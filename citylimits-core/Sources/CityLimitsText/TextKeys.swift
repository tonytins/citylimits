/// The labels buttons share between windows.
public enum ButtonText: String, TextKey {
    public static let table = 1

    case back
    case cancel
    case replace
    case leave
    case stay
    case yes
    case no
}

/// What the game tells the player in a notice, a question, or a line on the ticker.
public enum AlertText: String, TextKey {
    public static let table = 2

    case notSavedTitle
    case notSavedDuringDisaster
    case challengeWonTitle
    case challengeLostTitle
    case challengeWon
    case challengeLost
    case autosaveFailed
    case meetGoals
    case badFileName
    case replaceCityTitle
    case replaceCity
    case saved
    case autosaved
    case leaveForMenu
    case leaveForCity
    case unsavedDuringDisaster
    case unsaved
    case modsSkipped
    case savedKeepingOld
    case exported
    case replaceExportTitle
    case replaceExport
    case openAutosaveTitle
    case openAutosave
    case autosaveUnreadableTitle
    case autosaveUnreadable
    case quitTitle
    case quit
    case hasChanges
    case saveAndQuit
    case quitWithoutSaving
    case saveAndLeave
    case leaveWithoutSaving
    case notExportedTitle
    case settingsNotSavedTitle
    /// The backup made before a city's first loan, and what's asked when it can't be.
    case backedUp
    case notBackedUpTitle
    case notBackedUp
    case borrowAnyway
    /// The lenders are paid first from here on, and the way back.
    case lendersFirstTitle
    case lendersFirst
    case lendersFirstWithBackup
    case openBackup
    case carryOn
    case backupNotOpenedTitle
    case leaveForEarlier
    /// A mod's script failed, and won't run again until the city is opened again.
    case scriptStopped
    case settingsResetTitle
    case settingsReset
    case settingsResetKept

    public var variables: Int {
        switch self {
        case .badFileName, .replaceCity, .autosaved, .settingsResetKept, .leaveForMenu, .hasChanges, .modsSkipped, .replaceExport, .backedUp, .notBackedUp, .leaveForEarlier, .scriptStopped, .lendersFirst, .lendersFirstWithBackup: 1
        case .challengeWon, .meetGoals, .saved, .leaveForCity, .exported, .openAutosave, .autosaveUnreadable: 2
        case .savedKeepingOld: 3
        case .challengeLost: 5
        default: 0
        }
    }
}

/// The main menu, and the menus Escape opens over a city and over a scenario being edited.
public enum MenuText: String, TextKey {
    public static let table = 3

    case online
    case quit
    case editing
    case title
    case testing
}

/// New Game and New Scenario: a name, a seed, and the map it grows.
public enum NewCityText: String, TextKey {
    public static let table = 4

    case title
    case generate
    case noMap
    case badSeed
    case easy
    case medium
    case hard

    public var variables: Int {
        switch self {
        case .easy, .medium, .hard: 1
        default: 0
        }
    }
}

/// Load Game: the saved cities.
public enum LoadText: String, TextKey {
    public static let table = 5

    case title
    case open
    case pick
    case micropolis
    case autosave
    case backup
    case builtIn
    case unreadable
    case city
    case saved
    case challenge

    public var variables: Int {
        switch self {
        case .saved, .challenge: 1
        case .city: 3
        default: 0
        }
    }
}

/// Scenarios: the challenges, and the scenarios to edit.
public enum ScenarioText: String, TextKey {
    public static let table = 6

    case title
    case pick
    case pickToRead
    case cannotPlay
    case oneGoal
    case goals
    case draft
    case scenario
    case unreadable
    case cannotPlayBecause
    case noMapCity
    case goalsBy
    case draftBriefing
    case newTitle
    case newName
    case couldNotOpen
    case couldNotStart

    public var variables: Int {
        switch self {
        case .cannotPlay, .goals, .cannotPlayBecause, .goalsBy: 1
        case .scenario: 4
        default: 0
        }
    }
}

/// The scenario editor's details window.
public enum ScenarioDetailsText: String, TextKey {
    public static let table = 7

