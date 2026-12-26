import CityLimitsCore

// What the city says is found by the core's own names for it.
extension CityMessage: TextKey {
    public static let table = 19
}

extension HeadlineOccasion: TextKey {
    public static let table = HeadlineText.table
}

extension GameText {
    /// What an advisor does, and how they introduce themselves to the mayor.
    public func words(for advisor: AdvisorSpec, mayor: String, city: String) -> (role: String, introduction: String) {
        let games = BaseGame.bundled.advisor(advisor.id)
        let role = advisor.role ?? games?.role ?? string(AdvisorText.role)
        let introduction = advisor.introduction ?? games?.introduction ?? string(AdvisorText.introduction)
        let filled = Self.filling(introduction, ["{name}": advisor.name, "{mayor}": mayor, "{city}": city])
        return (role, filled)
    }

    /// What an advisor says of a topic: its headline, and the advice it opens into, in a
    /// mod's words or the game's. Nil for a topic with neither. `opinion` is what residents think of the
    /// mayor, asked for only when the words tell of it; whoever asks each frame gives one it kept.
    public func advice(
        on topic: AdvisorTopic, in city: CitySimulation, mayor: String, opinion: (() -> MayorOpinion)? = nil
    ) -> (headline: String, advice: String)? {
        guard let words = topic.words ?? BaseGame.bundled.topic(topic.id)?.words else { return nil }
        let year = city.budget.lastYear
        var values = [
            "{mayor}": mayor, "{city}": city.name, "{figure}": NewsDesk.grouped(city.figure(for: topic.condition)),
            "{income}": "$" + NewsDesk.grouped(year?.income ?? 0), "{spent}": "$" + NewsDesk.grouped(year?.expenses ?? 0),
        ]
        // What's due on the loans this year, and what's missing of it.
        if ["{payment}", "{short}"].contains(where: { words.headline.contains($0) || words.advice.contains($0) }) {
            let ending = city.budgetOutlook().yearEnd
            values["{payment}"] = "$" + NewsDesk.grouped(ending.loanCost + ending.loanMissed)
            values["{short}"] = "$" + NewsDesk.grouped(ending.loanMissed)
        }
        // What's behind the mayor's rating.
        if ["{grievance}", "{remedy}", "{praise}"].contains(where: { words.advice.contains($0) }) {
            let topics = (opinion?() ?? city.mayorOpinion()).topics
            let worst = topics.last.flatMap { $0.points < 0 ? $0.topic.rawValue : nil }
            let best = topics.first.flatMap { $0.points > 0 ? $0.topic.rawValue : nil }
            func said(_ topic: String?, _ part: String, _ settled: AdvisorText) -> String {
                string(topic.flatMap { AdvisorText(rawValue: $0 + part) } ?? settled)
            }
            values["{grievance}"] = said(worst, "Grievance", .settledGrievance)
            values["{remedy}"] = said(worst, "Remedy", .settledRemedy)
            if worst == RatingTopic.services.rawValue, let missed = city.mostMissedService {
                values["{grievance}"] = Self.filling(string(AdvisorText.publicServiceGrievance), ["{service}": missed.name])
                values["{remedy}"] = Self.filling(string(AdvisorText.publicServiceRemedy), ["{service}": missed.name])
            }
            values["{praise}"] = said(best, "Praise", .settledPraise)
        }
        // Any of the city's numbers can be told too, by its condition's name. A budget in trouble, or
        // a loan, is only so or not.
        for condition in CityCondition.allCases + city.definitions.publicServices.map({ .cover($0.id) }) where ![.budgetTrouble, .loanTrouble].contains(condition) {
            let placeholder = "{\(condition.rawValue)}"
            guard words.headline.contains(placeholder) || words.advice.contains(placeholder) else { continue }
            values[placeholder] = NewsDesk.grouped(city.figure(for: condition))
        }
        return (Self.filling(words.headline, values), Self.filling(words.advice, values))
    }

