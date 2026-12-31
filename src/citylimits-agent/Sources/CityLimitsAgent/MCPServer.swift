import CityLimitsCore
import Synchronization

/// Offers the agent's tools over the Model Context Protocol, on its stdio transport: a JSON-RPC
/// message a line. It answers clients of both eras, those that open with `initialize` and those
/// that say their version with every request, as from 2026-07-28. It's written by hand, as three
/// methods are little to follow and a library would be a dependency.
final class MCPServer {
    private static let modernVersion = "2026-07-28"
    /// The versions that open with `initialize`, the latest first.
    private static let olderVersions = ["2025-11-25", "2025-06-18", "2025-03-26", "2024-11-05"]
    private static let meta = "io.modelcontextprotocol/"
    private static let maxLineBytes = 1024 * 1024
    private static let cacheMilliseconds = 3_600_000

    private struct Failure: Error {
        let code: Int
        let message: String
        var data: JSON?

        static func badRequest(_ message: String) -> Failure { Failure(code: -32600, message: message) }
        static func badParameters(_ message: String) -> Failure { Failure(code: -32602, message: message) }
    }

    private let tools: AgentTools
    private let calls: MCPCalls
    private let identity: JSON
    private var hasInitialized = false

    init(_ tools: AgentTools, calls: MCPCalls, version: String) {
        (self.tools, self.calls) = (tools, calls)
        identity = .object([("name", .string("citylimits-agent")), ("title", .string("City Limits")), ("version", .string(version))])
    }

    /// The answer to a line, or nil when there's none to give.
    func answer(_ line: String) -> String? {
        guard !line.allSatisfy(\.isWhitespace) else { return nil }
        guard line.utf8.count <= Self.maxLineBytes, let message = try? JSON.parse(line) else {
            return write(nil, Failure(code: -32700, message: "The line isn't JSON, or is over \(Self.maxLineBytes) bytes."))
        }
        guard var request = try? JSONFields(message, at: "") else { return write(nil, .badRequest("A message is one JSON object.")) }
        let id = request.value("id")
        // A notification wants no answer, and the one that matters has been seen to already.
        if !request.has("id"), (try? request.string("method")) ?? nil != nil { return nil }
        guard let id, MCPCalls.isID(id) else { return write(nil, .badRequest("id: needs text or a whole number.")) }
        guard let method = (try? request.string("method")) ?? nil else { return write(id, .badRequest("method: is required.")) }
        guard calls.begin(id) else { return nil }
        do throws(Failure) {
            let parameters = request.value("params") ?? .object([])
            guard let fields = try? JSONFields(parameters, at: "params") else { throw .badParameters("params: needs an object.") }
            let result = try self.result(of: method, fields)
            guard calls.finish(id) else { return nil }
            return JSON.object([("jsonrpc", .string("2.0")), ("id", id), ("result", .object(result))]).line()
        } catch {
            return calls.finish(id) ? write(id, error) : nil
        }
    }

    private func write(_ id: JSON?, _ failure: Failure) -> String {
        let error = [("code", JSON.int(failure.code)), ("message", .string(failure.message))] + (failure.data.map { [("data", $0)] } ?? [])
        return JSON.object([("jsonrpc", .string("2.0"))] + (id.map { [("id", $0)] } ?? []) + [("error", .object(error))]).line()
    }

    private typealias Fields = [(key: String, value: JSON)]

    private func result(of method: String, _ parameters: JSONFields) throws(Failure) -> Fields {
        var parameters = parameters
        if method == "initialize" {
            hasInitialized = true
            return older((try? parameters.string("protocolVersion")) ?? nil)
        }
        let meta = (try? parameters.object("_meta")) ?? nil
        if var meta, meta.has(Self.meta + "protocolVersion") {
            try checkModern(&meta)
            let (fields, isCacheable): (Fields, Bool) = switch method {
            case "server/discover":
                ([("supportedVersions", .array([.string(Self.modernVersion)])), ("capabilities", Self.capabilities), ("instructions", .string(AgentTools.instructions))], true)
            case "tools/list": ([("tools", .array(AgentTools.definitions))], true)
            case "tools/call": (try call(&parameters), false)
            default: throw unknown(method)
            }
            return [("resultType", .string("complete"))] + fields
                + (isCacheable ? [("ttlMs", .int(Self.cacheMilliseconds)), ("cacheScope", .string("public"))] : [])
                + [("_meta", .object([(Self.meta + "serverInfo", identity)]))]
        }
        if method == "ping" { return [] }
        guard ["server/discover", "tools/list", "tools/call"].contains(method) else { throw unknown(method) }
        guard hasInitialized, method != "server/discover" else {
            throw .badParameters("params._meta: needs \(Self.meta)protocolVersion, such as \(Self.modernVersion). Older clients send initialize first.")
        }
        return method == "tools/list" ? [("tools", .array(AgentTools.definitions))] : try call(&parameters)
    }

