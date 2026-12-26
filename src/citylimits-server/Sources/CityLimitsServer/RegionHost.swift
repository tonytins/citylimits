import CityLimitsCore
import CityLimitsNetwork
import CityLimitsScripts
import Foundation

/// A region with its doors open. It answers the players who connect, asks the host about
/// newcomers, runs the clock while a mayor is here, and sends each player what happens to their
/// city. It knows nothing of sockets or of time passing by itself: it's handed lines and seconds.
///
/// Nobody outside is believed about anything. A player is who their keys say. They may look
/// at every city, and change only the one that's theirs. Spectators have none, so they change
/// nothing, and the clock doesn't run for them.
public final class RegionHost {
    /// What the host is told of.
    public enum Notice: Equatable, Sendable {
        /// Someone with an invite is waiting for `trust` or `remove`.
        case waiting(Visitor)
        case joined(Visitor)
        case left(Visitor)
        case founded(Visitor, city: String, named: String)
        case said(Visitor, String)
        /// A mod's script in a city printed something, or was refused something, as a line that names the mod.
        case scriptSaid(String, city: String)
        /// A mod's script in a city was stopped, by the mod's name.
        case scriptStopped(String, city: String, reason: String)
    }

    /// Someone who has proved who they are. The name is what they call themselves.
    public struct Visitor: Equatable, Sendable {
        public let fingerprint: String
        public let name: String
        public let role: RegionRole
        public let address: String
        public let keyExchange: KeyExchange
    }

    /// Someone the host trusts, or is being asked to.
    public struct Player: Equatable, Sendable {
        public enum State: String, Sendable { case waiting, here, away }
        public let fingerprint: String
        public let name: String
        /// What they are, or would be let in as.
        public let role: RegionRole
        public let city: String?
        public let state: State
    }

    private enum State {
        case shaking(HostHandshake)
        case waiting
        case here
    }

    private final class Connection {
        let id: Int
        let address: String
        let send: (String) -> Void
        let close: () -> Void
        var state: State
        var lines: SealedLines?
        var visitor: Visitor?
        /// The city they're sent what happens to: their own, or one they visit.
        var open: String?
        var stateSeconds = 0.0
        var heard = 0.0
        var said = 0.0
        /// How long since they last talked, or since they came.
        var sinceTalk = 0.0
        /// The art they've been sent. Each file goes once, so nobody has the region send for good.
        var fetched: Set<String> = []
        /// The cities as they were shown last, so only what has changed since goes.
        var shown: [RegionLand.Quarter: CityPicture] = [:]
        /// How much more may be asked for just now.
        var allowance = RegionHost.maxAllowance

        init(id: Int, address: String, handshake: HostHandshake, send: @escaping (String) -> Void, close: @escaping () -> Void) {
            (self.id, self.address, self.send, self.close) = (id, address, send, close)
            state = .shaking(handshake)
        }

        var isHere: Bool { if case .here = state { true } else { false } }
        var isWaiting: Bool { if case .waiting = state { true } else { false } }
        var isMayor: Bool { isHere && visitor?.role == .mayor }
        var fingerprint: String? { visitor?.fingerprint }
    }

    static let identityName = "identity.json"
    static let maxConnections = 32
    static let maxWaiting = 8
    static let handshakeSeconds = 10.0
    static let waitingSeconds = 600.0
    static let quietSeconds = 10.0
    static let silenceSeconds = 30.0
    // A stroke a frame is more than anyone draws for long.
    static let allowancePerSecond = 20.0
    static let maxAllowance = 60.0
    // For a city to found or to send, which is more work than a command.
    private static let requestCost = 10.0
    // Two lines a second, after a few at once.
    private static let sayingCost = 10.0
    /// How long an agent waits between one thing it says and the next, and after it comes.
    static let agentTalkSeconds = 10.0

