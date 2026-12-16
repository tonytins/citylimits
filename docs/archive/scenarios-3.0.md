# JSON scenarios, formats 1.0 to 3.0

Scenarios were JSON files until 0.6.216. 0.6 is the last version to read format 3.0, and doesn't write it; formats 1.x and 2.x need 0.5, on the `legacy/csharp` branch, which saves them again as 3.0. [Scenarios](../scenarios.md) describes the files that replaced them, `.scn` challenges and XML test scripts.

In 0.6, `citylimits convert my-town.json my-town.scn` makes a challenge of one, and the game's editor opens one and saves it as a `.scn`.

The rest of this page is as 0.5 described the format, so the code it names is the C# build's. Its examples say `"2.0"`, which 0.5 reads; for 0.6 that has to be `"3.0"`, and nothing else in them changes.

## The file, format 3.0

3.0 is 2.2 under the next major version, as every format rounded up with 0.5: its fields are 2.2's, and a game that reads 3.0 reads every 2.x file as it did. 2.1 added the `Stadium`, `Seaport`, and `Airport` tools and counts to 2.0, and 2.2 a disaster that repeats. 0.4 reads up to 2.2, and refuses 3.0 with a message.

```json
{
  "$schema": "https://raw.githubusercontent.com/tonytins/citylimits/main/docs/schemas/scenario.v2.0.schema.json",
  "format": "2.0",
  "name": "Demo town",
  "description": "A road with a residential, a commercial, and an industrial zone, powered by a coal plant up a line to the north; the industry is knocked down after a year.",
  "seed": 2000,
  "funds": 20000,
  "ends": "1902-01",
  "actions": [
    { "at": "1900-01", "tool": "Road", "from": { "x": 34, "y": 53 }, "to": { "x": 42, "y": 53 }, "expect": "Built" },
    { "at": "1900-01", "tool": "ZoneResidential", "from": { "x": 35, "y": 51 }, "expect": "Built" },
    { "at": "1900-01", "tool": "ZoneCommercial", "from": { "x": 38, "y": 51 }, "expect": "Built" },
    { "at": "1900-01", "tool": "ZoneIndustrial", "from": { "x": 41, "y": 51 }, "expect": "Built" },
    { "at": "1900-01", "tool": "CoalPowerPlant", "from": { "x": 35, "y": 40 }, "expect": "Built" },
    { "at": "1900-01", "tool": "PowerLine", "from": { "x": 35, "y": 43 }, "to": { "x": 35, "y": 49 }, "expect": "Built" },
    { "at": "1901-01", "tool": "Bulldoze", "from": { "x": 41, "y": 51 }, "expect": "Built" }
  ],
  "checks": [
    { "at": "1900-01", "count": "Road", "equals": 9 },
    { "at": "1902-01", "tile": { "x": 35, "y": 51 }, "use": "Residential", "development": 0 },
    { "at": "1902-01", "tile": { "x": 38, "y": 51 }, "use": "Commercial", "development": 0 },
    { "at": "1902-01", "count": "Developed", "equals": 1 },
    { "at": "1902-01", "tile": { "x": 38, "y": 50 }, "served": true, "powered": true },
    { "at": "1902-01", "tile": { "x": 42, "y": 52 }, "kind": "Rubble", "use": "None" },
    { "at": "1902-01", "fundsEquals": 16572 },
    { "at": "1902-01", "count": "Industrial", "equals": 0 }
  ]
}

```

A challenge has goals, and may start later and have a disaster:

```json
{
  "$schema": "https://raw.githubusercontent.com/tonytins/citylimits/main/docs/schemas/scenario.v2.0.schema.json",
  "format": "2.0",
  "name": "Quake country",
  "description": "A town on a fault line. Grow it to 2,000 people by 1916, earthquake or not.",
  "seed": 77,
  "start": 1906,
  "ends": "1916-01",
  "events": [ { "at": "1908-04", "disaster": "Earthquake" } ],
  "goals": [
    { "measure": "Population", "atLeast": 2000 },
    { "measure": "Funds", "atLeast": 0, "text": "Stay out of debt" }
  ]
}
```

### Fields

