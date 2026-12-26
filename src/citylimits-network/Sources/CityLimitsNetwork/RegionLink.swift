import CityLimitsCore
import Dispatch
import Foundation

/// A player's connection to a region, over the network and for as long as they play there. It
/// connects, runs the player's copy of their city, and after a break tries again by itself, with
/// the city left as it was. Nothing in it waits, so a game can call `update` every frame.
public final class RegionLink {
    public enum Stage: Equatable, Sendable {
        case connecting
        case securing
        /// The host is being asked whether to trust the player.
        case waitingForTrust
        /// What the region runs on is on its way, this much of it from 0 to 1.
        case fetching(Double)
        /// The player is in and has no city yet: `found` makes one.
        case withoutCity
        /// The city is on its way, this much of it from 0 to 1.
        case receiving(Double)
        /// The city is running through what happened since its last save, from 0 to 1.
        case catchingUp(Double)
        case playing
        /// The connection broke, and is tried again after a moment.
        case broken
        case ended(End)
    }

    public enum End: Equatable, Sendable {
        /// Nobody answered at the address.
        case unreachable
        /// The connection broke before the host had let the player in.
        case lost
        case refused(Refusal)
        case failed(String)
        case drifted
        /// The player left.
        case left
    }

    // The waits before each try after a break, the last of them for every try from then on.
    private static let retrySeconds = [1.0, 2, 4, 8, 15]
    private static let stepsAtOnce = 16

    public let region: KnownRegion
    private let identity: Identity
    private let code: String?
    private let name: String
    private let isAgent: Bool
    private let version: String
    private let art: ArtCache

    public private(set) var stage = Stage.connecting
    /// The copy of the city that's open, the player's own or the one they visit, or nil while there's none. Another takes its place when the host sends it again.
    public private(set) var city: CitySimulation?
    /// The key exchange the connection uses.
    public private(set) var keyExchange: KeyExchange?
    /// What the host has the player as, once they're in.
    public var role: RegionRole? { client?.role }
    /// The player's own city, if they have one.
    public var cityID: String? { client?.cityID }
    /// Whose city the player is visiting or on the way to. A visit goes on after a break.
    public private(set) var visiting: RegionLand.Quarter?
    /// The region's land and what the region is called, once the player is in.
    public var land: (ground: RegionLand, name: String)? { client?.land }
    /// The mods the region runs on, once its rules have come.
    public var mods: [AppliedMod]? { client?.definitions?.mods }
    /// The quarters of the land that have a city, and its name.
    public var settled: [RegionLand.Quarter: String] { client?.settled ?? [:] }
    /// How each city looked when `look` last asked.
    public var sights: [RegionLand.Quarter: CitySight] { client?.sights ?? [:] }
    /// What each mod's window in the player's own city shows, by the mod's id, while that city is open.
    public var modWindows: [String: ModSheet] { client?.modWindows ?? [:] }
    /// The speed the host has set, whether or not a city is open here.
    public var regionSpeed: GameSpeed { client?.speed ?? .paused }
    /// The host's speed, or paused while there's no host to hear it from.
    public var speed: GameSpeed { stage == .playing ? client?.speed ?? .paused : .paused }

    /// Told what happens in the region.
    public var onNews: ((RegionClient.News) -> Void)?

    private var inbox = Inbox<LineEvent>()
    private(set) var pipe: LinePipe?
    private var client: RegionClient?
    private var hasBeenLetIn = false
    private var tries = 0
    private var untilNextTry = 0.0
    private var answers: [Int: (RegionClient.Answer?) -> Void] = [:]

    /// Begins to connect. `code` is the invite's, for the first time. `art` is where the
    /// region's art is kept once it's fetched, which is the region's own folder for its host.
    /// `isAgent` says that a program is joining, and not a person.
    public init(
        _ region: KnownRegion, _ identity: Identity, code: String?, name: String, isAgent: Bool = false, version: String, art: ArtCache
    ) {
        (self.region, self.identity, self.code, self.name, self.isAgent, self.version, self.art) = (region, identity, code, name, isAgent, version, art)
        connect()
    }

    deinit { pipe?.close() }

    private func connect() {
        stage = .connecting
        // An inbox of its own, so nothing the last connection still says is heard in this one.
        let inbox = Inbox<LineEvent>()
        self.inbox = inbox
        LineDialer.connect(to: region.address, port: region.port) { inbox.put($0) }
    }

    // MARK: What the player asks

    /// Founds the player's city in a quarter nobody has.
    public func found(_ quarter: RegionLand.Quarter, name: String, then answer: @escaping (RegionClient.Answer?) -> Void) {
        guard isIn, let client, client.cityID == nil else { return answer(nil) }
        answers[client.found(quarter, name: name)] = answer
    }

    /// Asks the host for a command. The answer comes once the player's copy of the city has taken
    /// it, or is nil when the connection breaks first, and then the command may have been taken
    /// or not: the city that comes back shows which.
    public func request(_ command: CityCommand, then answer: @escaping (RegionClient.Answer?) -> Void) {
        guard stage == .playing, visiting == nil, let client else { return answer(nil) }
        answers[client.request(command)] = answer
    }

