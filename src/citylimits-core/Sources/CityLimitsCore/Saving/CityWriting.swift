import CityLimitsFiles

/// What the city says in each of its file's boxes. `CityBoxes` has the fields of each, and
/// `CityReading.swift` takes them back.
extension CitySimulation {
    /// A box and its fields, for each box the city has something to say in, in the order a file has
    /// them. What the Micropolis city before them holds isn't in any. Which city it is isn't said
    /// either: that's for the file to fill in.
    func parts() -> [(box: BoxShape, value: JSON)] {
        var parts = [(CityBoxes.city, cityPart()), (CityBoxes.budget, budgetPart()), (CityBoxes.neighbours, neighboursPart())]
        if let challenge { parts.append((CityBoxes.challenge, challenge.capture())) }
        if let zoneTypes = typesPart("types", places: "zones", of: \.isZone) { parts.append((CityBoxes.zoneTypes, zoneTypes)) }
        if let buildings = buildingsPart() { parts.append((CityBoxes.buildings, buildings)) }
        if rating != MayorRating() { parts.append((CityBoxes.rating, ratingPart())) }
        if unlocks != CityUnlocks() { parts.append((CityBoxes.unlocks, unlocksPart())) }
        if let mods = modsPart() { parts.append((CityBoxes.mods, mods)) }
        parts.append((CityBoxes.resume, resumePart()))
        return parts
    }

    private func ints(_ values: [Int]) -> JSON { .array(values.map(JSON.int)) }

    private func cityPart() -> JSON {
        .object([
            ("name", .string(name)), ("seed", .int(Int(seed))), ("founded", .int(foundedYear)), ("id", .null),
            ("mods", .array(definitions.mods.map { mod in
                .object([("id", .string(mod.id)), ("name", .string(mod.name)), ("version", mod.version.map(JSON.string) ?? .null)])
            })),
            ("mayor", mayor.map(JSON.string) ?? .null),
        ])
    }

    private func budgetPart() -> JSON {
        func modPay(_ lines: [BudgetYear.ModPay]) -> JSON {
            .array(lines.map { .object([("mod", .string($0.mod)), ("id", .string($0.id)), ("name", .string($0.name)), ("income", .int($0.income)), ("cost", .int($0.cost))]) })
        }
        func year(_ year: BudgetYear?) -> JSON {
            guard let year else { return .null }
            return .object([
                ("taxRate", .int(year.taxRate)), ("taxIncome", .int(year.taxIncome)), ("roadRequest", .int(year.roadRequest)),
                ("roadFunded", .int(year.roadFunded)), ("fireRequest", .int(year.fireRequest)), ("fireFunded", .int(year.fireFunded)),
                ("policeRequest", .int(year.policeRequest)), ("policeFunded", .int(year.policeFunded)), ("cut", .bool(year.cut)),
                ("ordinanceIncome", .int(year.ordinanceIncome)), ("ordinanceCost", .int(year.ordinanceCost)),
                ("dealIncome", .int(year.dealIncome)), ("dealCost", .int(year.dealCost)),
                ("powerCost", .int(year.powerCost)), ("venueCost", .int(year.venueCost)),
                ("loanCost", .int(year.loanCost)), ("loanMissed", .int(year.loanMissed)), ("grantIncome", .int(year.grantIncome)),
                ("publicServices", .array(year.publicServices.map {
                    .object([("service", .string($0.service)), ("request", .int($0.request)), ("funded", .int($0.funded))])
                })),
                ("modPay", modPay(year.mods)),
            ])
        }
        return .object([
            ("taxEffect", .int(budget.taxEffect)), ("roadEffect", .int(budget.roadEffect)),
            ("fireEffect", .int(budget.fireEffect)), ("policeEffect", .int(budget.policeEffect)), ("taxFund", .int(budget.taxFund)),
            ("roadFund", .int(budget.roadFund)), ("fireFund", .int(budget.fireFund)), ("policeFund", .int(budget.policeFund)),
            ("ordinanceIncomeFund", .int(budget.ordinanceIncomeFund)), ("ordinanceCostFund", .int(budget.ordinanceCostFund)),
            ("dealIncomeFund", .int(budget.dealIncomeFund)), ("dealCostFund", .int(budget.dealCostFund)),
            ("cut", .bool(budget.cutThisYear)), ("lastYear", year(budget.lastYear)), ("estimated", year(budget.estimated)),
            ("ordinances", .array(ordinances.saved.map(JSON.string))),
            // A deal's is with the buildings, as versions before them take only an ordinance's id here.
            ("turnedDown", .array(ordinances.turnedDown.filter { Petition.buildingID(ofDeal: $0) == nil }.map(JSON.string))),
            ("powerFund", .int(budget.powerFund)), ("venueFund", .int(budget.venueFund)),
            ("loans", .array(budget.loans.standing.map { loan in
                .object([
                    ("lender", .string(loan.lender)), ("owed", .int(loan.owed)), ("payment", .int(loan.payment)),
                    ("overdue", .int(loan.overdue)), ("waits", .bool(loan.waits)),
                ])
            })),
            ("yearsBehind", .int(budget.loans.yearsBehind)),
            ("ordinanceLevels", .array(ordinances.pickedLevels.sorted { $0.key < $1.key }.map { id, level in
                .object([("ordinance", .string(id)), ("level", .string(level))])
            })),
            ("publicServiceFunding", .array(budget.publicServiceFunding.sorted { $0.key < $1.key }.map { id, percent in
                .object([("service", .string(id)), ("percent", .int(percent))])
            })),
            ("publicServicePay", .array(Set(budget.publicServiceFunds.keys).union(budget.publicServiceEffects.keys).sorted().map { id in
                .object([("service", .string(id)), ("paid", .int(budget.publicServiceFunds[id] ?? 0)), ("effect", .int(budget.effect(ofPublicService: id)))])
            })),
            ("modEffects", .array(modEffects.map { effect in
                .object([
                    ("mod", .string(effect.mod)), ("id", .string(effect.id)), ("name", .string(effect.name)), ("money", .int(effect.money)),
                    ("countsLeft", effect.countsLeft.map(JSON.int) ?? .null),
                    ("changes", .array(SpecFormat.ordinanceEffects.compactMap { name, change in
                        effect.changes[change].map { .object([("effect", .string(name)), ("amount", .int($0))]) }
                    })),
                ])
            })),
            ("modPay", modPay(budget.modFunds)),
            ("mostPeople", mostPeople.map(JSON.int) ?? .null),
        ])
    }

