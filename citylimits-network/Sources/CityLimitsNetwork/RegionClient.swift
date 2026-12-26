import CityLimitsCore
import Foundation

/// A player's side of a region: from the handshake, through being trusted and getting their city,
/// to running their own copy of it as the host's clock goes. It knows nothing of sockets or
/// windows: it's handed the lines that come in, and says what to send.
///
/// Its city is only changed by what the host sends. `request` asks for a command, and the city
/// takes it once the host has, at the step the host gave it.
public final class RegionClient {
    /// Where joining has got to.
    public enum Stage: Equatable, Sendable {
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
        case ended(End)
    }

    public enum End: Equatable, Sendable {
        case refused(Refusal)
        /// The connection broke, or the host went quiet.
        case lost
        /// The host isn't who they should be, or said something that makes no sense.
        case failed(String)
        /// The city doesn't run here as it does for the host.
        case drifted
    }

    /// What became of a request.
    public enum Answer: Equatable, Sendable {
        /// The city took it, or gave this reason why not.
        case city(CommandResult)
        /// It never reached the city, with the host's word for why, such as `tooFast`.
        case refused(String)
    }

    /// What happens in the region that a player hears of.
    public enum News: Equatable, Sendable {
        case said(by: String, RegionRole, String)
        /// Someone who watches is here.
        case watching(String, RegionRole)
        /// From the host.
        case announced(String)
        case elected(String, city: String)
        /// The host cheated in a city.
        case cheated(RegionLand.Quarter, CityCommand)
        /// A mod's script did, by the mod's id.
        case scriptCheated(RegionLand.Quarter, mod: String, CityCommand)
        /// One in the open city has a headline.
        case headline(RegionLand.Quarter, mod: String, String)
    }

    private enum Pending {
        case answer(Int)
        case command(CityCommand)
        case checksum(UInt64)
    }

    /// Either side says something at least this often, if only an empty line.
    static let quietSeconds = 10.0
    static let silenceSeconds = 30.0
    /// More than a log comes to between two saves.
    private static let maxLogBytes = 64 * 1024 * 1024

    private let art: ArtCache
    /// What the region runs on, once it's here. The player's own mods have no part in it.
    public private(set) var definitions: CityDefinitions?
    private var fetch: RulesFetch?
    // Whether the host has said the player is in, and whether they've gone on to a city.
    private var isWelcome = false
    private var hasComeIn = false
    private let version: String
    private let code: String?
    private let name: String
    private let isAgent: Bool
    private let send: (String) -> Void
    private var handshake: PlayerHandshake
    private var hasProved = false
    private var lines: SealedLines?

    public private(set) var stage = Stage.securing
    /// This copy of the city that's open, once it's here: the player's own, or the one they visit.
    public private(set) var city: CitySimulation?
    /// What the host has the player as, once they're in.
    public private(set) var role: RegionRole?
    /// The player's own city, if they have one.
    public private(set) var cityID: String?
    /// Whose city the player is visiting, if it isn't their own that's open.
    public private(set) var visiting: RegionLand.Quarter?
    public private(set) var speed = GameSpeed.paused
    /// The region's land and what the region is called, once the player is in.
    public private(set) var land: (ground: RegionLand, name: String)?
    /// The quarters of the land that have a city, and its name.
    public private(set) var settled: [RegionLand.Quarter: String] = [:]
    /// How each city looked when `look` last asked.
    public private(set) var sights: [RegionLand.Quarter: CitySight] = [:]
    /// What each mod's window in the player's own city shows, by the mod's id, while that city is open.
    public private(set) var modWindows: [String: ModSheet] = [:]
    public let keyExchange: KeyExchange
    /// Told what became of a request. For one that was taken, that's once this copy of the city
    /// has done it too.
    public var onAnswer: ((_ number: Int, _ answer: Answer) -> Void)?

    public var onNews: ((News) -> Void)?