    private static let capabilities = JSON.object([("tools", .object([]))])

    private func unknown(_ method: String) -> Failure { Failure(code: -32601, message: "There's no method \(method.prefix(80)).") }

    private func older(_ asked: String?) -> Fields {
        let version = asked.flatMap { Self.olderVersions.contains($0) ? $0 : nil } ?? Self.olderVersions[0]
        return [("protocolVersion", .string(version)), ("capabilities", Self.capabilities), ("serverInfo", identity), ("instructions", .string(AgentTools.instructions))]
    }

    private func checkModern(_ meta: inout JSONFields) throws(Failure) {
        let version: String
        let capabilities: JSONFields?
        do throws(FormatError) {
            version = try meta.requiredString(Self.meta + "protocolVersion")
            capabilities = try meta.object(Self.meta + "clientCapabilities")
        } catch {
            throw .badParameters(error.message)
        }
        guard version == Self.modernVersion else {
            throw Failure(
                code: -32022, message: "Unsupported protocol version",
                data: .object([("supported", .array([.string(Self.modernVersion)])), ("requested", .string(String(version.prefix(80))))]))
        }
        guard capabilities != nil else { throw .badParameters("params._meta.\(Self.meta)clientCapabilities: is required.") }
    }

    private func call(_ parameters: inout JSONFields) throws(Failure) -> Fields {
        let name: String
        var arguments: JSONFields
        do throws(FormatError) {
            name = try parameters.requiredString("name")
            let given = try parameters.object("arguments")
            arguments = if let given { given } else { try JSONFields(.object([]), at: "") }
        } catch {
            throw .badParameters(error.message)
        }
        guard let tool = AgentTools.Tool(rawValue: name) else { throw .badParameters("There's no tool \(name.prefix(80)). tools/list has them.") }
        // What's wrong with a call goes to the model, which can put it right.
        let (text, isError): (String, Bool)
        do throws(FormatError) { (text, isError) = (try tools.call(tool, &arguments).line(), false) } catch { (text, isError) = (error.message, true) }
        return [("content", .array([.object([("type", .string("text")), ("text", .string(text))])])), ("isError", .bool(isError))]
    }
}

/// What the client has said about its calls while one may be running. The thread that reads its
/// lines writes here, and the one that answers them looks.
final class MCPCalls: Sendable {
    private struct State {
        var waiting: Set<String> = []
        var cancelled: Set<String> = []
        var current: String?
        var hasEnded = false
    }

    private let state = Mutex(State())

    static func isID(_ id: JSON) -> Bool {
        switch id {
        case .string: true
        case .number(let text): Int(text) != nil
        default: false
        }
    }

    /// Notes a line as it comes in, before those ahead of it are answered.
    func note(_ line: String) {
        guard let message = try? JSON.parse(line), var fields = try? JSONFields(message, at: "") else { return }
        if let id = fields.value("id"), Self.isID(id) {
            state.withLock { _ = $0.waiting.insert(id.line()) }
        } else if (try? fields.string("method")) == "notifications/cancelled", var parameters = (try? fields.object("params")) ?? nil, let id = parameters.value("requestId") {
            // One that's been answered, or never came, isn't remembered.
            state.withLock { if $0.waiting.contains(id.line()) { $0.cancelled.insert(id.line()) } }
        }
    }

    /// No more lines will come, so nobody waits for an answer.
    func end() { state.withLock { $0.hasEnded = true } }

    /// Whether the call that's running needn't go on.
    var isOver: Bool { state.withLock { state in state.hasEnded || state.current.map(state.cancelled.contains) == true } }

    /// False if it was cancelled before its turn.
    func begin(_ id: JSON) -> Bool {
        state.withLock { state in
            state.current = id.line()
            return !Self.drop(id, &state)
        }
    }

    /// False if it was cancelled meanwhile, and gets no answer.
    func finish(_ id: JSON) -> Bool {
        state.withLock { state in
            state.current = nil
            state.waiting.remove(id.line())
            return state.cancelled.remove(id.line()) == nil
        }
    }

    private static func drop(_ id: JSON, _ state: inout State) -> Bool {
        guard state.cancelled.remove(id.line()) != nil else { return false }
        state.waiting.remove(id.line())
        state.current = nil
        return true
    }
}
