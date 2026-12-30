/// One thing a player does to a city. Everything a player changes goes through
/// `CitySimulation.perform`, offline or over a network, so a city replayed from its commands is
/// the city that was played. A command gives the value wanted, never a change to it, so it means
/// the same whenever it arrives.
public enum CityCommand: Hashable, Sendable {
    case build(BuildStroke)
    /// Takes back the last stroke since time last moved, or does the last one taken back again.
    case undo
    case redo
    case setTaxRate(Int)
    case setFunding(roads: Int, fire: Int, police: Int)
    /// Funds a public service, by its id, in percent.
    case setPublicServiceFunding(String, Int)
    case setOrdinance(String, enacted: Bool)
    /// Picks an ordinance's level, by both ids, whether or not it's in force. `base` is its first.
    case setOrdinanceLevel(String, String)
    /// Cuts taxes to the rate the residents ask for. Refused when that isn't what they ask.
    case cutTax(to: Int)
    /// Turns down a petition, an ordinance's, a tax cut's, or a deal's. It isn't brought again until the refusal is over.
    case declinePetition(String)
    /// The refusal has lasted its time. Whoever keeps the player's time gives it.
    case allowPetition(String)
    case acceptOffer
    case declineOffer
    /// The player has had their time to answer the offer. Whoever keeps that time gives it.
    case withdrawOffer
    /// Makes a deal for so much power with the made-up neighbour on a side, at its price. It answers an offer of that neighbour's.
    case makeDeal(Side, DealKind, power: Int)
    case breakDeal(Side)
    /// Borrows from a lender, by its id, and pays off all that's owed to one.
    case borrow(String)
    case payOff(String)
    case rename(String)
    /// What the mayor is called, or nil for no name.
    case setMayor(String?)
    /// Takes what a mod that isn't installed left in the city out of it, by the mod's id.
    case removeMod(String)
    /// Sets something of a mod's going, or lifts it, by the mod's id and its own. Only the mod's script gives these.
    case setEffect(ModEffect)
    case liftEffect(String, of: String)
    /// Which disasters may strike on their own.
    case setDisasters(Set<Disaster>)
    /// Which of a region's cities is on a side, or none. The region gives it, never a player.
    case setNextDoor(Side, CityNextDoor?)
    /// Sends money to the real city on a side, until this much in all has gone there.
    case sendMoney(Side, total: Int)
    /// How much the city on a side has sent here in all. The region gives it, never a player.
    case receiveMoney(Side, total: Int)
    /// Something about a power contract with the real city on a side.
    case power(Side, PowerCommand)
    /// Cheats, for trying things out: the city's money, the mayor's rating, a disaster now, unlocking something,
    /// by the name the `build` order has for it, or a building's id, and whether the neighbours' deals renew themselves.
    case setFunds(Int)
    case setRating(Int)
    case strike(Disaster)
    case unlock(String)
    case setAutoRenew(Bool)

    /// Whether it's only for a city outside a region, which knows its mayors by its players, keeps
    /// its own mods, and whose clock doesn't wait for one of them to change their mind.
    public var isOfflineOnly: Bool {
        switch self {
        case .setMayor, .undo, .redo, .removeMod: true
        default: false
        }
    }

    /// Whether it's for whoever runs the city, such as a region's host, and not for its player.
    public var isHostOnly: Bool {
        switch self {
        case .setDisasters, .withdrawOffer, .allowPetition: true
        default: isRegionOnly || isScriptOnly || isCheat
        }
    }

    /// Whether it gives a city what no play could, so a region tells everyone of it.
    public var isCheat: Bool {
        switch self {
        case .setFunds, .setRating, .strike, .unlock, .setAutoRenew: true
        default: false
        }
    }

    /// Whether it's a mod's script's to give, and nobody else's.
    public var isScriptOnly: Bool {
        switch self {
        case .setEffect, .liftEffect: true
        default: false
        }
    }

    /// Whether it's what a region tells a city of the others, which not even its host may make up.
    public var isRegionOnly: Bool {
        switch self {
        case .setNextDoor, .receiveMoney: true
        case .power(_, let command): command.isRegionOnly
        default: false
        }
    }
}