    public let region: Region
    public let identity: Identity
    private let version: String
    private let warn: (String) -> Void
    private let onNotice: (Notice) -> Void
    private var book: HostBook
    private var clock = GameClock()
    // How long each city's mayor has had with it, by the city's id.
    private var playerTimes: [String: PlayerTime] = [:]
    private var connections: [Int: Connection] = [:]
    // The first cheat of each mod's script in each city, for those who come later to hear of too.
    private var scriptCheats: [(quarter: RegionLand.Quarter, mod: String, command: CityCommand)] = []
    // The scripts' headlines and the mods whose windows have changed, by city, since players were last told.
    private var untoldHeadlines: [String: [(mod: String, text: String)]] = [:]
    private var changedWindows: [String: Set<String>] = [:]
    // What came of scripts since the host was last told.
    private var scriptNotices: [Notice] = []

    /// Opens a region to players. Its identity and what the host decides are kept in the region's
    /// folder, so players find the same host wherever the folder goes.
    public init(
        _ region: Region, version: String, warn: @escaping (String) -> Void, onNotice: @escaping (Notice) -> Void
    ) throws(FormatError) {
        (self.region, self.version, self.warn, self.onNotice) = (region, playingVersion(version), warn, onNotice)
        identity = try Identity.load(orMakeAt: region.folder.appendingPathComponent(Self.identityName))
        book = try HostBook.open(in: region.folder, of: region.land.size)
        // A founding that was interrupted left its city's name here and no city.
        for index in book.players.indices {
            if let city = book.players[index].city, !region.cities.contains(where: { $0.id == city }) { book.players[index].city = nil }
        }
        region.onChecksum = { [weak self] id, step, checksum in self?.tell(.check(step, checksum), ofCity: id) }
        region.onTold = { [weak self] id, step, command in self?.tell(.at(step, command), ofCity: id) }
        region.onScripts = { [weak self] id, news in self?.hear(news, in: id) }
        for city in region.cities { try setDisasters([], in: city.id) }
    }

    // MARK: What the host decides

    public var speed: GameSpeed { book.speed }
    public var disasters: Set<Disaster> { book.disasters }
    public var requiresHybrid: Bool { book.requiresHybrid }
    public var agents: AgentAccess { book.agents }

    public var players: [Player] {
        let here = Set(connections.values.filter(\.isHere).compactMap(\.fingerprint))
        let waiting = connections.values.filter(\.isWaiting).sorted { $0.id < $1.id }.compactMap(\.visitor)
        // A spectator who's waiting to be a mayor is listed once.
        let trusted = book.players.filter { player in !waiting.contains { $0.fingerprint == player.fingerprint } }.map {
            Player(fingerprint: $0.fingerprint, name: $0.name, role: $0.role, city: $0.city, state: here.contains($0.fingerprint) ? .here : .away)
        }
        return trusted + waiting.map { Player(fingerprint: $0.fingerprint, name: $0.name, role: $0.role, city: nil, state: .waiting) }
    }

    /// Makes an invite for one person or agent, and for what they're to be. `address` and `port`
    /// are how they reach this computer.
    public func invite(address: String, port: Int, as role: RegionRole = .mayor) throws(FormatError) -> Invite {
        guard role != .agent || book.agents != .off else { throw FormatError("The region lets no agents in. Change that first.") }
        let invite = try Invite(address: address, port: port, host: identity.publicIdentity)
        try change { book throws(FormatError) in
            // The oldest makes room, as an invite nobody used would otherwise stay for good.
            if book.invitations.count >= HostBook.maxInvitations { book.invitations.removeFirst() }
            book.invitations.append(HostBook.Invitation(mark: invite.mark, role: role))
        }
        return invite
    }

    /// Trusts someone who was never asked about, as the host is by their own region.
    public func admit(_ fingerprint: String, name: String) throws(FormatError) {
        guard !book.players.contains(where: { $0.fingerprint == fingerprint }) else { return }
        try checkRoom(for: .mayor)
        try change { book throws(FormatError) in book.players.append(HostBook.Player(fingerprint: fingerprint, name: name)) }
    }

    private func checkRoom(for role: RegionRole) throws(FormatError) {
        let most = region.land.size.most(role)
        guard book.players.count(where: { $0.role == role }) < most else { throw FormatError("The region already has \(most) \(role.rawValue)s. Remove one first.") }
    }