    private static func word(for kind: DealKind) -> JSON { .string(kind == .cityBuys ? "cityBuys" : "citySells") }

    private func neighboursPart() -> JSON {
        .object([
            ("deals", .array(neighbours.deals.map { deal in
                .object([
                    ("side", .string(deal.side.name)), ("kind", Self.word(for: deal.kind)), ("power", .int(deal.power)),
                    ("money", .int(deal.money)), ("endStep", .int(deal.endStep)),
                ])
            })),
            ("offer", neighbours.offer.map { offer in
                .object([
                    ("side", .string(offer.side.name)), ("kind", Self.word(for: offer.kind)), ("power", .int(offer.power)),
                    ("money", .int(offer.money)), ("years", .int(offer.years)), ("expiresStep", .int(offer.expiresStep)),
                ])
            } ?? .null),
            ("grudgeUntil", ints(neighbours.grudgeUntil)), ("nextDoor", nextDoorPart()), ("money", moneyPart()), ("contracts", contractsPart()),
            ("renewsDeals", .bool(neighbours.renewsDeals)),
            ("renewalsAsked", .array(Side.allCases.filter(neighbours.renewalsAsked.contains).map { .string($0.name) })),
            ("towns", .array(neighbours.recorded.map { .object([("side", .string($0.side.name)), ("id", .string($0.id)), ("name", .string($0.name))]) })),
        ])
    }

    private func nextDoorPart() -> JSON {
        .array(Side.allCases.compactMap { side in
            neighbours.nextDoor[side].map { city in
                .object([
                    ("side", .string(side.name)), ("name", .string(city.name)), ("people", .int(city.people)),
                    ("joined", .array(city.joined.names.map(JSON.string))),
                ])
            }
        })
    }

    private func moneyPart() -> JSON {
        .array(Side.allCases.compactMap { side in
            neighbours.money[side].map { .object([("side", .string(side.name)), ("sent", .int($0.sent)), ("received", .int($0.received))]) }
        })
    }

    private func contractsPart() -> JSON {
        func terms(_ terms: PowerTerms) -> JSON {
            .object([("kind", Self.word(for: terms.kind)), ("power", .int(terms.power)), ("money", .int(terms.money)), ("years", .int(terms.years))])
        }
        return .array(Side.allCases.compactMap { side in
            neighbours.power[side].map { dealings in
                .object([
                    ("side", .string(side.name)), ("offered", dealings.offered.map(terms) ?? .null), ("asked", dealings.asked.map(terms) ?? .null),
                    ("agreed", .int(dealings.agreed)), ("broken", .int(dealings.broken)),
                    ("contract", dealings.contract.map { contract in
                        .object([
                            ("number", .int(contract.number)), ("terms", terms(contract.terms)), ("startStep", .int(contract.startStep)),
                            ("months", .int(contract.months)), ("delivered", .int(contract.delivered)), ("paid", .int(contract.paid)),
                        ])
                    } ?? .null),
                ])
            }
        })
    }