    case add
    case title
    case startSet
    case tooMany
    case badStart
    case badEnds
    case badFunds
    case badGoal
    case badDisaster
    case badRepeat
    case mostRows
    case populationMeasure
    case fundsMeasure
    case pollutionMeasure
    case crimeMeasure
    case trafficMeasure
    case mayorRatingMeasure
    case goalWord
    case disasterWord
    case emptyGoal

    public var variables: Int {
        switch self {
        case .startSet, .tooMany, .badGoal, .badDisaster, .badRepeat, .mostRows, .emptyGoal: 1
        default: 0
        }
    }
}

/// The settings.
public enum SettingsText: String, TextKey {
    public static let table = 8

    case title
    case restoreTitle
    case restoreQuestion
    case restoreYes
    case modsNote
    case noMods
    case modBy
    case modSkipped
    case modHasScript
    case modScriptStopped
    case off
    case modIsSkipped
    case modScriptOff
    case modScriptFailed
    case addsServices
    case modsFolderProblem
    case missingNote
    case missingHeld
    case missingUnknown
    case missingZones
    case missingBuildings
    case missingOrdinances
    case missingServices
    case missingPetitions
    case missingMemory
    case removeTitle
    case removeBuildings
    case removeZones
    case removeOrdinances
    case removeFunding
    case removePetitions
    case removeMemory
    case removeForGood
    case removeYes

    public var variables: Int {
        switch self {
        case .noMods, .modBy, .modSkipped, .modScriptStopped, .missingZones, .missingBuildings, .missingOrdinances, .missingServices, .addsServices, .modsFolderProblem, .removeTitle: 1
        default: 0
        }
    }
}

/// Help, and the tip window.
public enum HelpText: String, TextKey {
    public static let table = 9

    case title
    case saveControlMac
    case loadControlMac
    case undoControlMac
    case noTips
    case tipTitle
    case aboutMap
    case aboutTime
    case aboutQuery
    case aboutZones
    case aboutPower
    case aboutBulldozer
    case aboutBudget
    case aboutOrdinances
    case aboutNews
    case aboutMaps
    case aboutLand
    case aboutStations
    case aboutPorts
    case aboutWindows
    case aboutHelp
}

/// The budget.
public enum BudgetText: String, TextKey {
    public static let table = 10

    case title
    case noYearYet
    case moneyRanOut
    case upkeepOverTaxes
    case contracts
    case percent
    case shortOfMoney
    case loanMissed
    case payBack
    case yearly
    case lasts
    case owed
    case left
    case overdue
    case oneYear
    case years
    case borrow
    case payOff
    case loanTerms
    case noLoansOverdue
    case noLoansDuringDisaster
    case noLoansWhileEditing
    case lendersFirst
    case couldntBorrow

    public var variables: Int {
        switch self {
        case .percent, .loanMissed, .years, .loanTerms, .owed: 1
        case .upkeepOverTaxes, .contracts: 2
        default: 0
        }
    }
}

/// The demand chart.
public enum DemandText: String, TextKey {
    public static let table = 11

    case title
    case pulls
    case taxes
    case ratios
    case chartWaiting
    case underAMonth
    case lastMonth
    case lastMonths
    case lastYears
    case nothingHeld
    case wantsStadium
    case wantsAirport
    case wantsSeaport
    case heldAtZero

    public var variables: Int {
        switch self {
        case .lastMonths, .lastYears, .heldAtZero: 1
        case .taxes, .ratios: 2
        case .pulls: 3
        default: 0
        }
    }
}

/// The city panel: an overview of the city, its ordinances, and the goals of its challenge.
public enum CityPanelText: String, TextKey {
    public static let table = 12