    /// Goes to another player's city, to look at and not to change.
    public func visit(_ quarter: RegionLand.Quarter) {
        guard isIn else { return }
        client?.visit(quarter)
        follow()
    }

    /// Goes back to the player's own city, or to having none open.
    public func endVisit() {
        guard isIn else { return }
        client?.endVisit()
        follow()
    }

    /// Says something to everyone in the region. It comes back as news.
    public func chat(_ text: String, then answer: @escaping (RegionClient.Answer?) -> Void) {
        guard isIn, let client else { return answer(nil) }
        answers[client.chat(text)] = answer
    }

    /// Presses a button in a mod's window, in the player's own city.
    public func press(_ button: String, of mod: String, then answer: @escaping (RegionClient.Answer?) -> Void) {
        guard stage == .playing, visiting == nil, let client else { return answer(nil) }
        answers[client.press(button, of: mod)] = answer
    }

    /// Whether the host has let the player in and can be asked things now.
    public var isIn: Bool {
        switch stage {
        case .withoutCity, .receiving, .catchingUp, .playing: true
        default: false
        }
    }

    /// Asks how every city in the region looks just now, for `sights`. False when there's no host
    /// to ask. The answer comes once they're all here, or is nil when the connection breaks first.
    @discardableResult
    public func look(then answer: ((RegionClient.Answer?) -> Void)? = nil) -> Bool {
        guard isIn, let client else {
            answer?(nil)
            return false
        }
        let number = client.look()
        answers[number] = answer
        return true
    }

    public func leave() {
        client?.leave()
        end(.left)
    }

    // MARK: Each frame

    /// Hears what has come in, and runs the city, for at most `budget` seconds.
    public func update(_ elapsed: Double, budget: Double = 0.01) {
        if case .ended = stage { return }
        if stage == .broken {
            untilNextTry -= elapsed
            if untilNextTry <= 0 { connect() }
            return
        }
        client?.wait(seconds: elapsed)
        let end = DispatchTime.now() + budget
        while DispatchTime.now() < end, let event = inbox.next() { take(event) }
        follow()
        while DispatchTime.now() < end, let client, client.run(steps: Self.stepsAtOnce) > 0 {}
        follow()
    }

    private func take(_ event: LineEvent) {
        switch event {
        case .opened(let pipe):
            self.pipe = pipe
            do throws(FormatError) {
                let client = try RegionClient(
                    identity, hostFingerprint: region.fingerprint, hostExchange: region.exchange, code: code, name: name, isAgent: isAgent, version: version,
                    art: art, visiting: visiting, send: { pipe.send($0) })
                client.onAnswer = { [weak self] number, answer in self?.answers.removeValue(forKey: number)?(answer) }
                client.onNews = { [weak self] news in self?.onNews?(news) }
                self.client = client
                keyExchange = client.keyExchange
                client.start()
                pipe.readMore()
            } catch {
                end(.failed(error.message))
            }
        case .line(_, let line): client?.receive(line)
        case .readAll: pipe?.readMore()
        case .closed: client?.connectionClosed()
        case .failed: hasBeenLetIn ? breakOff() : end(.unreachable)
        }
    }

    // Brings the stage along with the client's.
    private func follow() {
        guard let client else { return }
        if case .ended = client.stage {} else { visiting = client.visiting }
        switch client.stage {
        case .securing: stage = .securing
        case .waitingForTrust: stage = .waitingForTrust
        case .fetching(let share): (stage, hasBeenLetIn) = (.fetching(share), true)
        case .withoutCity: (stage, hasBeenLetIn, city) = (.withoutCity, true, nil)
        case .receiving(let share): (stage, hasBeenLetIn) = (.receiving(share), true)
        case .catchingUp(let share): (stage, hasBeenLetIn) = (.catchingUp(share), true)
        case .playing: (stage, hasBeenLetIn, city, tries) = (.playing, true, client.city, 0)
        case .ended(.lost): hasBeenLetIn ? breakOff() : end(.lost)
        // The host gave up on a connection that went quiet, or has no room just now.
        case .ended(.refused(.silent)) where hasBeenLetIn, .ended(.refused(.busy)) where hasBeenLetIn: breakOff()
        case .ended(.refused(let refusal)): end(.refused(refusal))
        case .ended(.failed(let reason)): end(.failed(reason))
        case .ended(.drifted): end(.drifted)
        }
    }

    private func breakOff() {
        hangUp()
        untilNextTry = Self.retrySeconds[min(tries, Self.retrySeconds.count - 1)]
        tries += 1
        stage = .broken
    }

    private func end(_ how: End) {
        if case .ended = stage { return }
        hangUp()
        stage = .ended(how)
    }

    // Nobody is left waiting for an answer that can't come.
    private func hangUp() {
        pipe?.close()
        (pipe, client) = (nil, nil)
        let left = answers.values
        answers = [:]
        for answer in left { answer(nil) }
    }
}