    /// Lets someone who's waiting in, from now on.
    public func trust(_ fingerprint: String) throws(FormatError) {
        guard let connection = connections.values.first(where: { $0.isWaiting && $0.fingerprint == fingerprint }), let visitor = connection.visitor else {
            throw FormatError("Nobody with that fingerprint is waiting.")
        }
        try checkRoom(for: visitor.role)
        try change { book throws(FormatError) in
            book.invitations.removeAll { $0.fingerprint == fingerprint }
            book.players.removeAll { $0.fingerprint == fingerprint }
            book.players.append(HostBook.Player(fingerprint: fingerprint, name: visitor.name, role: visitor.role))
        }
        welcome(connection)
    }

    /// Turns away someone who's waiting, or stops trusting a player. A player's city stays, with
    /// nobody to play it, and a spectator who's turned away as a mayor stays a spectator.
    public func remove(_ fingerprint: String) throws(FormatError) {
        let connection = connections.values.first { $0.fingerprint == fingerprint }
        let player = connection?.isWaiting == true ? nil : book.players.first { $0.fingerprint == fingerprint }
        guard connection != nil || player != nil else { throw FormatError("There's no player with that fingerprint.") }
        try change { book throws(FormatError) in
            book.invitations.removeAll { $0.fingerprint == fingerprint }
            if player != nil { book.players.removeAll { $0.fingerprint == fingerprint } }
        }
        if let connection { end(connection, player == nil ? .denied : .removed) }
        if let city = player?.city { try setDisasters([], in: city) }
    }

    /// Gives a city to another player, who's elected its mayor, as when the one who founded it is
    /// gone or has lost their key. Everyone here hears of it.
    public func elect(_ fingerprint: String, mayorOf id: String) throws(FormatError) {
        let city = try region.city(id).city
        guard let player = book.players.first(where: { $0.fingerprint == fingerprint }) else { throw FormatError("There's no player with that fingerprint.") }
        guard player.role == .mayor else { throw FormatError("\(player.name) is here to watch. Invite them as a mayor first.") }
        guard player.city == nil else { throw FormatError("\(player.name) already has a city.") }
        let mayor = players.first { $0.city == id }
        if let mayor, mayor.state == .here { throw FormatError("\(mayor.name) is here, and is \(city.name)'s mayor.") }
        try change { book throws(FormatError) in
            for index in book.players.indices {
                if book.players[index].city == id { book.players[index].city = nil }
                if book.players[index].fingerprint == fingerprint { book.players[index].city = id }
            }
        }
        for connection in connections.values where connection.isHere { say(.elected(player.name, city: city.name), to: connection) }
        if let connection = connections.values.first(where: { $0.isHere && $0.fingerprint == fingerprint }) {
            say(.welcome(.mayor, city: id), to: connection)
            try settleDisasters(for: connection)
        }
    }

    /// Says something to everyone here, as the host.
    public func announce(_ text: String) throws(FormatError) {
        guard let text = ChatText.trimmed(text) else { throw FormatError("What's said is 1 to \(ChatText.maxLength) characters, on one line.") }
        for connection in connections.values where connection.isHere { say(.announced(text), to: connection) }
    }

    public func set(speed: GameSpeed) throws(FormatError) {
        try change { book throws(FormatError) in book.speed = speed }
        for connection in connections.values where connection.isHere { say(.speed(speed), to: connection) }
        if speed == .paused { try region.mark() }
    }

    /// Chooses which disasters may strike the cities whose players are here. One whose player is
    /// away, or visiting another, has none.
    public func set(disasters: Set<Disaster>) throws(FormatError) {
        try change { book throws(FormatError) in book.disasters = disasters }
        for connection in connections.values where connection.isHere { try settleDisasters(for: connection) }
    }

    /// Chooses whether everyone needs the hybrid key exchange, and ends connections without it.
    public func set(requiresHybrid: Bool) throws(FormatError) {
        guard !requiresHybrid || identity.publicIdentity.hasHybrid else { throw FormatError("This host has no hybrid key itself.") }
        try change { book throws(FormatError) in book.requiresHybrid = requiresHybrid }
        guard requiresHybrid else { return }
        for connection in Array(connections.values) where connection.visitor?.keyExchange == .classical { end(connection, .hybrid) }
    }