/// Why a command other than a stroke was refused.
public enum CommandRefusal: CaseIterable, Sendable {
    case badName
    case taxRateOutOfRange
    case fundingOutOfRange
    case noService
    /// No such ordinance or level, or it's already as the command wants it.
    case ordinanceUnchanged
    /// Nobody asks for it, or they've been turned down already, or, to allow it, they haven't.
    case noPetition
    case noOffer
    case noDeal
    case badNeighbour
    /// No real city on that side.
    case noCityThere
    case notEnoughMoney
    /// No more than was sent before, or than can be.
    case badAmount
    /// The treasury holds no more.
    case treasuryFull
    case badTerms
    /// The offer isn't the one that was accepted.
    case offerChanged
    /// There's a deal or a contract on that side already.
    case dealStanding
    /// No power line meets one across the border.
    case linesDontMeet
    /// The power line on that side isn't joined to a power plant.
    case lineLeadsNowhere
    /// A region's city is on that side, which deals in contracts.
    case realCityThere
    /// The neighbours don't deal with a city this small.
    case tooFewPeople
    /// The city broke a deal with that neighbour too lately.
    case holdsGrudge
    /// The city hasn't as much power to spare.
    case notEnoughPower
    case noLender
    /// The city has a loan from that lender already.
    case loanStanding
    /// Nobody lends while a payment is overdue, or during a disaster.
    case loanOverdue
    case disasterUnderWay
    /// Nothing is owed to that lender.
    case noLoan
    /// Nothing was built since time last moved, or it's all been undone.
    case nothingToUndo
    case nothingToRedo
    /// The mod is installed, or left nothing in the city.
    case modNotMissing
    /// The effect is one no city could have, or its mod isn't one this city runs on.
    case badEffect
    /// The mod has as many going as it may.
    case tooManyEffects
    /// The mod has none by that id.
    case noEffect
    case fundsOutOfRange
    case ratingOutOfRange
    /// The city has nothing that disaster could strike.
    case nothingToStrike
    /// There's no such thing to unlock, or the city has it already.
    case notLocked
}

/// What came of a command. One that wasn't taken changed nothing.
public enum CommandResult: Hashable, Sendable {
    case done
    case built(BuildResult)
    case refused(CommandRefusal)

    public var wasTaken: Bool {
        switch self {
        case .done: true
        case .built(let result): result.changed
        case .refused: false
        }
    }
}

extension CitySimulation {
    /// Does what a player asked, if the city can, and tells `onCommand` of a command it took.
    /// A command may come from anywhere, so nothing in it is trusted.
    @discardableResult
    public func perform(_ command: CityCommand) -> CommandResult {
        let result = carryOut(command)
        if result.wasTaken { onCommand?(command) }
        return result
    }