    case copySeed
    case event
    case renameKeys
    case renameHint
    case noYearYet
    case seed
    case copied
    case beingEdited
    case underWay
    case lost
    case won
    case moreEvents
    case noEvents
    case goalsLabel
    case goal
    case goalMet
    case goalNotYet
    case goalMissed
    case noEffects
    case moneyOnly
    case effects
    case residentialEffect
    case commercialEffect
    case industrialEffect
    case crimeEffect
    case pollutionEffect
    case firesEffect
    case powerEffect
    case trafficEffect
    case ordinancesNone
    case mayor
    case mayorLength
    case people
    case perThousand
    case enacted
    case ratingRising
    case ratingSteady
    case ratingFalling
    case crimeTopic
    case pollutionTopic
    case trafficTopic
    case taxesTopic
    case jobsTopic
    case powerTopic
    case servicesTopic
    case leavingTopic
    case petitionsTopic
    case dealsTopic
    case loansTopic

    public var variables: Int {
        switch self {
        case .seed, .mayorLength, .people, .enacted, .moreEvents, .goalsLabel, .goalMet, .goalNotYet, .goalMissed,
            .noEffects, .residentialEffect, .commercialEffect, .industrialEffect, .crimeEffect, .pollutionEffect,
            .firesEffect, .powerEffect, .trafficEffect: 1
        case .event, .goal, .effects: 2
        default: 0
        }
    }
}

/// The Neighbours map: the city among the cities around it, and what's between it and the one chosen.
public enum NeighbourText: String, TextKey {
    public static let table = 29

    case title
    case power
    case answer
    case place
    case people
    case peopleAndMayor
    case offerMark
    case dealMark
    case notConnected
    case roadLink
    case railLink
    case powerLink
    case stopsShort
    case sellsPower
    case buysPower
    case asksToSell
    case asksToBuy
    case offeredToBuy
    case offeredToSell
    case partly
    case dealWith
    case moneyCrossed
    case noDeal
    case visit
    case goBack
    case found
    case region

    public var variables: Int {
        switch self {
        case .people, .stopsShort: 1
        case .place, .peopleAndMayor, .partly, .dealWith, .moneyCrossed, .region: 2
        case .sellsPower, .buysPower, .asksToSell, .asksToBuy, .offeredToBuy, .offeredToSell: 3
        default: 0
        }
    }
}

/// A neighbour's offer of a power deal, the question before one is broken, sending money, and power
/// contracts with the cities of a region.
public enum DealText: String, TextKey {
    public static let table = 13

    case message
    case title
    case offerToSell
    case offerToBuy
    case breakTitle
    case breakCost
    case breakDeal
    case keepDeal
    case sendTitle
    case sendFunds
    case badAmount
    case tooMuch
    case notSent
    case contractMessage
    case contractBreakCost
    case contractTooDear
    case powerTitle
    case plants
    case badPower
    case badMoney
    case badYears
    case couldntBeDone
    case offerGone
    case offerChanged
    case dealStanding
    case linesDontMeet
    case notEnoughMoney
    case dealOver
    case noCityThere

    public var variables: Int {
        switch self {
        case .title, .breakTitle, .sendTitle, .tooMuch, .notSent, .powerTitle, .badPower, .badMoney, .badYears: 1
        case .sendFunds, .contractBreakCost: 2
        case .breakCost, .contractTooDear, .plants: 3
        case .offerToSell, .offerToBuy: 4
        case .contractMessage: 5
        case .message: 9
        default: 0
        }
    }
}

/// The data views: their title, and what their colours mean.
public enum DataText: String, TextKey {
    public static let table = 14

    case title
    case fireMap
    case policeMap
    case high
    case low
    case powered
    case noPower
    case powerLine
    case residents

    public var variables: Int { self == .residents ? 1 : 0 }
}

/// The status bar.
public enum StatusText: String, TextKey {
    public static let table = 14

    case population
    case frameRate
    case simulationPaused
    case yearly
    case mayorRating

    public var variables: Int {
        switch self {
        case .simulationPaused: 0
        case .population, .frameRate, .yearly, .mayorRating: 1
        }
    }
}

/// Names and figures several windows show.
public enum SharedText: String, TextKey {
    public static let table = 15

    case month
    case foundedThisYear
    case oneYearOld
    case yearsOld
    case fire
    case flood
    case earthquake
    case meltdown
    case planeCrash
    case shipwreck
    case tornado
    case monster
    case north
    case east
    case south
    case west
    case population
    case breakdown
    case fundsAndTax
    case residentialDemand
    case commercialDemand
    case industrialDemand
    case cityNameLength
    case noMapFile
    case mapNotDrawn