    /// Chooses what agents may do. Those who may do nothing any more are let go, and can come back
    /// once they may.
    public func set(agents: AgentAccess) throws(FormatError) {
        try change { book throws(FormatError) in book.agents = agents }
        guard agents == .off else { return }
        for connection in Array(connections.values) where connection.visitor?.role == .agent { end(connection, .agents) }
    }

    /// Has a city do something, and tells whoever has it open. Everyone hears of a cheat.
    public func perform(_ command: CityCommand, in id: String) throws(FormatError) -> CommandResult {
        let step = try region.city(id).city.tickCount
        let result = try region.perform(command, in: id) { tell(.at(step, command), ofCity: id) }
        if result.wasTaken {
            if case .rename = command { tellSettled(try region.city(id)) }
            // The other mayors share the region, so none of them is cheated on unawares.
            if command.isCheat {
                let quarter = try region.city(id).quarter
                for connection in connections.values where connection.isHere { say(.cheated(quarter, command), to: connection) }
            }
        }
        return result
    }

    private func hear(_ news: CityScripts.News, in id: String) {
        switch news {
        case .said(let line): scriptNotices.append(.scriptSaid(line, city: id))
        case .stopped(let mod, let reason): scriptNotices.append(.scriptStopped(mod.name, city: id, reason: reason))
        case .ordered(_, .rename): carryOn { () throws(FormatError) in tellSettled(try region.city(id)) }
        case .ordered(let mod, let command) where command.isCheat:
            guard let quarter = RegionLand.Quarter(rawValue: id), !scriptCheats.contains(where: { $0.quarter == quarter && $0.mod == mod.id }) else { return }
            scriptCheats.append((quarter, mod.id, command))
            for connection in connections.values where connection.isHere { say(.scriptCheated(quarter, mod: mod.id, command), to: connection) }
        case .headline(let mod, let text):
            untoldHeadlines[id, default: []].append((mod.id, text))
            // As many as a ticker keeps.
            if untoldHeadlines[id]!.count > NewsQueue.capacity { untoldHeadlines[id]!.removeFirst() }
        case .window(let mod, _): changedWindows[id, default: []].insert(mod.id)
        case .ordered, .asked, .remembers, .answered: break
        }
    }

    // However often scripts speak up while the clock runs, players hear it once, as it is by then.
    private func tellOfScripts() {
        let (headlines, windows) = (untoldHeadlines, changedWindows)
        (untoldHeadlines, changedWindows) = ([:], [:])
        for (id, lines) in headlines {
            guard let quarter = RegionLand.Quarter(rawValue: id) else { continue }
            for (mod, text) in lines { tell(.headline(quarter, mod: mod, text), ofCity: id) }
        }
        for (id, mods) in windows {
            for connection in connections.values where hasOwnOpen(id, connection) { sendWindows(of: mods, in: id, to: connection) }
        }
    }

    private func hasOwnOpen(_ id: String, _ connection: Connection) -> Bool { connection.open == id && connection.isMayor && city(of: connection) == id }

    private func sendWindows(of mods: some Collection<String>, in id: String, to connection: Connection) {
        guard let quarter = RegionLand.Quarter(rawValue: id) else { return }
        let windows = region.modWindows(in: quarter)
        for mod in mods.sorted() { say(.window(quarter, mod: mod, windows[mod]), to: connection) }
    }

    /// Founds a city nobody has yet, for the host to have someone elected or moved to.
    public func found(_ quarter: RegionLand.Quarter, name: String) throws(FormatError) {
        try region.found(quarter, name: name)
        try setDisasters([], in: quarter.rawValue)
        tellSettled(try region.city(quarter.rawValue))
    }

    private func tellSettled(_ city: RegionCity) {
        for connection in connections.values where connection.isHere { say(.settled(city.quarter, name: city.city.name), to: connection) }
    }

    // The change counts once it's on the disk.
    private func change(_ make: (inout HostBook) throws(FormatError) -> Void) throws(FormatError) {
        var changed = book
        try make(&changed)
        guard changed != book else { return }
        try changed.keep(in: region.folder)
        book = changed
    }

    private func setDisasters(_ disasters: Set<Disaster>, in id: String) throws(FormatError) {
        guard try region.city(id).city.randomDisasters != disasters else { return }
        _ = try perform(.setDisasters(disasters), in: id)
    }