    /// What an advisor says before a loan is taken: what it is, and then how it looks and what to expect.
    public func words(onBorrowingFrom lender: LenderSpec, in city: CitySimulation, mayor: String) -> (headline: String, advice: String) {
        func money(_ amount: Int) -> String { "$" + NewsDesk.grouped(amount) }
        var values = [
            "{mayor}": mayor, "{city}": city.name, "{lender}": lender.name, "{amount}": money(lender.amount), "{payBack}": money(lender.payBack),
            "{interest}": money(lender.payBack - lender.amount), "{payment}": money(lender.payment), "{firstYear}": "\(city.firstLoanPaymentYear)",
            "{funds}": money(city.treasury.funds),
        ]
        let view: AdvisorText
        switch city.loanAdvice(on: lender) {
        case .hasTheMoney: view = .hasTheMoney
        case .waits(let years):
            view = .waits
            values["{cash}"] = money(city.estimateBudget().cashFlow)
            values["{year}"] = "\(city.date.year + years)"
        case .raisesTaxes(let gain): (view, values["{gain}"]) = (.raisesTaxes, money(gain))
        case .cutsOrdinances(let cost): (view, values["{gain}"]) = (.cutsOrdinances, money(cost))
        case .needsIt: view = .needsIt
        }
        return (Self.filling(string(AdvisorText.borrowing), values), Self.filling(string(view) + "\n\n" + string(AdvisorText.loanWarning), values))
    }

    /// A petition as its window tells it: who asks, for whom if they say, for what, and in what words.
    public func words(for petition: Petition, in city: CitySimulation, mayor: String) -> (petitioner: String, group: String?, wanted: String, plea: String) {
        let petitioner = city.definitions.petitioner(for: petition), games = petitioner.flatMap { BaseGame.bundled.petitioner($0.id) }
        let name = petitioner?.name ?? string(AdvisorText.residents)
        let plea = petitioner?.plea ?? games?.plea ?? string(AdvisorText.plea)
        let group = petitioner?.group ?? games?.group
        let wanted = self.wanted(petition)
        let values = values(for: petition, from: name, in: city, mayor: mayor)
        return (name, group.map { Self.filling($0, values) }, wanted, Self.filling(plea, values))
    }

    /// Who a petitioner speaks for, in a city, or nil when nothing says.
    public func group(of petitioner: PetitionerSpec, city: String) -> String? {
        (petitioner.group ?? BaseGame.bundled.petitioner(petitioner.id)?.group).map { Self.filling($0, ["{city}": city]) }
    }

    /// What whoever brought a petition says once the mayor has agreed to it or turned it down.
    public func reply(to petition: Petition, agreed: Bool, in city: CitySimulation, mayor: String) -> String {
        let petitioner = city.definitions.petitioner(for: petition), games = petitioner.flatMap { BaseGame.bundled.petitioner($0.id) }
        let part = agreed ? \PetitionerSpec.thanks : \.grumble
        let given = petitioner?[keyPath: part] ?? games?[keyPath: part]
        let name = petitioner?.name ?? string(AdvisorText.residents)
        return Self.filling(given ?? string(agreed ? AdvisorText.thanks : .grumble), values(for: petition, from: name, in: city, mayor: mayor))
    }

    // What a petitioner's words can tell.
    private func values(for petition: Petition, from name: String, in city: CitySimulation, mayor: String) -> [String: String] {
        Self.moneyValues(of: petition, in: city).merging(["{name}": name, "{mayor}": mayor, "{city}": city.name, "{ordinance}": wanted(petition)]) { $1 }
    }

    // What a petition earns or costs in a year, and what backing out of one costs, for its words.
    private static func moneyValues(of petition: Petition, in city: CitySimulation) -> [String: String] {
        let fee = if case .deal(_, let deal) = petition { deal.fee } else { 0 }
        return ["{money}": "$" + NewsDesk.grouped(abs(city.yearlyMoney(of: petition))), "{fee}": "$" + NewsDesk.grouped(fee)]
    }