    private func carryOut(_ command: CityCommand) -> CommandResult {
        switch command {
        case .build(let stroke):
            // Far enough off the map, a stroke's arithmetic could overflow.
            guard stroke.isWithinReach else { return .built(BuildResult(status: .refused, reason: .offTheMap)) }
            return .built(build(stroke))
        case .undo:
            return undoStroke()
        case .redo:
            return redoStroke()
        case .setTaxRate(let rate):
            return budget.setTaxRate(rate) ? .done : .refused(.taxRateOutOfRange)
        case .setFunding(let roads, let fire, let police):
            return budget.setFunding(roads: roads, fire: fire, police: police) ? .done : .refused(.fundingOutOfRange)
        case .setPublicServiceFunding(let id, let percent):
            guard definitions.publicService(id) != nil else { return .refused(.noService) }
            return budget.setFunding(ofPublicService: id, percent) ? .done : .refused(.fundingOutOfRange)
        case .setOrdinance(let id, let enacted):
            return setOrdinance(id, enacted: enacted) ? .done : .refused(.ordinanceUnchanged)
        case .setOrdinanceLevel(let id, let level):
            return setOrdinanceLevel(id, to: level) ? .done : .refused(.ordinanceUnchanged)
        case .cutTax(let rate):
            return cutTax(to: rate) ? .done : .refused(.noPetition)
        case .declinePetition(Petition.taxCutID):
            return turnDown(definitions.economy.taxCut != nil && ordinances.quiet(Petition.taxCutID))
        case .declinePetition(let id) where declineDeal(id):
            // Whoever offered it isn't one of the residents, who don't mind.
            return .done
        case .declinePetition(let id):
            return turnDown(ordinances.decline(id))
        case .allowPetition(let id):
            return ordinances.allow(id) ? .done : .refused(.noPetition)
        case .acceptOffer:
            return acceptOffer().map(CommandResult.refused) ?? .done
        case .declineOffer:
            return declineOffer() ? .done : .refused(.noOffer)
        case .withdrawOffer:
            return withdrawOffer() ? .done : .refused(.noOffer)
        case .makeDeal(let side, let kind, let power):
            return makeDeal(side, kind, power: power).map(CommandResult.refused) ?? .done
        case .breakDeal(let side):
            return breakDeal(with: side) ? .done : breakContract(with: side).map(CommandResult.refused) ?? .done
        case .borrow(let lender):
            return borrow(from: lender).map(CommandResult.refused) ?? .done
        case .payOff(let lender):
            return payOff(lender).map(CommandResult.refused) ?? .done
        case .rename(let name):
            return rename(name) ? .done : .refused(.badName)
        case .setMayor(let name):
            return setMayor(name) ? .done : .refused(.badName)
        case .removeMod(let id):
            return removeMod(id)
        case .setEffect(let effect):
            return setEffect(effect).map(CommandResult.refused) ?? .done
        case .liftEffect(let id, let mod):
            return liftEffect(id, of: mod).map(CommandResult.refused) ?? .done
        case .setDisasters(let disasters):
            randomDisasters = disasters
            return .done
        case .setNextDoor(let side, let city):
            guard city?.isValid != false else { return .refused(.badNeighbour) }
            neighbours.nextDoor[side] = city
            return .done
        case .sendMoney(let side, let total):
            return sendMoney(to: side, total: total).map(CommandResult.refused) ?? .done
        case .receiveMoney(let side, let total):
            return receiveMoney(from: side, total: total).map(CommandResult.refused) ?? .done
        case .power(let side, let command):
            return carryOut(command, on: side).map(CommandResult.refused) ?? .done
        case .setFunds(let funds):
            guard Treasury.range.contains(funds) else { return .refused(.fundsOutOfRange) }
            treasury.restore(funds)
            return .done
        case .setRating(let value):
            guard MayorRating.range.contains(value) else { return .refused(.ratingOutOfRange) }
            rating.value = value
            return .done
        case .strike(let disaster):
            let before = random
            guard strike(disaster) else {
                // Looking for somewhere used some up, and a command that's refused changes nothing.
                random = before
                return .refused(.nothingToStrike)
            }
            // What was built may be gone, so it can't be taken back.
            strokes.clear()
            return .done
        case .unlock(let name):
            return unlock(name) ? .done : .refused(.notLocked)
        case .setAutoRenew(let isOn):
            neighbours.renewsDeals = isOn
            return .done
        }
    }

    // The residents who asked hold it against the mayor.
    private func turnDown(_ wasAsked: Bool) -> CommandResult {
        guard wasAsked else { return .refused(.noPetition) }
        rating.hold(MayorRating.petitionPoints, on: .petitions)
        return .done
    }
}

extension BuildStroke {
    fileprivate var isWithinReach: Bool {
        [startX, startY, endX, endY].allSatisfy(ScenarioLoader.coordinates.contains)
    }
}

// MARK: - As a line of text