    public var variables: Int {
        switch self {
        case .yearsOld, .population, .residentialDemand, .commercialDemand, .industrialDemand, .cityNameLength: 1
        case .month, .fundsAndTax: 2
        case .breakdown: 3
        default: 0
        }
    }
}

/// The tools, and what the pointer says about a stroke.
public enum ToolText: String, TextKey {
    public static let table = 16

    case tile
    case nameAndPrice
    case roadsGroup
    case zonesGroup
    case powerGroup
    case safetyGroup
    case civicGroup
    case otherBuildings
    case namePriceAndCost
    case namePriceAndIncome
    case serviceReaches
    case serviceWouldReach
    case serviceStillReaches
    case morePollution
    case lessPollution
    case moreCrime
    case lessCrime
    case higherLandValue
    case lowerLandValue
    case percent
    case leisureGroup
    case portsGroup
    case query
    case road
    case residential
    case commercial
    case industrial
    case bulldozer
    case coalPowerPlant
    case nuclearPowerPlant
    case powerLine
    case fireStation
    case policeStation
    case park
    case rail
    case stadium
    case seaport
    case airport
    case queryShort
    case roadShort
    case residentialShort
    case commercialShort
    case industrialShort
    case bulldozerShort
    case coalPowerPlantShort
    case nuclearPowerPlantShort
    case powerLineShort
    case fireStationShort
    case policeStationShort
    case parkShort
    case railShort
    case stadiumShort
    case seaportShort
    case airportShort
    case price
    case free
    case previewFree
    case forFree
    case forPrice
    case oneTile
    case tiles
    case oneZone
    case zones
    case cleared
    case builtRoad
    case laidRail
    case laidPark
    case strungPowerLine
    case builtCoalPlant
    case builtNuclearPlant
    case builtFireStation
    case builtPoliceStation
    case builtStadium
    case builtSeaport
    case builtAirport
    case zoned
    case alreadyDone
    case nothingToClear
    case partOfAZone
    case onFire
    case flooded
    case radioactive
    case notEnoughMoney
    case cannotBuildHere
    case offTheMap
    case refused
    case zoneTypeMissing
    case undone
    case undoneForMoney
    case redone
    case nothingToUndo
    case nothingToRedo
    case tooManyZoneTypes
    case buildingMissing
    case notForSale
    case builtBuilding
    /// Several small buildings, laid by one drag.
    case builtBuildings

    public var variables: Int {
        switch self {
        case .price, .forPrice, .tiles, .zones, .builtCoalPlant, .builtNuclearPlant,
            .builtFireStation, .builtPoliceStation, .builtStadium, .builtSeaport, .builtAirport, .notEnoughMoney, .builtBuilding, .undone, .percent,
            .morePollution, .lessPollution, .moreCrime, .lessCrime, .higherLandValue, .lowerLandValue: 1
        case .namePriceAndCost, .namePriceAndIncome, .serviceWouldReach: 3
        case .tile, .nameAndPrice, .serviceReaches, .serviceStillReaches, .cleared, .builtRoad, .laidRail, .laidPark, .strungPowerLine, .zoned, .undoneForMoney, .redone, .builtBuildings: 2
        default: 0
        }
    }
}

/// What the scenario editor says on the bar, on the ticker, and in its questions.
public enum EditorText: String, TextKey {
    public static let table = 17

    case didReset
    case didStartOver
    case opened
    case testingBar
    case editingBar
    case noOtherCity
    case testBegan
    case resetTitle
    case resetWarning
    case reset
    case startOverTitle
    case startOverWarning
    case startOver
    case notWhileTesting
    case replaceTitle
    case replace

    public var variables: Int {
        switch self {
        case .didReset, .didStartOver, .opened, .testingBar, .editingBar, .testBegan, .startOverTitle, .replace: 1
        default: 0
        }
    }
}

/// The Query window.
public enum QueryText: String, TextKey {
    public static let table = 25

