import Foundation

public struct SalesTokens: Codable {
    public var accessToken: String
    public var refreshToken: String
}
public struct InputPage: Decodable { public var items:[InputConversation];public var hasMore:Bool;public var page:Int;public var unverifiedCount:Int?;public var observedAt:Date }
public struct APIProblem: Error, LocalizedError {
    public var status:Int
    public var message:String
    public var errorDescription:String? {message}
}
private struct Envelope<T:Decodable>: Decodable { var success:Bool;var data:T?;var error:Failure? }
private struct Failure:Decodable {var code:String;var message:String}
private final class NoRedirects:NSObject,URLSessionTaskDelegate {
    func urlSession(_ session:URLSession,task:URLSessionTask,willPerformHTTPRedirection response:HTTPURLResponse,newRequest request:URLRequest,completionHandler:@escaping(URLRequest?)->Void) {completionHandler(nil)}
}
@MainActor public final class SalesAPI {
    private let base=URL(string:"https://backend.xsoft-sistemas.com/api/mobile/v1/")!
    private let session:URLSession
    private let redirectGuard=NoRedirects()
    private var tokens:SalesTokens?
    private var refreshTask:Task<SalesTokens,Error>?
    private var sessionGeneration=UUID()
    private var sessionRestoreAllowed = true
    public var onTokens:((SalesTokens?)throws->Void)?
    public var signedIn:Bool {tokens != nil}
    public func restoreSession(_ saved: SalesTokens) {
        guard sessionRestoreAllowed, tokens == nil else { return }
        tokens = saved; sessionRestoreAllowed = false
    }
    public init(tokens:SalesTokens?=nil) {
        self.tokens=tokens
        let config=URLSessionConfiguration.ephemeral;config.httpCookieStorage=nil;config.urlCache=nil;config.timeoutIntervalForRequest=20
        session=URLSession(configuration:config,delegate:redirectGuard,delegateQueue:nil)
    }
    public func login(username:String,password:String) async throws {
        sessionRestoreAllowed = false
        let pair:SalesTokens=try await raw("auth/login",method:"POST",body:JSONSerialization.data(withJSONObject:["username":username,"password":password,"remember":true]),authenticated:false)
        guard !pair.accessToken.isEmpty,!pair.refreshToken.isEmpty else {throw APIProblem(status:502,message:"Sesión incompleta.")}
        try onTokens?(pair);tokens=pair
    }
    public func logout() async throws {
        sessionRestoreAllowed = false
        struct Empty:Decodable {}
        let access=tokens?.accessToken
        sessionGeneration=UUID();refreshTask?.cancel();refreshTask=nil;tokens=nil;try onTokens?(nil)
        guard let access else{return}
        let _:Empty=try await raw("auth/logout",method:"POST",body:Data("{}".utf8),authenticated:true,tokenOverride:access)
    }
    public func conversations(page:Int) async throws -> InputPage {try await request("sales-workflow/conversations?page=\(page)")}
    public func publish(_ r:RemoteReview,objective:String) async throws -> RemoteReceipt {
        let encoder=JSONEncoder()
        return try await request("sales-workflow/reviews",method:"POST",body:encoder.encode(SalesPublishBody(r,objective:objective)))
    }
    public func receipt(_ r:RemoteReview) async throws -> RemoteReceipt {try await request("sales-workflow/reviews/\(r.review.draftID.uuidString.lowercased())/\(r.review.revision)")}
    public func invalidate(_ r:RemoteReview) async throws {
        struct Result:Decodable{var invalidated:Bool}
        let _:Result=try await request("sales-workflow/reviews/\(r.review.draftID.uuidString.lowercased())/invalidate",method:"POST",body:Data("{}".utf8))
    }
    private func request<T:Decodable>(_ path:String,method:String="GET",body:Data?=nil) async throws -> T {
        let generation=sessionGeneration
        do{return try await raw(path,method:method,body:body,authenticated:true)}
        catch let error as APIProblem where error.status==401 {
            guard generation==sessionGeneration else{throw APIProblem(status:401,message:"La sesión fue cerrada.")}
            if refreshTask == nil {
                guard let current=tokens else {throw error}
                refreshTask=Task {
                    let refreshed:SalesTokens=try await self.raw("auth/refresh",method:"POST",body:JSONSerialization.data(withJSONObject:["refreshToken":current.refreshToken]),authenticated:false)
                    return refreshed
                }
            }
            do {let pair=try await refreshTask!.value;guard generation==sessionGeneration else{throw APIProblem(status:401,message:"La sesión fue cerrada.")};try onTokens?(pair);tokens=pair;refreshTask=nil}
            catch {if generation==sessionGeneration {refreshTask=nil;tokens=nil;try? onTokens?(nil)};throw error}
            return try await raw(path,method:method,body:body,authenticated:true)
        }
    }
    private func raw<T:Decodable>(_ path:String,method:String,body:Data?,authenticated:Bool,tokenOverride:String?=nil) async throws -> T {
        guard let url=URL(string:path,relativeTo:base)?.absoluteURL,url.host==base.host,url.scheme=="https" else {throw APIProblem(status:400,message:"Origen inválido.")}
        var req=URLRequest(url:url);req.httpMethod=method;req.httpBody=body;req.setValue("application/json",forHTTPHeaderField:"Content-Type")
        if authenticated {guard let access=tokenOverride ?? tokens?.accessToken else{throw APIProblem(status:401,message:"Ingresá a XPortal para conectar Ventas.")};req.setValue("Bearer "+access,forHTTPHeaderField:"Authorization")}
        let (data,response)=try await session.data(for:req)
        guard let http=response as? HTTPURLResponse else{throw APIProblem(status:502,message:"Respuesta no verificable.")}
        guard data.count<=8_000_000 else{throw APIProblem(status:502,message:"La respuesta supera el límite permitido.")}
        guard (200..<300).contains(http.statusCode) else {
            let message=http.statusCode==404 ? "El puente de Ventas todavía no está publicado en el backend." : http.statusCode==403 ? "Esta cuenta no tiene permiso para conectar Workflow Ventas." : "No se completó la conexión con XPortal (\(http.statusCode))."
            throw APIProblem(status:http.statusCode,message:message)
        }
        let value=try Self.decoder().decode(Envelope<T>.self,from:data)
        guard value.success,let result=value.data else{throw APIProblem(status:http.statusCode,message:value.error?.message ?? "Respuesta incompleta.")}
        return result
    }
    public static func decoder()->JSONDecoder {
        let decoder=JSONDecoder();decoder.dateDecodingStrategy = .custom { d in
            let value=try d.singleValueContainer().decode(String.self)
            let fractional=ISO8601DateFormatter();fractional.formatOptions=[.withInternetDateTime,.withFractionalSeconds]
            guard let date=fractional.date(from:value) ?? ISO8601DateFormatter().date(from:value) else{throw APIProblem(status:502,message:"Fecha de origen inválida.")}
            return date
        };return decoder
    }
}