    // One that isn't about is an empty list.
    private func vehiclesPart() -> JSON {
        .object([
            ("plane", ints(vehicles.plane.map { [$0.x, $0.y, $0.frame, $0.destinationX, $0.destinationY] } ?? [])),
            ("helicopter", ints(vehicles.helicopter.map {
                [$0.x, $0.y, $0.frame, $0.destinationX, $0.destinationY, $0.homeX, $0.homeY, $0.movesLeft]
            } ?? [])),
            ("ship", ints(vehicles.ship.map { [$0.x, $0.y, $0.frame, $0.newDirection, Way(rawValue: $0.newDirection)?.opposite.rawValue ?? 10, $0.count] } ?? [])),
            ("shipTrip", ints(vehicles.ship.map { [$0.isLeaving ? 1 : 0, $0.portX, $0.portY, $0.wait] } ?? [])),
        ])
    }

    // The centres of a type of their own, by type and by what they stand on.
    private func typesPart(_ list: String, places: String, of isWanted: (TileUse) -> Bool) -> JSON? {
        struct Entry: Hashable {
            let id: String
            let core: TileUse
        }
        var order: [Entry] = []
        var centres: [Entry: [JSON]] = [:]
        // A map names its types in the order its zones are numbered by, which the box keeps.
        for (index, id) in map.typeIDs.enumerated() {
            for y in 0..<map.height {
                for x in 0..<map.width where map[x, y].type == index + 1 && isWanted(map[x, y].use) {
                    let entry = Entry(id: id, core: map[x, y].use)
                    if centres[entry] == nil { order.append(entry) }
                    centres[entry, default: []] += [.int(x), .int(y)]
                }
            }
        }
        guard !order.isEmpty else { return nil }
        return .object([(list, .array(order.map { entry in
            .object([("id", .string(entry.id)), ("core", .string("\(entry.core)")), (places, .array(centres[entry] ?? []))])
        }))])
    }

    private func buildingsPart() -> JSON? {
        let kinds = typesPart("kinds", places: "centres", of: { !$0.isZone })?.field("kinds")
        let refused = ordinances.turnedDown.compactMap(Petition.buildingID(ofDeal:))
        guard kinds != nil || !refused.isEmpty else { return nil }
        return .object([("kinds", kinds ?? .array([])), ("turnedDown", .array(refused.map(JSON.string)))])
    }

    // One that adds nothing a city could use, and whose script remembers nothing and has nothing going, has nothing to keep.
    private func modsPart() -> JSON? {
        func list(_ ids: Set<String>) -> JSON { .array(ids.sorted().map(JSON.string)) }
        let used = mods.filter { !$0.added.isEmpty || hasMore(of: $0) }
        guard !used.isEmpty else { return nil }
        return .object([("mods", .array(used.map { mod in
            .object([
                ("id", .string(mod.id)), ("name", .string(mod.name)), ("version", mod.version.map(JSON.string) ?? .null),
                ("zoneTypes", list(mod.added.zoneTypes)), ("buildings", list(mod.added.buildings)),
                ("ordinances", list(mod.added.ordinances)), ("publicServices", list(mod.added.publicServices)),
                ("memory", scriptMemories[mod.id].map(JSON.string) ?? .null),
                ("questions", .array(modQuestions.filter { $0.mod == mod.id }.map { .object([("id", .string($0.id))] + $0.sheet.fields) })),
            ])
        }))])
    }

    private func unlocksPart() -> JSON {
        .object([
            ("earned", .array(unlocks.earned.sorted().map(JSON.string))),
            ("months", .array(unlocks.months.sorted { $0.key < $1.key }.map { .object([("name", .string($0.key)), ("months", .int($0.value))]) })),
        ])
    }

    private func ratingPart() -> JSON {
        func held(_ topic: RatingTopic) -> JSON { .int(rating.held[topic, default: 0]) }
        return .object([("value", .int(rating.value)), ("petitions", held(.petitions)), ("deals", held(.deals)), ("loans", held(.loans)), ("lowest", .int(rating.lowestThisYear))])
    }

    // MARK: Where the simulation had got to

