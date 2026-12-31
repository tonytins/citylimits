import CityLimitsCore
import CityLimitsNetwork
import Dispatch
import Foundation

/// An agent in a region: it stays connected, and reads what it's asked for. Everything happens
/// on the thread that calls it, and only while a call runs.
final class RegionWatch {
    /// How long anything but the host's trust may take.
    static let answerSeconds = 45.0
    // A little more than a host waits, so the host is the one to say no.
    static let trustSeconds = 630.0
    private static let napSeconds = 0.01
    // A little more than the host wants between two lines from an agent.
    private static let talkSeconds = 10.5

    private let link: RegionLink
    private let name: String
    private let version: String
    private let log: (String) -> Void
    private var last = DispatchTime.now()
    private var messages = CityMessageFilter()
    private var listeningTo: CitySimulation?

    /// Told what happens in the region, and what the open city says.
    var onNews: ((JSON) -> Void)?
    /// Asked while something is waited for: whether whoever wants it has given up.
    var isOver: () -> Bool = { false }

    /// `log` gets what an error leaves out, for the person who runs the agent: where the region is, and words a host chose.
    init(_ region: KnownRegion, _ folder: AgentFolder, code: String? = nil, name: String, version: String, log: @escaping (String) -> Void) throws(FormatError) {
        (self.name, self.version, self.log) = (name, playingVersion(version), log)
        link = RegionLink(region, try folder.identity(), code: code, name: name, isAgent: true, version: version, art: folder.art)
        link.onNews = { [unowned self] news in tell(news) }
    }

    // MARK: Coming and going

    /// Waits until the host has let the agent in. `onWaiting` is called if the host has to be asked.
    func enter(onWaiting: () -> Void = {}) throws(FormatError) {
        if try !run(Self.answerSeconds, until: { link.isIn || link.stage == .waitingForTrust }) { throw late }
        guard !link.isIn else { return }
        onWaiting()
        if try !run(Self.trustSeconds, until: { link.isIn }) { throw late }
    }

    func leave() { link.leave() }

    /// Stays in the region for a time, or until it ends for nil, and hears what happens.
    func listen(seconds: Double?) throws(FormatError) {
        _ = try run(seconds ?? .infinity) { false }
    }

    /// Hears what has come in, and lets the open city run on. Throws once the region is gone for good.
    func update() throws(FormatError) {
        let now = DispatchTime.now()
        link.update(Double(now.uptimeNanoseconds - last.uptimeNanoseconds) / 1e9)
        last = now
        hearCity()
        if case .ended(let end) = link.stage { throw FormatError(text(for: end)) }
    }

    /// Whether the region is gone for good, and not only for a moment.
    var hasEnded: Bool { if case .ended = link.stage { true } else { false } }

    private func run(_ seconds: Double, until isSo: () -> Bool) throws(FormatError) -> Bool {
        let start = DispatchTime.now()
        while !isSo() {
            try update()
            if isSo() { return true }
            if isOver() { throw FormatError("It was called off.") }
            if Double(last.uptimeNanoseconds - start.uptimeNanoseconds) / 1e9 > seconds { return false }
            // There's no time to lose while a city is on its way.
            switch link.stage {
            case .receiving, .catchingUp: break
            default: Thread.sleep(forTimeInterval: Self.napSeconds)
            }
        }
        return true
    }

    private var late: FormatError {
        detail("no answer in time")
        return FormatError("The region took too long to answer.")
    }

    private func detail(_ text: String) { log("\(link.region.address), port \(link.region.port): \(text)") }

    // MARK: Reading

    /// The region: its cities, as anyone in it sees them.
    func region() throws(FormatError) -> JSON {
        var answer: RegionClient.Answer?
        var hasAnswered = false
        // A connection that breaks here is made again, and asked again.
        for _ in 0..<3 where answer == nil {
            hasAnswered = false
            link.look { (answer, hasAnswered) = ($0, true) }
            guard try run(Self.answerSeconds, until: { hasAnswered }), answer == nil else { break }
            try enter()
        }
        if case .refused = answer { throw FormatError("The host is being asked for too much at once. Try again in a moment.") }
        guard case .city = answer, let land = link.land else { throw late }
        let cities = land.ground.size.quarters.compactMap { quarter in link.settled[quarter].map { (quarter, $0, link.sights[quarter]) } }
        return .object([
            ("speed", .string("\(link.regionSpeed)")),
            ("cities", .array(cities.map { quarter, name, sight in
                .object([
                    ("city", .string(quarter.rawValue)), ("people", .int(sight?.people ?? 0)), ("mayorIsHere", .bool(sight?.mayor?.isHere ?? false)),
                    Report.fromPlayers([("name", name), ("mayor", sight?.mayor?.name)]),
                ])
            })),
            ("emptyQuarters", .array(land.ground.size.quarters.filter { link.settled[$0] == nil }.map { .string($0.rawValue) })),
            ("me", .string(name)),
            Report.fromPlayers([("region", land.name)], mods: (link.mods ?? []).map(\.name)),
        ])
    }

    /// A city, as its mayor knows it.
    func city(_ quarter: RegionLand.Quarter) throws(FormatError) -> JSON { Report.city(quarter, try open(quarter)) }