extension CityCommand {
    /// The command as a line: a word for what it does, then its values, parted by single spaces.
    public var line: String {
        switch self {
        case .build(let stroke):
            let type = stroke.type.map { " \($0)" } ?? ""
            return "build \(stroke.action.fileName) \(stroke.startX) \(stroke.startY) \(stroke.endX) \(stroke.endY)\(type)"
        case .undo:
            return "undo"
        case .redo:
            return "redo"
        case .setTaxRate(let rate):
            return "tax \(rate)"
        case .setFunding(let roads, let fire, let police):
            return "funding \(roads) \(fire) \(police)"
        case .setPublicServiceFunding(let id, let percent):
            return "funding \(id) \(percent)"
        case .setOrdinance(let id, let enacted):
            return "ordinance \(id) \(enacted ? "on" : "off")"
        case .setOrdinanceLevel(let id, let level):
            return "level \(id) \(level)"
        case .cutTax(let rate):
            return "taxcut \(rate)"
        case .declinePetition(let id):
            return "petition \(id) decline"
        case .allowPetition(let id):
            return "petition \(id) allow"
        case .acceptOffer:
            return "offer accept"
        case .declineOffer:
            return "offer decline"
        case .withdrawOffer:
            return "offer withdraw"
        case .makeDeal(let side, let kind, let power):
            return "deal \(side.name) \(kind == .cityBuys ? "buy" : "sell") \(power)"
        case .breakDeal(let side):
            return "breakdeal \(side.name)"
        case .borrow(let lender):
            return "borrow \(lender)"
        case .payOff(let lender):
            return "payoff \(lender)"
        case .rename(let name):
            // A name the city took has nothing but whitespace around it that could break the line.
            return "rename \(name.trimmingWhitespace)"
        case .setMayor(let name):
            return name.map { "mayor \($0.trimmingWhitespace)" } ?? "mayor"
        case .removeMod(let id):
            return "removemod \(id)"
        case .setEffect(let effect):
            let changes = SpecFormat.ordinanceEffects.compactMap { name, change in effect.changes[change].map { "\(name)=\($0)" } }.joined(separator: ",")
            return "effect \(effect.mod) \(effect.id) \(effect.monthsLeft.map(String.init) ?? "none") \(effect.money) \(changes.isEmpty ? "none" : changes) \(effect.name)"
        case .liftEffect(let id, let mod):
            return "lift \(mod) \(id)"
        case .setDisasters(let disasters):
            let names = Disaster.allCases.filter(disasters.contains).map(\.fileName)
            return "disasters \(names.isEmpty ? "none" : names.joined(separator: " "))"
        case .setNextDoor(let side, let city):
            guard let city else { return "nextdoor \(side.name) none" }
            let joined = city.joined.isEmpty ? "none" : city.joined.names.joined(separator: ",")
            return "nextdoor \(side.name) \(city.people) \(joined) \(city.name.trimmingWhitespace)"
        case .sendMoney(let side, let total):
            return "send \(side.name) \(total)"
        case .receiveMoney(let side, let total):
            return "receive \(side.name) \(total)"
        case .power(let side, let command):
            return "power \(side.name) \(command.words)"
        case .setFunds(let funds):
            return "funds \(funds)"
        case .setRating(let value):
            return "rating \(value)"
        case .strike(let disaster):
            return "disaster \(disaster.fileName)"
        case .unlock(let name):
            return "unlock \(name)"
        case .setAutoRenew(let isOn):
            return "autorenew \(isOn)"
        }
    }