    // What a petition is for, as a name: an ordinance's, a tax cut's, or a building's.
    private func wanted(_ petition: Petition) -> String {
        switch petition {
        case .ordinance(let ordinance): Self.headlineCase(ordinance.name)
        case .taxCut(let cut): Self.filling(string(AdvisorText.taxCut), ["{rate}": "\(cut.to)%"])
        case .deal(let building, _): Self.headlineCase(building.name)
        }
    }

    /// What an advisor thinks of a petition: a mod's words on it, the game's, a mod's on any, or
    /// what follows from what it does. The game's own words are only for one that does as it does in
    /// the game, so an advisor is never wrong about one a mod changed.
    public func opinion(of advisor: AdvisorSpec, on petition: Petition, in city: CitySimulation, mayor: String) -> String {
        func words(of advisor: AdvisorSpec?, on id: String?) -> String? { advisor?.opinions.first { $0.ordinance == id }?.words }
        func general(_ trait: String) -> String? { AdvisorText(rawValue: "\(advisor.id)On\(trait)").map { string($0) } }
        // The game's own words on this one, and what it says of any like it.
        let own = (Self.isHighTaxCut(petition) ? general("HighTaxCut") : nil)
            ?? (Self.isTheGames(petition) ? words(of: BaseGame.bundled.advisor(advisor.id), on: petition.id) : nil)
        let words =
            words(of: advisor, on: petition.id) ?? own ?? words(of: advisor, on: nil)
            ?? Self.traits(of: petition).lazy.compactMap(general).first ?? string(AdvisorText.opinion)
        return Self.filling(words, Self.moneyValues(of: petition, in: city).merging([
            "{name}": advisor.name, "{mayor}": mayor, "{city}": city.name, "{ordinance}": wanted(petition), "{taxRate}": "\(city.budget.taxRate)",
        ]) { $1 })
    }

    // Whether what's asked for does as it does in the game, so the game's words on it are so.
    private static func isTheGames(_ petition: Petition) -> Bool {
        switch petition {
        case .taxCut: return true
        case .ordinance(let ordinance):
            let games = CityDefinitions.base.ordinance(ordinance.id)
            return games?.money == ordinance.money && games?.effects == ordinance.effects
        case .deal(let building, let deal):
            let games = CityDefinitions.base.building(building.id)
            return games?.money == building.money && games?.influences == building.influences && games?.deal?.fee == deal.fee
        }
    }

    // Past what the city's own messages call fair, a cut is worth more than it costs.
    private static func isHighTaxCut(_ petition: Petition) -> Bool {
        if case .taxCut(let cut) = petition { cut.from > CitySimulation.highestFairTax } else { false }
    }

    private static func traits(of petition: Petition) -> [String] {
        switch petition {
        case .taxCut: []
        case .ordinance(let ordinance): traits(of: ordinance)
        case .deal(let building, _): traits(of: building)
        }
    }

    // As an ordinance's, by the building's money and what it does to the land around it. It has no traffic of its own.
    private static func traits(of building: BuildingSpec) -> [String] {
        let influences = building.influences.filter { $0.strength != 0 }
        let good = influences.contains { ($0.strength > 0) == ($0.effect == .landValue) }, bad = influences.contains { ($0.strength > 0) != ($0.effect == .landValue) }
        return [
            building.money == 0 ? "Free" : building.money > 0 ? "Earner" : "Cost", "SameTraffic",
            good && bad ? "Mixed" : good ? "Help" : bad ? "Harm" : "NoEffect",
        ]
    }