    case title
    case burning
    case flooded
    case radioactive
    case damaged
    case power
    case landValue
    case crime
    case pollution
    case architect
    case yes
    case no
    case none
    case low
    case medium
    case high
    case growth
    case population
    case road
    case supplies
    case cityPower
    case upkeep
    case funding
    case cover
    case serves
    case traffic
    case level
    case undeveloped
    case house
    case houses
    case powerTiles
    case powerUsed
    case yearly
    case percent
    case homes
    case shops
    case industry
    case light
    case heavy
    case budget
    case earns
    /// Beside a public service's name: how many residents it reaches.
    case reaches
    /// What backing out of a building's deal costs, the way to, and the question first.
    case backingOut
    case backOut
    case backOutTitle
    case backOutCost
    case keep
    /// A set: who may have drawn a building up.
    case architectName

    public var variables: Int {
        switch self {
        case .houses, .powerTiles, .yearly, .percent, .reaches, .backOutTitle, .backOutCost: 1
        case .level, .powerUsed: 2
        default: 0
        }
    }
}

/// What the pointer says of the tile under it.
public enum TileText: String, TextKey {
    public static let table = 18

    case grass
    case water
    case trees
    case rubble
    case road
    case bridge
    case rail
    case railTunnel
    case powerLine
    case powerLineUnderWater
    case roadAndPowerLine
    case railAndRoad
    case railAndPowerLine
    case woods
    case fountain
    case hospital
    case church
    case zoneLevel
    case zoneWithHouse
    case zoneWithHouses
    case zoneEmpty
    case noPower
    case burning
    case flooded
    case radioactive
    case damaged
    case aResidentialZone
    case aCommercialZone
    case anIndustrialZone
    case aCoalPowerPlant
    case aNuclearPowerPlant
    case aFireStation
    case aPoliceStation
    case aHospital
    case aChurch
    case aStadium
    case aSeaport
    case anAirport
    case damagedBuilding
    /// One of a mod's that isn't installed.
    case smallBuilding
    case aSmallBuilding

    public var variables: Int {
        switch self {
        case .zoneWithHouse, .zoneEmpty, .noPower, .damaged, .damagedBuilding: 1
        case .zoneWithHouses: 2
        case .zoneLevel: 4
        default: 0
        }
    }
}

/// The ticker's news of ordinances, of deals with the neighbours, and of money between them.
public enum NewsText: String, TextKey {
    public static let table = 20

    case petition
    case taxCut
    case dealOffered
    case dealAgreed
    case dealBackedOut
    case dealLost
    case enacted
    case repealed
    case ordinanceMoved
    case offerToSell
    case offerToBuy
    case dealDeclined
    case dealEnded
    case dealBroken
    case moneySent
    case offerWithdrawn
    case powerShort
    case powerWhole
    case powerUnpaid
    case loanTaken
    case loanPaidOff
    case loanPaidUp
    case loanMissed
    case stillOverspent
    case stillCut
    case lendersFirst
    case loansCaughtUp

    public var variables: Int {
        switch self {
        case .lendersFirst, .loansCaughtUp, .stillCut: 1
        case .petition, .ordinanceMoved, .taxCut, .dealOffered, .moneySent, .powerWhole, .loanTaken, .loanMissed: 3
        case .dealAgreed, .dealBackedOut, .dealLost, .enacted, .repealed, .dealDeclined, .dealEnded, .dealBroken, .offerWithdrawn, .powerUnpaid, .loanPaidOff, .loanPaidUp, .stillOverspent: 2
        case .offerToSell, .offerToBuy, .powerShort: 4
        }
    }
}

/// The ticker's headlines that aren't for an occasion, and the lines under the logo while the game loads.
public enum HeadlineText: String, TextKey {
    public static let table = 21

    case flavour
    case populationMilestone
    case newYear
    case ratingUp25
    case ratingUp50
    case ratingUp75
    case ratingDown25
    case ratingDown50
    case ratingDown75
    case tip
    case loading
    case tow
}

/// The ticker's running stories. Each is every line of its name, in the table's order.
public enum StoryText: String, TextKey {
    public static let table = 23

