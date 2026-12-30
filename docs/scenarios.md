# Scenarios

A scenario is a city set up from a file: a seed and a script of tool strokes, or a saved city, disasters that strike on set dates, what should be true along the way, and goals to meet by an end date. It serves two audiences with one format:

- **Players** get a challenge: a starting city, maybe a disaster along the way, and goals to reach by a date. A scenario with goals is a challenge.
- **Developers and agents** get a reproducible run. Because the simulation is deterministic, the same file gives the same city, tick for tick, on any machine. A bug that a scenario shows can be handed to someone else as a file, checked from the command line with no window, and kept as a test. Checks are for them: a scenario with only checks is a test.

It comes in two files:

| File | What it is | Made by |
|---|---|---|
| `.scn` | [A challenge](#the-challenge-file), with the city it starts from inside | the scenario editor |
| `.xml` | [A test script](#the-xml-version-1), which grows its map from a seed or starts from a saved city | hand |

Both hold the same XML. JSON scenarios from 0.5 [are read only by 0.6](#older-scenarios).

A scenario run is read-only. It never writes `settings.json`, a save, or any other file; it reads only the saved city a scenario starts from. It reports through the log and, on request, a JSON report on stdout. It doesn't need a debugging protocol or a live connection to the game.

## Playing a scenario

The main menu's Scenarios opens a list of the challenges a player can pick (`ScenarioWindow`, `ScenarioCatalog.challenges()`): the scenarios with goals in the game's own folder, then those in the player's own, `Documents/CityLimits/Scenarios`, which the game makes. A scenario with only checks is a test, for agents, and isn't listed; a draft from the editor, with neither goals nor checks yet, is listed to edit but can't be played until it has a goal. A file that can't be read is listed with why, and can't be played. Picking one shows its briefing, its description and its goals, beside a map of the city it starts with; Play, or a double-click, starts it.

A played scenario is a city like any other, with its challenge (`Challenge`, kept by `CitySimulation.challenge`): a city made from a seed runs on the base game's definitions and the scenario's own, whatever mods are installed, and takes the scenario's name. Its actions are made on their dates, as a scripted town grows, and its events strike on theirs; its checks are left out of play. Disasters on their own follow the player's settings, as in any city; `disasters` decides them only in a run. The city panel shows the challenge, its end date, and each goal with what the city measures now. At the end date the goals are judged, and a notice says whether the challenge was won or lost, and which goals weren't met; the city plays on after, won or lost. Saving partway keeps the challenge, with what is still to come.

## The built-in challenges

| Challenge | Starts | Ends | The trouble | Goals |
|---|---|---|---|---|
| `first-town` | 1900, open land by a river | 1910 | A fire along the way | 2,000 people, out of debt |
| `smokestack` | 1965, about 18,000 people | 1975 | Industry and a coal plant in the middle of town | Average pollution 65 or less, 15,000 people |
| `hard-times` | 1972, about 21,000 people | 1982 | No police, and crime everywhere | Average crime 90 or less, 15,000 people |
| `aftershock` | 1922, about 21,000 people | 1928 | Earthquakes in 1922 and 1924 | 10,000 people, out of debt |

Each is a `.scn`. The last three were made with the editor's own machinery: a town laid out and grown on a seeded map, then saved through `ScenarioEdit`. `citylimits-converter aftershock.scn aftershock.ctyf` shows what one holds as JSON, to compare two versions of it. Each is lost when left alone. Win or lose, the city plays on, so their numbers are a starting point, open to tuning in the editor.

## Editing a scenario

A city builder is a map editor turned into a game, so a scenario is edited in the game itself, in the same view it is played in. The Scenarios list's Edit opens the scenario's city (`ScenarioEdit`), paused, with the bar saying it is being edited. The editor is a session of its own (`EditorSession`), beside play's, over the same screen:

- Building is free, paused or playing; the city's money is left as the scenario has it.
- The scenario's goals, actions, and events are kept aside as a draft that nothing acts on; the city panel opens on its Goals tab to show it, with an Edit Scenario button under them.
- Edit Scenario opens the scenario's details, with a tab for its name, start year, end, starting money, and description, one for up to five goals, and one for up to five disasters, each of which may repeat. Nothing changes until Apply, which checks the details as a file would be read (`ScenarioEdit.change(_:city:)`, through `ScenarioWriter`), and says what is wrong without closing, on the tab it's on; Cancel drops every edit. Moving the start year of a scenario made from a seed moves its city's founding there (`CitySimulation.moveFounding(to:)`), everything built on it kept, since the map grows from the seed alone and never from the year; the scenario's own strokes and checks move with it. A scenario that starts from a saved city takes its start and its money from the city, so the window only shows them.
- Playing tests the scenario. The city as it stands is kept as a checkpoint, and the scenario runs on it as it would for a player: its actions and events come on their dates, and its goals are judged at its end date.
- The Escape menu's Reset the Test puts the city back as it was at the checkpoint, undoing the test and everything built during it. Start Over opens the scenario's city afresh, dropping every change.

A test from the same checkpoint runs the same every time, as the simulation is deterministic. A scenario's details can't be changed, nor the scenario saved, while it is tested, and no other city can be opened while one is edited.

Ctrl+S, or the Escape menu's Save, saves the scenario to the player's `Documents/CityLimits/Scenarios` as `<name>.scn`, its city and the challenge in [one file](#the-challenge-file) (`ScenarioEdit.save(_:)`): from then on it starts from that city, whatever it was made from, its strokes, goals, and disasters kept. A game's own scenario is saved there as a copy, and the original is left as it was; an XML or a JSON scenario edited there is saved as a `.scn`, its own files left where they were, and the list then shows the `.scn` if they share a name; saving over another scenario of the same name asks first, and leaving asks only when something changed since the last save. A city that is burning or flooded, or isn't 120 by 100, can't be saved, as [in play](./saving.md#saving-and-loading-in-the-game), and what was saved before stays. A saved city's start year and money can still move while the city is at its founding, as a seed's can.

The Help window's Scenario Editor topic, from the question mark on the bar or F1, sums this up in the game.

The Scenarios list's New asks for a name, then opens the land to shape, as New Game does (`LandSession`): which sides are sea, what's in the middle, how much water and how many trees, a seed, and brushes to paint with. Accept opens it to edit on that land, from 1900 with $20,000, running ten years, with no goals or disasters yet.

## Running a scenario

```sh
citylimits scenario list                                # the built-in scenarios, by id; challenges say so
citylimits scenario demo-town --headless                # run a built-in scenario by id
citylimits scenario --file my-bug.xml --headless       # run a scenario from a file, .xml or .scn
citylimits scenario demo-town --headless --ticks 768    # run this many ticks instead of to the end date
citylimits scenario demo-town --headless --json         # the report as JSON on stdout
citylimits scenario demo-town --headless --verbose      # every tile each action changed, too
```

Scenarios run only with the global `--headless` flag, and a run without it is refused, so a script written today keeps its meaning once a scenario can open in a window. `scenario list` opens no window, so it doesn't need the flag.

Built-in scenarios are the files in `src/citylimits-content/Sources/CityLimitsContent/Resources/Scenarios/`, plus `demo-town`, which is defined in code, where it can't go missing, as the town this document's examples describe. A file scenario's id is its file name without `.scn` or `.xml`; with both, the `.scn` is read. A scenario that can't be read says why and runs nothing, with exit code 1; nothing ever runs in its place. An id may contain only lowercase letters, digits, and hyphens, so an id can never name a path outside that folder.

### Exit codes

| Code | Meaning |
|---|---|
| 0 | The scenario ran and every check passed |
| 1 | The scenario could not run: the file is missing, too large, or invalid, or its saved city can't be opened. This includes a run that fell back to `demo-town` |
| 2 | The command line was wrong (`ExitCode.usage`) |
| 3 | The scenario ran, and at least one check failed |

Code 3 is `ExitCode.checksFailed`, added for scenarios. A caller can then tell a broken scenario (1) from a city that didn't do what was expected (3) without reading the output. Goals don't change the exit code: a challenge that was lost is still a run that worked, and the report's `won` says how it went.

### Output

Without `--json`, the run writes to the log as `citylimits --headless` does: the setup, each action, disaster, and check with its date and tick, each goal at the end, and a summary line.

`--verbose` adds every tile each action changed, beside the totals: in the log, a line for each tile under its action, with how many tiles were skipped for each reason, and in the JSON report, each action's `changes`.

With `--json`, stdout carries the report and nothing else, so it can be piped into a parser. For that run, the log moves to stderr.

## Time

A file names its times as the game's dates: a month, written `YYYY-MM`, and the week of it, 1 to 4, the first when none is given. The calendar moves on a week, a 48th of a year, every 16 ticks, so a month is 64 ticks and a year 768, and January 1900 is where it starts unless a scenario starts later. A date is the first step of its week: `at="1902-03" week="2"` is 16 ticks into March 1902. A zone gets its chance to grow when the scan reaches its band, once a week.

Underneath, the runner counts ticks from the scenario's start, and the report gives each time as both a date and a tick. A tick is one step of the simulation, one phase of Micropolis' cycle, the same unit as `citylimits --headless --ticks`; `CityCalendar` holds these numbers.

## The challenge file

A challenge is one file, `.scn`: the city it starts from, saved as any city is, with the XML below beside it. [City and challenge files](./city-file.md) specifies it. The city brings its own seed, map, money, and date, so the XML has no `seed`, `<map>`, `funds`, `start`, or `city`. Only art its `<definitions>` name stays outside, beside the file.

SimCity 2000's scenarios are `.scn` files too. One is refused, as not being CityLimits'.

`citylimits challenge` makes a scenario in XML into a challenge, with the city it starts from, whether saved or grown from its seed. [`citylimits-converter`](./saving.md#a-city-as-json) makes a challenge into other kinds of file. Neither writes over a file unless given `--replace`. A challenge from 0.6 or 0.7 has to be [moved](./saving.md#cities-from-06-and-07) before the game opens it.

```sh
citylimits challenge my-town.xml my-town.scn      # a challenge of it
citylimits-converter my-town.scn my-town.ctyf     # a challenge as JSON, to look into or compare
citylimits-converter my-town.ctyf my-town.scn     # and back
citylimits-converter my-town.scn my-town.cty      # its city, for Micropolis
```

## The XML, version 1

This is a whole test script, the demo town:

```xml
<?xml version="1.0" encoding="UTF-8"?>
<scenario version="1" name="Demo town" seed="2000" funds="20000" ends="1902-01"
          xmlns:xsi="http://www.w3.org/2001/XMLSchema-instance"
          xsi:noNamespaceSchemaLocation="https://raw.githubusercontent.com/tonytins/citylimits/main/docs/schemas/scenario.v1.xsd">
  <description>
    A road with a residential, a commercial, and an industrial zone, powered by a coal plant up
    a line to the north; the industry is knocked down after a year.
  </description>
  <actions>
    <stroke at="1900-01" tool="Road" expect="Built"><from x="34" y="53"/><to x="42" y="53"/></stroke>
    <stroke at="1900-01" tool="ZoneResidential" expect="Built"><from x="35" y="51"/></stroke>
    <stroke at="1900-01" tool="ZoneCommercial" expect="Built"><from x="38" y="51"/></stroke>
    <stroke at="1900-01" tool="ZoneIndustrial" expect="Built"><from x="41" y="51"/></stroke>
    <stroke at="1900-01" tool="CoalPowerPlant" expect="Built"><from x="35" y="40"/></stroke>
    <stroke at="1900-01" tool="PowerLine" expect="Built"><from x="35" y="43"/><to x="35" y="49"/></stroke>
    <stroke at="1901-01" tool="Bulldoze" expect="Built"><from x="41" y="51"/></stroke>
  </actions>
  <checks>
    <count at="1900-01" of="Road" equals="9"/>
    <tile at="1902-01" use="Residential" development="0"><where x="35" y="51"/></tile>
    <tile at="1902-01" use="Commercial" development="0"><where x="38" y="51"/></tile>
    <count at="1902-01" of="Developed" equals="1"/>
    <tile at="1902-01" served="true" powered="true"><where x="38" y="50"/></tile>
    <tile at="1902-01" kind="Rubble" use="None"><where x="42" y="52"/></tile>
    <funds at="1902-01" equals="16511"/>
    <count at="1902-01" of="Industrial" equals="0"/>
  </checks>
</scenario>
```

A challenge has goals, and may start later and have a disaster:

```xml
<scenario version="1" name="Quake country" seed="77" start="1906" ends="1916-01">
  <description>A town on a fault line. Grow it to 2,000 people by 1916, earthquake or not.</description>
  <events>
    <disaster at="1908-04" kind="Earthquake"/>
  </events>
  <goals>
    <goal measure="Population" atLeast="2000"/>
    <goal measure="Funds" atLeast="0">Stay out of debt</goal>
  </goals>
</scenario>
```

Single values are attributes; a description and a goal's words are text inside their elements, where a wrapped line joins the one before and a blank line starts a paragraph. Comments go anywhere.

### On `<scenario>`

| Attribute | Required | Meaning |
|---|---|---|
| `version` | yes | The file format's version, `1`. Another is refused with a message saying which this version reads |
| `requires` | no | Extensions to the format the scenario can't do without, separated by spaces. There are none yet, so a file that names one is refused |
| `name` | yes | A display name, 1 to 80 characters |
| `seed` | yes, without `city` | The seed the map and the simulation are built from: any 32-bit integer |
| `funds` | no | The starting treasury, from 0 to 1 000 000. Default: the definitions' starting funds, $25,000 |
| `start` | no | The year the city's calendar starts in, January of it, from 1900 to 9999. Default: 1900 |
| `city` | no | A saved city to start from instead of a seed: see [Starting from a saved city](#starting-from-a-saved-city) |
| `ends` | yes | The month the scenario ends at, its first step, when the goals are judged; no earlier than the start, and at most 100 000 ticks, about 130 years, after it. It may be the start itself, for a scenario that only looks at its first moment |
| `disasters` | no | `true` lets disasters happen on their own, as they do in the game with the player's settings on: fires, floods, and earthquakes. Default: `false`, so a scenario's result never depends on the machine's settings. A fire or flood already under way goes on either way, and `<events>` strike either way |

| Element in it | Meaning |
|---|---|
| `<description>` | One or two sentences, up to 500 characters |
| `<map width height/>` | The map's size, each side from 16 to 512. Default: the game's map, `TileMap.defaultWidth` by `TileMap.defaultHeight` |
| `<definitions>` | Definitions of the scenario's own; see below |
| `<actions>` | Tool strokes made on the map; see below. Up to 10 000 |
| `<events>` | Disasters that strike on set dates; see below. Up to 10 000 |
| `<checks>` | What must be true along the way; see below. Up to 10 000 |
| `<goals>` | What a player has to meet by the end; see below. Up to 10 000. A scenario with any is a challenge |

Every element is optional, and they may come in any order.

### Starting from a saved city

`city="riverton.ctyx"` starts an XML scenario from a city saved beside the scenario file, or in a folder beside it; a path that leaves the scenario's folder is refused. The city brings its own seed, map, money, and date, so `seed`, `<map>`, `funds`, and `start` are refused beside it, and every date counts from the city's own. The city is opened when the scenario is read, so a city that can't be opened is refused then, with the reason, and again afresh each time the scenario runs. Only a scenario read from a file can start from a city; one given as text alone, as `demo-town` is, can't.

### Its own definitions

A scenario runs on the base game's definitions, whatever mods are installed, with nothing locked: the stadium, the seaport, and the airport are open from the start. `<definitions>` changes them for that scenario alone, with the elements a mod's spec file has, zone types and buildings included ([Tuning mods](./modding/tuning.md)):

```xml
<scenario version="1" name="Hotels by the road" seed="2000" ends="1902-01">
  <definitions>
    <zoneType id="hotel" on="commercial" name="Hotels" price="150"/>
  </definitions>
  <actions>
    <stroke at="1900-01" tool="ZoneCommercial" zoneType="hotel" expect="Built"><from x="38" y="51"/></stroke>
  </actions>
  <checks>
    <tile at="1900-01" zoneType="hotel"><where x="38" y="51"/></tile>
  </checks>
</scenario>
```

It needs no `version` of its own. Art is named by a path from the scenario's folder. Two limits: a city saved partway through a challenge doesn't keep the scenario's definitions, so a zone type only they define plays as its core zone once the city is reopened, and what only they lock is open; and the editor saves a scenario's definitions, but doesn't copy their art to the new folder, so copy it there yourself.

### Actions

Each `<stroke>` in `<actions>` is one tool stroke, made exactly as a player makes it: the tool pressed on `<from>` and dragged to `<to>`.

| In `<stroke>` | Required | Meaning |
|---|---|---|
| `at`, `week` | yes, `week` no | The date the stroke is made at, before the city's step then |
| `tool` | yes | A `BuildAction` name: `Road`, `ZoneResidential`, `ZoneCommercial`, `ZoneIndustrial`, `Bulldoze`, `CoalPowerPlant`, `NuclearPowerPlant`, `PowerLine`, `FireStation`, `PoliceStation`, `Park`, `Rail`, `Stadium`, `Seaport`, `Airport`, `Building`, `SmallBuilding` |
| `building` | for `Building` and `SmallBuilding` | The id of [the building](./modding/tuning.md#buildings) to place: `Building` for one on a `hospital`, and `SmallBuilding` for one on a `smallBuilding`, such as `solar-panel`, which fills what the stroke covers with as many as fit. One the definitions don't have is refused when the stroke is made, and so is one with no price, unless it's [a deal](./modding/tuning.md#deals) the city can take |
| `zoneType` | no | The id of the zone type to lay, for a zone tool. One the definitions don't have on that tool's zone is refused when the stroke is made, as in the game |
| `expect` | no | A `BuildStatus` (`Built`, `Unchanged`, `Refused`), or a status and a `BuildRefusal`, as in `Refused:NotEnoughFunds`, `Refused:PartOfAZone`, `Unchanged:AlreadyDone`, `Refused:OnFire`, for a tile that is burning, or `Refused:Flooded`, for one under water |
| `<from x y/>` | yes | The tile the stroke starts on |
| `<to x y/>` | no | The tile the stroke is dragged to. Default: `<from>`, a stroke that doesn't move |

A stroke covers what `BuildStroke.Bounds` says it covers, as in the game:

- **A road** runs in one straight line from `<from>`, across or down, whichever way `<to>` is further; across wins a tie. Over water it is a bridge, which needs a road beside it to start from.
- **Zones** are laid as a grid of 3 by 3 zones, the first centred on `<from>`, adding a zone for each whole 3 tiles `<to>` lies away. A single zone is a stroke with no `<to>`, centred on `<from>`.
- **A power line** runs like a road. Under water it needs something beside it that carries power to start from, and over a straight road it makes a road-and-line tile.
- **Parks** cover the rectangle from `<from>` to `<to>`, a tile each, on clear ground or rubble.
- **A fire or police station**, or a building of the definitions' own, is one 3 by 3 building, placed as a power plant is, below.
- **A power plant** is one 4 by 4 building, centred on `<to>` (or on `<from>` when there is no `<to>`), one tile in from its top-left corner. As in the game, dragging moves it rather than adding more.
- **The bulldozer** covers the rectangle from `<from>` to `<to>`. It knocks a zone or a plant down only when its centre is inside that rectangle.

Every action goes through `CityBuilder.Apply`, so it is priced, refused, and skipped exactly as the tools are: $10 a road tile, $50 a bridge tile, $20 a rail tile, $100 a tunnel, $5 a power line tile, $25 under water, $10 a park tile, $100 a zone, $500 a fire or police station, $3,000 a coal power plant, $5,000 a nuclear power plant, $1 more for each tile of trees or rubble cleared, $1 for each tile bulldozed or zone or plant knocked down, and nothing refunded. A stroke the city can't pay for, or that runs off the map, changes nothing; within a stroke, a tile or zone that can't be built on is skipped and the rest is built. Actions on the same date run in file order.

The money also changes once a year, as in Micropolis: the city collects its taxes and pays its upkeep at phase 9 of each count that comes round to a whole year, the first time nine ticks into the scenario and then each January, at the default 7% tax and full funding. Power plants, parks, stadiums, seaports, and airports have upkeep too, which [a mod can change](./modding/tuning.md#power-plants). A `<funds equals>` check after a year's turn includes it.

A refusal is not an error, because a scenario may set out to show one. It is recorded in the report, and it fails the run only if `expect` says otherwise. `expect` describes the stroke's result as a whole, the same `BuildResult` the game turns into its message.

### Events

Each `<disaster>` in `<events>` strikes on a date, at a random place, as Micropolis' scenarios strike theirs, whatever `disasters` says. Each is reported as one on its own is, and the report says whether it found anywhere to strike.

| In `<disaster>` | Required | Meaning |
|---|---|---|
| `at`, `week` | yes, `week` no | The date it strikes, after the actions then and before the checks |
| `kind` | yes | `Fire`, a fire on something that can burn, as Micropolis' Disasters menu starts one; `Flood`, the water rising from a shore onto the land beside it, which a map with no shore can't have; `Earthquake`, which shakes the whole city; `Meltdown`, the first nuclear plant on the map melting down, which a city without one can't have; `PlaneCrash`, the plane in the air coming down where it flies, or `Shipwreck`, the ship at sea running aground where it sails, which a city with none under way can't have; or `Tornado`, a tornado touching down, or `Monster`, the monster coming up out of the water, whatever the pollution, and making for the most polluted place; either one already about comes again instead (`CitySimulation.Strike`). A name an older version doesn't know is refused there, as any unknown one is |
| `<repeat weeks times/>` | no | The disaster strikes again: `<repeat weeks="10" times="4"/>` strikes four times in all, the first at `at`, then every 10 weeks, as Micropolis' Hamburg is fire-bombed. Both are whole numbers from 1, and the last strike must come by `ends`. Each strike is reported on its own, with the event's index |

### Goals

A `<goal>` is what a player has to meet by the end. Every goal is judged on the scenario's last step, at `ends`; the challenge is won when all of them are met, and lost otherwise. Goals are for players, and don't fail a run: the report's `won` says how it went.

| In `<goal>` | Required | Meaning |
|---|---|---|
| `measure` | yes | What it measures: `Population`, as the bar shows it; `Funds`, less all that's owed on loans; `Pollution`, the city's average over the blocks that have any, 0 to 255; `Crime`, its average, 0 to 250; `Traffic`, the year's traffic average, 0 to 576; or `MayorRating`, what residents think of the mayor, -100 to 100, which starts at 0 and takes about three years to settle. Versions before 0.9.930 don't know `MayorRating`, and refuse a scenario or a city that has it |
| `atLeast`, `atMost` | one or both | The least and the most the measure may be. Funds may be below zero |
| its text | no | How the goal reads to a player, up to 120 characters. Default: worded from the measure, such as "Have a population of at least 2,000" or "Keep average crime at most 60" |

### Checks

A check is made at its `at` and `week`, after the actions and the events then. Each is an element for what it looks at, with one or more conditions as attributes. A check outside the scenario's dates is refused when the file is loaded.

| Check | Conditions |
|---|---|
| `<tile>`, with `<where x y/>` in it | `kind` (a `TileKind`), `use` (a `TileUse`), `development`, `developmentAtLeast`, `developmentAtMost`, `served` (true or false), `powered` (true or false), `zoneType` (the id of the zone type its zone is), `building` (the id of the building it's part of) |
| `<funds>` | `equals`, `atLeast`, `atMost` |
| `<count of>`: a name below | `equals`, `atLeast`, `atMost` |

A tile check reads the tile as the game's readout does. On any tile of a zone, `development` is the zone's building level, which its centre holds: 0 while it has no building (a residential zone may have houses), then 1 up to its spec's levels, 4 for residential, 5 for commercial, and 4 for industrial (`TileMap.ZoneStateAt`); a file may give it from 0 to 5. `served` is whether a road or rail lies along the zone's edge (`RoadNetwork.IsZoneServed`). `served` on a tile that isn't part of a zone fails, with the reason that the tile has no zone. `powered` is whether the tile's zone or plant had power when the scan last reached its centre (`TileState.Powered`); a zone is first given power on the scan after the first trace, in phase 11, so a check on it belongs in the month's third week or later, 32 ticks in. On a tile that isn't part of a zone or a plant it fails, with the reason that the tile has no zone or plant.

| `of` | What it counts |
|---|---|
| `Road` | Road tiles, bridges included |
| `Bridge` | Road tiles over water |
| `Residential`, `Commercial`, `Industrial` | Zones of that kind, by their centres, not tiles |
| `Developed` | Zones with any population, single houses included, as the `--headless` summary does |
| `CoalPowerPlant`, `NuclearPowerPlant` | Power plants of that kind, by their centres, not tiles |
| `PowerLine` | Tiles with a power line, under water or under a road included |
| `FireStation`, `PoliceStation` | Stations of that kind, by their centres, not tiles |
| `Park` | Park tiles |
| `Hospital`, `Church` | Hospitals and churches, by their centres; a residential zone becomes one when the city needs it. [A building](./modding/tuning.md#buildings) counts as the hospital it stands on |
| `Rail` | Rail tiles, tunnels and crossings included |
| `Stadium`, `Seaport`, `Airport` | Stadiums, seaports, and airports, by their centres, not tiles |

### Validation

The file crosses a boundary, so it is checked before anything runs, and the first problem is reported with its line, as in `line 12, <from> x: needs a number from -512 to 1023, not 5000.`.

- A file over 1 MiB is refused before it is parsed, and so is one with a `DOCTYPE`, in an encoding other than UTF-8, or nested more than 32 deep.
- An element or attribute the game doesn't know is ignored, and named in a warning in the log, so a file written for a later version still runs; one that can't do without an addition says so in `requires`. A misspelt check can therefore pass by not being made: read the log's warnings, or check the file against [the schema](#the-schema), which refuses what it doesn't know.
- Enum names are matched exactly, with the casing the C# build gave them, such as `ZoneResidential` and `PlaneCrash`.
- Every number is range-checked as the tables above say. A stroke's coordinates run from -512 to 1023, so a stroke can be made to run off the map on purpose; the builder refuses it with `OffTheMap`, which is part of what a scenario can test.
- A tile check outside the map is refused at load time, as is a date outside the scenario's, a week outside 1 to 4, and a goal that can never be met.

`XMLTag` and `XMLFields` in `src/citylimits-core/Sources/CityLimitsCore/Formats/XML.swift` do this, over Foundation's `XMLParser`.

## The schema

`docs/schemas/scenario.v1.xsd` describes the file, and takes in `definitions.v1.xsd` for `<definitions>`. Name it as the example above does, and an editor such as VS Code with an XML extension checks the file and suggests its names as you write. From the command line, `xmllint --noout --schema docs/schemas/scenario.v1.xsd my-bug.xml` checks one. It is stricter than the game, so it catches a misspelling the game would ignore. It is written by hand: a change to the loader changes it too.

## The report, version 1

The report is a stable interface: agents, scripts, and later a server may read it. Adding a field is allowed within a version. Renaming, removing, or changing the meaning of a field means bumping `format`. Unlike the files people write, the report's `format` stays a whole number, so scripts already reading it keep working.

```json
{
  "format": 1,
  "scenario": { "name": "Demo town", "source": "demo-town", "seed": 2000, "ticks": 1536, "start": "1900-01", "ends": "1902-01" },
  "passed": true,
  "final": {
    "tick": 1536,
    "cityTime": 96,
    "date": "1902-01",
    "funds": 16511,
    "counts": { "road": 9, "bridge": 0, "residential": 1, "commercial": 1, "industrial": 0, "developed": 1, "coalPowerPlant": 1, "nuclearPowerPlant": 0, "powerLine": 7, "fireStation": 0, "policeStation": 0, "park": 0, "hospital": 0, "church": 0, "rail": 0 }
  },
  "actions": [
    { "index": 0, "tick": 0, "tool": "Road", "status": "Built", "tiles": 9, "skipped": {}, "cost": 90, "met": true, "date": "1900-01" },
    { "index": 1, "tick": 0, "tool": "ZoneResidential", "status": "Built", "tiles": 9, "skipped": {}, "cost": 100, "met": true, "date": "1900-01" },
    { "index": 4, "tick": 0, "tool": "CoalPowerPlant", "status": "Built", "tiles": 16, "skipped": {}, "cost": 3000, "met": true, "date": "1900-01" },
    { "index": 5, "tick": 0, "tool": "PowerLine", "status": "Built", "tiles": 7, "skipped": {}, "cost": 35, "met": true, "date": "1900-01" },
    { "index": 6, "tick": 768, "tool": "Bulldoze", "status": "Built", "tiles": 9, "skipped": {}, "cost": 1, "met": true, "date": "1901-01" }
  ],
  "events": [],
  "checks": [
    { "index": 0, "tick": 0, "passed": true, "date": "1900-01" },
    { "index": 3, "tick": 1536, "passed": true, "date": "1902-01" }
  ],
  "goals": []
}
```

A failed check carries what was expected and what was found, and sets the top-level `passed` to false:

```json
{ "index": 3, "tick": 1536, "passed": false, "expected": "funds equal 19609", "actual": "19599", "date": "1902-01" }
```

A challenge's report also says whether it was won, how each goal stood, and how each event went:

```json
"won": false,
"events": [ { "index": 0, "tick": 1728, "date": "1908-04", "disaster": "Earthquake", "happened": true } ],
"goals": [
  { "index": 0, "text": "Have a population of at least 2,000", "met": false, "found": 1460 },
  { "index": 1, "text": "Stay out of debt", "met": true, "found": 3120 }
]
```

`source` is the built-in id, or the file path as given on the command line. For an action, `status` and, when it wasn't built, `reason` are its `BuildResult`; `tiles` is how many tiles it changed; `skipped` maps each `BuildRefusal` to how many tiles it skipped for that reason, or how many zones for a zone stroke, as `BuildPlan.SkippedBecause` counts them; `met` is present only when the action had an `expect`; and `changes`, present only with `--verbose`, lists each tile the action changed as `{ "x", "y", "ground", "use" }`, its `TileKind` and `TileUse` names, empty when it built nothing. Skipped tiles are counted, not listed. `start` and `ends`, and each action's, event's, and check's `date`, are the same times as their ticks, as the file names dates. `won` is present only for a challenge; `found` is what the goal's measure came to at the end. The example shows the shape of the report. It is not the output of a real run, and growth in particular depends on the seed's rolls.

## Where the code goes

| Part | Place |
|---|---|
| The file model, the loader, and the validation | `src/citylimits-core/Sources/CityLimitsCore/Scenarios/Scenario.swift` |
| A challenge's file | `src/citylimits-core/Sources/CityLimitsCore/Saving/ChallengeFile.swift` |
| The runner and the report | `src/citylimits-core/Sources/CityLimitsCore/Scenarios/ScenarioRunner.swift` |
| The writer and the editor's rules | `src/citylimits-core/Sources/CityLimitsCore/Scenarios/ScenarioEdit.swift` |
| The command | `src/citylimits-core/Sources/CityLimitsCommands/`, on swift-argument-parser, which loads, runs, logs, and writes the report |
| The built-in scenarios | `src/citylimits-content/Sources/CityLimitsContent/Resources/Scenarios/`, the challenges as `.scn` and the test scripts as `.xml`, and `demo-town` in `Scenario.swift` |
| The tests | `src/citylimits-core/Tests/CityLimitsCoreTests/`: the loader, the runner, the editor, and one test that runs every built-in scenario and expects it to pass |

The runner lives in the core library, not in the game, so the tests can run a scenario exactly as the command does, and the command lives in the core's package too. A bug found with a scenario becomes a regression test by adding the file. The built-in files are in `citylimits-content`, and the tests never import the game.

The runner takes no logger. It returns the report and raises an event per action, disaster, and check, and the command turns those into the run's log lines, which are the command's own output, so their format doesn't depend on how swift-log's log is set up.

The default map size is `TileMap.defaultWidth` and `TileMap.defaultHeight` in `src/citylimits-core/Sources/CityLimitsCore/World/`, which the game, the headless run, and the scenario defaults all read, so they can't drift apart.

## What it is not

- **Not a save format.** A `.scn` holds the city a challenge starts from, not one being played, which is saved as a city. See [Saving cities](./saving.md).
- **Not a scripting language.** There are no loops, variables, or conditions. If a scenario needs one, write a test instead.
- **Not live control.** A scenario runs to the end and reports. It doesn't accept commands while it runs.
- **Not a Micropolis scenario.** The roadmap borrows the scenarios' names, and nothing else: their city files belong to their authors, and every CityLimits scenario is original work.

## Older scenarios

Scenarios were JSON up to 0.6.215. From 0.7, CityLimits doesn't read them: the Scenarios window lists one with the reason. 0.6 reads format 3.0, and its editor and `citylimits convert` save one as a `.scn`. Formats 1.x and 2.x need 0.5, which saves them again as 3.0.

[The archive](./archive/scenarios-3.0.md) describes them all. 0.5 reads JSON only, so it can't run an XML scenario or a `.scn`.
