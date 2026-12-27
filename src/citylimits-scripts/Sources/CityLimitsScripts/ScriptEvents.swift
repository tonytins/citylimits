import CityLimitsCore

/// Something a script is told of: `on_` and its name is the function that hears it, with its details in
/// one table. The modding guide, docs/modding/scripts.md, lists them all.
struct ScriptEvent {
    let name: String
    let details: ScriptValue
    /// The id of the mod whose script alone is told, or nil for all of them.
    var mod: String?

    init(_ name: String, _ details: ScriptValue) { (self.name, self.details) = (name, details) }

    /// The mayor's answer to a question of a mod's.
    static func answer(_ button: String, to question: ModQuestion) -> ScriptEvent {
        var event = ScriptEvent("answer", ["id": .string(question.id), "answer": .string(button)])
        event.mod = question.mod
        return event
    }

    /// A button pressed in a mod's window.
    static func press(_ button: String, of mod: String) -> ScriptEvent {
        var event = ScriptEvent("press", ["id": .string(button)])
        event.mod = mod
        return event
    }

    /// A disaster, and where it struck, for one that has a place.
    init(_ disaster: CityMessage, at place: (x: Int, y: Int)?) {
        let name = disaster.rawValue.replacing("Reported", with: "")
        // As `disaster` takes it.
        var details: [ScriptValue.Key: ScriptValue] = ["kind": .string(name.prefix(1).uppercased() + name.dropFirst())]
        if let place { (details["x"], details["y"]) = (.integer(place.x), .integer(place.y)) }
        self.init("disaster", .table(details))
    }

    /// Something the city has unlocked, by its name. Several at once are each told of.
    init(unlocked name: String, in city: CitySimulation) {
        var details: [ScriptValue.Key: ScriptValue] = ["id": .string(name), "reward": .boolean(city.definitions.isReward(name))]
        if let building = city.definitions.building(name) { details["name"] = .string(building.name) }
        self.init("unlocked", .table(details))
    }

    /// Nil for what no script is told of. A disaster and what's unlocked have initializers of their own.
    init?(_ event: CityEvent, in city: CitySimulation) {
        switch event {
        case .petition(let petition): self.init(petition, money: city.yearlyMoney(of: petition))
        case .ordinance(let news):
            var details: [ScriptValue.Key: ScriptValue] = ["id": .string(news.ordinance.id), "name": .string(news.ordinance.name)]
            details["what"] = switch news.kind {
            case .enacted: "enacted"
            case .repealed: "repealed"
            case .moved: "moved"
            }
            if let level = city.ordinances.choices(for: news.ordinance.id).first(where: \.isPicked) { details["level"] = .string(level.id) }
            self.init("ordinance", .table(details))
        case .buildings(let news): self.init(news)
        case .deal(let news):
            let what: ScriptValue = switch news.kind {
            case .agreed: "agreed"
            case .backedOut: "backedOut"
            case .lost: "lost"
            }
            self.init("deal", ["what": what, "building": .string(news.building.id), "name": .string(news.building.name)])
        case .neighbour(let news): self.init(news)
        case .loan(let news): self.init(news)
        case .contract(let news): self.init(news)
        case .money(let news):
            self.init("money", ["what": news.isReceived ? "received" : "sent", "side": .string(news.side.name), "name": .string(news.name), "money": .integer(news.amount)])
        case .effectOver(let effect):
            self.init("over", ["id": .string(effect.id), "name": .string(effect.name)])
            mod = effect.mod
        default: return nil
        }
    }

    // One that's lost is told of by itself, so it has no count.
    private init?(_ news: BuildingNews) {
        guard let what = BuiltKind.on(news.use, hasType: news.type != nil)?.what else { return nil }
        var details: [ScriptValue.Key: ScriptValue] = ["what": .string(what.rawValue), "x": .integer(news.x), "y": .integer(news.y)]
        if let type = news.type { details["type"] = .string(type) }
        if news.kind != .lost { details["count"] = .integer(news.count) }
        let name = switch news.kind {
        case .built: "built"
        case .bulldozed: "bulldozed"
        case .lost: "lost"
        }
        self.init(name, .table(details))
    }

    private init(_ petition: Petition, money: Int) {
        var details: [ScriptValue.Key: ScriptValue] = ["id": .string(petition.id), "money": .integer(money)]
        switch petition {
        case .ordinance(let ordinance): (details["kind"], details["name"]) = ("ordinance", .string(ordinance.name))
        case .taxCut(let cut): (details["kind"], details["from"], details["to"]) = ("taxCut", .integer(cut.from), .integer(cut.to))
        case .deal(let building, _):
            (details["kind"], details["building"], details["name"]) = ("deal", .string(building.id), .string(building.name))
        }
        self.init("petition", .table(details))
    }

    // A neighbour's offer is heard by itself, as it's the one that waits for an answer.
    private init(_ news: NeighbourNews) {
        var details: [ScriptValue.Key: ScriptValue] = [
            "side": .string(news.neighbour.side.name), "name": .string(news.neighbour.name), "power": .integer(news.power), "money": .integer(news.money),
        ]
        details["kind"] = Self.kind(news.deal)
        let what: String? = switch news.kind {
        case .offer, .renewal: nil
        case .accepted: "accepted"
        case .declined: "declined"
        case .lapsed: "lapsed"
        case .ended: "ended"
        case .broken: "broken"
        }
        if let what { details["what"] = .string(what) } else { details["renews"] = .boolean(news.kind == .renewal) }
        self.init(what == nil ? "offer" : "deal", .table(details))
    }

    // As this city's orders have it.
    private static func kind(_ deal: DealKind) -> ScriptValue {
        switch deal {
        case .cityBuys: "buy"
        case .citySells: "sell"
        }
    }

    // A contract with the region's city next door. Its terms are as `power <side> accept` takes them.
    private init(_ news: ContractNews) {
        var details: [ScriptValue.Key: ScriptValue] = [
            "side": .string(news.side.name), "name": .string(news.name), "kind": Self.kind(news.terms.kind), "power": .integer(news.terms.power),
            "money": .integer(news.terms.money), "years": .integer(news.terms.years),
        ]
        details["what"] = switch news.kind {
        case .asked: "asked"
        case .withdrawn: "withdrawn"
        case .signed: "signed"
        case .declined: "declined"
        case .ended: "ended"
        case .broken: "broken"
        case .short: "short"
        case .whole: "whole"
        case .unpaid: "unpaid"
        }
        if case .short(let tiles) = news.kind { details["arrives"] = .integer(tiles) }
        self.init("contract", .table(details))
    }

    private init(_ news: LoanNews) {
        let details: ScriptValue = switch news {
        case .taken(let lender): ["what": "taken", "lender": .string(lender.id), "money": .integer(lender.amount)]
        case .paidOff(let lender, let amount): ["what": "paidOff", "lender": .string(lender), "money": .integer(amount)]
        case .paidUp(let lender): ["what": "paidUp", "lender": .string(lender)]
        case .missed(let money, let fee): ["what": "missed", "money": .integer(money), "fee": .integer(fee)]
        case .comesFirst: ["what": "comesFirst"]
        case .caughtUp: ["what": "caughtUp"]
        }
        self.init("loan", details)
    }
}