    case ishard
    case toiletPaper
    case tigerpaw
    case accordions
}

/// The Furry News Network's headlines, for a region or a city and its neighbours. Each is a set the game picks from.
public enum RegionNewsText: String, TextKey {
    public static let table = 24

    case founded
    case renamed
    case milestone
    case largest
    case passed
    case flavour
    case rivals
    case mayorAway
}

/// Joining a region over a network, and playing in one.
public enum RegionText: String, TextKey {
    public static let table = 22

    case ownRegion
    case newRegionTitle
    case region
    case newRegion
    case needsPick
    case needsInvite
    case foundTitle
    case progressTitle
    case connecting
    case securing
    case waitingForTrust
    case founding
    case fetching
    case receiving
    case catchingUp
    case arrived
    case broken
    case stoppedTitle
    case unreachable
    case lost
    case version
    case hybrid
    case notInvited
    case badName
    case busy
    case denied
    case removed
    case replaced
    case garbled
    case closing
    case otherReason
    case drifted
    case hostSetsSpeed
    case hostKeepsCity
    case hostOpensCities
    case noUndo
    case tooFast
    case notDone
    case mayor
    case took
    case back
    case menuTitle
    case notFounded
    case keepTrying
    case nameLength
    case sealedHybrid
    case sealedClassical
    case yourKey
    case chatTitle
    case said
    case hostSaid
    case unsayable
    case saidTooFast
    case notSaid
    case elected
    case hostTitle
    case needsRegion
    case regionExists
    case badPort
    case opening
    case saving
    case notHostedTitle
    case deskTitle
    case inviteCopied
    case rowWaiting
    case rowHere
    case rowAway
    case rowYou
    case noCity
    case key
    case arrivedNews
    case leftNews
    case foundedNews
    case closeTitle
    case closeCost
    case closeCostMany
    case removeTitle
    case removeCost
    case removeCostNoCity
    case remove
    case closeRegion
    case electTitle
    case rowVacant
    case rowMayorAway
    case electCost
    case pickQuarter
    case noQuarters
    case landTitle
    case newLandTitle
    case newLandAbout
    case chooseLand
    case people
    case emptyQuarter
    case noMayor
    case mayorAway
    case pickCity
    case visiting
    case visitingNews
    case tripTitle
    case togetherTitle
    case togetherAbout
    case modsTitle
    case modBy
    case noMods
    case changeModsAbout
    case modsWhenOpened
    case changingMods
    case modsChanged
    case loseModsTitle
    case loseMods
    case useMyMods
    case spectatorNews
    case agentNews
    case spectatorSaid
    case agentSaid
    case wrongRole
    case noAgents
    case spectatorWaiting
    case agentWaiting
    case isSpectator
    case isAgent
    case watchCity
    case agentsAbout
    case agentInviteCopied
    case leave
    case host
    case join
    case mayorsAndInvites
    case hostCheated
    case scriptCheated

    public var variables: Int {
        switch self {
        case .ownRegion, .newRegion, .connecting, .waitingForTrust, .founding, .arrived, .otherReason, .notDone, .mayor, .nameLength,
            .yourKey, .hostSaid, .unsayable, .regionExists, .opening, .rowWaiting, .key, .arrivedNews, .leftNews, .closeCost, .closeCostMany, .removeTitle, .removeCost, .electTitle, .rowVacant, .electCost,
            .landTitle, .newLandTitle, .people, .mayorAway, .visiting, .visitingNews, .togetherTitle, .modsTitle, .loseMods, .spectatorNews, .agentNews, .spectatorWaiting, .agentWaiting: 1
        case .region, .unreachable, .version, .took, .back,
            .said, .elected, .deskTitle, .rowHere, .rowAway, .rowYou, .foundedNews, .rowMayorAway, .togetherAbout, .modBy, .spectatorSaid, .agentSaid, .hostCheated: 2
        case .scriptCheated: 3
        default: 0
        }
    }
}

/// The Meet window, and an advisor's and a petition's. An advisor's own lines go by their id.
public enum AdvisorText: String, TextKey {
    public static let table = 26

