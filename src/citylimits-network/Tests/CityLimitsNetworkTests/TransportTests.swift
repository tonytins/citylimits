import CityLimitsCore
import Dispatch
import Foundation
import Testing

@testable import CityLimitsNetwork

struct TransportTests {
    private func next(_ inbox: Inbox<LineEvent>, seconds: Double = 5) -> LineEvent? { inbox.next(before: .now() + seconds) }

    /// The events until one of a kind, so a test needn't say how TCP cut the lines up.
    private func lines(_ inbox: Inbox<LineEvent>, _ pipe: LinePipe, count: Int) -> [String] {
        var lines: [String] = []
        pipe.readMore()
        while lines.count < count, let event = next(inbox) {
            switch event {
            case .line(_, let line): lines.append(line)
            case .readAll: pipe.readMore()
            default: return lines
            }
        }
        return lines
    }

    private func connect(_ address: String = "localhost") throws -> (near: LinePipe, nearBox: Inbox<LineEvent>, far: LinePipe, farBox: Inbox<LineEvent>) {
        let (nearBox, farBox) = (Inbox<LineEvent>(), Inbox<LineEvent>())
        let listener = try LineListener(port: 0) { farBox.put($0) }
        defer { listener.stop() }
        LineDialer.connect(to: address, port: listener.port) { nearBox.put($0) }
        guard case .opened(let near) = next(nearBox), case .opened(let far) = next(farBox) else { throw FormatError("no connection") }
        return (near, nearBox, far, farBox)
    }

    // A name is tried over IPv6 and IPv4, whichever the system has for it.
    @Test(arguments: ["localhost", "127.0.0.1"])
    func linesArriveWholeAndInOrder(address: String) throws {
        let (near, nearBox, far, farBox) = try connect(address)
        let sent = ["hello", "", "é", String(repeating: "x", count: SealedLines.maxSealedBytes)] + (0..<500).map { "line \($0)" }
        for line in sent { near.send(line) }
        #expect(lines(farBox, far, count: sent.count) == sent)
        far.send("ok")
        far.close()
        // What was sent before closing still arrives.
        #expect(lines(nearBox, near, count: 1) == ["ok"])
        near.readMore()
        while let event = next(nearBox) { if case .closed = event { return } else { near.readMore() } }
        Issue.record("the connection didn't close")
    }

    @Test func aLineThatIsTooLongEndsTheConnection() throws {
        let (near, _, far, farBox) = try connect()
        near.send(String(repeating: "x", count: SealedLines.maxSealedBytes + 2))
        far.readMore()
        while let event = next(farBox) {
            switch event {
            case .closed: return
            case .readAll: far.readMore()
            default: Issue.record("\(event)")
            }
        }
        Issue.record("the connection didn't close")
    }

    /// Someone told goodbye while they're still talking hears it, rather than a broken connection.
    @Test func aGoodbyeIsHeardOverWhatWasntRead() throws {
        for _ in 0..<50 {
            let (near, nearBox, far, farBox) = try connect()
            for _ in 0..<20 { near.send("still talking") }
            #expect(next(farBox, seconds: 0.005) == nil)
            far.send("goodbye")
            far.close()
            near.send("and more")
            #expect(lines(nearBox, near, count: 1) == ["goodbye"])
            near.close()
        }
    }

    /// Lines nobody asks for stay in the network, not in memory.
    @Test func nothingIsReadUntilItsAskedFor() throws {
        let (near, _, far, farBox) = try connect()
        near.send("early")
        #expect(next(farBox, seconds: 0.3) == nil)
        #expect(lines(farBox, far, count: 1) == ["early"])
    }

    @Test func aPortInUseOrNobodyThereIsSaid() throws {
        let listener = try LineListener(port: 0) { _ in }
        #expect(throws: FormatError("Port \(listener.port) is already in use.")) { try LineListener(port: listener.port) { _ in } }
        listener.stop()
        let box = Inbox<LineEvent>()
        LineDialer.connect(to: "nobody.invalid", port: 1) { box.put($0) }
        guard case .failed = next(box, seconds: 15) else {
            Issue.record("it wasn't said")
            return
        }
    }
}