    private func resumePart() -> JSON {
        .object([
            ("random", .string(random.state.hex)), ("phase", .int(tickCount % CityCalendar.stepsPerCount)), ("census", censusPart()),
            ("demand", demandPart()), ("power", powerPart()), ("services", servicesPart()), ("community", communityPart()),
            ("cityMaps", cityMapsPart()),
            ("cycle", .object([
                ("roadTiles", .int(roadTiles)), ("budgetedRoadTiles", .int(budgetedRoadTiles)),
                ("budgetedFireStations", .int(budgetedFireStations)), ("budgetedPoliceStations", .int(budgetedPoliceStations)),
            ])),
            ("traffic", .object([("density", ints(traffic.blocks))])), ("roadTraffic", .object([("average", .int(traffic.average))])),
            ("rail", .object([("tiles", .int(railTiles)), ("budgetedTiles", .int(budgetedRailTiles))])),
            ("pollution", .object([("blocks", ints(maps.pollution)), ("average", .int(maps.pollutionAverage))])),
            ("crime", .object([("blocks", ints(maps.crime)), ("average", .int(maps.crimeAverage))])), ("facilities", facilitiesPart()),
            ("vehicles", vehiclesPart()),
        ])
    }

    private func censusPart() -> JSON {
        .object([
            ("residential", .int(census.residential)), ("commercial", .int(census.commercial)), ("industrial", .int(census.industrial)),
            ("residentPopulation", .int(census.residentPopulation)), ("commercialPopulation", .int(census.commercialPopulation)),
            ("industrialPopulation", .int(census.industrialPopulation)),
        ])
    }

    private func demandPart() -> JSON {
        .object([
            ("residential", .int(demand.residential)), ("commercial", .int(demand.commercial)), ("industrial", .int(demand.industrial)),
            ("taxablePopulation", .int(demand.taxablePopulation)), ("residentialPull", .int(demand.residentialPull)),
            ("commercialPull", .int(demand.commercialPull)), ("industrialPull", .int(demand.industrialPull)),
            ("taxPushApplied", .int(demand.taxPushApplied)), ("jobsPerResident", .number(String(demand.jobsPerResident))),
            ("workersPerJob", .number(String(demand.workersPerJob))), ("historyCount", .int(demand.historyCount)),
            ("residentialHistory", ints(demand.residentialHistory)), ("commercialHistory", ints(demand.commercialHistory)),
            ("industrialHistory", ints(demand.industrialHistory)),
        ])
    }

    private func powerPart() -> JSON {
        let rows: JSON = power.width == 0 ? .array([]) : .array((0..<(power.poweredTiles.count / power.width)).map { y in
            .string(String((0..<power.width).map { x in power.poweredTiles[y * power.width + x] ? "1" : "0" }))
        })
        return .object([
            ("plants", ints(power.plants.flatMap { [$0.x, $0.y] })), ("powered", rows), ("coalPlants", .int(power.coalPlants)),
            ("nuclearPlants", .int(power.nuclearPlants)), ("zones", .int(power.zones)), ("poweredBuildings", .int(power.poweredBuildings)),
            ("unpoweredBuildings", .int(power.unpoweredBuildings)), ("capacity", .int(power.capacity)), ("buildingCapacity", .int(power.buildingCapacity)),
            ("poweredTiles", .int(power.poweredTileCount)), ("brownedOut", .bool(power.isBrownedOut)),
        ])
    }

    private func servicesPart() -> JSON {
        .object([
            ("fireStations", .int(services.fireStations)), ("policeStations", .int(services.policeStations)),
            ("fireRaw", ints(services.fireRaw)), ("policeRaw", ints(services.policeRaw)), ("fire", ints(services.fire)),
            ("police", ints(services.police)),
        ])
    }

    private func communityPart() -> JSON {
        .object([
            ("hospitals", .int(community.hospitals)), ("churches", .int(community.churches)),
            ("hospitalNeed", .int(community.hospitalNeed)), ("churchNeed", .int(community.churchNeed)),
        ])
    }

    private func cityMapsPart() -> JSON {
        .object([
            ("centerX", .int(maps.centerX)), ("centerY", .int(maps.centerY)), ("landValueAverage", .int(maps.landValueAverage)),
            ("landValue", ints(maps.landValues)), ("density", ints(maps.density)), ("terrain", ints(maps.terrain)),
            ("commercialRate", ints(maps.commercialRates)),
        ])
    }

    private func facilitiesPart() -> JSON {
        .object([
            ("stadiums", .int(facilities.stadiums)), ("seaports", .int(facilities.seaports)), ("airports", .int(facilities.airports)),
            ("residentialCapped", .bool(facilities.caps.contains(.residential))),
            ("commercialCapped", .bool(facilities.caps.contains(.commercial))),
            ("industrialCapped", .bool(facilities.caps.contains(.industrial))),
        ])
    }
}