    // A player's own city has the region's disasters unless they're visiting another.
    private func settleDisasters(for connection: Connection) throws(FormatError) {
        guard let own = city(of: connection) else { return }
        try setDisasters(connection.open ?? own == own ? book.disasters : [], in: own)
    }

    // MARK: Connections

    /// Someone connected.
    public func connect(_ id: Int, address: String, send: @escaping (String) -> Void, close: @escaping () -> Void) {
        let connection = Connection(id: id, address: address, handshake: HostHandshake(identity, requiresHybrid: book.requiresHybrid), send: send, close: close)
        guard connections.count < Self.maxConnections else { return turnAway(connection, .busy) }
        connections[id] = connection
    }

    /// The other side of a connection is gone.
    public func disconnect(_ id: Int) {
        if let connection = connections[id] { forget(connection) }
    }

    /// Takes a line that came in on a connection.
    public func receive(_ line: String, from id: Int) {
        guard let connection = connections[id] else { return }
        do throws(FormatError) {
            if case .shaking(let handshake) = connection.state { return try shake(connection, handshake, line) }
            guard let text = try connection.lines?.open(line) else { return }
            connection.heard = 0
            if !text.isEmpty { try take(PlayerLine(line: text), from: connection) }
        } catch {
            end(connection, .garbled)
        }
    }

    private func shake(_ connection: Connection, _ state: HostHandshake, _ line: String) throws(FormatError) {
        if let refusal = state.refusal(of: line) { return end(connection, refusal) }
        var handshake = state
        guard handshake.isProved else {
            connection.send(try handshake.answer(line))
            connection.state = .shaking(handshake)
            return
        }
        let player = try handshake.finish(line)
        connection.lines = player.lines
        guard case .join(let version, let isAgent, let code, let name) = try PlayerLine(line: player.line) else { return end(connection, .garbled) }
        let fingerprint = player.identity.fingerprint
        let mark = code.flatMap(Invite.mark(of:))
        let known = book.players.first { $0.fingerprint == fingerprint }
        let invitation = book.invitations.firstIndex { $0.mark == mark && ($0.fingerprint ?? fingerprint) == fingerprint }
        let invitedAs = invitation.map { book.invitations[$0].role }
        // A spectator becomes a mayor with a mayor's invite. Anyone else who's trusted stays what they are.
        let isTrusted = known != nil && !(known?.role == .spectator && invitedAs == .mayor)
        // A stranger isn't told anything about the region.
        guard let role = isTrusted ? known?.role : invitedAs else { return end(connection, .invite) }
        guard isAgent == (role == .agent) else { return end(connection, .role) }
        guard !isAgent || book.agents != .off else { return end(connection, .agents) }
        guard version == self.version else { return end(connection, .version(self.version)) }
        guard CitySimulation.isValidName(name) else { return end(connection, .name) }
        let visitor = Visitor(
            fingerprint: fingerprint, name: name.trimmingCharacters(in: .whitespacesAndNewlines), role: role, address: connection.address, keyExchange: player.keyExchange)
        for old in Array(connections.values) where old.fingerprint == fingerprint { end(old, .replaced) }
        connection.visitor = visitor
        connection.stateSeconds = 0

        if isTrusted {
            rename(visitor)
            return welcome(connection)
        }
        guard connections.values.count(where: \.isWaiting) < Self.maxWaiting else { return end(connection, .busy) }
        if let invitation { try change { book throws(FormatError) in book.invitations[invitation].fingerprint = fingerprint } }
        connection.state = .waiting
        say(.wait, to: connection)
        onNotice(.waiting(visitor))
    }

    // What a player calls themselves may change, and it's only for show.
    private func rename(_ visitor: Visitor) {
        do throws(FormatError) {
            try change { book throws(FormatError) in
                for index in book.players.indices where book.players[index].fingerprint == visitor.fingerprint { book.players[index].name = visitor.name }
            }
        } catch {
            warn(error.message)
        }
    }

