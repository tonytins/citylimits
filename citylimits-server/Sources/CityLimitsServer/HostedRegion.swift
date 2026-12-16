import CityLimitsCore
import CityLimitsNetwork
import Foundation
import Synchronization

/// A region that a program with a window hosts. The region, its port, and its clock are on a
/// thread of their own, so neither holds up the other: what's asked is done there, and `update`
/// brings the answers back. Nothing here waits but `waitUntilClosed`.
@MainActor
public final class HostedRegion {
    public struct City: Equatable, Sendable {
        public let id: String
        public let name: String
        /// Its player's fingerprint, if it has one.
        public let mayor: String?
    }

    /// How the region is, as of a moment ago.
    public struct Standing: Equatable, Sendable {
        public let port: Int
        public let host: PublicIdentity
        public let players: [RegionHost.Player]
        public let cities: [City]
        public let speed: GameSpeed
        public let disasters: Set<Disaster>
        public let requiresHybrid: Bool
    }

    public enum Stage: Equatable, Sendable {
        case opening
        case open(Standing)
        /// Everything that could be saved is. The reason is there if it wasn't asked to close.
        case closed(FormatError?)
    }

    /// Where a region is kept, and whether to make it first.
    public struct Place: Sendable {
        public let folder: URL
        public let isNew: Bool

        public init(_ folder: URL, isNew: Bool) { (self.folder, self.isNew) = (folder, isNew) }
    }

    // What the two threads share.
    private final class Shared: Sendable {
        let stage = Mutex(Stage.opening)
        let toDo = Inbox<RegionServer.Event>()
        let notices = Inbox<RegionHost.Notice>()
        let warnings = Inbox<String>()
        let hasClosed = DispatchSemaphore(value: 0)
    }

    private let shared = Shared()
    // Those who wait for an answer. Each is tried every update, and says whether it has come.
    private var waiting: [() -> Bool] = []

    /// Told who comes and goes, and what they say.
    public var onNotice: ((RegionHost.Notice) -> Void)?
    /// Told what's wrong with the region and doesn't stop it.
    public var onWarning: ((String) -> Void)?

    public var stage: Stage { shared.stage.withLock { $0 } }
    public var standing: Standing? { if case .open(let standing) = stage { standing } else { nil } }

    /// Begins to open a region to players on a port, or on any that's free for 0.
    public init(_ place: Place, port: Int, version: String, definitions: CityDefinitions) {
        Thread.detachNewThread { [shared] in
            var problem: FormatError?
            do throws(FormatError) {
                try Self.host(place, port: port, version: version, definitions: definitions, shared)
            } catch {
                problem = error
            }
            shared.stage.withLock { $0 = .closed(problem) }
            shared.hasClosed.signal()
        }
    }

    deinit { shared.toDo.put(.stop) }

    private nonisolated static func host(_ place: Place, port: Int, version: String, definitions: CityDefinitions, _ shared: Shared) throws(FormatError) {
        if place.isNew { try Region.create(at: place.folder) }
        let warn = { (text: String) in shared.warnings.put(text) }
        let region = try Region(opening: place.folder, definitions: definitions, warn: warn)
        let server = try RegionServer(region, port: port, version: version, inbox: shared.toDo, warn: warn) { shared.notices.put($0) }
        let show = {
            let standing = standing(of: server)
            shared.stage.withLock { if $0 != .open(standing) { $0 = .open(standing) } }
        }
        show()
        try server.serve(onBeat: show)
        try region.save()
    }

    private nonisolated static func standing(of server: RegionServer) -> Standing {
        let host = server.host
        let players = host.players
        return Standing(
            port: server.listener.port, host: host.identity.publicIdentity, players: players,
            cities: host.region.cities.map { city in City(id: city.id, name: city.city.name, mayor: players.first { $0.city == city.id }?.fingerprint) },
            speed: host.speed, disasters: host.disasters, requiresHybrid: host.requiresHybrid)
    }

    // MARK: What the host does

    /// Has the region do something, on its own thread, and answers in a later `update`. Once the
    /// region has closed there's no answer.
    public func ask<Value: Sendable>(
        _ work: @escaping @Sendable (RegionHost) throws(FormatError) -> Value, then answer: @escaping (Result<Value, FormatError>) -> Void
    ) {
        let reply = Reply<Value>()
        waiting.append {
            guard let result = reply.result.withLock({ $0 }) else { return false }
            answer(result)
            return true
        }
        shared.toDo.put(.work { host in
            let result: Result<Value, FormatError>
            do throws(FormatError) { result = .success(try work(host)) } catch { result = .failure(error) }
            reply.result.withLock { $0 = result }
        })
    }

    private final class Reply<Value: Sendable>: Sendable {
        let result = Mutex<Result<Value, FormatError>?>(nil)
    }

    /// Saves the region and lets everyone go. `stage` says when it has.
    public func close() { shared.toDo.put(.stop) }

    /// Waits until the region has closed, for a program that's ending. False if it took too long.
    public func waitUntilClosed(seconds: Double) -> Bool {
        close()
        if case .closed = stage { return true }
        return shared.hasClosed.wait(timeout: .now() + seconds) == .success
    }

    /// Brings what has happened over to this thread. Call every frame.
    public func update() {
        let asked = waiting
        waiting = []
        waiting = asked.filter { !$0() } + waiting
        while let notice = shared.notices.next() { onNotice?(notice) }
        while let warning = shared.warnings.next() { onWarning?(warning) }
    }
}
