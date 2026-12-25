import CityLimitsCore

/// Something a script is told of: `on_` and its name is the function that hears it, with its details in
/// one table. The modding guide, docs/modding/scripts.md, lists them all.
struct ScriptEvent {
    let name: String
    let details: ScriptValue

    init(_ name: String, _ details: ScriptValue) { (self.name, self.details) = (name, details) }

    /// A disaster, and where it struck, for one that has a place.
    init(_ disaster: CityMessage, at place: (x: Int, y: Int)?) {
        let name = disaster.rawValue.replacing("Reported", with: "")
        // As `disaster` takes it.
        var details: [ScriptValue.Key: ScriptValue] = ["kind": .string(name.prefix(1).uppercased() + name.dropFirst())]
        if let place { (details["x"], details["y"]) = (.integer(place.x), .integer(place.y)) }
        self.init("disaster", .table(details))
    }

    /// Nil for what no script is told of. A disaster has an initializer of its own.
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
        case .deal(let news):
            let what: ScriptValue = switch news.kind {
            case .agreed: "agreed"
            case .backedOut: "backedOut"
            case .lost: "lost"
            }
            self.init("deal", ["what": what, "building": .string(news.building.id), "name": .string(news.building.name)])
        case .neighbour(let news): self.init(news)
        case .loan(let news): self.init(news)
        default: return nil
        }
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
        details["kind"] = switch news.deal {
        case .cityBuys: "buy"
        case .citySells: "sell"
        }
        let what: String? = switch news.kind {
        case .offer: nil
        case .accepted: "accepted"
        case .declined: "declined"
        case .lapsed: "lapsed"
        case .ended: "ended"
        case .broken: "broken"
        }
        if let what { details["what"] = .string(what) }
        self.init(what == nil ? "offer" : "deal", .table(details))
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