    private func welcome(_ connection: Connection) {
        guard let visitor = connection.visitor else { return }
        connection.state = .here
        let city = city(of: connection)
        let rules = Data(region.rules.utf8)
        say(.rules(rules.count), to: connection)
        send(rules, to: connection)
        say(.speed(book.speed), to: connection)
        let land = Data(region.land.text.utf8)
        say(.land(seed: region.land.seed, bytes: land.count, name: region.name), to: connection)
        send(land, to: connection)
        for city in region.cities { say(.settled(city.quarter, name: city.city.name), to: connection) }
        say(.welcome(visitor.role, city: city), to: connection)
        for (quarter, mod, command) in scriptCheats { say(.scriptCheated(quarter, mod: mod, command), to: connection) }
        for other in connections.values.sorted(by: { $0.id < $1.id }) where other.isHere && other.id != connection.id {
            if let watcher = other.visitor, watcher.role != .mayor { say(.watching(watcher.name, watcher.role), to: connection) }
            if visitor.role != .mayor { say(.watching(visitor.name, visitor.role), to: other) }
        }
        onNotice(.joined(visitor))
        carryOn { () throws(FormatError) in try settleDisasters(for: connection) }
    }

    private func city(of connection: Connection) -> String? { book.players.first { $0.fingerprint == connection.fingerprint }?.city }

    private func end(_ connection: Connection, _ refusal: Refusal) {
        turnAway(connection, refusal)
        forget(connection)
    }

    // Before the seal the reason goes as it is. The player takes that as a hint and no more.
    private func turnAway(_ connection: Connection, _ refusal: Refusal) {
        if connection.lines != nil { say(.no(refusal), to: connection) } else { connection.send(HostLine.no(refusal).line) }
        connection.close()
    }

    private func forget(_ connection: Connection) {
        guard connections.removeValue(forKey: connection.id) != nil, connection.isHere, let visitor = connection.visitor else { return }
        onNotice(.left(visitor))
        if let city = city(of: connection) { carryOn { () throws(FormatError) in try setDisasters([], in: city) } }
        // The clock stops with the last mayor to leave, so what's here is kept.
        if connection.isMayor, !connections.values.contains(where: \.isMayor) { carryOn { () throws(FormatError) in try region.save() } }
    }

    // Only a region that can't be written fails here, and it says so itself from then on.
    private func carryOn(_ work: () throws(FormatError) -> Void) {
        do throws(FormatError) { try work() } catch { if region.failure == nil { warn(error.message) } }
    }

    // MARK: What players ask