    /// Reads a command from its line. It says whether the line is a command, not whether a city
    /// would take it.
    public init(line: String) throws(FormatError) {
        // Split by bytes, as a name may start with a mark that joins itself to the space before it.
        let words = line.utf8.split(separator: UInt8(ascii: " "), omittingEmptySubsequences: false).map { String(Substring($0)) }
        let values = Array(words.dropFirst())

        func expect(_ counts: ClosedRange<Int>, _ usage: String) throws(FormatError) {
            guard counts.contains(values.count), !values.contains("") else { throw FormatError("'\(words[0])' is written: \(usage)") }
        }
        func number(_ index: Int) throws(FormatError) -> Int {
            guard let value = Int(values[index]) else { throw FormatError("\(words[0]): '\(values[index])' is not a whole number.") }
            return value
        }

        func side(_ index: Int) throws(FormatError) -> Side {
            guard let side = Side(name: values[index]) else {
                throw FormatError("\(words[0]): '\(values[index])' is not one of \(Side.allCases.map(\.name).joined(separator: ", ")).")
            }
            return side
        }

        switch words[0] {
        case "build":
            try expect(5...6, "build <tool> <from x> <from y> <to x> <to y> [zone type or building]")
            let action = try BuildAction.named(values[0], at: "build")
            let type = values.count > 5 ? values[5] : nil
            guard type == nil || action.takesType else { throw FormatError("build: \(values[0]) takes no zone type.") }
            guard type != nil || !action.namesBuilding else { throw FormatError("build: \(values[0]) needs the building's id.") }
            var stroke = BuildStroke(action, try number(1), try number(2), type: type)
            stroke.drag(to: try number(3), try number(4))
            self = .build(stroke)
        case "undo":
            try expect(0...0, "undo")
            self = .undo
        case "redo":
            try expect(0...0, "redo")
            self = .redo
        case "tax":
            try expect(1...1, "tax <percent>")
            self = .setTaxRate(try number(0))
        case "taxcut":
            try expect(1...1, "taxcut <percent>")
            self = .cutTax(to: try number(0))
        case "funding":
            try expect(2...3, "funding <roads> <fire> <police>, or funding <public service> <percent>")
            if values.count == 2 {
                guard SpecFormat.isValidPublicServiceId(values[0]) else { throw FormatError("funding: '\(values[0])' can't name a public service.") }
                self = .setPublicServiceFunding(values[0], try number(1))
                return
            }
            self = .setFunding(roads: try number(0), fire: try number(1), police: try number(2))
        case "ordinance":
            try expect(2...2, "ordinance <id> on|off")
            guard ["on", "off"].contains(values[1]) else { throw FormatError("ordinance: '\(values[1])' is neither on nor off.") }
            self = .setOrdinance(values[0], enacted: values[1] == "on")
        case "level":
            try expect(2...2, "level <ordinance> <level>")
            self = .setOrdinanceLevel(values[0], values[1])
        case "petition":
            try expect(2...2, "petition <id> decline|allow")
            switch values[1] {
            case "decline": self = .declinePetition(values[0])
            case "allow": self = .allowPetition(values[0])
            default: throw FormatError("petition: '\(values[1])' is neither decline nor allow.")
            }
        case "offer":
            try expect(1...1, "offer accept|decline|withdraw")
            switch values[0] {
            case "accept": self = .acceptOffer
            case "decline": self = .declineOffer
            case "withdraw": self = .withdrawOffer
            default: throw FormatError("offer: '\(values[0])' is not one of accept, decline, withdraw.")
            }
        case "deal":
            try expect(3...3, "deal <side> buy|sell <tiles of power>")
            guard ["buy", "sell"].contains(values[1]) else { throw FormatError("deal: '\(values[1])' is neither buy nor sell.") }
            self = .makeDeal(try side(0), values[1] == "buy" ? .cityBuys : .citySells, power: try number(2))
        case "breakdeal":
            try expect(1...1, "breakdeal <side>")
            self = .breakDeal(try side(0))
        case "borrow":
            try expect(1...1, "borrow <lender>")
            self = .borrow(values[0])
        case "payoff":
            try expect(1...1, "payoff <lender>")
            self = .payOff(values[0])
        case "rename":
            let name = values.joined(separator: " ")
            guard CitySimulation.isValidName(name) else {
                throw FormatError("rename: a city's name is 1 to \(CitySimulation.maxNameLength) characters, with no control characters.")
            }
            self = .rename(name)
        case "mayor":
            let name = values.isEmpty ? nil : values.joined(separator: " ")
            guard name == nil || CitySimulation.isValidName(name) else {
                throw FormatError("mayor: a mayor's name is 1 to \(CitySimulation.maxNameLength) characters, with no control characters.")
            }
            self = .setMayor(name)
        case "removemod":
            try expect(1...1, "removemod <mod>")
            self = .removeMod(values[0])
        case "effect":
            let usage = "effect <mod> <id> <months, or none> <money a year> <what it changes, or none> <name>"
            guard values.count >= 6 else { throw FormatError("'effect' is written: \(usage)") }
            let effect = ModEffect(
                mod: values[0], id: values[1], name: values[5...].joined(separator: " "), money: try number(3),
                changes: values[4] == "none" ? [:] : try Self.changes(values[4]), months: values[2] == "none" ? nil : try number(2))
            if let problem = effect.problem { throw FormatError("effect: \(problem).") }
            self = .setEffect(effect)
        case "lift":
            try expect(2...2, "lift <mod> <id>")
            self = .liftEffect(values[1], of: values[0])
        case "disasters":
            try expect(1...Disaster.allCases.count, "disasters none, or the disasters that may strike")
            var disasters: Set<Disaster> = []
            if values != ["none"] { for value in values { disasters.insert(try Disaster.named(value, at: "disasters")) } }
            self = .setDisasters(disasters)
        case "nextdoor":
            let usage = "nextdoor <side> none, or nextdoor <side> <people> <what joins them> <name>"
            guard values.count == 2 || values.count >= 4 else { throw FormatError("'nextdoor' is written: \(usage)") }
            if values.count == 2 {
                guard values[1] == "none" else { throw FormatError("'nextdoor' is written: \(usage)") }
                self = .setNextDoor(try side(0), nil)
                return
            }
            let names = values[2] == "none" ? [] : values[2].split(separator: ",", omittingEmptySubsequences: false).map(String.init)
            guard let joined = Connections(names: names) else { throw FormatError("nextdoor: '\(values[2])' isn't none, or road, rail, and power with commas between.") }
            let city = CityNextDoor(name: values[3...].joined(separator: " "), people: try number(1), joined: joined)
            guard city.isValid else { throw FormatError("nextdoor: needs people from 0 to \(CityNextDoor.mostPeople), and a city's name.") }
            self = .setNextDoor(try side(0), city)
        case "send":
            try expect(2...2, "send <side> <money sent there in all>")
            self = .sendMoney(try side(0), total: try number(1))
        case "receive":
            try expect(2...2, "receive <side> <money received from there in all>")
            self = .receiveMoney(try side(0), total: try number(1))
        case "power":
            try expect(2...7, "power <side> offer|accept buy|sell <tiles> <money a year> <years>, or power <side> withdraw|decline")
            self = .power(try side(0), try PowerCommand(words: values.dropFirst()))
        case "funds":
            try expect(1...1, "funds <money>")
            self = .setFunds(try number(0))
        case "rating":
            try expect(1...1, "rating <\(MayorRating.range.lowerBound) to \(MayorRating.range.upperBound)>")
            self = .setRating(try number(0))
        case "disaster":
            try expect(1...1, "disaster \(Disaster.allCases.map(\.fileName).joined(separator: "|"))")
            self = .strike(try Disaster.named(values[0], at: "disaster"))
        case "unlock":
            try expect(1...1, "unlock <tool, or a building's id>")
            self = .unlock(values[0])
        case "autorenew":
            try expect(1...1, "autorenew true|false")
            guard let isOn = Bool(values[0]) else { throw FormatError("autorenew: '\(values[0])' is neither true nor false.") }
            self = .setAutoRenew(isOn)
        default:
            throw FormatError("'\(words[0])' is not a command.")
        }
    }

    // Such as `traffic=15,crime=-3`, each at most once.
    private static func changes(_ text: String) throws(FormatError) -> [OrdinanceEffect: Int] {
        var changes: [OrdinanceEffect: Int] = [:]
        for part in text.split(separator: ",", omittingEmptySubsequences: false) {
            let pair = part.split(separator: "=", maxSplits: 1, omittingEmptySubsequences: false).map(String.init)
            guard pair.count == 2, let amount = Int(pair[1]), let effect = OrdinanceEffect(name: pair[0]), changes[effect] == nil else {
                throw FormatError("effect: '\(part)' isn't something it can change and by how much, such as traffic=15, or is there twice.")
            }
            changes[effect] = amount
        }
        return changes
    }
}