    private var lastNumber = 0
    // What was asked that the player's own city has no part in, and that isn't answered yet.
    private var apart: Set<Int> = []
    // The city whose picture is coming in.
    private var lookingAt: (quarter: RegionLand.Quarter, people: Int, mayor: CitySight.Mayor?, picture: CityPicture, changesLeft: Int)?
    // The number of the last time a city was asked for, or 0 once that doesn't matter any more.
    private var opening = 0
    // Every time one was asked for that isn't answered yet, in order.
    private var openings: [Int] = []
    // What the last command the city took came to, for the answer that follows it.
    private var lastResult = CommandResult.done
    private var heard = 0.0
    private var said = 0.0
    // The land that's on its way.
    private var landing: (seed: Int32, size: RegionLand.Size, name: String, data: Data)?
    // The city that's on its way.
    private var arriving: (id: String, step: Int, save: Int, log: Int, data: Data)?
    // Whether the one on its way isn't wanted any more.
    private var isPassing = false
    // What's to happen to the city, in order, and how far it may run.
    private var pending: [(step: Int, what: Pending)] = []
    private var nextPending = 0
    private var limit = 0
    // Where catching up began, and the step that ends it.
    private var catchingUp: (from: Int, to: Int)?

    /// Begins to join a host who's known by their fingerprint, with an invite's code the first time.
    /// `visiting` is the city to go to first, for a player who comes back to a visit.
    /// `art` is where fetched art is kept, and `isAgent` says that a program is joining, and not a
    /// person.
    public init(
        _ identity: Identity, hostFingerprint: String, hostExchange: KeyExchange, code: String?, name: String, isAgent: Bool = false, version: String, art: ArtCache,
        visiting: RegionLand.Quarter? = nil, send: @escaping (String) -> Void
    ) throws(FormatError) {
        handshake = try PlayerHandshake(identity, hostFingerprint: hostFingerprint, hostExchange: hostExchange)
        keyExchange = handshake.keyExchange
        self.visiting = visiting
        (self.code, self.name, self.isAgent, self.version, self.art, self.send) = (code, name, isAgent, playingVersion(version), art, send)
    }

    /// Says hello. Call once the connection is there.
    public func start() { send(handshake.hello) }

    private func end(_ how: End) {
        if case .ended = stage { return }
        stage = .ended(how)
        lines = nil
    }

    private var hasEnded: Bool { if case .ended = stage { true } else { false } }

    // MARK: Saying

    private func say(_ line: PlayerLine) { say(line.line) }

    private func say(_ text: String) {
        do throws(FormatError) {
            guard let sealed = try lines?.seal(text) else { return }
            said = 0
            send(sealed)
        } catch {
            end(.failed(error.message))
        }
    }

    private func number() -> Int {
        lastNumber += 1
        return lastNumber
    }

    /// Founds the player's city in a quarter nobody has. The answer comes with the number returned.
    @discardableResult
    public func found(_ quarter: RegionLand.Quarter, name: String) -> Int {
        let number = number()
        say(.found(number, quarter, name: name))
        return number
    }

    /// Goes to a city in the region that isn't the player's, to look at and not to change. The
    /// player's own runs on at the host meanwhile.
    public func visit(_ quarter: RegionLand.Quarter) {
        guard quarter.rawValue != cityID, settled[quarter] != nil else { return }
        visiting = quarter
        open(quarter.rawValue)
    }

    /// Ends a visit, and goes to the player's own city if they have one.
    public func endVisit() {
        guard visiting != nil else { return }
        visiting = nil
        if let cityID { return open(cityID) }
        say(.close)
        (city, opening, modWindows, stage) = (nil, 0, [:], .withoutCity)
    }

    /// Asks the host for a command. The answer comes with the number returned.
    @discardableResult
    public func request(_ command: CityCommand) -> Int {
        let number = number()
        say(.command(number, command))
        return number
    }

    /// Says something to everyone in the region, which comes back as news once the host has passed
    /// it on. The answer comes with the number returned.
    @discardableResult
    public func chat(_ text: String) -> Int {
        let number = number()
        apart.insert(number)
        say(.say(number, text))
        return number
    }

    /// Asks how every city in the region looks just now, for `sights`. The answer comes with the
    /// number returned, once they're all here.
    @discardableResult
    public func look() -> Int {
        let number = number()
        apart.insert(number)
        say(.look(number))
        return number
    }

