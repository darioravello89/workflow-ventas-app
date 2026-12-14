import Foundation

public struct DatabaseCredentials: Codable, Equatable {
    public var host: String
    public var port: Int
    public var password: String
    public var certificateAuthority: String
    public var useManagedTunnel: Bool?
    public init(host: String, port: Int = 3306, password: String, certificateAuthority: String = "", useManagedTunnel: Bool = false) {
        self.host = host; self.port = port; self.password = password; self.certificateAuthority = certificateAuthority
        self.useManagedTunnel = useManagedTunnel
    }
    public func validate() throws {
        guard host.range(of: "^[A-Za-z0-9][A-Za-z0-9.:-]{0,252}$", options: .regularExpression) != nil,
              (1...65535).contains(port), !password.isEmpty, !password.contains("\0"),
              !password.contains("\n"), !password.contains("\r") else { throw WorkflowError.blocked("Revisá el servidor, puerto y contraseña de la BD.") }
    }
}
public struct DatabaseProspect: Decodable, Equatable, Identifiable {
    public var id: Int
    public var name: String
    public var phone: String
    public var business: String
    public var stage: String
    public var businessName: String?
    public var notes: String?
    public var workflowTag: String?
    public var tags: [String]?
}
public struct DatabaseBusiness: Decodable, Identifiable { public var id: Int; public var name: String }
public struct DatabaseProspectSnapshot { public var items: [DatabaseProspect]; public var tagsAvailable: Bool }
public protocol SalesSQLRunner {
    func execute(_ sql: String, credentials: DatabaseCredentials) async throws -> String
}
/// Uses the locally installed MariaDB client. No shell or command-line password.
public struct LocalMariaDBRunner: SalesSQLRunner {
    public init() {}
    public func execute(_ sql: String, credentials: DatabaseCredentials) async throws -> String {
        try credentials.validate()
        let tunnelPort = credentials.useManagedTunnel == true ? try await SalesDatabaseTunnel.shared.ensure(databaseHost: credentials.host, databasePort: credentials.port) : nil
        return try await Task.detached(priority: .utility) {
            let fm = FileManager.default
            let candidates = ["/opt/homebrew/bin/mariadb", "/opt/homebrew/bin/mysql", "/usr/local/bin/mariadb", "/usr/local/bin/mysql"]
            guard let executable = candidates.first(where: { fm.isExecutableFile(atPath: $0) }) else { throw WorkflowError.blocked("Falta el cliente MariaDB en esta Mac.") }
            let dir = fm.temporaryDirectory.appendingPathComponent("workflow-sales-db-" + UUID().uuidString)
            try fm.createDirectory(at: dir, withIntermediateDirectories: false, attributes: [.posixPermissions: 0o700])
            defer { try? fm.removeItem(at: dir) }
            func privateFile(_ name: String, _ content: Data = Data()) throws -> URL {
                let url = dir.appendingPathComponent(name)
                guard fm.createFile(atPath: url.path, contents: content, attributes: [.posixPermissions: 0o600]) else { throw WorkflowError.blocked("No se pudo preparar la conexión privada.") }
                return url
            }
            let escaped = credentials.password.replacingOccurrences(of: "\\", with: "\\\\").replacingOccurrences(of: "\"", with: "\\\"").replacingOccurrences(of: "\t", with: "\\t")
            let config = try privateFile("client.cnf", Data("[client]\npassword=\"\(escaped)\"\n".utf8))
            let input = try privateFile("input.sql", Data(sql.utf8))
            let output = try privateFile("output.json")
            let errors = try privateFile("error.txt")
            let stdin = try FileHandle(forReadingFrom: input)
            let stdout = try FileHandle(forWritingTo: output)
            let stderr = try FileHandle(forWritingTo: errors)
            defer { try? stdin.close(); try? stdout.close(); try? stderr.close() }
            let process = Process()
            process.executableURL = URL(fileURLWithPath: executable)
            process.arguments = ["--defaults-file=" + config.path, "--protocol=TCP", "--host=" + (tunnelPort == nil ? credentials.host : "127.0.0.1"),
                "--port=\(tunnelPort ?? credentials.port)", "--user=vendedor", "--database=xsoft", "--batch", "--raw", "--skip-column-names",
                "--default-character-set=utf8mb4", "--connect-timeout=8", "--skip-reconnect", "--local-infile=0"]
            process.arguments! += tunnelPort == nil ? ["--ssl", "--ssl-verify-server-cert"] : ["--skip-ssl"]
            if tunnelPort == nil && !credentials.certificateAuthority.isEmpty { process.arguments!.append("--ssl-ca=" + credentials.certificateAuthority) }
            process.environment = ["PATH": "/usr/bin:/bin:/opt/homebrew/bin", "HOME": fm.homeDirectoryForCurrentUser.path]
            process.standardInput = stdin; process.standardOutput = stdout; process.standardError = stderr
            try process.run()
            let timeout = DispatchWorkItem { if process.isRunning { process.terminate() } }
            DispatchQueue.global().asyncAfter(deadline: .now() + 20, execute: timeout)
            process.waitUntilExit(); timeout.cancel()
            guard process.terminationStatus == 0 else {
                let error = (try? String(contentsOf: errors)) ?? ""
                if error.localizedCaseInsensitiveContains("server does not support") || error.localizedCaseInsensitiveContains("does not support ssl") { throw WorkflowError.blocked("La BD no ofrece TLS. Necesitás un túnel SSH verificado o habilitar TLS en el servidor.") }
                if error.contains("2026") || error.localizedCaseInsensitiveContains("certificate") { throw WorkflowError.blocked("No se pudo verificar el certificado TLS de la BD. Revisá el servidor y el certificado CA.") }
                if error.contains("1045") { throw WorkflowError.blocked("La BD rechazó el usuario vendedor o su contraseña, o el host no está habilitado.") }
                if error.contains("1142") || error.contains("1143") { throw WorkflowError.blocked("Falta un permiso de prospectos para vendedor. Revisá el script de permisos.") }
                throw WorkflowError.blocked("No se completó la operación en la BD. Verificá la conexión antes de reintentar; la app conciliará los registros existentes.")
            }
            let bytes = try Data(contentsOf: output)
            guard bytes.count <= 4_000_000 else { throw WorkflowError.blocked("La consulta excedió el límite de lectura.") }
            return String(decoding: bytes, as: UTF8.self)
        }.value
    }
}
public struct DirectSalesDatabase {
    public static let sellerID = 405 // Verified against XPortal's vendedor account, 2026-12-14.
    private let runner: any SalesSQLRunner
    private var stageNamesSQL: String { SalesStage.allCases.map { Self.literal($0.title) }.joined(separator: ",") }
    public init(runner: any SalesSQLRunner = LocalMariaDBRunner()) { self.runner = runner }
    static func literal(_ text: String) -> String {
        text.isEmpty ? "_utf8mb4''" : "CONVERT(0x" + text.utf8.map { String(format: "%02x", $0) }.joined() + " USING utf8mb4)"
    }
    private func rows<T: Decodable>(_ output: String, as: T.Type) throws -> [T] {
        try output.split(separator: "\n").filter { $0.first == "{" }.map { try JSONDecoder().decode(T.self, from: Data($0.utf8)) }
    }
    public func test(_ credentials: DatabaseCredentials) async throws {
        let output = try await runner.execute("SELECT CURRENT_USER(); SHOW SESSION STATUS LIKE 'Ssl_cipher'; SELECT ID_Prospecto,Nombre_Contacto,Telefono,ID_Rubro,ID_Usuario FROM xsoft.t_emp_Prospecto LIMIT 0; SELECT JSON_OBJECT('engine',ENGINE) FROM information_schema.TABLES WHERE TABLE_SCHEMA='xsoft' AND TABLE_NAME IN ('t_emp_Prospecto','t_emp_ProspectoSeguimiento');", credentials: credentials)
        let lines = output.split(separator: "\n")
        guard lines.first?.hasPrefix("vendedor@") == true,
              (credentials.useManagedTunnel == true || lines.contains(where: { $0.hasPrefix("Ssl_cipher\t") && $0.split(separator: "\t").count == 2 })) else { throw WorkflowError.blocked("La conexión debe usar vendedor y cifrado TLS o el túnel SSH verificado.") }
        struct TableEngine: Decodable { var engine: String }
        let engines = try rows(output, as: TableEngine.self)
        guard engines.count == 2, engines.allSatisfy({ $0.engine.lowercased() == "innodb" }) else { throw WorkflowError.blocked("Las tablas de prospectos y seguimientos deben admitir transacciones InnoDB antes de habilitar la conexión.") }
    }
    public func businesses(_ credentials: DatabaseCredentials) async throws -> [DatabaseBusiness] {
        let output = try await runner.execute("SELECT JSON_OBJECT('id',ID_Rubro,'name',Nombre) FROM xsoft.t_mae_Rubro WHERE Nombre IS NOT NULL ORDER BY Nombre LIMIT 500;", credentials: credentials)
        return try rows(output, as: DatabaseBusiness.self)
    }
    /// Link only an exact phone with one global match, owned by this salesperson.
    public func uniqueExistingProspect(phone: String, credentials: DatabaseCredentials) async throws -> DatabaseProspect? {
        guard WorkflowEngine.validPhone(phone) else { return nil }
        let number = Self.literal(phone)
        let sql = """
        SELECT JSON_OBJECT('id',p.ID_Prospecto,'name',COALESCE(p.Nombre_Contacto,''),'phone',REGEXP_REPLACE(p.Telefono,'[^0-9]',''),'business',COALESCE(r.Nombre,''),'businessName',COALESCE(p.Nombre_Negocio,''),'notes',COALESCE(p.Notas,''),'stage',COALESCE(e.Nombre,''))
        FROM xsoft.t_emp_Prospecto p LEFT JOIN xsoft.t_mae_Rubro r ON r.ID_Rubro=p.ID_Rubro
        LEFT JOIN xsoft.t_emp_ProspectoEstado e ON e.ID_ProspectoEstado=p.ID_ProspectoEstado
        WHERE p.ID_Usuario=405 AND p.Activo=1 AND REGEXP_REPLACE(COALESCE(p.Telefono,''),'[^0-9]','')=\(number)
        AND (SELECT COUNT(*) FROM xsoft.t_emp_Prospecto WHERE REGEXP_REPLACE(COALESCE(Telefono,''),'[^0-9]','')=\(number))=1 LIMIT 1;
        """
        return try rows(await runner.execute(sql, credentials: credentials), as: DatabaseProspect.self).first
    }
    public func prospects(_ credentials: DatabaseCredentials) async throws -> [DatabaseProspect] {
        try await prospectSnapshot(credentials).items
    }
    public func prospectSnapshot(_ credentials: DatabaseCredentials) async throws -> DatabaseProspectSnapshot {
        let sql = """
        SELECT JSON_OBJECT('id',p.ID_Prospecto,'name',COALESCE(p.Nombre_Contacto,''),'phone',COALESCE(p.Telefono,''),'business',COALESCE(r.Nombre,''),'businessName',COALESCE(p.Nombre_Negocio,''),'notes',COALESCE(p.Notas,''),'stage',COALESCE(e.Nombre,''),
        'tags',(SELECT COALESCE(JSON_ARRAYAGG(t.Nombre),JSON_ARRAY()) FROM xsoft.t_emp_ProspectoEtiquetaRelacion rel JOIN xsoft.t_emp_ProspectoEtiqueta t ON t.ID_ProspectoEtiqueta=rel.ID_ProspectoEtiqueta WHERE rel.ID_Prospecto=p.ID_Prospecto AND t.ID_Empresa=1 AND t.ID_UsuarioAmbito=405 AND t.activo=1),
        'workflowTag',(SELECT IF(COUNT(*)=1,MIN(t.Nombre),NULL) FROM xsoft.t_emp_ProspectoEtiquetaRelacion rel JOIN xsoft.t_emp_ProspectoEtiqueta t ON t.ID_ProspectoEtiqueta=rel.ID_ProspectoEtiqueta WHERE rel.ID_Prospecto=p.ID_Prospecto AND t.ID_Empresa=1 AND t.ID_UsuarioAmbito=405 AND t.activo=1 AND t.Nombre IN (\(stageNamesSQL))))
        FROM xsoft.t_emp_Prospecto p LEFT JOIN xsoft.t_mae_Rubro r ON r.ID_Rubro=p.ID_Rubro
        LEFT JOIN xsoft.t_emp_ProspectoEstado e ON e.ID_ProspectoEstado=p.ID_ProspectoEstado
        WHERE p.ID_Usuario=405 AND p.Activo=1 ORDER BY COALESCE(p.fecha_update,p.fecha_insert) DESC,p.ID_Prospecto DESC LIMIT 100;
        """
        do {
            let output = try await runner.execute(sql, credentials: credentials)
            return DatabaseProspectSnapshot(items: try rows(output, as: DatabaseProspect.self), tagsAvailable: true)
        } catch {
            guard error.localizedDescription.hasPrefix("Falta un permiso") else { throw error }
            let fallback = """
            SELECT JSON_OBJECT('id',p.ID_Prospecto,'name',COALESCE(p.Nombre_Contacto,''),'phone',COALESCE(p.Telefono,''),'business',COALESCE(r.Nombre,''),'businessName',COALESCE(p.Nombre_Negocio,''),'notes',COALESCE(p.Notas,''),'stage',COALESCE(e.Nombre,''))
            FROM xsoft.t_emp_Prospecto p LEFT JOIN xsoft.t_mae_Rubro r ON r.ID_Rubro=p.ID_Rubro
            LEFT JOIN xsoft.t_emp_ProspectoEstado e ON e.ID_ProspectoEstado=p.ID_ProspectoEstado
            WHERE p.ID_Usuario=405 AND p.Activo=1 ORDER BY COALESCE(p.fecha_update,p.fecha_insert) DESC,p.ID_Prospecto DESC LIMIT 100;
            """
            let output = try await runner.execute(fallback, credentials: credentials)
            return DatabaseProspectSnapshot(items: try rows(output, as: DatabaseProspect.self), tagsAvailable: false)
        }
    }
    /// Existing matches are never overwritten or merged; ambiguous identities stop the registration.
    public func register(name: String, phone: String, businessID: Int, credentials: DatabaseCredentials) async throws -> Int {
        let name = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !name.isEmpty, name.count <= 255, name.contains(where: { $0.isLetter }), WorkflowEngine.validPhone(phone), businessID > 0 else { throw WorkflowError.blocked("Completá nombre real, teléfono internacional verificado y rubro.") }
        try await test(credentials)
        let phoneSQL = Self.literal(phone), nameSQL = Self.literal(name)
        let lockSQL = Self.literal("workflow-sales-" + String(digest(Data(phone.utf8)).prefix(40)))
        let sql = """
        SET SESSION max_statement_time=12;
        SET @locked=GET_LOCK(\(lockSQL),5);
        START TRANSACTION;
        SELECT COUNT(*),MIN(ID_Prospecto),MIN(ID_Usuario),MIN(Activo+0) INTO @matches,@existing,@owner,@active FROM xsoft.t_emp_Prospecto
        WHERE REGEXP_REPLACE(COALESCE(Telefono,''),'[^0-9]','')=\(phoneSQL);
        INSERT INTO xsoft.t_emp_Prospecto (Nombre_Contacto,Telefono,ID_Rubro,ID_Usuario,ID_UsuarioOriginal,Fecha_Contacto,Notas,fecha_insert,usuario_insert)
        SELECT \(nameSQL),\(phoneSQL),\(businessID),405,405,DATE(CONVERT_TZ(UTC_TIMESTAMP(),'+00:00','-03:00')),'',CONVERT_TZ(UTC_TIMESTAMP(),'+00:00','-03:00'),'vendedor'
        WHERE @locked=1 AND @matches=0 AND EXISTS(SELECT 1 FROM xsoft.t_mae_Rubro WHERE ID_Rubro=\(businessID));
        SET @created=ROW_COUNT();
        SET @result=IF(@locked=1 AND @created=1,LAST_INSERT_ID(),IF(@locked=1 AND @matches=1 AND @owner=405 AND @active=1,@existing,0));
        COMMIT;
        SELECT JSON_OBJECT('id',COALESCE(@result,0));
        DO RELEASE_LOCK(\(lockSQL));
        """
        let output = try await runner.execute(sql, credentials: credentials)
        struct Result: Decodable { var id: Int }
        guard let result = try rows(output, as: Result.self).first, result.id > 0 else { throw WorkflowError.blocked("No se registró: hay una coincidencia ambigua, de otro vendedor, un rubro inexistente o una operación concurrente. Revisá la ficha en XPortal.") }
        // Read back the exact ID and phone after committing, including retries after uncertain results.
        let check = try await runner.execute("SELECT JSON_OBJECT('id',ID_Prospecto) FROM xsoft.t_emp_Prospecto WHERE ID_Prospecto=\(result.id) AND ID_Usuario=405 AND REGEXP_REPLACE(COALESCE(Telefono,''),'[^0-9]','')=\(phoneSQL) AND (SELECT COUNT(*) FROM xsoft.t_emp_Prospecto WHERE REGEXP_REPLACE(COALESCE(Telefono,''),'[^0-9]','')=\(phoneSQL))=1 LIMIT 1;", credentials: credentials)
        guard try rows(check, as: Result.self).first?.id == result.id else { throw WorkflowError.blocked("Alta enviada a la BD, pendiente de verificar. No repitas el alta manualmente.") }
        return result.id
    }
    public func recordStage(databaseID: Int, expectedPhone: String, eventID: UUID, stage: SalesStage, reason: String, credentials: DatabaseCredentials) async throws {
        guard databaseID > 0, WorkflowEngine.validPhone(expectedPhone), !reason.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty, reason.count <= 2000 else { throw WorkflowError.blocked("Falta la ficha, su identidad o el motivo de clasificación.") }
        try await test(credentials)
        let phone = Self.literal(expectedPhone)
        let enginesOutput = try await runner.execute("SELECT JSON_OBJECT('engine',ENGINE) FROM information_schema.TABLES WHERE TABLE_SCHEMA='xsoft' AND TABLE_NAME IN ('t_emp_ProspectoEtiqueta','t_emp_ProspectoEtiquetaRelacion');", credentials: credentials)
        struct TagEngine: Decodable { var engine: String }
        let tagEngines = try rows(enginesOutput, as: TagEngine.self)
        guard tagEngines.count == 2, tagEngines.allSatisfy({ $0.engine.lowercased() == "innodb" }) else { throw WorkflowError.blocked("Las etiquetas requieren tablas InnoDB para registrarse de forma transaccional.") }
        let marker = "[Workflow Ventas:" + eventID.uuidString.lowercased() + "]"
        let prefix = Self.literal(marker + "%")
        let comment = Self.literal(marker + " Estado: " + stage.title + ". " + reason)
        let lock = Self.literal("wf-stage-" + eventID.uuidString.lowercased())
        let sql = """
        SET SESSION max_statement_time=12;
        SET @locked=GET_LOCK(\(lock),5);
        START TRANSACTION;
        SELECT ID_Prospecto FROM xsoft.t_emp_Prospecto WHERE ID_Prospecto=\(databaseID) AND ID_Usuario=405 FOR UPDATE;
        INSERT IGNORE INTO xsoft.t_emp_ProspectoEtiqueta (ID_Empresa,ID_UsuarioAmbito,Nombre,usuario_insert,fecha_insert)
        SELECT 1,405,\(Self.literal(stage.title)),'vendedor',CONVERT_TZ(UTC_TIMESTAMP(),'+00:00','-03:00')
        FROM xsoft.t_emp_Prospecto p WHERE p.ID_Prospecto=\(databaseID) AND p.ID_Usuario=405 AND p.Activo=1 AND REGEXP_REPLACE(COALESCE(p.Telefono,''),'[^0-9]','')=\(phone) AND @locked=1;
        SET @tag=(SELECT MIN(ID_ProspectoEtiqueta) FROM xsoft.t_emp_ProspectoEtiqueta WHERE ID_Empresa=1 AND ID_UsuarioAmbito=405 AND Nombre=\(Self.literal(stage.title)) AND activo=1);
        INSERT INTO xsoft.t_emp_ProspectoSeguimiento (ID_Prospecto,Comentarios,ID_EstadoProspecto,fecha_insert,usuario_insert)
        SELECT p.ID_Prospecto,\(comment),p.ID_ProspectoEstado,CONVERT_TZ(UTC_TIMESTAMP(),'+00:00','-03:00'),'vendedor'
        FROM xsoft.t_emp_Prospecto p WHERE p.ID_Prospecto=\(databaseID) AND p.ID_Usuario=405 AND p.Activo=1 AND REGEXP_REPLACE(COALESCE(p.Telefono,''),'[^0-9]','')=\(phone) AND @locked=1 AND @tag IS NOT NULL
        AND NOT EXISTS (SELECT 1 FROM xsoft.t_emp_ProspectoSeguimiento WHERE ID_Prospecto=\(databaseID) AND Comentarios LIKE \(prefix));
        SET @added=ROW_COUNT();
        DELETE rel FROM xsoft.t_emp_ProspectoEtiquetaRelacion rel
        JOIN xsoft.t_emp_ProspectoEtiqueta t ON t.ID_ProspectoEtiqueta=rel.ID_ProspectoEtiqueta
        WHERE rel.ID_Prospecto=\(databaseID) AND t.ID_Empresa=1 AND t.ID_UsuarioAmbito=405 AND t.Nombre IN (\(stageNamesSQL))
        AND rel.ID_ProspectoEtiqueta<>@tag AND @added=1 AND @locked=1;
        INSERT INTO xsoft.t_emp_ProspectoEtiquetaRelacion (ID_Prospecto,ID_ProspectoEtiqueta,usuario_insert,fecha_insert)
        SELECT \(databaseID),@tag,'vendedor',CONVERT_TZ(UTC_TIMESTAMP(),'+00:00','-03:00') WHERE @added=1 AND @locked=1
        AND NOT EXISTS(SELECT 1 FROM xsoft.t_emp_ProspectoEtiquetaRelacion WHERE ID_Prospecto=\(databaseID) AND ID_ProspectoEtiqueta=@tag);
        UPDATE xsoft.t_emp_Prospecto SET Notas=CONCAT(\(comment),CHAR(10),COALESCE(Notas,'')),
        Fecha_Proximo_Seguimiento=IF(\(stage.suppressesContact ? 1 : 0)=1,NULL,Fecha_Proximo_Seguimiento),
        Hora_Proximo_Seguimiento=IF(\(stage.suppressesContact ? 1 : 0)=1,NULL,Hora_Proximo_Seguimiento),
        fecha_update=CONVERT_TZ(UTC_TIMESTAMP(),'+00:00','-03:00'),usuario_update='vendedor'
        WHERE ID_Prospecto=\(databaseID) AND ID_Usuario=405 AND Activo=1 AND REGEXP_REPLACE(COALESCE(Telefono,''),'[^0-9]','')=\(phone) AND @locked=1 AND @added=1;
        COMMIT;
        DO RELEASE_LOCK(\(lock));
        """
        _ = try await runner.execute(sql, credentials: credentials)
        let check = try await runner.execute("SELECT JSON_OBJECT('id',p.ID_Prospecto) FROM xsoft.t_emp_Prospecto p WHERE p.ID_Prospecto=\(databaseID) AND p.ID_Usuario=405 AND REGEXP_REPLACE(COALESCE(p.Telefono,''),'[^0-9]','')=\(phone) AND (\(stage.suppressesContact ? 1 : 0)=0 OR p.Fecha_Proximo_Seguimiento IS NULL) AND EXISTS(SELECT 1 FROM xsoft.t_emp_ProspectoEtiquetaRelacion rel JOIN xsoft.t_emp_ProspectoEtiqueta t ON t.ID_ProspectoEtiqueta=rel.ID_ProspectoEtiqueta WHERE rel.ID_Prospecto=p.ID_Prospecto AND t.ID_Empresa=1 AND t.ID_UsuarioAmbito=405 AND t.activo=1 AND t.Nombre=\(Self.literal(stage.title))) AND EXISTS(SELECT 1 FROM xsoft.t_emp_ProspectoSeguimiento s WHERE s.ID_Prospecto=p.ID_Prospecto AND s.Comentarios LIKE \(prefix)) LIMIT 1;", credentials: credentials)
        struct Result: Decodable { var id: Int }
        guard try rows(check, as: Result.self).first?.id == databaseID else { throw WorkflowError.blocked("La clasificación quedó pendiente de verificar en la BD.") }
    }
    /// Append a versioned state summary, preserving existing notes and numeric CRM stage.
    /// An uncertain retry uses the same event; only verified notes + history confirm success.
    public func recordSummary(databaseID: Int, expectedPhone: String, summary: ConversationSummary, credentials: DatabaseCredentials) async throws {
        guard databaseID > 0, WorkflowEngine.validPhone(expectedPhone), !summary.text.isEmpty, summary.text.count <= 2000,
              summary.sourceFingerprint.count == 64, summary.sourceFingerprint.allSatisfy({ $0.isHexDigit }),
              !summary.text.contains("[workflow-sales-summary:"), !summary.text.contains("[/workflow-sales-summary]") else { throw WorkflowError.blocked("Falta un resumen válido o una identidad verificada.") }
        try await test(credentials)
        let phone = Self.literal(expectedPhone), comment = Self.literal(summary.notesBlock)
        let prefix = Self.literal("[workflow-sales-summary:" + summary.eventID.uuidString.lowercased() + ";%")
        let lock = Self.literal("workflow-sales-summary-\(databaseID)")
        struct Check: Decodable { let notes: String }
        let before = try await runner.execute("SELECT JSON_OBJECT('notes',COALESCE(Notas,'')) FROM xsoft.t_emp_Prospecto WHERE ID_Prospecto=\(databaseID) AND ID_Usuario=405 AND Activo=1 AND REGEXP_REPLACE(COALESCE(Telefono,''),'[^0-9]','')=\(phone) LIMIT 1;", credentials: credentials)
        guard let current = try rows(before, as: Check.self).first else { throw WorkflowError.blocked("La ficha no coincide con el teléfono y vendedor esperados.") }
        if let newer = ConversationSummary.latest(in: current.notes), newer.eventID != summary.eventID, newer.updatedAt > summary.updatedAt {
            throw WorkflowError.blocked("Existe un resumen más reciente en la BD. Revisá la ficha antes de guardar este contexto.")
        }
        let expectedNotesHash = Self.literal(digest(Data(current.notes.utf8)))
        let sql = """
        SET SESSION max_statement_time=12;
        SET @locked=GET_LOCK(\(lock),5);
        START TRANSACTION;
        SELECT ID_Prospecto FROM xsoft.t_emp_Prospecto WHERE ID_Prospecto=\(databaseID) AND ID_Usuario=405 FOR UPDATE;
        INSERT INTO xsoft.t_emp_ProspectoSeguimiento (ID_Prospecto,Comentarios,ID_EstadoProspecto,fecha_insert,usuario_insert)
        SELECT p.ID_Prospecto,\(comment),p.ID_ProspectoEstado,CONVERT_TZ(UTC_TIMESTAMP(),'+00:00','-03:00'),'vendedor'
        FROM xsoft.t_emp_Prospecto p WHERE p.ID_Prospecto=\(databaseID) AND p.ID_Usuario=405 AND p.Activo=1
        AND REGEXP_REPLACE(COALESCE(p.Telefono,''),'[^0-9]','')=\(phone) AND @locked=1
        AND SHA2(COALESCE(p.Notas,''),256)=\(expectedNotesHash)
        AND NOT EXISTS(SELECT 1 FROM xsoft.t_emp_ProspectoSeguimiento WHERE ID_Prospecto=\(databaseID) AND Comentarios LIKE \(prefix));
        SET @added=ROW_COUNT();
        UPDATE xsoft.t_emp_Prospecto SET Notas=CONCAT(\(comment),CHAR(10),COALESCE(Notas,'')),
        fecha_update=CONVERT_TZ(UTC_TIMESTAMP(),'+00:00','-03:00'),usuario_update='vendedor'
        WHERE ID_Prospecto=\(databaseID) AND ID_Usuario=405 AND Activo=1
        AND REGEXP_REPLACE(COALESCE(Telefono,''),'[^0-9]','')=\(phone) AND @locked=1 AND @added=1
        AND SHA2(COALESCE(Notas,''),256)=\(expectedNotesHash);
        COMMIT;
        DO RELEASE_LOCK(\(lock));
        """
        _ = try await runner.execute(sql, credentials: credentials)
        let output = try await runner.execute("SELECT JSON_OBJECT('notes',COALESCE(p.Notas,'')) FROM xsoft.t_emp_Prospecto p WHERE p.ID_Prospecto=\(databaseID) AND p.ID_Usuario=405 AND p.Activo=1 AND REGEXP_REPLACE(COALESCE(p.Telefono,''),'[^0-9]','')=\(phone) AND LOCATE(\(comment),COALESCE(p.Notas,''))>0 AND EXISTS(SELECT 1 FROM xsoft.t_emp_ProspectoSeguimiento s WHERE s.ID_Prospecto=p.ID_Prospecto AND s.Comentarios=\(comment)) LIMIT 1;", credentials: credentials)
        guard let check = try rows(output, as: Check.self).first, let stored = ConversationSummary.latest(in: check.notes),
              stored.eventID == summary.eventID, stored.text == summary.text else { throw WorkflowError.blocked("El resumen quedó pendiente de verificar, o hay un resumen más reciente en la BD.") }
    }

}
