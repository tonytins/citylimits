import CityLimitsFiles

/// What the city says in each of its file's boxes. `CityBoxes` has the fields of each, and
/// `CityReading.swift` takes them back.
extension CitySimulation {
    /// A box and its fields, for each box the city has something to say in, in the order a file has
    /// them. What the Micropolis city before them holds isn't in any. Which city it is isn't either:
    /// that's the file's to say.
    func parts() -> [(box: BoxShape, value: JSON)] {
        var parts = [(CityBoxes.city, JSON.object([("name", .string(name)), ("seed", .int(Int(seed))), ("founded", .int(foundedYear))]))]
        if !definitions.mods.isEmpty { parts.append((CityBoxes.mods, modsPart())) }
        parts += [(CityBoxes.budget, budgetPart()), (CityBoxes.ordinances, ordinancesPart()), (CityBoxes.neighbours, neighboursPart())]
        if !neighbours.nextDoor.isEmpty { parts.append((CityBoxes.nextDoor, nextDoorPart())) }
        if !neighbours.money.isEmpty { parts.append((CityBoxes.money, moneyPart())) }
        if !neighbours.power.isEmpty { parts.append((CityBoxes.contracts, contractsPart())) }
        if let challenge { parts.append((CityBoxes.challenge, challenge.capture())) }
        if vehicles.plane != nil || vehicles.helicopter != nil || vehicles.ship != nil { parts.append((CityBoxes.vehicles, vehiclesPart())) }
        if let zoneTypes = zoneTypesPart() { parts.append((CityBoxes.zoneTypes, zoneTypes)) }
        parts.append((CityBoxes.resume, resumePart()))
        return parts
    }

    private func ints(_ values: [Int]) -> JSON { .array(values.map(JSON.int)) }

    private func modsPart() -> JSON {
        .object([("mods", .array(definitions.mods.map { mod in
            .object([("id", .string(mod.id)), ("name", .string(mod.name)), ("version", mod.version.map(JSON.string) ?? .null)])
        }))])
    }

    private func budgetPart() -> JSON {
        func year(_ year: BudgetYear?) -> JSON {
            guard let year else { return .null }
            return .object([
                ("taxRate", .int(year.taxRate)), ("taxIncome", .int(year.taxIncome)), ("roadRequest", .int(year.roadRequest)),
                ("roadFunded", .int(year.roadFunded)), ("fireRequest", .int(year.fireRequest)), ("fireFunded", .int(year.fireFunded)),
                ("policeRequest", .int(year.policeRequest)), ("policeFunded", .int(year.policeFunded)), ("cut", .bool(year.cut)),
            ])
        }
        return .object([
            ("taxEffect", .int(budget.taxEffect)), ("roadEffect", .int(budget.roadEffect)),
            ("fireEffect", .int(budget.fireEffect)), ("policeEffect", .int(budget.policeEffect)), ("taxFund", .int(budget.taxFund)),
            ("roadFund", .int(budget.roadFund)), ("fireFund", .int(budget.fireFund)), ("policeFund", .int(budget.policeFund)),
            ("cut", .bool(budget.cutThisYear)), ("lastYear", year(budget.lastYear)), ("estimated", year(budget.estimated)),
        ])
    }

    private func ordinancesPart() -> JSON {
        .object([
            ("enacted", .array(ordinances.enacted.map(JSON.string))), ("incomeFund", .int(budget.ordinanceIncomeFund)),
            ("costFund", .int(budget.ordinanceCostFund)),
            ("lastYear", ints(budget.lastYear.map { [$0.ordinanceIncome, $0.ordinanceCost] } ?? [])),
            ("estimated", ints(budget.estimated.map { [$0.ordinanceIncome, $0.ordinanceCost] } ?? [])),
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
            ("grudgeUntil", ints(neighbours.grudgeUntil)), ("incomeFund", .int(budget.dealIncomeFund)),
            ("costFund", .int(budget.dealCostFund)),
            ("lastYear", ints(budget.lastYear.map { [$0.dealIncome, $0.dealCost] } ?? [])),
            ("estimated", ints(budget.estimated.map { [$0.dealIncome, $0.dealCost] } ?? [])),
        ])
    }

    private func nextDoorPart() -> JSON {
        .object([("cities", .array(Side.allCases.compactMap { side in
            neighbours.nextDoor[side].map { city in
                .object([
                    ("side", .string(side.name)), ("name", .string(city.name)), ("people", .int(city.people)),
                    ("joined", .array(city.joined.names.map(JSON.string))),
                ])
            }
        }))])
    }

    private func moneyPart() -> JSON {
        .object([("sides", .array(Side.allCases.compactMap { side in
            neighbours.money[side].map { .object([("side", .string(side.name)), ("sent", .int($0.sent)), ("received", .int($0.received))]) }
        }))])
    }

    private func contractsPart() -> JSON {
        func terms(_ terms: PowerTerms) -> JSON {
            .object([("kind", Self.word(for: terms.kind)), ("power", .int(terms.power)), ("money", .int(terms.money)), ("years", .int(terms.years))])
        }
        return .object([("sides", .array(Side.allCases.compactMap { side in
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
        }))])
    }

    // One that isn't about is an empty list.
    private func vehiclesPart() -> JSON {
        .object([
            ("plane", ints(vehicles.plane.map { [$0.x, $0.y, $0.frame, $0.destinationX, $0.destinationY] } ?? [])),
            ("helicopter", ints(vehicles.helicopter.map {
                [$0.x, $0.y, $0.frame, $0.destinationX, $0.destinationY, $0.homeX, $0.homeY, $0.movesLeft]
            } ?? [])),
            ("ship", ints(vehicles.ship.map { [$0.x, $0.y, $0.frame, $0.newDirection, $0.wayBack, $0.count] } ?? [])),
        ])
    }

    // The zones of a type of their own, by type and by the core zone they're on.
    private func zoneTypesPart() -> JSON? {
        struct Entry: Hashable {
            let id: String
            let core: TileUse
        }
        var order: [Entry] = []
        var centres: [Entry: [JSON]] = [:]
        // A map names its types in the order its zones are numbered by, which the box keeps.
        for (index, id) in map.zoneTypeIDs.enumerated() {
            for y in 0..<map.height {
                for x in 0..<map.width where map[x, y].zoneType == index + 1 {
                    let entry = Entry(id: id, core: map[x, y].use)
                    if centres[entry] == nil { order.append(entry) }
                    centres[entry, default: []] += [.int(x), .int(y)]
                }
            }
        }
        guard !order.isEmpty else { return nil }
        return .object([("types", .array(order.map { entry in
            .object([("id", .string(entry.id)), ("core", .string("\(entry.core)")), ("zones", .array(centres[entry] ?? []))])
        }))])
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
            ("unpoweredBuildings", .int(power.unpoweredBuildings)), ("capacity", .int(power.capacity)),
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