    /// Presses a button in a mod's window. The answer comes with the number returned, and what the window
    /// shows then comes by itself.
    @discardableResult
    public func press(_ button: String, of mod: String) -> Int {
        let number = number()
        apart.insert(number)
        say(.press(number, mod: mod, button: button))
        return number
    }

    /// Leaves the region.
    public func leave() {
        say(.bye)
        end(.lost)
    }

    // MARK: Hearing

    /// Takes a line the host sent.
    public func receive(_ line: String) {
        guard !hasEnded else { return }
        heard = 0
        do throws(FormatError) {
            guard lines != nil else {
                // Before the seal anyone could have written this, so it's only a hint.
                if line.hasPrefix("no "), case .no(let refusal) = try HostLine(line: line) { return end(.refused(refusal)) }
                if hasProved {
                    lines = try handshake.finish(line)
                    say(.join(version: version, isAgent: isAgent, code: code, name: name))
                } else {
                    send(try handshake.prove(line))
                    hasProved = true
                }
                return
            }
            let text = try lines!.open(line)
            if !text.isEmpty { try take(HostLine(line: text)) }
        } catch {
            end(.failed(error.message))
        }
    }

    /// The connection closed.
    public func connectionClosed() { end(.lost) }

    /// Counts time, so a connection that's gone quiet is noticed, and kept open when it isn't.
    public func wait(seconds: Double) {
        guard !hasEnded else { return }
        (heard, said) = (heard + seconds, said + seconds)
        if heard >= Self.silenceSeconds { return end(.lost) }
        if said >= Self.quietSeconds { say("") }
    }