    case title
    /// Before a loan: what it is, how it looks from the city's figures, what to expect of the
    /// lender, and whether the city is backed up first.
    case borrowing
    case hasTheMoney
    case waits
    case raisesTaxes
    case cutsOrdinances
    case needsIt
    case loanWarning
    case backsUp
    case noBackup
    /// What an advisor with no lines of their own is, and what's said of them.
    case role
    case introduction
    case financeRole
    case financeIntroduction
    case planningRole
    case planningIntroduction
    case transportRole
    case transportIntroduction
    /// Above the open petitions, and the answers to one.
    case petitions
    case enact
    case turnDown
    case ask
    /// What a yes earns or costs, and what a loan's payments are and for how long.
    case aYear
    case payments
    /// A petition for lower taxes: its name, the way to agree, and what it changes.
    case taxCut
    case agree
    case taxRates
    /// What either answer to a petition takes off the mayor's rating.
    case ratingIfRefused
    case ratingIfAccepted
    /// The way to take a deal, which goes on to a place for its building, and what it comes with.
    case choosePlace
    case landValueNearby
    case crimeNearby
    case pollutionNearby
    /// Who asks when no petitioner has the issue.
    case residents
    /// What a petitioner with no words of their own says. The game's have theirs, by their id.
    case plea
    case otisPlea
    case margoPlea
    case priyaPlea
    case fernPlea
    case clementPlea
    case rosaPlea
    case hankPlea
    case dorisPlea
    case draxonPlea
    /// What a petitioner says to a yes and to a no.
    case thanks
    case grumble
    case otisThanks
    case otisGrumble
    case margoThanks
    case margoGrumble
    case priyaThanks
    case priyaGrumble
    case fernThanks
    case fernGrumble
    case clementThanks
    case clementGrumble
    case rosaThanks
    case rosaGrumble
    case hankThanks
    case hankGrumble
    case dorisThanks
    case dorisGrumble
    case draxonThanks
    case draxonGrumble
    // Who each speaks for.
    case otisGroup
    case margoGroup
    case priyaGroup
    case fernGroup
    case clementGroup
    case rosaGroup
    case hankGroup
    case dorisGroup
    case draxonGroup
    // What's said of each topic, by its id.
    case loanHeadline
    case loanAdvice
    case budgetHeadline
    case budgetAdvice
    case taxesHeadline
    case taxesAdvice
    case fireFundingHeadline
    case fireFundingAdvice
    case policeFundingHeadline
    case policeFundingAdvice
    case crimeHeadline
    case crimeAdvice
    case powerHeadline
    case powerAdvice
    case pollutionHeadline
    case pollutionAdvice
    case housingHeadline
    case housingAdvice
    case shopsHeadline
    case shopsAdvice
    case jobsHeadline
    case jobsAdvice
    case trafficHeadline
    case trafficAdvice
    case roadsHeadline
    case roadsAdvice
    case safeStreetsHeadline
    case safeStreetsAdvice
    case cleanAirHeadline
    case cleanAirAdvice
    case clearRoadsHeadline
    case clearRoadsAdvice
    case unpopularHeadline
    case unpopularAdvice
    case popularHeadline
    case popularAdvice
    // What residents mind the most and what to do about it, and what they like the most, by the
    // topic of the mayor's rating, or `settled` when there's nothing in particular.
    case crimeGrievance
    case crimeRemedy
    case pollutionGrievance
    case pollutionRemedy
    case trafficGrievance
    case trafficRemedy
    case taxesGrievance
    case taxesRemedy
    case jobsGrievance
    case jobsRemedy
    case powerGrievance
    case powerRemedy
    case servicesGrievance
    case servicesRemedy
    case publicServiceGrievance
    case publicServiceRemedy
    case leavingGrievance
    case leavingRemedy
    case petitionsGrievance
    case petitionsRemedy
    case dealsGrievance
    case dealsRemedy
    case loansGrievance
    case loansRemedy
    case settledGrievance
    case settledRemedy
    case crimePraise
    case pollutionPraise
    case trafficPraise
    case taxesPraise
    case jobsPraise
    case powerPraise
    case servicesPraise
    case settledPraise
    // What's thought of each of the game's ordinances, by both ids.
    case financeOnSalesTax
    case financeOnIncomeTax
    case financeOnLegalizedGambling
    case financeOnParkingFines
    case financeOnNeighbourhoodWatch
    case financeOnSmokeDetectors
    case financeOnPollutionControls
    case financeOnEnergyConservation
    case financeOnTourismPromotion
    case financeOnIndustrialPromotion
    case planningOnSalesTax
    case planningOnIncomeTax
    case planningOnLegalizedGambling
    case planningOnParkingFines
    case planningOnNeighbourhoodWatch
    case planningOnSmokeDetectors
    case planningOnPollutionControls
    case planningOnEnergyConservation
    case planningOnTourismPromotion
    case planningOnIndustrialPromotion
    case transportOnSalesTax
    case transportOnIncomeTax
    case transportOnLegalizedGambling
    case transportOnParkingFines
    case transportOnNeighbourhoodWatch
    case transportOnSmokeDetectors
    case transportOnPollutionControls
    case transportOnEnergyConservation
    case transportOnTourismPromotion
    case transportOnIndustrialPromotion
    // And of any other, by what it does.
    case financeOnEarner
    case financeOnCost
    case financeOnFree
    case planningOnHelp
    case planningOnHarm
    case planningOnMixed
    case planningOnNoEffect
    case transportOnLessTraffic
    case transportOnMoreTraffic
    case transportOnSameTraffic
    case financeOnTaxCut
    case financeOnHighTaxCut
    case planningOnTaxCut
    case transportOnTaxCut
    // And of the game's one deal.
    case financeOnTpawWarehouse
    case planningOnTpawWarehouse
    case transportOnTpawWarehouse
    /// What an advisor with no words on it says.
    case opinion
    /// The way from one advisor's opinion to the next one's.
    case nextAdvisor