    /// What a building does to the land around it, in a line, or nil for nothing.
    public func nearby(_ building: BuildingSpec) -> String? {
        let around = building.influences.filter { $0.strength != 0 }.map { influence in
            let name = string(influence.effect == .landValue ? AdvisorText.landValueNearby : influence.effect == .crime ? .crimeNearby : .pollutionNearby)
            return "\(name) \(influence.strength > 0 ? "+" : "")\(influence.strength)"
        }
        return around.isEmpty ? nil : around.joined(separator: ", ")
    }

    // What an advisor can go by when they've no words on an ordinance: each of the game's has words
    // on one of the three, so which one they care about is up to the text.
    private static func traits(of ordinance: OrdinanceSpec) -> [String] {
        let traffic = ordinance.amount(of: .traffic)
        let effects = ordinance.effects.filter { $0.value != 0 }
        let good = effects.contains { ($0.value > 0) == $0.key.isGood }, bad = effects.contains { ($0.value > 0) != $0.key.isGood }
        return [
            ordinance.money == 0 ? "Free" : ordinance.money > 0 ? "Earner" : "Cost",
            traffic == 0 ? "SameTraffic" : traffic < 0 ? "LessTraffic" : "MoreTraffic",
            good && bad ? "Mixed" : good ? "Help" : bad ? "Harm" : "NoEffect",
        ]
    }

    /// What a tax cut changes, such as "12% to 10%".
    public func taxes(of cut: TaxCut) -> String {
        Self.filling(string(AdvisorText.taxRates), ["{from}": "\(cut.from)%", "{to}": "\(cut.to)%"])
    }

    /// What a petition would earn or cost a city, such as "$24 a year", or nil for one that's free.
    public func yearlyMoney(of petition: Petition, in city: CitySimulation) -> String? {
        let money = city.yearlyMoney(of: petition)
        guard money != 0 else { return nil }
        return Self.filling(string(AdvisorText.aYear), ["{money}": "$" + NewsDesk.grouped(abs(money))])
    }

    /// "Smoke detectors" as "Smoke Detectors", leaving the rest of each word as a mod wrote it.
    public static func headlineCase(_ name: String) -> String {
        name.split(separator: " ", omittingEmptySubsequences: false).map { $0.prefix(1).uppercased() + $0.dropFirst() }.joined(separator: " ")
    }

    // Reads the text once through, so what goes in a placeholder is never read for more.
    static func filling(_ text: String, _ values: [String: String]) -> String {
        var (result, rest) = ("", Substring(text))
        while let open = rest.firstIndex(of: "{") {
            result += rest[..<open]
            rest = rest[open...]
            guard let key = values.keys.first(where: rest.hasPrefix) else {
                result.append(rest.removeFirst())
                continue
            }
            result += values[key] ?? ""
            rest = rest.dropFirst(key.count)
        }
        return result + rest
    }

    /// What the Query window says of a place: its name, what's wrong there, and its readings.
    public struct QueryWords: Hashable, Sendable {
        public struct Row: Hashable, Sendable {
            public let label: String
            public let value: String
            /// Whether it holds the building back.
            public var isProblem = false
        }

        public let name: String
        public let condition: String?
        /// What it is and does, with what mods say of it last.
        public let rows: [Row]
        /// How it is around it.
        public let surroundings: [Row]
        /// Whether the budget pays for it, so the window has a way there.
        public let isInBudget: Bool
        /// What a mod says of it.
        public let description: String?
    }