    private func take(_ line: PlayerLine, from connection: Connection) throws(FormatError) {
        if case .bye = line {
            connection.close()
            return forget(connection)
        }
        guard connection.isHere else { throw FormatError("A player who's waiting only waits.") }
        switch line {
        case .join: throw FormatError("A player joins once.")
        case .fetch(let name):
            guard connection.fetched.insert(name).inserted, let data = region.art(name) else { return say(.noArt(name), to: connection) }
            say(.art(name, data.count), to: connection)
            send(data, to: connection)
        case .command(let number, let command):
            guard spend(1, connection) else { return say(.refused(number, reason: "tooFast"), to: connection) }
            guard connection.isMayor else { return say(.refused(number, reason: "spectator"), to: connection) }
            guard let city = city(of: connection) else { return say(.refused(number, reason: "noCity"), to: connection) }
            guard connection.open == city else { return say(.refused(number, reason: "notOpen"), to: connection) }
            if command.isHostOnly || command.isOfflineOnly { return say(.refused(number, reason: "hostOnly"), to: connection) }
            switch try perform(command, in: city) {
            case .built(let result) where !result.changed: say(.refused(number, reason: "\(result.reason)"), to: connection)
            case .refused(let reason): say(.refused(number, reason: "\(reason)"), to: connection)
            case .done, .built: say(.took(number), to: connection)
            }
        case .found(let number, let quarter, let name):
            guard spend(Self.requestCost, connection) else { return say(.refused(number, reason: "tooFast"), to: connection) }
            do throws(FormatError) {
                let city = try found(quarter, name, for: connection)
                say(.founded(city: city), to: connection)
                say(.took(number), to: connection)
            } catch {
                say(.refused(number, reason: error.message), to: connection)
            }
        case .open(let number, let city):
            guard spend(Self.requestCost, connection) else { return say(.refused(number, reason: "tooFast"), to: connection) }
            guard region.cities.contains(where: { $0.id == city }) else { return say(.refused(number, reason: "noCity"), to: connection) }
            connection.open = city
            try settleDisasters(for: connection)
            try send(city, to: connection)
            say(.took(number), to: connection)
            if hasOwnOpen(city, connection), let quarter = RegionLand.Quarter(rawValue: city) { sendWindows(of: region.modWindows(in: quarter).keys, in: city, to: connection) }
        case .close:
            connection.open = nil
        case .say(let number, let text):
            guard spend(Self.sayingCost, connection) else { return say(.refused(number, reason: "tooFast"), to: connection) }
            guard let visitor = connection.visitor, let text = ChatText.trimmed(text) else { return say(.refused(number, reason: "unsayable"), to: connection) }
            if visitor.role == .agent {
                guard book.agents == .chat else { return say(.refused(number, reason: "agentsOnlyWatch"), to: connection) }
                guard connection.sinceTalk >= Self.agentTalkSeconds else { return say(.refused(number, reason: "tooFast"), to: connection) }
            }
            connection.sinceTalk = 0
            for other in connections.values where other.isHere { say(.said(by: visitor.name, visitor.role, text), to: other) }
            say(.took(number), to: connection)
            onNotice(.said(visitor, text))
        case .look(let number):
            guard spend(Self.requestCost, connection) else { return say(.refused(number, reason: "tooFast"), to: connection) }
            for city in region.cities { show(city, to: connection) }
            say(.took(number), to: connection)
        case .press(let number, let mod, let button):
            guard spend(1, connection) else { return say(.refused(number, reason: "tooFast"), to: connection) }
            guard connection.isMayor else { return say(.refused(number, reason: "spectator"), to: connection) }
            guard let city = city(of: connection) else { return say(.refused(number, reason: "noCity"), to: connection) }
            guard connection.open == city else { return say(.refused(number, reason: "notOpen"), to: connection) }
            let wasPressed = try region.press(button, of: mod, in: city)
            // What it came to is on its way first.
            tellOfScripts()
            say(wasPressed ? .took(number) : .refused(number, reason: "noButton"), to: connection)
        case .bye: break
        }
    }

    // What anyone in the region may see of a city.
    private func show(_ city: RegionCity, to connection: Connection) {
        let mayor = players.first { $0.city == city.id }.map { CitySight.Mayor(name: $0.name, isHere: $0.state == .here) }
        let (people, picture) = (max(0, city.city.census.cityPopulation), CityPicture(of: city.city.map))
        let changes = connection.shown[city.quarter].map(picture.changes(since:))
        connection.shown[city.quarter] = picture
        if let changes, changes.count < CityPicture.bytes {
            say(.sight(city.quarter, people: people, mayor: mayor, changed: changes.count / CityPicture.bytesPerChange), to: connection)
            for part in HostLine.parts(of: changes) { say(.tiles(part), to: connection) }
        } else {
            say(.sight(city.quarter, people: people, mayor: mayor, changed: nil), to: connection)
            for part in picture.parts { say(.picture(part), to: connection) }
        }
    }

    private func spend(_ cost: Double, _ connection: Connection) -> Bool {
        guard connection.allowance >= cost else { return false }
        connection.allowance -= cost
        return true
    }

    private func found(_ quarter: RegionLand.Quarter, _ name: String, for connection: Connection) throws(FormatError) -> String {
        guard connection.isMayor else { throw FormatError("A spectator has no city here. The host can invite you as a mayor.") }
        guard let visitor = connection.visitor, city(of: connection) == nil else { throw FormatError("You already have a city here.") }
        guard CitySimulation.isValidName(name) else { throw FormatError("A city's name is 1 to \(CitySimulation.maxNameLength) characters, with no control characters.") }
        let id = quarter.rawValue
        // Checked before it's written down as theirs, as another player may be its mayor.
        guard !region.cities.contains(where: { $0.quarter == quarter }) else { throw FormatError("Someone already has that quarter.") }
        func own(_ city: String?) throws(FormatError) {
            try change { book throws(FormatError) in
                for index in book.players.indices where book.players[index].fingerprint == visitor.fingerprint { book.players[index].city = city }
            }
        }
        // Whose it is comes first, so one that's founded is never left with nobody.
        try own(id)
        do throws(FormatError) {
            try region.found(quarter, name: name)
        } catch {
            try own(nil)
            throw error
        }
        // What was open was someone else's, and theirs comes next.
        connection.open = nil
        try settleDisasters(for: connection)
        let city = try region.city(id)
        tellSettled(city)
        onNotice(.founded(visitor, city: id, named: city.city.name))
        return id
    }

