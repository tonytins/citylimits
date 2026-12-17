import CityLimitsCore
import CityLimitsNetwork
import Dispatch
import Foundation

/// An agent in a region: it stays connected, and reads what it's asked for. Everything happens
/// on the thread that calls it, and only while a call runs.
final class RegionWatch {
    /// How long anything but the host's trust may take.
    static let answerSeconds = 60.0
    // A little more than a host waits, so the host is the one to say no.
    static let trustSeconds = 630.0
    private static let napSeconds = 0.01

    private let link: RegionLink
    private let name: String
    private let version: String
    private var last = DispatchTime.now()
    private var messages = CityMessageFilter()
    private var listeningTo: CitySimulation?

    /// Told what happens in the region, and what the open city says.
    var onNews: ((JSON) -> Void)?

    init(_ region: KnownRegion, _ folder: AgentFolder, code: String? = nil, name: String, version: String) throws(FormatError) {
        (self.name, self.version) = (name, playingVersion(version))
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

    private func run(_ seconds: Double, until isSo: () -> Bool) throws(FormatError) -> Bool {
        let start = DispatchTime.now()
        while !isSo() {
            let now = DispatchTime.now()
            link.update(Double(now.uptimeNanoseconds - last.uptimeNanoseconds) / 1e9)
            last = now
            hearCity()
            if case .ended(let end) = link.stage { throw FormatError(text(for: end)) }
            if isSo() { return true }
            if Double(now.uptimeNanoseconds - start.uptimeNanoseconds) / 1e9 > seconds { return false }
            // There's no time to lose while a city is on its way.
            switch link.stage {
            case .receiving, .catchingUp: break
            default: Thread.sleep(forTimeInterval: Self.napSeconds)
            }
        }
        return true
    }

    private var late: FormatError { FormatError("The region at \(link.region.address), port \(link.region.port), took too long to answer.") }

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
        guard case .city = answer, let land = link.land else { throw late }
        let cities = RegionLand.Quarter.allCases.compactMap { quarter in link.settled[quarter].map { (quarter, $0, link.sights[quarter]) } }
        return .object([
            ("speed", .string("\(link.regionSpeed)")),
            ("cities", .array(cities.map { quarter, name, sight in
                .object([
                    ("city", .string(quarter.rawValue)), ("people", .int(sight?.people ?? 0)), ("mayorIsHere", .bool(sight?.mayor?.isHere ?? false)),
                    Report.fromPlayers([("name", name), ("mayor", sight?.mayor?.name)]),
                ])
            })),
            ("emptyQuarters", .array(RegionLand.Quarter.allCases.filter { link.settled[$0] == nil }.map { .string($0.rawValue) })),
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

    // MARK: News

    private func tell(_ news: RegionClient.News) {
        switch news {
        case .said(let name, let role, let text): onNews?(.object([("news", .string("said")), ("role", .string(role.rawValue)), Report.fromPlayers([("name", name), ("text", text)])]))
        case .announced(let text): onNews?(.object([("news", .string("announced")), Report.fromPlayers([("text", text)])]))
        case .elected(let name, let city): onNews?(.object([("news", .string("elected")), Report.fromPlayers([("name", name), ("cityName", city)])]))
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

    private func text(for end: RegionLink.End) -> String {
        switch end {
        case .unreachable: "Nobody answered at \(link.region.address), port \(link.region.port)."
        case .lost, .left, .refused(.silent): "The connection broke."
        case .failed(let reason): reason
        case .drifted: "The city doesn't come out the same here as on the host's computer."
        case .refused(.version(let theirs)): "The region runs CityLimits \(theirs), and this is \(version)."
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
        case .refused(.other(let word)): "The host ended the connection: \(word)"
        }
    }
}
