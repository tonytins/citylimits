import CityLimitsCore
import CityLimitsNetwork
import Dispatch
import Foundation

/// Runs a host over the network: connections, lines of JSON, and the clock, all on the one thread
/// that calls `run`.
final class RegionServer {
    private enum Event: Sendable {
        case network(LineEvent)
        case input(String)
        case stop
    }

    private static let beatSeconds = 0.05
    private static let signals = [SIGINT, SIGTERM, SIGHUP]

    private let host: RegionHost
    private let listener: LineListener
    private let inbox = Inbox<Event>()
    private let output: (String) -> Void
    private var console: RegionConsole
    private var pipes: [Int: LinePipe] = [:]

    init(_ region: Region, port: Int, version: String, output: @escaping (String) -> Void, warn: @escaping (String) -> Void) throws(FormatError) {
        self.output = output
        host = try RegionHost(region, version: version, warn: warn) { output($0.json.line()) }
        listener = try LineListener(port: port) { [inbox] in inbox.put(.network($0)) }
        console = RegionConsole(region, host: host, port: listener.port)
    }

    /// Runs until it's told to stop by a line or a signal. The end of the input isn't one, as a
    /// server started with no terminal has none.
    func run(input: @escaping @Sendable () -> String?) throws(FormatError) {
        let sources = Self.signals.map { number in
            signal(number, SIG_IGN)
            let source = DispatchSource.makeSignalSource(signal: number, queue: .global())
            source.setEventHandler { [inbox] in inbox.put(.stop) }
            source.resume()
            return source
        }
        defer {
            sources.forEach { $0.cancel() }
            Self.signals.forEach { signal($0, SIG_DFL) }
            listener.stop()
        }
        Thread.detachNewThread { [inbox] in
            while let line = input() { inbox.put(.input(line)) }
        }
        output(JSON.object([("event", .string("listening")), ("port", .int(listener.port))]).line())

        var last = DispatchTime.now()
        while !console.isDone {
            // At least a little time for events, however long the last beat took.
            let deadline = max(last + Self.beatSeconds, .now() + Self.beatSeconds / 5)
            while !console.isDone, let event = inbox.next(before: deadline) { take(event) }
            let now = DispatchTime.now()
            try host.advance(Double(now.uptimeNanoseconds - last.uptimeNanoseconds) / 1e9)
            last = now
        }
        host.stop()
        // What's been said goes out before the program ends.
        let end = DispatchTime.now() + 2
        while !pipes.isEmpty, let event = inbox.next(before: end) {
            if case .network(.closed(let id)) = event { pipes[id] = nil }
        }
    }

    private func take(_ event: Event) {
        switch event {
        case .stop: console.stop()
        case .input(let line):
            if !line.allSatisfy(\.isWhitespace) { output(console.answer(line)) }
        case .network(.opened(let pipe)):
            pipes[pipe.id] = pipe
            host.connect(pipe.id, address: pipe.address, send: { pipe.send($0) }, close: { pipe.close() })
            pipe.readMore()
        case .network(.line(let id, let line)): host.receive(line, from: id)
        case .network(.readAll(let id)): pipes[id]?.readMore()
        case .network(.closed(let id)):
            pipes[id] = nil
            host.disconnect(id)
        case .network(.failed): break
        }
    }
}

extension RegionHost.Notice {
    /// The notice as the line that tells of it.
    var json: JSON {
        switch self {
        case .waiting(let visitor): Self.json("waiting", visitor)
        case .joined(let visitor): Self.json("joined", visitor)
        case .left(let visitor): Self.json("left", visitor)
        case .founded(let visitor, let city): Self.json("founded", visitor, [("city", .string(city))])
        case .said(let visitor, let text): Self.json("said", visitor, [("text", .string(text))])
        }
    }

    private static func json(_ event: String, _ visitor: RegionHost.Visitor, _ more: [(key: String, value: JSON)] = []) -> JSON {
        .object([
            ("event", .string(event)), ("player", .string(visitor.fingerprint)), ("name", .string(visitor.name)), ("address", .string(visitor.address)),
            ("keyExchange", .string(visitor.keyExchange.rawValue)),
        ] + more)
    }
}