    /// What stands on part of a city.
    func map(_ quarter: RegionLand.Quarter, _ area: MapArea) throws(FormatError) -> JSON { Report.map(quarter, try open(quarter), area) }

    /// Opens a city, if it isn't the one that's open, and waits for it to catch up with the region.
    @discardableResult
    func open(_ quarter: RegionLand.Quarter) throws(FormatError) -> CitySimulation {
        if link.visiting != quarter {
            guard link.settled[quarter] != nil else { throw FormatError("There's no city in the \(quarter.rawValue).") }
            link.visit(quarter)
        }
        guard try run(Self.answerSeconds, until: { link.stage == .playing && link.visiting == quarter }), let city = link.city else { throw late }
        return city
    }

    // MARK: Talking

    /// Says a line to everyone in the region, after waiting for the agent's turn if it has to.
    func say(_ text: String) throws(FormatError) {
        var answer: RegionClient.Answer?
        for isLast in [false, true] {
            var hasAnswered = false
            link.chat(text) { (answer, hasAnswered) = ($0, true) }
            guard try run(Self.answerSeconds, until: { hasAnswered }) else { throw late }
            guard answer == .refused("tooFast"), !isLast else { break }
            _ = try run(Self.talkSeconds) { false }
        }
        switch answer {
        case .city: return
        case .refused("agentsOnlyWatch"): throw FormatError("The host lets agents watch here, and not talk.")
        case .refused("tooFast"): throw FormatError("The host wants agents to wait longer between lines. It wasn't said.")
        case .refused(let reason):
            detail("a line was refused: \(reason)")
            throw FormatError("The host wouldn't take the line.")
        case nil: throw FormatError("The connection broke. It may not have been said.")
        }
    }

    // MARK: News

    private func tell(_ news: RegionClient.News) {
        switch news {
        case .said(let name, let role, let text): onNews?(.object([("news", .string("said")), ("role", .string(role.rawValue)), Report.fromPlayers([("name", name), ("text", text)])]))
        case .announced(let text): onNews?(.object([("news", .string("announced")), Report.fromPlayers([("text", text)])]))
        case .elected(let name, let city): onNews?(.object([("news", .string("elected")), Report.fromPlayers([("name", name), ("cityName", city)])]))
        // None of it is text anyone wrote: a mod goes by its id.
        case .cheated(let quarter, let command): onNews?(.object([("news", .string("cheated")), ("city", .string(quarter.rawValue)), ("command", .string(command.line))]))
        case .scriptCheated(let quarter, let mod, let command):
            onNews?(.object([("news", .string("cheated")), ("city", .string(quarter.rawValue)), ("mod", .string(mod)), ("command", .string(command.line))]))
        case .headline(let quarter, let mod, let text):
            onNews?(.object([("news", .string("headline")), ("city", .string(quarter.rawValue)), ("mod", .string(mod)), Report.fromPlayers([("text", text)])]))
        case .watching(let name, let role): onNews?(.object([("news", .string("watching")), ("role", .string(role.rawValue)), Report.fromPlayers([("name", name)])]))
        }
    }

    // Another copy takes the city's place whenever it's sent again, and it's heard only once it
    // has caught up, so what happened before isn't told as news.
    private func hearCity() {
        guard onNews != nil, link.stage == .playing, let city = link.city, city !== listeningTo, let quarter = link.visiting else { return }
        listeningTo = city
        city.onEvent = { [unowned self, unowned city] event in
            guard case .message(let message) = event, messages.shouldPass(message, cityTime: city.cityTime) else { return }
            onNews?(.object([("news", .string("city")), ("city", .string(quarter.rawValue)), ("date", .string("\(city.date)")), ("message", .string(message.rawValue))]))
        }
    }

    // MARK: Why it ended

    // An error isn't under `fromPlayers`, so nothing a host could have written goes in one.
    private func text(for end: RegionLink.End) -> String {
        switch end {
        case .unreachable: detail("nobody answered")
        case .failed(let reason): detail(reason)
        case .refused(let refusal): detail("the host said no: \(refusal.text)")
        case .lost, .left, .drifted: break
        }
        return switch end {
        case .unreachable: "Nobody answered at the region's address."
        case .lost, .left, .refused(.silent): "The connection broke."
        case .failed: "Something from the host made no sense here, so the connection was ended."
        case .drifted: "The city doesn't come out the same here as on the host's computer."
        case .refused(.version): "The region runs another version of City Limits. This is \(version)."
        case .refused(.hybrid): "The host wants a key exchange this system doesn't have. On a Mac it needs macOS 26."
        case .refused(.invite): "The invite has been used, or the host doesn't know this agent."
        case .refused(.role): "The invite isn't an agent's. Ask the host for one that is."
        case .refused(.agents): "The host lets no agents in."
        case .refused(.name): "The host wouldn't take the agent's name, which needs 1 to \(CitySimulation.maxNameLength) characters."
        case .refused(.busy): "The region has no room at the door just now."
        case .refused(.denied): "The host didn't let the agent in."
        case .refused(.removed): "The host has removed the agent from the region."
        case .refused(.replaced): "The agent has joined from somewhere else. Only one of it can be there at a time."
        case .refused(.garbled): "The host couldn't make sense of this agent."
        case .refused(.closing): "The host has closed the region."
        case .refused(.other): "The host ended the connection."
        }
    }
}