| Field | Required | Meaning |
|---|---|---|
| `$schema` | no | The scenario's schema, `docs/schemas/scenario.v2.0.schema.json`, for editors to check the file against; the game ignores it |
| `format` | yes | The file format version, `"3.0"`, or a 2.x one, `"2.2"`, `"2.1"`, or `"2.0"`. A file of format 1, such as `"1.3"`, is read as [format 1](#format-1). A newer minor version, or another major one, is refused with a message saying which this version reads |
| `name` | yes | A display name, 1 to 80 characters |
| `description` | no | One or two sentences, up to 500 characters |
| `seed` | yes, without `city` | The seed the map and the simulation are built from: any 32-bit integer |
| `map` | no | `width` and `height`, each from 16 to 512. Default: the game's map, `MapSize.DefaultWidth` by `MapSize.DefaultHeight` |
| `funds` | no | The starting treasury, from 0 to 1 000 000. Default: `Treasury.StartingFunds` |
| `start` | no | The year the city's calendar starts in, January of it, from 1900 to 9999. Default: 1900 |
| `city` | no | A saved city to start from instead of a seed: see [Starting from a saved city](#starting-from-a-saved-city) |
| `ends` | yes | The month the scenario ends at, its first step, when the goals are judged; no earlier than the start, and at most 100 000 ticks, about 130 years, after it. It may be the start itself, for a scenario that only looks at its first moment |
| `disasters` | no | `true` lets disasters happen on their own, as they do in the game with the player's settings on: fires, floods, and earthquakes. Default: `false`, so a scenario's result never depends on the machine's settings. A fire or flood already under way goes on either way, and `events` strike either way |
| `actions` | no | Tool strokes made on the map; see below. Up to 10 000 entries |
| `events` | no | Disasters that strike on set dates; see below. Up to 10 000 entries |
| `checks` | no | What must be true along the way; see below. Up to 10 000 entries |
| `goals` | no | What a player has to meet by the end; see below. Up to 10 000 entries. A scenario with any is a challenge |

### Starting from a saved city

`"city": "riverton.ctyf"` starts the scenario from a city saved as a `.ctyf` or a `.ctyx` file beside the scenario file, or in a folder beside it; a path that leaves the scenario's folder is refused. The city brings its own seed, map, money, definitions, and date, so `seed`, `map`, `funds`, and `start` are refused beside it, and every date counts from the city's own. The city is opened when the scenario is read, so a city that can't be opened is refused then, with the reason, and again afresh each time the scenario runs. Only a scenario read from a file can start from a city; one given as text alone, as `demo-town` is, can't.

### Actions

An action is one tool stroke, made exactly as a player makes it: the tool pressed on `from` and dragged to `to`.

| Field | Required | Meaning |
|---|---|---|
| `at`, `week` | yes, `week` no | The date the stroke is made at, before the city's step then |
| `tool` | yes | A `BuildAction` name: `Road`, `ZoneResidential`, `ZoneCommercial`, `ZoneIndustrial`, `Bulldoze`, `CoalPowerPlant`, `NuclearPowerPlant`, `PowerLine`, `FireStation`, `PoliceStation`, `Park`, `Rail`, and from 2.1 `Stadium`, `Seaport`, `Airport` |
| `from` | yes | `{ "x", "y" }`: the tile the stroke starts on |
| `to` | no | `{ "x", "y" }`: the tile the stroke is dragged to. Default: `from`, a stroke that doesn't move |
| `expect` | no | A `BuildStatus` (`Built`, `Unchanged`, `Refused`), or a status and a `BuildRefusal`, as in `Refused:NotEnoughFunds`, `Refused:PartOfAZone`, `Unchanged:AlreadyDone`, `Refused:OnFire`, for a tile that is burning, or `Refused:Flooded`, for one under water |
A stroke covers what `BuildStroke.Bounds` says it covers, as in the game:

- **A road** runs in one straight line from `from`, across or down, whichever way `to` is further; across wins a tie. Over water it is a bridge, which needs a road beside it to start from.
- **Zones** are laid as a grid of 3 by 3 zones, the first centred on `from`, adding a zone for each whole 3 tiles `to` lies away. A single zone is a stroke with no `to`, centred on `from`.
- **A power line** runs like a road. Under water it needs something beside it that carries power to start from, and over a straight road it makes a road-and-line tile.
- **Parks** cover the rectangle from `from` to `to`, a tile each, on clear ground or rubble.
- **A fire or police station** is one 3 by 3 building, placed as a power plant is, below.
- **A power plant** is one 4 by 4 building, centred on `to` (or on `from` when there is no `to`), one tile in from its top-left corner. As in the game, dragging moves it rather than adding more.
- **The bulldozer** covers the rectangle from `from` to `to`. It knocks a zone or a plant down only when its centre is inside that rectangle.

Every action goes through `CityBuilder.Apply`, so it is priced, refused, and skipped exactly as the tools are: $10 a road tile, $50 a bridge tile, $20 a rail tile, $100 a tunnel, $5 a power line tile, $25 under water, $10 a park tile, $100 a zone, $500 a fire or police station, $3,000 a coal power plant, $5,000 a nuclear power plant, $1 more for each tile of trees or rubble cleared, $1 for each tile bulldozed or zone or plant knocked down, and nothing refunded. A stroke the city can't pay for, or that runs off the map, changes nothing; within a stroke, a tile or zone that can't be built on is skipped and the rest is built. Actions on the same date run in file order.

The money also changes once a year, as in Micropolis: the city collects its taxes and pays its upkeep at phase 9 of each count that comes round to a whole year, the first time nine ticks into the scenario and then each January, at the default 7% tax and full funding. A `fundsEquals` check after a year's turn includes it.

A refusal is not an error, because a scenario may set out to show one. It is recorded in the report, and it fails the run only if `expect` says otherwise. `expect` describes the stroke's result as a whole, the same `BuildResult` the game turns into its message.

### Events

An event is a disaster that strikes on a date, at a random place, as Micropolis' scenarios strike theirs, whatever `disasters` says. Each is reported as one on its own is, and the report says whether it found anywhere to strike.

| Field | Required | Meaning |
|---|---|---|
| `at`, `week` | yes, `week` no | The date it strikes, after the actions then and before the checks |
| `disaster` | yes | `Fire`, a fire on something that can burn, as Micropolis' Disasters menu starts one; `Flood`, the water rising from a shore onto the land beside it, which a map with no shore can't have; `Earthquake`, which shakes the whole city; `Meltdown`, from 0.5.110, the first nuclear plant on the map melting down, which a city without one can't have; from 0.5.111, `PlaneCrash`, the plane in the air coming down where it flies, or `Shipwreck`, the ship at sea running aground where it sails, which a city with none under way can't have; or, from 0.5.112, `Tornado`, a tornado touching down, or `Monster`, the monster coming up out of the water, whatever the pollution, and making for the most polluted place; either one already about comes again instead (`CitySimulation.Strike`). A name an older version doesn't know is refused there, as any unknown one is |
| `repeat` | no | From 2.2, the disaster strikes again: `{ "weeks": 10, "times": 4 }` strikes four times in all, the first at `at`, then every 10 weeks, as Micropolis' Hamburg is fire-bombed. Both are whole numbers from 1, not words, and the last strike must come by `ends`. Each strike is reported on its own, with the event's index |

### Goals

A goal is what a player has to meet by the end. Every goal is judged on the scenario's last step, at `ends`; the challenge is won when all of them are met, and lost otherwise. Goals are for players, and don't fail a run: the report's `won` says how it went.

| Field | Required | Meaning |
|---|---|---|
| `measure` | yes | What it measures: `Population`, as the bar shows it; `Funds`; `Pollution`, the city's average over the blocks that have any, 0 to 255; `Crime`, its average, 0 to 250; or `Traffic`, the year's traffic average, 0 to 576 |
| `atLeast`, `atMost` | one or both | The least and the most the measure may be. Funds may be below zero |
| `text` | no | How the goal reads to a player, up to 120 characters. Default: worded from the measure, such as "Have a population of at least 2,000" or "Keep average crime at most 60" |

### Checks

A check is made at its `at` and `week`, after the actions and the events then. Each check names one subject and one or more conditions. A check outside the scenario's dates is refused when the file is loaded.

| Subject | Conditions |
|---|---|
| `tile`: `{ "x", "y" }` | `kind` (a `TileKind`), `use` (a `TileUse`), `development`, `developmentAtLeast`, `developmentAtMost`, `served` (true or false), `powered` (true or false) |
| `funds`, no value | `fundsAtLeast`, `fundsAtMost`, `fundsEquals` |
| `count`: a subject below | `equals`, `atLeast`, `atMost` |

A tile check reads the tile as the game's readout does. On any tile of a zone, `development` is the zone's building level, which its centre holds: 0 while it has no building (a residential zone may have houses), then 1 up to its spec's levels, 4 for residential, 5 for commercial, and 4 for industrial (`TileMap.ZoneStateAt`); a file may give it from 0 to 5. `served` is whether a road or rail lies along the zone's edge (`RoadNetwork.IsZoneServed`). `served` on a tile that isn't part of a zone fails, with the reason that the tile has no zone. `powered` is whether the tile's zone or plant had power when the scan last reached its centre (`TileState.Powered`); a zone is first given power on the scan after the first trace, in phase 11, so a check on it belongs in the month's third week or later, 32 ticks in. On a tile that isn't part of a zone or a plant it fails, with the reason that the tile has no zone or plant.

| Count | What it counts |
|---|---|
| `Road` | Road tiles, bridges included |
| `Bridge` | Road tiles over water |
| `Residential`, `Commercial`, `Industrial` | Zones of that kind, by their centres, not tiles |
| `Developed` | Zones with any population, single houses included, as the `--headless` summary does |
| `CoalPowerPlant`, `NuclearPowerPlant` | Power plants of that kind, by their centres, not tiles |
| `PowerLine` | Tiles with a power line, under water or under a road included |
| `FireStation`, `PoliceStation` | Stations of that kind, by their centres, not tiles |
| `Park` | Park tiles |
| `Hospital`, `Church` | Hospitals and churches, by their centres; a residential zone becomes one when the city needs it |
| `Rail` | Rail tiles, tunnels and crossings included |
| `Stadium`, `Seaport`, `Airport` | Stadiums, seaports, and airports, by their centres, not tiles; from 2.1 |

### Validation

The file crosses a boundary, so it is checked before anything runs, and the first problem is reported with its location, as in `actions[3].from.x: needs a number from -512 to 1023, not 5000.`.

- A file over 1 MiB is refused before it is parsed.
- An unknown field is refused, so a misspelt check can't silently pass.
- Enum names are matched exactly, with the casing the C# build gave them, such as `ZoneResidential` and `PlaneCrash`.
- Every number is range-checked as the tables above say. A stroke's coordinates run from -512 to 1023, so a stroke can be made to run off the map on purpose; the builder refuses it with `OffTheMap`, which is part of what a scenario can test.
- A tile check outside the map is refused at load time, as is a date outside the scenario's, a week outside 1 to 4, and a goal that can never be met.

The core's own JSON reader does this, with no package.

## Format 1

Files of format 1, `"1.0"` to `"1.3"`, are read by 0.5, so scripts and agents' files written before 2.0 keep working there; 0.6 refuses them, as it does 2.x, and 0.5 saves either again as 3.0. They count time in ticks from January 1900, where 2.0 names dates: `"ticks"` in place of `ends`, and `"tick"` in place of `at` and `week` on actions and checks. They have no `start`, `city`, `events`, or `goals`, and a field of one format is refused in the other. 1.1 added the `Rail` tool and count, 1.2 `disasters` and `Refused:OnFire`, and 1.3 `Refused:Flooded`, with floods and earthquakes among the disasters. Their schemas are `docs/schemas/scenario.v1.0.schema.json` to `scenario.v1.3.schema.json`.

## The schema

`docs/schemas/scenario.v3.0.schema.json` describes the file (`scenario.v2.2.schema.json` 2.2, which differs only in its name, `scenario.v2.1.schema.json` 2.1, without `repeat`, and `scenario.v2.0.schema.json` 2.0, which differs from 2.1 only in its name), and the files for 1.0 to 1.3 format 1: its fields and their types, with no others. Name it in `"$schema"`, as the built-in scenarios do, and an editor such as VS Code checks the file and suggests its fields as you write. The schema is generated from the loader's own code and checked by a test, so it stays current; the loader's checks go further, to ranges and the rules between fields, and decide what runs.
