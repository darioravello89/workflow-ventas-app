import Foundation
import Darwin

public protocol WorkspaceStorage: AnyObject {
    func load() throws -> Workspace
    func save(_ workspace: Workspace) throws
}
/// One writer for the whole lifetime of the process; refuse a second app instance.
public final class FileStorage: WorkspaceStorage {
    public let directory: URL
    private var descriptor: Int32 = -1
    public init(directory: URL) throws {
        self.directory = directory
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true, attributes: [.posixPermissions: 0o700])
        descriptor = Darwin.open(directory.appendingPathComponent("workspace.lock").path, O_CREAT | O_RDWR, 0o600)
        guard descriptor >= 0, flock(descriptor, LOCK_EX | LOCK_NB) == 0 else {
            if descriptor >= 0 { Darwin.close(descriptor); descriptor = -1 }
            throw WorkflowError.blocked("Workflow Ventas ya está abierto o no puede bloquear su almacenamiento.")
        }
    }
    deinit { if descriptor >= 0 { flock(descriptor, LOCK_UN); Darwin.close(descriptor) } }
    public func load() throws -> Workspace {
        let url = directory.appendingPathComponent("workspace.json")
        guard FileManager.default.fileExists(atPath: url.path) else { return Workspace() }
        let value = try JSONDecoder().decode(Workspace.self, from: Data(contentsOf: url))
        guard value.schema == 1 else { throw WorkflowError.blocked("Formato de datos no compatible. No se sobrescribió el archivo.") }
        return value
    }
    public func save(_ workspace: Workspace) throws {
        let url = directory.appendingPathComponent("workspace.json")
        let data = try JSONEncoder().encode(workspace)
        try data.write(to: url, options: [.atomic])
        try FileManager.default.setAttributes([.posixPermissions: 0o600], ofItemAtPath: url.path)
        // Read back before publishing the new in-memory state.
        guard try JSONDecoder().decode(Workspace.self, from: Data(contentsOf: url)) == workspace else { throw WorkflowError.blocked("No se pudo verificar la persistencia.") }
    }
    public func importAttachment(_ url: URL) throws -> Attachment {
        let bytes = try Data(contentsOf: url, options: .mappedIfSafe)
        guard bytes.count <= 25_000_000 else { throw WorkflowError.blocked("El archivo supera 25 MB.") }
        let hash = digest(bytes)
        let folder = directory.appendingPathComponent("attachments")
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true, attributes: [.posixPermissions: 0o700])
        let target = folder.appendingPathComponent(hash + "." + url.pathExtension)
        try bytes.write(to: target, options: .atomic)
        try FileManager.default.setAttributes([.posixPermissions: 0o600], ofItemAtPath: target.path)
        return Attachment(name: url.lastPathComponent, path: target.path, sha256: hash)
    }
}