    private func send(_ city: String, to connection: Connection) throws(FormatError) {
        let (save, log) = try region.contents(of: city)
        say(.city(city, step: try region.city(city).city.tickCount, save: save.count, log: log.count), to: connection)
        send(save + log, to: connection)
    }

    private func send(_ all: Data, to connection: Connection) {
        for start in stride(from: 0, to: all.count, by: HostLine.dataBytes) {
            say(.data(all.subdata(in: start..<min(start + HostLine.dataBytes, all.count))), to: connection)
        }
    }

    // MARK: Telling

    private func tell(_ line: HostLine, ofCity id: String) {
        for connection in connections.values where connection.open == id { say(line, to: connection) }
    }

    private func say(_ line: HostLine, to connection: Connection) { say(line.line, to: connection) }

    private func say(_ text: String, to connection: Connection) {
        do throws(FormatError) {
            guard let sealed = try connection.lines?.seal(text) else { return }
            connection.said = 0
            connection.send(sealed)
        } catch {
            connection.close()
        }
    }

    // MARK: Time

    /// Counts time: runs the clock if a mayor is here, and ends connections that have gone quiet.
    /// Throws once the region can't go on.
    public func advance(_ seconds: Double) throws(FormatError) {
        if let failure = region.failure { throw failure }
        let notices = scriptNotices
        scriptNotices = []
        notices.forEach(onNotice)
        for connection in Array(connections.values) { watch(connection, seconds) }
        if connections.values.contains(where: \.isMayor), !region.cities.isEmpty {
            try keepPlayerTime(seconds)
            let steps = clock.advance(seconds * book.speed.multiplier)
            if steps > 0 {
                try region.run(steps: steps)
                for connection in connections.values {
                    if let open = connection.open { say(.run(try region.city(open).city.tickCount), to: connection) }
                }
            }
        }
        tellOfScripts()
        if let failure = region.failure { throw failure }
    }

    // The cities whose mayors are in them, and not away or visiting another's.
    private var playedCities: Set<String> { Set(connections.values.filter(\.isHere).compactMap { city(of: $0) == $0.open ? $0.open : nil }) }

    // A mayor has as long to answer a neighbour's offer at any speed, and residents they turned down
    // are quiet as long. Neither goes on while they're away.
    private func keepPlayerTime(_ seconds: Double) throws(FormatError) {
        guard book.speed != .paused else { return }
        for id in playedCities {
            let city = try region.city(id).city
            if playerTimes[id, default: PlayerTime()].advance(seconds, offer: city.neighbours.offer) == .withdraw { _ = try perform(.withdrawOffer, in: id) }
            for petition in playerTimes[id, default: PlayerTime()].refusalsOver(in: city.ordinances) { _ = try perform(.allowPetition(petition), in: id) }
        }
    }

    private func watch(_ connection: Connection, _ seconds: Double) {
        connection.stateSeconds += seconds
        connection.heard += seconds
        connection.said += seconds
        connection.sinceTalk += seconds
        connection.allowance = min(Self.maxAllowance, connection.allowance + seconds * Self.allowancePerSecond)
        switch connection.state {
        case .shaking where connection.stateSeconds >= Self.handshakeSeconds: return end(connection, .silent)
        case .waiting where connection.stateSeconds >= Self.waitingSeconds: return end(connection, .denied)
        case .shaking: return
        case .waiting, .here: break
        }
        if connection.heard >= Self.silenceSeconds { return end(connection, .silent) }
        if connection.said >= Self.quietSeconds { say("", to: connection) }
    }

    /// Tells everyone the region is closing, and lets them go.
    public func stop() {
        for connection in Array(connections.values) { end(connection, .closing) }
    }
}