    public func words(for query: CityQuery, in city: CitySimulation) -> QueryWords {
        var rows: [QueryWords.Row] = []
        func add(_ label: QueryText, _ value: String) { rows.append(QueryWords.Row(label: string(label), value: value)) }
        func addUpkeep(_ money: Int) { add(.upkeep, string(QueryText.yearly, "$" + NewsDesk.grouped(money))) }
        var isInBudget = false
        switch query.details {
        case .zone(let level, let levels, let houses, let people):
            let growth = level > 0 ? string(QueryText.level, level, levels)
                : houses > 1 ? string(QueryText.houses, houses) : string(houses == 1 ? QueryText.house : .undeveloped)
            add(.growth, growth)
            if people > 0 { add(.population, NewsDesk.grouped(people)) }
        case .plant(let upkeep, let supplies, let used, let capacity):
            isInBudget = true
            addUpkeep(upkeep)
            add(.supplies, string(QueryText.powerTiles, NewsDesk.grouped(supplies)))
            add(.cityPower, string(QueryText.powerUsed, NewsDesk.grouped(used), NewsDesk.grouped(capacity)))
        case .station(let upkeep, let funding, let cover):
            isInBudget = true
            addUpkeep(upkeep)
            add(.funding, string(QueryText.percent, funding))
            add(.cover, string(QueryText.percent, cover))
        case .facility(let upkeep, let zone):
            isInBudget = true
            addUpkeep(upkeep)
            add(.serves, string(zone == .residential ? QueryText.homes : zone == .commercial ? .shops : .industry))
        case .way(let traffic, let funding):
            isInBudget = true
            if let traffic { add(.traffic, string(traffic == .none ? QueryText.none : traffic == .light ? .light : .heavy)) }
            add(.funding, string(QueryText.percent, funding))
        case .building(let money, let fee, let service, let power):
            if let money {
                isInBudget = true
                add(money < 0 ? .upkeep : .earns, string(QueryText.yearly, "$" + NewsDesk.grouped(abs(money))))
            }
            if let power {
                add(.supplies, string(QueryText.powerTiles, NewsDesk.grouped(power.supplies)))
                add(.cityPower, string(QueryText.powerUsed, NewsDesk.grouped(power.used), NewsDesk.grouped(power.capacity)))
            }
            if let service {
                isInBudget = true
                add(.funding, string(QueryText.percent, service.funding))
                add(.cover, string(QueryText.percent, service.cover))
                rows.append(QueryWords.Row(label: service.name, value: string(QueryText.reaches, service.reached)))
            }
            if let fee { add(.backingOut, "$" + NewsDesk.grouped(fee)) }
        case .nothingMore: break
        }
        let architects = lines(QueryText.architectName)
        if let number = query.architect, !architects.isEmpty { add(.architect, architects[Int(number % UInt64(architects.count))]) }

        for extra in query.extras {
            let value = switch extra.value {
            case .words(let words): words
            case .number(let number): NewsDesk.grouped(number)
            case .percent(let percent): string(QueryText.percent, percent)
            case .yesOrNo(let isSo): string(isSo ? QueryText.yes : .no)
            }
            rows.append(QueryWords.Row(label: extra.label, value: value))
        }

        var surroundings: [QueryWords.Row] = []
        for (label, isThere) in [(QueryText.power, query.isPowered), (.road, query.isReached)] {
            guard let isThere else { continue }
            surroundings.append(QueryWords.Row(label: string(label), value: string(isThere ? QueryText.yes : .no), isProblem: !isThere))
        }
        for (label, grade) in [(QueryText.landValue, query.landValue), (.crime, query.crime), (.pollution, query.pollution)] {
            surroundings.append(QueryWords.Row(label: string(label), value: string(Self.word(for: grade))))
        }

        let condition: QueryText? = switch query.condition {
        case .burning: .burning
        case .flooded: .flooded
        case .radioactive: .radioactive
        case .damaged: .damaged
        case nil: nil
        }
        // A zone's readout goes on to its growth, which isn't its name.
        let name = query.state.isZoned
            ? city.definitions.zone(of: query.state, on: city.map).name
            : readout(query.x, query.y, on: city.map, definitions: city.definitions)
        return QueryWords(name: name, condition: condition.map { string($0) }, rows: rows, surroundings: surroundings, isInBudget: isInBudget, description: query.description)
    }

    private static func word(for grade: CityQuery.Grade) -> QueryText {
        switch grade {
        case .none: .none
        case .low: .low
        case .medium: .medium
        case .high: .high
        }
    }