    func take(_ line: HostLine) throws(FormatError) {
        switch line {
        case .wait: stage = .waitingForTrust
        case .no(let refusal): end(.refused(refusal))
        case .rules(let size):
            guard fetch == nil, definitions == nil else { throw FormatError("The host sent its rules twice.") }
            fetch = try RulesFetch(size: size, art: art)
            stage = .fetching(0)
        case .art(let name, let size):
            guard fetch != nil else { throw FormatError("The host sent art nobody asked for.") }
            try fetch!.begin(name, size: size)
        case .noArt(let name):
            guard fetch != nil else { throw FormatError("The host sent art nobody asked for.") }
            try goOnFetching(fetch!.goWithout(name))
        case .land(let seed, let bytes, let name):
            guard land == nil, landing == nil, let size = RegionLand.Size.allCases.first(where: { $0.textBytes == bytes }) else { throw FormatError("The host sent land that isn't a region's.") }
            landing = (seed, size, name, Data())
        case .settled(let quarter, let name):
            try check(quarter)
            settled[quarter] = name
        case .sight(let quarter, let people, let mayor, let changed):
            try check(quarter)
            guard let changed else {
                lookingAt = (quarter, people, mayor, CityPicture(), 0)
                return
            }
            guard let known = sights[quarter] else { throw FormatError("The host sent what changed in a city it hasn't shown.") }
            lookingAt = (quarter, people, mayor, known.picture, changed)
            if changed == 0 { finishLooking() }
        case .picture(let data):
            guard lookingAt != nil else { throw FormatError("The host sent a picture of no city.") }
            try lookingAt!.picture.add(data)
            if lookingAt!.picture.isWhole { finishLooking() }
        case .tiles(let data):
            let count = data.count / CityPicture.bytesPerChange
            guard let left = lookingAt?.changesLeft, count > 0, count <= left else { throw FormatError("The host sent tiles of no city.") }
            try lookingAt!.picture.change(data)
            lookingAt!.changesLeft -= count
            if count == left { finishLooking() }
        case .welcome(let role, let own):
            guard land != nil else { throw FormatError("The host sent no land.") }
            (self.role, cityID) = (role, own)
            isWelcome = true
            if definitions != nil { comeIn() }
        case .founded(let own):
            (cityID, visiting) = (own, nil)
            open(own)
        case .city(let id, let step, let save, let log):
            guard let number = openings.first, (1...CityFiles.maxBytes).contains(save), (1...Self.maxLogBytes).contains(log) else { throw FormatError("The host sent a city nobody asked for.") }
            arriving = (id, step, save, log, Data())
            // The player has gone on to another since.
            isPassing = number != opening
            guard isPassing || id == visiting?.rawValue ?? cityID else { throw FormatError("The host sent a city nobody asked for.") }
            if isPassing { return }
            limit = step
            settlePending()
            stage = .receiving(0)
        // It comes whole before any art that was asked for.
        case .data(let data) where landing != nil: try addLand(data)
        case .data(let data) where fetch != nil: try goOnFetching(fetch!.add(data))
        case .data(let data):
            guard let city = arriving, city.data.count + data.count <= city.save + city.log else { throw FormatError("The host sent more than it said it would.") }
            arriving!.data.append(data)
            let (count, total) = (arriving!.data.count, city.save + city.log)
            if isPassing {
                if count == total { arriving = nil }
                return
            }
            stage = .receiving(Double(count) / Double(total))
            if count == total { try openArrived() }
        case .took(let number) where apart.remove(number) != nil: onAnswer?(number, .city(.done))
        case .took(let number) where openings.first == number: openings.removeFirst()
        // In line with the commands, so it's told once this copy has done what it answers.
        case .took(let number): pending.append((max(limit, pending.last?.step ?? 0), .answer(number)))
        case .refused(let number, let reason) where openings.first == number:
            openings.removeFirst()
            guard number == opening else { return }
            // A visit that can't be made ends where the player was going to go anyway.
            if visiting != nil { endVisit() } else { end(.failed("The host didn't send the city: \(reason).")) }
        case .refused(let number, let reason):
            apart.remove(number)
            onAnswer?(number, Self.answer(reason))
        // Nothing of the old city's matters between asking for it again and its coming.
        case .at(let step, let command): pending.append((step, .command(command)))
        case .check(let step, let checksum): pending.append((step, .checksum(checksum)))
        case .run(let step): limit = max(limit, step)
        case .speed(let speed): self.speed = speed
        case .said(let name, let role, let text): onNews?(.said(by: name, role, text))
        case .watching(let name, let role): onNews?(.watching(name, role))
        case .announced(let text): onNews?(.announced(text))
        case .elected(let name, let city): onNews?(.elected(name, city: city))
        case .cheated(let quarter, let command): onNews?(.cheated(quarter, command))
        case .scriptCheated(let quarter, let mod, let command): onNews?(.scriptCheated(quarter, mod: mod, command))
        // The player may have gone on to another city since.
        case .headline(let quarter, let mod, let text): if quarter == openQuarter { onNews?(.headline(quarter, mod: mod, text)) }
        case .window(let quarter, let mod, let sheet): if quarter == openQuarter, visiting == nil { modWindows[mod] = sheet }
        }
    }

    // Whose city is open, or on its way.
    private var openQuarter: RegionLand.Quarter? { opening == 0 ? nil : visiting ?? cityID.flatMap(RegionLand.Quarter.init(rawValue:)) }

    private func finishLooking() {
        guard let (quarter, people, mayor, picture, _) = lookingAt else { return }
        sights[quarter] = CitySight(people: people, mayor: mayor, picture: picture)
        lookingAt = nil
    }

    private func check(_ quarter: RegionLand.Quarter) throws(FormatError) {
        guard let land, land.ground.size.quarters.contains(quarter) else { throw FormatError("The host sent a city that isn't on the region's land.") }
    }

    private func addLand(_ data: Data) throws(FormatError) {
        landing!.data.append(data)
        guard let (seed, size, name, data) = landing, data.count >= size.textBytes else { return }
        guard data.count == size.textBytes else { throw FormatError("The host sent more than it said it would.") }
        land = (try RegionLand(seed: seed, size: size, text: String(decoding: data, as: UTF8.self)), name)
        landing = nil
    }

    private func goOnFetching(_ names: [String]) {
        for name in names { say(.fetch(name)) }
        guard let fetch else { return }
        stage = .fetching(fetch.share)
        guard let definitions = fetch.definitions else { return }
        (self.definitions, self.fetch) = (definitions, nil)
        if isWelcome { comeIn() }
    }