    public var variables: Int {
        switch self {
        case .payments: 2
        case .ratingIfRefused, .ratingIfAccepted: 1
        default: 0
        }
    }
}

/// Photos of the city.
public enum PhotoText: String, TextKey {
    public static let table = 27

    case take
    case saved
    case notTaken
    case album
    case albums
    case none
    case others
    case place
    case previous
    case next
    case funds
    case cannotOpen
    case close
    case photos
    case captionNotSaved
    case notDeleted

    public var variables: Int {
        switch self {
        case .place: 2
        case .saved, .notTaken, .funds, .cannotOpen, .captionNotSaved, .notDeleted: 1
        default: 0
        }
    }
}

/// Shaping the land before a city is on it.
public enum LandText: String, TextKey {
    public static let table = 28

    case title
    case againTitle
    case againQuestion
    case leaveTitle
    case leaveQuestion
}

/// About CityLimits.
public enum AboutText: String, TextKey {
    public static let table = 30

    case title
    case version
    case commits
    case oneCommit
    case nobody
    case cityLimits
    case micropolis
    case raylib
    case raylibSwift
    case hudini
    case gitVersion
    case swiftCST
    case nightwing
    case apple
    case figtree
    case appleName
    case licenceMissing

    public var variables: Int {
        switch self {
        case .commits: 2
        case .version, .oneCommit: 1
        default: 0
        }
    }
}

/// The developer console.
public enum ConsoleText: String, TextKey {
    public static let table = 31

    case title
    case welcome
    case echo
    /// A set, a line for each.
    case help
    case done
    case built
    case refused
    case notTaken
    case needsCheats
    case cheatsOn
    case cheatsOff
    case frameRateOn
    case frameRateOff
    case notHere
    case regionsAlone
    case running
    case ran
    case stopped
    case notRunning
    case statusTime
    case statusMoney
    case statusRating
    case statusTopic
    case statusService

    public var variables: Int {
        switch self {
        case .statusTime, .statusMoney, .statusService: 3
        case .statusRating, .statusTopic: 2
        case .echo, .built, .refused, .running, .ran, .stopped: 1
        default: 0
        }
    }
}