    /// A line for the tile readout: what is on a tile and how it's doing.
    public func readout(_ x: Int, _ y: Int, on map: TileMap, definitions: CityDefinitions, hazards: Hazards? = nil) -> String {
        if let hazards {
            if hazards.isBurning(x, y) { return string(TileText.burning) }
            if hazards.isFlooded(x, y) { return string(TileText.flooded) }
            if hazards.isRadioactive(x, y) { return string(TileText.radioactive) }
            if let owner = hazards.holeOwner(x, y) {
                if let building = definitions.building(of: map[owner.x, owner.y], on: map) { return string(TileText.damagedBuilding, building.name) }
                if let part = part(of: map[owner.x, owner.y].use) { return string(TileText.damaged, string(part)) }
            }
        }

        let state = map[x, y]
        switch state.use {
        case .none: return string(ground(state.kind))
        case .road: return string(state.isBridge ? TileText.bridge : .road)
        case .rail: return string(state.isTunnel ? TileText.railTunnel : .rail)
        case .powerLine: return string(state.kind == .water ? TileText.powerLineUnderWater : .powerLine)
        case .roadAcrossPowerLine, .roadDownPowerLine: return string(TileText.roadAndPowerLine)
        case .railAcrossRoad, .railDownRoad: return string(TileText.railAndRoad)
        case .railAcrossPowerLine, .railDownPowerLine: return string(TileText.railAndPowerLine)
        case .park: return string(Parks.isWooded(x, y) ? TileText.woods : .fountain)
        case .hospital: return definitions.building(of: map.centerState(x, y), on: map)?.name ?? string(TileText.hospital)
        case .smallBuilding: return definitions.building(of: map.centerState(x, y), on: map)?.name ?? string(TileText.smallBuilding)
        case .church: return string(TileText.church)
        case .coalPowerPlant, .nuclearPowerPlant: return definitions.plant(state.use).name
        case .fireStation, .policeStation: return definitions.service(state.use).name
        case .stadium, .seaport, .airport: return definitions.facility(state.use).name
        case .residential, .commercial, .industrial: return zone(x, y, on: map, definitions: definitions)
        }
    }

    private func zone(_ x: Int, _ y: Int, on map: TileMap, definitions: CityDefinitions) -> String {
        let center = map.centerOf(x, y)
        let state = map[center.x, center.y]
        let spec = definitions.zone(of: state, on: map)
        let population = spec.population(on: map, centerX: center.x, centerY: center.y)
        let growth =
            if state.development > 0 {
                string(TileText.zoneLevel, spec.name, state.development, spec.levels, NewsDesk.grouped(CityCensus.people(population, in: state.use)))
            } else if population == 1 {
                string(TileText.zoneWithHouse, spec.name)
            } else if population > 0 {
                string(TileText.zoneWithHouses, spec.name, population)
            } else {
                string(TileText.zoneEmpty, spec.name)
            }
        return state.powered ? growth : string(TileText.noPower, growth)
    }

    private func ground(_ kind: TileKind) -> TileText {
        switch kind {
        case .grass: .grass
        case .water: .water
        case .trees: .trees
        case .rubble: .rubble
        }
    }

    // What a damaged tile is part of, or nil for what takes up only one tile.
    private func part(of use: TileUse) -> TileText? {
        switch use {
        case .residential: .aResidentialZone
        case .commercial: .aCommercialZone
        case .industrial: .anIndustrialZone
        case .coalPowerPlant: .aCoalPowerPlant
        case .nuclearPowerPlant: .aNuclearPowerPlant
        case .fireStation: .aFireStation
        case .policeStation: .aPoliceStation
        case .hospital: .aHospital
        case .church: .aChurch
        case .smallBuilding: .aSmallBuilding
        case .stadium: .aStadium
        case .seaport: .aSeaport
        case .airport: .anAirport
        default: nil
        }
    }
}