    // Goes to the city that was being visited, or the player's own. A welcome that comes later is
    // for a city the player has been elected to.
    private func comeIn() {
        if hasComeIn || visiting.map({ settled[$0] == nil || $0.rawValue == cityID }) == true { visiting = nil }
        hasComeIn = true
        if let city = visiting?.rawValue ?? cityID { open(city) } else { stage = .withoutCity }
    }

    private static func answer(_ reason: String) -> Answer {
        if let refusal = BuildRefusal.allCases.first(where: { "\($0)" == reason }) {
            let isUnchanged = refusal == .alreadyDone || refusal == .nothingToClear
            return .city(.built(BuildResult(status: isUnchanged ? .unchanged : .refused, reason: refusal)))
        }
        if let refusal = CommandRefusal.allCases.first(where: { "\($0)" == reason }) { return .city(.refused(refusal)) }
        return .refused(reason)
    }

    // A city that's sent again has done what was still to do, so its answers are due.
    private func settlePending() {
        let left = pending[nextPending...]
        (pending, nextPending) = ([], 0)
        for case (_, .answer(let number)) in left { onAnswer?(number, .city(.done)) }
    }

    private func open(_ id: String) {
        stage = .receiving(0)
        // They come again with the city.
        modWindows = [:]
        opening = number()
        openings.append(opening)
        say(.open(opening, city: id))
    }

    // The save and the log, put together as a server that was stopped does it.
    private func openArrived() throws(FormatError) {
        guard let arrived = arriving, let definitions else { return }
        arriving = nil
        let loaded = try CityFiles.read(bytes: Array(arrived.data.prefix(arrived.save)), definitions: definitions)
        guard let text = String(validating: arrived.data.dropFirst(arrived.save), as: UTF8.self) else { throw FormatError("The city's log isn't text.") }
        let log = try CommandLog(text: text)
        guard log.startStep == loaded.city.tickCount, log.startChecksum == loaded.city.checksum() else { return end(.drifted) }
        pending = log.entries.compactMap { step, entry in
            switch entry {
            case .command(let command): (step, .command(command))
            case .checksum(let checksum): (step, .checksum(checksum))
            // The host runs the scripts, and leaves these out.
            case .memory: nil
            }
        }
        (city, nextPending, catchingUp) = (loaded.city, 0, (log.startStep, arrived.step))
        stage = .catchingUp(0)
    }

    // MARK: Running

    /// Runs the city towards the host's clock, by at most a number of steps, and returns how many
    /// it ran. Nothing happens once it's there.
    @discardableResult
    public func run(steps: Int) -> Int {
        guard let city, arriving == nil else { return 0 }
        switch stage {
        case .playing, .catchingUp: break
        default: return 0
        }
        let start = city.tickCount
        let end = min(limit, start + max(0, steps))
        while nextPending < pending.count, pending[nextPending].step <= end {
            let (step, what) = pending[nextPending]
            guard step >= city.tickCount else { drift(); return city.tickCount - start }
            city.run(steps: step - city.tickCount)
            switch what {
            case .command(let command):
                lastResult = city.perform(command)
                guard lastResult.wasTaken else { drift(); return city.tickCount - start }
            case .answer(let number):
                // Told last, as whoever hears it may ask for more.
                nextPending += 1
                onAnswer?(number, .city(lastResult))
                continue
            case .checksum(let checksum): guard city.checksum() == checksum else { drift(); return city.tickCount - start }
            }
            nextPending += 1
        }
        city.run(steps: end - city.tickCount)
        if nextPending == pending.count { (pending, nextPending) = ([], 0) }
        if let (from, to) = catchingUp {
            stage = .catchingUp(to > from ? min(1, Double(city.tickCount - from) / Double(to - from)) : 1)
            if city.tickCount >= to, pending.isEmpty || pending[nextPending].step > to {
                catchingUp = nil
                stage = .playing
            }
        }
        return city.tickCount - start
    }

    // The copy isn't the host's city any more. One that was fine gets the city again; one that
    // can't even follow a fresh copy of it never will.
    private func drift() {
        guard catchingUp == nil, let id = visiting?.rawValue ?? cityID else { return end(.drifted) }
        open(id)
    }
}
