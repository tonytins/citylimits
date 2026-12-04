# CityLimits roadmap

> **Last reviewed:** 2026-12-04 · **Last updated:** 2026-12-04 · **Change:** minor (Kobe, phase 3: a zone type's own drawings and icon) · **Stage:** beta

Forward-looking: where CityLimits stands, what blocks the next milestone,  
and what comes next. Verified status and evidence are in the  
[scorecard](./scorecard.md).

Keep it current: when work lands, update its milestone row and checklist,  
re-estimate what remains, and add a line to the revision history.

Milestones up to Kyoto are named after the cities Micropolis ships with;
from Senri on, after Japanese cities and towns, with no theme to match, as
Tony Bark chose. The names are labels, not a release order: Tony Bark may
re-order or re-cut them as the design settles. Estimates are rough hours
for one developer and are re-measured when a milestone lands.

## Releases

Each minor version is a line, and some lines are kept for the long term,
in the manner of Ubuntu's and .NET's, without dates.

| Line | Milestones | Kind | What it is |
|---|---|---|---|
| 0.3 | the alpha | kept | The alpha, with backports on `release/0.3.100` to `release/0.3.102` |
| 0.4 | Happy Isle, Kyoto | current | The beta: scenarios to play and their editor. It stays playable after 0.5 |
| 0.5 | Senri | long-term | Every format moves to a new major version, the base game becomes data a mod can change, and the game is packaged for each platform. It reads and writes the old formats and the new, the old chosen in the settings; every line after reads the old for good |
| 0.6 | Yokohama | | Online play, after SimCity 2000 Network Edition. Its new state arrives as features in the 0.5 formats, so 0.5 can open its cities single-player. It still writes the old formats, chosen on the command line |
| 0.7 | unnamed | long-term | The next long-term line. It drops the writers of the formats 0.4 reads, and keeps reading them |

0.6 began as the port from C# to Swift, as Tony Bark chose on 2026-11-12,
before online play: it reads and writes the 0.5 formats only, so the old
writers this table gives 0.6 are left to 0.5. Where Yokohama falls now is
Tony Bark's to settle.

A long-term line is kept on its own branch, such as `release/0.5`, while the
next one is built. A fix there is an ordinary patch: GitInfo counts it up,
as 0.5.1xx, with no fourth number, unlike the 0.3 backports.

## Alpha gate

Alpha means CityLimits is a playable little city: a player can start a  
game, lay out a town, and watch it grow and misbehave in ways it can read.  
A row blocks alpha only when the player cannot complete that workflow at  
all. Missing depth or a clumsy path is `partial, not blocking`, which makes  
it a later milestone.

| Core workflow | Works end to end? | Evidence | Hours to pass (est.) |
|---|---|---|---|
| Start a game and look at a map | yes | A resizable "CityLimits" window opens on a 120 by 100 seeded map of rivers, lakes, and woods, drawn from a tile sheet, with a camera that pans, zooms, and clamps, and a readout of the tile under the mouse (CORE-1, MAP-1, MAP-2, MAP-3, MAP-4, CORE-6) | 0 |
| Lay roads, zone land, and see the city grow | yes | The player lays roads and bridges, zones 3 by 3 land, and bulldozes, as in Micropolis and at its prices, and the city grows on its own: zones take trips, follow residential, commercial, and industrial demand, grow houses and then buildings where they cluster, and decline when demand turns (ZONE-1 to ZONE-5, SIM-1 to SIM-7) | 0 |
| Read the city's state: money, power, demand, and problems | yes | The HUD shows the date, the tick, the speed, the funds, and what the held tool costs, and the tile readout names what is on the tile. The status bar shows the population and a panel shows demand; unpowered zones blink a lightning bolt, the readout says when a zone has no power, and brownouts and blackouts show as messages. The budget panel shows the year's taxes and upkeep and opens by itself on a deficit. The overview map shows the whole city, and power, coverage, land value, and population density over it (UI-2, ECON-1, ECON-3, ECON-5) | 0 |
| Keep the city running for a long session without a crash | yes | The frame loop catches and reports, the tick loop runs, and the settings survive a session, a packaged game's too (REL-1, CORE-8). A city saves with Ctrl+S and loads from the start menu or Ctrl+O, running on exactly as it would have, and a damaged save is refused with the reason (UI-5) | 0 |

**Result: alpha, and now beta.** Every row passes: with saving in, each  
core workflow works end to end. The owner marked CityLimits an alpha with  
0.3.100, and Tony Bark marked it a beta with 0.4.100, once Deadwood was  
complete; it stays a beta for a while, whatever its version, as the  
focus turns to polish.

## Current focus

**The port to Swift, 0.6.** The C# code had grown too heavy to carry a
game, a scenario editor, and network play in one loop of switches, so
CityLimits is ported to Swift, with raylib-swift and Hudini, and the C#
build stays on the `legacy/csharp` branch as it was at 0.5. The Swift
build plays like the C# one, reads and writes the 0.5 formats, and runs on
Linux for now. Play and the editor are sessions of their own over one
shared screen. Saving waits out a disaster, and the ticker says so. See
[the port's checklist](#the-port-to-swift-06).

**Next: Kobe, 0.6.2xx.** Residential, commercial, and industrial stay the
engine's own, and any number of zone types build on them as data: a tourist
zone of hotels is a kind of commercial zone a mod can add, with no code. The
definitions, test scripts, and the scenario inside a `.scn` move to XML,
which modders know and which can carry comments. See
[its checklist](#kobe-zone-types-and-xml).

**Then: Hakone, 0.6.3xx.** The formats the port carried over were designed
before CityLimits had a firm rule for forward compatibility, and every part
of them shows it: a features list beside the chunks, minor versions beside
the features, a new chunk for every field, a second encoding for every part,
and writers for older versions. Hakone starts the city and scenario formats
again at version 1, on a plain Micropolis city with CityLimits' own
contributions after it. See [its checklist](#hakone-city-and-scenario-formats).

The engine plays like Micropolis, and 0.4 is a beta with scenarios to play,
four built-in challenges, and a scenario editor built into the game. Happy
Isle and Kyoto are complete, and with them 0.4.

Next, in order:

1. **Senri, 0.5**, a small long-term milestone before online play:
   - N1, the formats and the specs: every format moves to its next major
     version, a save names its features rather than counting minor
     versions, and lists its mods rather than carrying their definitions;
     the base game becomes data in `common/`, with more of it made specs a
     mod can change; and packaging for each platform. The old formats are
     still written, chosen in the settings. Done (N1a to N1d).
   - N2, influences and power: the stations' coverage made general, so
     facilities can raise or lower land value, crime, and pollution
     around them; and power that reaches buildings along the roads,
     without a line beside every street. Done.
   - N3, the unified title bar and an Editing scenarios page in the help. Done.
   - N4, ordinances after SimCity 3000: city-wide rules the player turns
     on and off at any time, each earning or costing money and nudging
     the city, with the ones the city needs asked for on the ticker. Done.
   - N5, neighbours after SimCity 3000: connections at the map's edges,
     and deals offered as SimCity 3000 offers them, in what the game
     already has. After N4, whose clickable ticker and panel the deals
     reuse. Done.
   - N6, oversights found on the way.
2. **Yokohama, 0.6**, online play: the server first, bringing online
   neighbours and the region view, settled when it starts.

## Milestones

"Done" is the share of the milestone's checklist below that is complete.  
"Remaining" estimates the open items only.

| Milestone | Done | Remaining (h, est.) | Notes |
|---|---:|---:|---|
| New Dullsville: Foundation | 100% | 0 | The solution, the core library, the tests, the fixed timestep, the camera, the tools, and the settings are all in |
| Neat Map: Terrain and the tile grid | 100% | 0 | Meets the baseline: Micropolis' terrain on its 120 by 100 map, with rivers, lakes, an island one map in ten, and woods, and shores and wood edges drawn from the sheet |
| Line City: Roads and zoning | 100% | 0 | Meets the baseline: strokes with a preview, straight roads and bridges, 3 by 3 zones laid as a grid and served from their edges, and the $1 bulldozer, at Micropolis' prices |
| Kowloon: Simulation core | 100% | 0 | Time runs as in Micropolis: the 16-phase cycle, the 48ths-of-a-year calendar, and its pace. Scenarios run from files and from the command line. Zones grow and decline one by one, with population, demand, and trips. The heart of the game |
| Joffburg: Services and economy | 100% | 0 | Meets the baseline: power, taxes and the budget, services (stations, coverage, parks, hospitals, and churches), and the overview map with its power, coverage, land value, and density modes, as in Micropolis |
| Radial: Traffic and commuting | 100% | 0 | Meets the baseline: versioned file formats with schemas, read without reflection, the traffic map trips leave and what it shows and costs, and rail, with tunnels, crossings, trips along it, its upkeep and message, and the commuter train |
| Deadwood: Land value, pollution, disasters | 100% | 0 | Meets the baseline: pollution and crime, fire with the ticker's fire-risk hints, floods, and earthquakes, as in Micropolis, with free repair and the settings' disaster switches |
| Happy Isle: Player-facing game | 100% | 0 | The palette, laid out as Micropolis', and the HUD, with its bar along the bottom over a news ticker after Tony Bark's mock-up; the budget, demand, and city panels, the overview's power mode, the settings window, and the New City window; cities that save, load, autosave, and import from Micropolis; and scenarios to play, with four built-in challenges |
| Kyoto: The scenario editor | 100% | 0 | The interface library it shares with play, the stadium, the seaport, and the airport the alpha missed, with the demand they hold back, the shared city view, editing a scenario in the game, tested by playing, its details, and saving it, with a New City window |
| Senri (0.5, long-term): Formats, specs, neighbours, and packaging | 90% | 2–6 | Every format is at its next major and can be written for 0.4, the base game is data in `common/`, with more of it as specs, power runs along roads, facilities influence the land around them, every window has a unified title bar, the city has ordinances and neighbours to deal with, and the game is packaged for Linux, Windows, and macOS; what else turns up before online play is left |
| The port to Swift (0.6) | 100% | 0 | The core, the game, the formats, the editor, and the docs are ported, and the C# projects are off `main`. Next, the formats are reviewed against the forward compatibility rule |
| Kobe (0.6.2xx): Zone types and XML | 67% | 9–15 | Underway: zone types are data over the core zones, recorded on the map, saved, laid from the palette, and drawn with their own art; still to come, zone types over residential, commercial, and industrial as data, the palette built from them, their drawings, and definitions and test scripts in XML |
| Hakone (0.6.3xx): City and scenario formats | 0% | 21–37 | Planned: `.clc` cities and `.scn` challenges at version 1, each a Micropolis `.cty` body with a CityLimits trailer; the 0.5 formats' readers removed |
| Yokohama (0.6): Online play | 0% | unestimated | Nothing yet: a Network Edition-style shared city, hosted by `CityLimits.Server`. Its checklist is a draft, settled when it starts |
| | **Total** | **≈ 40–70, Yokohama unestimated** | |

## Upcoming work, ranked

| Rank | Work | Milestone | Estimate (h) |
|---|---|---|---|
| 1 | Phase 4: definitions and test scripts in XML, with XSD schemas | Kobe | 6–10 |
| 2 | Phase 5: a tourist test mod and the docs | Kobe | 3–5 |
| 3 | Hakone, phases 1 to 5: the city and scenario formats at version 1 | Hakone | 21–37 |
| 4 | Senri, N6: oversights, `--headless` only reading `common/` (the C# build, on `legacy/csharp`) | Senri | 2–6 |

Every row of the alpha gate passes, and CityLimits is an alpha since 0.3.100,
and a beta since 0.4.100.

## Milestone checklists

### New Dullsville: Foundation

- [x] A solution with the game project, the core library, and the test  
  project, each in its own folder.
- [x] The test project references the core library, and the game project  
  has the folders the workspace map names.
- [x] A window that opens and closes cleanly.
- [x] The window carries the game's name and can be resized.
- [x] A fixed-timestep loop: the simulation ticks at a fixed rate, the  
  renderer draws once per frame, and the tick size never changes.
- [x] Speed control: pause, Normal, Fast, and Super fast, changing how many ticks run  
  per frame and nothing else.
- [x] Input: the mouse position in world space, keyboard shortcuts, and a  
  selected tool.
- [x] A camera: pan, zoom, and clamping to the map bounds.
- [x] One seeded PRNG, owned by the simulation, so a run is reproducible.
- [x] Settings (window size, fullscreen, speed) saved to disk and read  
  back on start, with a bad file reported rather than fatal.
- [x] A test project that builds and runs.
- [x] A first real test: the same seed gives the same sequence.

### Neat Map: Terrain and the tile grid

- [x] A tile grid of a fixed size, stored as arrays, not as one object per  
  tile, in `CityLimits.Core/World/`.
- [x] Terrain generation: water, trees, and grass, from the seed, so the  
  same seed gives the same map.
- [x] Terrain rendering from a tile atlas, with no per-frame allocation.  
  `CityLimits/Assets/tiles.png` is drawn from `Rendering/TileAtlas.cs`, and  
  the sheet is loaded once at startup.
- [x] A hover highlight and a readout of the tile under the mouse. The  
  readout names the ground and says what can be done with it.
- [x] The map edge is defined: the world outside the map is not a tile  
  that can be built on.
- [x] Terrain like the baseline's: meandering rivers, lakes, sometimes an  
  island, and patches of trees, with shores and forest edges smoothed by  
  the sheet's edge tiles, and no rock, on a map of 120 by 100 tiles, the  
  size Micropolis uses. `CityLimits.Core/World/TileMapGenerator.cs` lays  
  it out, `TerrainEdges` reads the edges from the map, and `TileAtlas`  
  picks the sheet's shore and wood-edge drawings from them.

### Line City: Roads and zoning

- [x] Draw roads, with a cost, and a refusal when the player cannot pay.
- [x] Roads are drawn from the sheet, with the drawing chosen from the  
  sides that join another road.
- [x] Buildings are drawn from the tile's own state, not from a second  
  list of buildings.
- [x] Tools are strokes, as in the baseline: pressing starts one,  
  dragging stretches it, a preview shows its tiles and its total cost,  
  and releasing applies it, skipping the tiles that can't be built on and  
  refusing it whole when it runs off the map or the city can't pay for  
  all of it. Escape cancels it. `CityLimits.Core/World/BuildStroke.cs`,  
  `BuildPlan.cs`, and `CityBuilder.Plan` and `Apply`.
- [x] Roads snap to a straight line, cross water as bridges at $50 a  
  tile, started from a road beside them, and clear trees and rubble for  
  $1 more.
- [x] Zones are 3 by 3 with a centre, laid as a grid by dragging, refused  
  unless their tiles are clear, at $100 a zone, and drawn from the sheet.
- [x] A zone is served when a road runs along its edge, not at a corner.
- [x] The bulldozer costs $1 a tile and refunds nothing, and clears a  
  zone only through its centre, leaving rubble.

### Kowloon: Simulation core

- [x] A tick that advances the date and updates the world, and does the  
  same thing every time given the same inputs, in  
  `CityLimits.Core/Simulation/`.
- [x] The baseline's calendar and cycle: the year counted in 48ths from  
  January 1900, each count run as 16 phases with the map scanned in 8  
  bands, at about 3 minutes a year at Normal speed, with Fast and Super  
  fast at 5 and 50 times that. `CityCalendar`, `GameSpeed`, and  
  `CitySimulation.Tick`.
- [x] Population: people, jobs, and migration between zones, through the  
  census, demand, and each zone's growth and decline.
- [x] Demand: residential, commercial, and industrial, shown as three  
  values the player can read: `CityCensus`, `CityDemand`, and the HUD's  
  demand panel.
- [x] Development per zone, as in the baseline: a zone needs a traffic  
  trip, and its score (demand plus its own worth) decides whether it  
  grows, declines, or stays (`ZoneGrowth`), with land value and density  
  from `CityMaps`. A zone without power never grows, since Joffburg's grid.
- [x] Housing capacity by development level, so population follows  
  density: single houses, then building levels, with each level's  
  population in the zone's spec.
- [x] A determinism test, in `CityLimits.Tests/`: the same seed and the  
  same actions give the same city after a fixed number of ticks. It covers  
  the tiles and the money today, and it grows with the population model.
- [x] Scenarios, phase 1, as [docs/scenarios.md](./scenarios.md)  
  specifies. A scenario file holds a seed, timed tool strokes, and  
  checks, and `CityLimits.Core/Scenarios/` loads and runs it.  
  `citylimits scenario` runs it with no window, logs it, and writes a  
  versioned JSON report with `--json`. The built-in scenarios live in  
  `CityLimits/Assets/Scenarios/`, and each one runs as a test.  
  `demo-town` is defined in code as the fallback, and falling back is  
  always reported.

### Joffburg: Services and economy

- [x] Power plants and a power grid, with each tile either powered or  
  unserved. `Footprint`, `PowerLines`, and `PowerGrid`; plants are a  
  `PlantSpec`.
- [x] Power demand that follows the grid, and a visible brownout when  
  demand outruns supply. As in Micropolis, every  
  zone and line tile a plant powers draws on it, whether anyone lives  
  there or not, so a coal plant carries about 50 zones; the owner chose  
  this over demand by population. A brownout is a message, and the zones  
  left dark blink the bolt.
- [x] Taxes, a budget, and a deficit the player has to answer.  
  `CityBudget` and `UI/BudgetPanel.cs`; the budget is always automatic,  
  and its panel opens by itself on a deficit or a cut.
- [x] Services: police, fire, and parks, with a coverage effect. Stations  
  and their coverage maps (`ServiceCoverage`) and parks (`Parks`) are in;  
  as in Micropolis, coverage acts on crime and fires, which come with  
  Deadwood, and parks raise land value.
- [x] A budget panel and a power overlay that show what the simulation  
  actually thinks. `UI/BudgetPanel.cs`, and `UI/OverviewMap.cs`, the  
  overview map as in Micropolis, with modes for power, fire and police  
  coverage, land value, and population density.

### Radial: Traffic and commuting

Built to the Micropolis baseline, in the phases Tony Bark settled. The  
earlier plan's congestion feeding back into demand and land value isn't  
Micropolis, and Tony Bark dropped it; traffic reaches land value through  
pollution, in Deadwood.

- [x] R0: files that say their version and survive trimming. Saves,  
  scenarios, and mod files carry major.minor format versions, every JSON  
  format reads through generated code with reflection-based JSON off, the  
  binary codec's model is kept for the trimmer, and `docs/schemas/` holds  
  schemas generated from the readers (`docs/saving.md`).
- [x] R1: the traffic map. A trip that arrives leaves traffic on every  
  other road tile it passed, on 2 by 2 blocks, fading each cycle, capped  
  at 240 (where Micropolis caps it only one time in six, Tony Bark chose  
  always). Saved from format 1.1, with 1.0 saves upgraded.
- [x] R2: what traffic shows and costs. Animated light and heavy traffic  
  on roads, heavy traffic counting twice toward road upkeep, the yearly  
  traffic average and its message, and a traffic mode on the overview  
  map. Saved from format 1.3.
- [x] R3: rail, as in Micropolis: a rail tool, rail crossing roads and  
  power lines, tunnels, and trips along rail as well as roads, with  
  rail's upkeep, its message, and the commuter train, drawn by the game  
  alone as Tony Bark chose. Saved from format 1.4 as a part an older  
  version can leave out. The palette's buttons became switches and its  
  number keys were dropped, as Tony Bark chose.

### Deadwood: Land value, pollution, disasters

Built to the Micropolis baseline, in the phases Tony Bark settled. Of  
Micropolis' disasters, fire, floods, and earthquakes are in Deadwood; its  
tornado, monster, and meltdown are left for later, and the roll that  
would bring them does nothing. Every disaster is reported in red on the  
news ticker the moment it starts. Fire also gets hints ahead of time,  
which Tony Bark asked for after SimCity 3000: flavour headlines when the  
city's fire risk runs high, which read the city and never decide a fire.  
Damage is repaired as in Micropolis, at no cost: a zone redraws its  
damaged tiles as it next grows or declines, plants, stations, hospitals,  
and churches redraw those that are bare ground now and then, and the  
player clears rubble.  
Starting a disaster on demand, as Micropolis' Disasters menu does, waits  
for a new set of palette art from Tony Bark, since the interface follows  
later games, where such tools live in the palette.

- [x] D1: land value, from a set of desirability factors, with an  
  overlay. Closeness to the centre, terrain, pollution, and crime, as in  
  Micropolis; the overview's Value mode shows it, and Crime has a mode of  
  its own. Crime is 128 less land value plus density, less police  
  coverage, and takes 20 off land value above 190.
- [x] D1: pollution from industry and traffic, and its effect on land  
  value. As Micropolis' core counts it, every tile of a building, as Tony  
  Bark chose over the Java port's centre alone; it lowers land value and  
  homes' worth, stops homes growing above 128, and has an overview mode  
  and a message. Its numbers are constants until the definitions format  
  can grow without stopping older versions opening new saves. Saved from  
  format 1.5, as two parts older versions may leave out or keep.
- [x] D2: fire. Fires start, spread to buildings, and are answered by  
  the fire service, with hints on the ticker when the risk runs high,  
  as in Micropolis (`World/Fires.cs`). A building keeps standing with the  
  holes fire leaves, and is redrawn as it grows; a burning centre takes  
  the building's tiles with something on them, as Tony Bark chose;  
  explosions set their fires at once. Fires start on their own only when  
  the player's Disasters and Fires switches allow, and the dice are  
  rolled either way. Saved from format 1.6 with every building written  
  whole, so older versions open the city repaired.
- [x] D3: earthquakes and floods, from Micropolis' disaster roll,  
  reported as they start (`World/Floods.cs`). A flood rises from a shore,  
  spreads for 30 cycles, and drains to bare ground; one reaching a centre  
  floods the whole building, as Tony Bark chose. An earthquake shakes  
  300 to 1 000 tiles and wrecks the outer tiles of buildings among them,  
  to rubble or to a fire of its own, and the view shakes. Each has its own switch on the  
  settings' Disasters tab. Saved from format 1.7, floods as a part of  
  their own. With them came a small pop-up window (`UI/NoticePanel.cs`),  
  which Tony Bark asked for, first used to say fullscreen waits for a  
  restart.
- [x] D2 and D3: damage and recovery, as in Micropolis: zones redraw  
  their holes as they grow, plants, stations, hospitals, and churches  
  redraw holes of bare ground every 8 or 16 counts, and the player clears  
  rubble (`World/Hazards.cs`).

### Happy Isle: Player-facing game

- [x] A tool palette that holds every tool. Laid out as Micropolis'  
  (`UI/ToolPaletteView.cs`); its buttons are switches, and since Radial's  
  R3 there are no number keys, as Tony Bark chose.
- [x] A HUD: population, funds, date, speed, and the demand bars  
  (`UI/Hud.cs`). The bar follows Tony Bark's mock-up in  
  `docs/design/`, along the bottom, with pause and speed buttons, the  
  city's name, a demand meter that opens the demand panel  
  (`UI/DemandPanel.cs`), and a help button that opens the help window  
  (`UI/HelpPanel.cs`). Under it, a news ticker (`UI/NewsTicker.cs`)  
  carries the game's notices, the city's messages, and headlines from  
  the city's world; build hints show beside the pointer.
- [x] Panels for the budget and power: the budget panel  
  (`UI/BudgetPanel.cs`), and power as the overview map's power mode  
  (`UI/OverviewMap.cs`). The city score was dropped by Tony Bark, since  
  CityLimits rates a city by ideas of its own.
- [x] Save and load: a city serializes to disk and reloads exactly, and a  
  corrupt file is reported, not fatal, since S2c (`docs/saving.md`). The  
  phases after it add formats and autosave. The owner settled the plan: one  
  save model in `CityLimits.Core`, holding everything, the cycle's  
  half-done figures included, so a city saves at any moment and loads  
  back exactly; three formats over it; saves in  
  `Documents/CityLimits/Cities`, listed in the game, with no file dialog.
  - [x] S1: per-user folders. Settings in the config folder, mods and  
    saves under `Documents/CityLimits`, so a packaged game such as the  
    AppImage can write them (`GameFolders`).
  - [x] S2a: the loading screen and the start menu, after the owner's  
    mock-up, with New Game naming the city and the in-game menu leading  
    back. Load Game is dimmed until S2c.
  - [x] S2b: the city panel, added by the owner: a click on the name  
    shows the city at a glance, its mods, and its seed, which a click  
    copies, and renames the city on Enter. The windows share  
    `IMovableWindow`.
  - [x] S2c: the save model and `.fcl`, its flat JSON form, checked  
    strictly; Ctrl+S to save and Ctrl+O to open, asking before  
    overwriting; Load Game's list; and a test that a loaded city runs on  
    tick for tick like one never saved.
  - [x] S3: `.cl`, the binary form, after Micropolis' city files, with  
    tagged, checksummed chunks for CityLimits' own state; Ctrl+S writes  
    it unless a city came from `.fcl`.
  - [x] S4: autosave every 15 minutes of play, skipped when nothing  
    changed, written whole through a temporary file; one autosave, with  
    an option for two.
  - [x] S5: importing Micropolis' `.cty` cities, reporting anything  
    CityLimits doesn't have yet, which becomes bare ground. Import only.
- [x] A settings window, added by Tony Bark: from the start menu or the  
  Escape menu, which became one column of buttons (Resume, Save, Load,  
  Settings, Main menu, Quit), with tabs for Graphics (fullscreen) and  
  Gameplay (autosave off, one, or two) (`UI/SettingsPanel.cs`).
- [x] Scenarios to play, in the phases Tony Bark settled. Format 2.0  
  counts time in the game's dates, a month with an optional week, not  
  ticks, and still reads 1.x files; a scenario starts from a seed and  
  strokes or a saved city, can start in a later year, has goals judged  
  at an end date and disasters on dates, and is listed on the start page  
  when it has goals, so agents' tests stay on the command line. Saving  
  partway keeps the scenario; at the end a pop-up says won or lost, and  
  the city plays on. The first challenges are written fresh.
  - [x] P1: a city's calendar can start in a later year  
    (`CitySimulation`'s `startYear`), counted from 1900 in steps so  
    saves don't change.
  - [x] P2: scenario format 2.0: dates in place of ticks, a start year  
    or a saved city to start from, disasters on dates, and goals judged at  
    the end, reported as `won` apart from `passed`; format 1 still read,  
    and the built-ins rewritten.
  - [x] P3: playing a challenge from the start menu's Scenarios  
    (`UI/ScenarioPanel.cs`, `ChallengeShelf`), the game's own and the  
    player's from `Documents/CityLimits/Scenarios`; its actions and  
    disasters made on their dates, its goals in the city panel, a pop-up  
    with the result, and the challenge saved with its city (save 1.8).  
    The demo-town fallback is dropped, and `first-town` is an example.
  - [x] P4: the first built-in challenges, made with the editor's own
    machinery: towns grown on seeded maps and saved through
    `ScenarioEdit` with their cities beside them. Smokestack (1965),
    pollution from industry in the middle of town; Hard Times (1972), a
    town with no police; and Aftershock (1922), two earthquakes to
    rebuild from; beside First Town. Each is lost left alone, and a
    scripted answer won Smokestack and Hard Times. Win or lose, the city
    plays on, so their goals are left for Tony Bark to tune in the
    editor.
- [x] A start screen and a new-city flow: the loading screen, the start
  menu, and the New City window (Kyoto, K4), with the city's name, its
  seed, the map that seed grows, and Generate; clicking the name in the
  top bar renames the city. Choosing a map size moves to Senri, where the
  terrain becomes a spec.

### Kyoto: The scenario editor

A city builder is a level editor turned into a game, as Tony Bark put it,  
so CityLimits gets a built-in editor for scenarios, sharing what play  
draws and how the player works it. It saves what format 2.0 reads: a  
scenario file and the city it starts from beside it.

- [x] The interface split out of the game into `CityLimits.Interface`, a  
  library of its own the editor can share with play.
- [x] K0: the buildings the alpha missed, which Tony Bark brought in so  
  the palette is whole before the editor shares it: a stadium, a  
  seaport, and an airport, at Micropolis' sizes and prices, with  
  Micropolis' demand caps, which hold residential, industrial, or  
  commercial demand at zero in a big city without one  
  (`Simulation/Facilities.cs`), saved from format 1.9 in a part of their  
  own, imported from Micropolis' cities, and placeable by scenarios from  
  format 2.1. Their prices are constants for now, and Micropolis' ship,  
  planes, and helicopters come later, as Tony Bark chose.
- [x] K1: a city view, the map's drawing, the camera, the palette's  
  strokes, and the overview, pulled out of `GameLoop` into the interface  
  library (`UI/CityView.cs`), for play and the editor to share; play is  
  unchanged. The city panel's mods column made way for the challenge's,  
  as Tony Bark chose: a challenge's name, end, standing, and disasters  
  to come beside the city, read-only in play; a free city's panel has  
  the city alone.
- [x] K2: editing a scenario in the game itself, as Tony Bark put it,  
  opened from the Scenarios panel's Edit: the same view as play, paused,  
  with everything free, paused or playing. Playing tests the scenario  
  from a checkpoint, its actions, events, and goals running as for a  
  player; the Escape menu goes back to before play, or starts over from  
  the scenario's city (`Scenarios/ScenarioEdit.cs`). Terrain tools wait  
  for Tony Bark's own icons.
- [x] K2b: a row under the Scenarios and Load lists, as Tony Bark  
  sketched it: the briefing, or a saved city's stats, beside a map of  
  the city (`UI/MapPreview.cs`, in the overview's colours), made once  
  when one is picked. The Load window now picks a city first and opens  
  it with Open, Enter, or a second click; both windows are taller.
- [x] K3: the scenario's details, as Tony Bark laid them out: the city  
  panel's Edit scenario opens a window of three columns, its name,  
  dates, money, and description; its goals; and its disasters, with  
  Apply and Cancel (`UI/ScenarioWindow.cs`, `ScenarioDetails`). Apply  
  checks them as a file would be read, through a writer of format 2.2  
  (`ScenarioWriter`); moving a seeded scenario's start year moves its  
  city's founding there, everything built kept, as Tony Bark suggested,  
  since the map doesn't depend on the year. A disaster can repeat, `"repeat": { "weeks": 10,  
  "times": 4 }` (format 2.2). The button row, the text area, and the  
  smaller text field are made to be used again.
- [x] K4: saving the scenario in format 2.2 to the player's  
  `Documents/CityLimits/Scenarios`, its city beside it as `.fcl`, as Tony  
  Bark chose, a game's own scenario saved as a copy; Ctrl+S, or the  
  Escape menu's Save, saves, and leaving asks only with changes since.  
  The Scenarios panel's New starts one from a seed in the New City  
  window, which New Game shares: the seed's map beside it, and Generate  
  for another, as the OLPC port's terrain editor does. A draft, with no  
  goals yet, is listed to edit, not to play. A saved city's start and  
  money move too while it is at its founding. Trying it from the editor  
  came with K2.
### Senri: Formats, specs, neighbours, and packaging

Version 0.5, the first long-term line: a small milestone between the editor
and online play, as Tony Bark set it out. Its formats are the ones online
play builds on, so 0.6 adds to them rather than changing them.

- [x] N1: the formats and the specs, in one phase, as Tony Bark asked.
  - [x] Every format rounds up to its next major version: city saves 1.10
    to 2.0, scenarios 2.2 to 3.0, and definitions and mods 1.0 to 2.0.
    Older versions refuse the new majors with a message; 0.5 reads every
    format before them, for good. City saves are 2.0 (N1a), scenarios
    3.0, 2.2's fields under the next major (N1b), and definitions 2.0,
    with `plants.json` renamed `power.json` and still read (N1c).
  - [x] A save names its features, as HTML's do, rather than counting
    minor versions, as a plain list of names: new state is a new
    feature, and the version moves only for a change that breaks. A part
    an older version doesn't know is left out, here and when saving, and
    one a save leaves out is filled in as the version that added it
    fills it; `connections` is reserved for N5 and carried through
    intact (N1a).
  - [x] A save lists the mods its city was played with, not their
    definitions, and runs on the base game and the mods installed;
    opening a city played with other mods says so (N1a). Offline, the
    seed is what makes a map; matching mods online is the server's to
    manage.
  - [x] The base game as data: its spec files in `common/` beside the
    settings, since a packaged game's own folder can't be written to,
    written again by each new build and read before the mods, with the
    code's own values as the fallback when they're missing or damaged,
    said so in the log (N1c). A mod's spec files may sit in folders of
    its own.
  - [x] More of the game as specs a mod can change: every tool's price
    (roads, bridges, rail, power lines, parks, the bulldozer, and the
    stadium, seaport, and airport), the facilities' demand caps and
    pollution, services' coverage, strength and reach, and the economy's
    starting money and tax (N1c). Disasters and terrain stay in code, as
    Tony Bark chose, with the engine's rules, its calendar, cycle, and
    tick.
  - [x] The old formats written as well as the new, for every format,
    chosen by Save for 0.4 in the settings, so a city or a mod can still
    go back to 0.4. One save model, written as 1.10 by putting format 1's
    definitions and parts list back, so the old writer stays thin. City
    saves are done (N1a), and scenarios, written as 2.2 with their cities
    as 1.10 (N1b), each checked against 0.4.111 itself; a city saved for
    0.4 carries its definitions in format 1.0, and a mod written in 1.0
    still reads in both (N1c). Yokohama moves the choice to the command
    line, and 0.7 drops the old writers, as Tony Bark settled.
  - [x] Packaging for each platform from one place, after Photocraft's
    `packaging/`: a shared `env.sh` that reads the version once, then a
    script for each platform, run from Linux or macOS: an AppImage and a
    `.tar.gz` for Linux, a zip for Windows, and `CityLimits.app` for
    Apple silicon and Intel Macs, each carrying the .NET runtime, with
    tools downloaded at pinned, checked versions (N1d). The base game's
    data is in its code, and `common/` is written when it starts. An
    installer is left for later. The Mac app stays signed ad hoc, as
    Tony Bark chose: a Developer ID costs more than a solo project needs.
- [x] `citylimits scenario --verbose`: the report lists every tile an
  action changed, beside the totals it gives by default, as Tony Bark
  chose (N1d).
- [x] N2: influences and power, as Tony Bark chose, in one release.
  - [x] Influences: the fire and police stations'
    coverage made general, so a facility (the stadium, seaport, and
    airport) can raise or lower the land value, crime, or pollution
    around it. Each is optional in the spec files, with an
    `effect` (`landValue`, `crime`, or `pollution`), a `strength`, which
    may be negative, such as an airport's noise, and a `reach`, as a
    station's has; definitions 2.1. New mechanics underneath, tuning to
    the player. The base game sets its own values, since CityLimits isn't
    bound to Micropolis, each for Tony Bark to approve. Influences are
    worked out from the map each cycle, so a save needs nothing new. Parks
    have none, as SimCity 3000's are buildings of their own; roads, rail,
    and power lines stay out, since reach means something else on a
    network. A facility without power has none. The base game's: a
    stadium raises land value by 20, reach 2; a seaport lowers it by 20,
    reach 2; an airport, by 30, reach 3; crime has none, for now (N2b).
  - [x] Power along roads: a zone or building on a road is powered when a
    powered one is on the same road network. The road joins them without
    being powered itself, or using the plants' capacity, as in SimCity
    (2013), so a street needs no line beside it; a line still reaches what
    no road does. Each is an optional `carriesPower` on the road and rail
    entries in `infrastructure.json`: the base game turns it on for roads,
    rail stays off for now, and a mod can turn either back to Micropolis'
    rules. Parks don't carry power, as Tony Bark chose. When capacity runs short, the buildings nearest the plant along
    the road keep power, each whole. Definitions 2.1. The built-in
    scenarios and challenges follow the new rule; left alone, each
    challenge is still lost (N2a).
- [x] N3: a unified title bar for every window, macOS-style, as Tony
  Bark chose: a red close button at its left, the title in its middle,
  and toolbar items at its right, such as the settings' tabs and the
  help's pages, with the buttons that commit or cancel kept at the
  bottom. Every window moves by it, the start menu's included. A title
  can be edited in place where a window turns that on, off by default;
  the city panel does, for the city's name, in place of its own field.
  The start menu and the in-game menu stay as they are. An Editing
  scenarios page in the Help window, beside the keys.
- [x] N4: ordinances, after SimCity 3000, as Tony Bark chose.
  - [x] The rules (N4a): ten ordinances, any of which the player enacts
    or repeals at any time, each earning or costing money a year by the
    city's population, collected with the taxes on a line of the budget
    of its own, and nudging what the city already works out: demand,
    crime, industry's pollution, fires breaking out, the plants'
    capacity, or traffic. `ordinances.json`, in definitions 2.2, lets a
    mod rename them, change their money, and change what they do, but
    not add others. Each quarter, a city of 2,000 or more asks for the
    one it most wants and hasn't enacted, from its brownouts, crime,
    pollution, fires, money, and slack business. Saved as the
    `ordinances` feature, the first since 2.0, which a save for 0.4
    leaves out.
  - [x] The panel and the ticker (N4b): an Ordinances page in the city
    panel's toolbar, each ordinance a named button with what it earns or
    costs for every 1,000 people and, under the pointer, what it does;
    the budget's line; and the ticker's ordinance news in blue,
    clickable, opening that page: what the city asks for, and what was
    enacted or repealed.
- [x] N5: neighbours, after SimCity 3000, as Tony Bark chose: the map's
  edges border neighbouring cities, made up from the city's seed so they
  stay the same, and roads, rail, and power lines run to an edge connect
  to them. Neighbours offer deals as SimCity 3000's do, in a window of
  their own: what the game already has to trade, power first, for a
  monthly sum over a term, shown in the budget, with a cost for breaking
  one; and road and rail connections lift demand. Saved as
  `connections`, which 0.5.100 already reserves. Yokohama's region and
  online neighbours build on it.
  - [x] The rules (N5a): four neighbours, named and sized from the seed
    by a hash of their own, never the city's dice. A road, rail, or
    power line on an edge tile connects to that side; each road lifts
    commercial and industrial demand by 20, and each rail line
    industrial by 30. Every six months, a neighbour with a power line to
    a city of 2,000 or more offers a deal: 300 tiles of power for $60 a
    year a hundred to a city browned out, or to buy half its spare
    capacity, up to 500, at $40 a hundred, for ten years. An offer
    stands three months. A deal carries power and money only while its
    line is up; breaking one costs a year's money, and the neighbour
    won't deal for five years. Deals show in the budget, and are saved
    as `connections`.
  - [x] The window and the ticker (N5b): an offer in a window of its own,
    taken or turned down there; a Neighbours page in the city panel,
    with each neighbour, its connections, and its deal, which can be
    broken, after asking; the budget's deal line; and the news in blue
    on the ticker, opening the offer standing or the page.
- [ ] N6: oversights found on the way, fixed before Yokohama starts.
  - [x] A Debug build keeps its settings beside itself, reading the
    player's own once, so working on the game never changes them; cities,
    mods, and scenarios stay where a player's copy keeps them (N6a).
  - [x] The rest of Micropolis' disasters, under the master Disasters
    switch, each with a row on the Disasters tab and a name for scenario
    events, with no format's version moving.
    - [x] A nuclear plant's meltdown, at Micropolis' odds as the scan
      passes it, and the radioactive ground it leaves, which nothing can
      build on or clear until it decays, some 85 years on average;
      `Meltdown` for scenario events, and the `radiation` feature (N6b).
    - [x] Planes and helicopters from a powered airport and ships from a
      powered seaport, as Micropolis' sprites, which can collide, run
      aground, and set fires where they come down, with the helicopter's
      traffic reports; `PlaneCrash` and `Shipwreck` for scenario events,
      and the `vehicles` feature (N6c).
    - [x] The tornado, which wanders and wrecks what it passes, and the
      monster, which comes up out of the water in a city whose pollution
      averages over 60, tramples its way to the worst of it, and goes
      home, both as Micropolis' sprites, with the helicopter chasing
      either; `Tornado` and `Monster` for scenario events, and the
      `menaces` feature (N6d).
  - [ ] `--headless` only reads `common/`, and leaves writing it to the
    game in a window, as Tony Bark asked; 0.5.101 writes it from both.

### The port to Swift (0.6)

Ported in phases, each checked against the C# build, as the scorecard's
[port section](./scorecard.md#the-swift-port-06) records.

- [x] Phase 1: the Swift package, beside the C# projects, with the C#
  build moved to `legacy/csharp`.
- [x] Phase 2: the world and the simulation, matching the C# build's
  terrain, towns, and disasters step for step.
- [x] Phase 3: the formats, definitions and mods, scenarios, the command
  line, and Micropolis imports, matching the C# build's saves and reports.
- [x] Phase 4: play on raylib-swift and Hudini: the map and tools, the HUD,
  the windows, the start menu, saving, loading, autosave, scenarios, and
  saving held off during a disaster.
- [x] Phase 5a: the scenario editor as a session of its own.
- [x] Phase 5b: the docs.
- [x] Phase 5c: the C# projects removed from `main`, with their packaging,
  CI, and C# skills, which stay on `legacy/csharp`; CI on `main` builds and
  tests the Swift package.
- [x] Afterwards: the formats reviewed against the forward compatibility
  rule, as Tony Bark asked, which became [Hakone](#hakone-city-and-scenario-formats).

### Kobe: Zone types and XML

Version 0.6.2xx, named for the port city, where many kinds of cargo come
through one harbour, as many zone types come through three core zones. It
comes before Hakone, whose second map layer records zone types.

Settled with Tony Bark on 2026-11-19:

- **Three core zones.** Residential, commercial, and industrial stay the
  engine's own: demand, the census, jobs, traffic, and growth are written
  for them.
- **Zone types are data.** A zone type names the core zone it is based
  on, with its own id, name, price, populations, and drawings, after
  Cities: Skylines' specialisations. The engine treats it as its core zone,
  with its own numbers, so a mod adds one with no code. Behaviour data
  can't describe, such as visitors arriving by air, is engine code, added
  when it is designed.
- **The map holds both.** A tile keeps its core zone, and a small number
  for its zone type, from a list of zone ids the city keeps once. The map
  stays the state.
- **Demand is shared.** A zone type draws on its core zone's demand.
- **Drawings.** A zone type uses its core zone's drawings at first, and
  can name its own.
- **A missing zone type falls back.** A city whose zone type's mod isn't
  installed opens with those zones as their core zone, keeping their ids,
  so installing the mod again brings them back.
- **XML.** Mod definitions, test scripts, and the scenario inside a
  `.scn` are XML, read with Swift's own `FoundationXML`, as Hudini reads
  UIScript, with no new package; a document with a `DOCTYPE` is refused,
  so no entity can be expanded. An element or attribute a reader doesn't
  know is ignored, and a `requires` attribute names the extensions it
  must understand. Schemas are XSD. `settings.json` and the `--json`
  scenario report stay JSON.

- **The debug mirror** of `.clc` and `.scn` is JSON, for a quick look with
  tools such as `jq`.
- **Packages first.** swift-argument-parser, swift-log, and
  swift-configuration come in a phase 0 of scaffolding, before the zones,
  so every phase after has them, as Tony Bark chose.

Settled with Tony Bark on 2026-12-04, before phase 1:

- **The type is on the zone's centre**, as its level and power are, so
  a zone can't disagree with itself; the map keeps the list of ids, up
  to 255.
- **Types come from code until XML.** Phase 1 adds them from code and
  tests, and the JSON definitions aren't extended for them; mods add
  them from phase 4, in XML.
- **The palette's zone types** sit in a row after the zones, three to a
  row, each with its core zone's icon and a badge of its name's first
  letter until it has art of its own, as Tony Bark chose before phase 2.
- **A small feature in the 2.0 save.** The city save gains a `zoneTypes`
  feature, with no compatibility extras, since Hakone replaces the
  format.

Settled with Tony Bark on 2026-12-04, before phase 3:

- **A zone type's art is one image** in a fixed grid: the empty zone in
  the top row, then a row for each land-value class, low to high, with
  the levels left to right, each building 48 pixels square. The game
  checks its size, and a missing or wrong image is reported and drawn
  with the core zone's art. Templates for each core zone are in
  `docs/modding/templates/zone-types`.
- **Levels and classes stay the core zone's**, so the image's size is
  fixed by its core zone; lifting that can come later.
- **Residential types keep the base game's single houses.**
- **A type may name a palette icon** and its highlighted version, and
  keeps the letter badge without one.
- **Phase 3 before phase 4.** Phase 3 loads the art, named from code;
  phase 4's XML names it from a mod.

Phases:

- [x] Phase 0: scaffolding: the command line on swift-argument-parser,
  keeping its exit codes 0, 1, 2, and 3; logging through swift-log; and
  debug switches through swift-configuration; `GitVersion.txt` at 0.6.200.
  The command line is its own target, `CityLimitsCommands`, which the tests
  import; `--headless` and `--ticks` are the root command's, given before
  or after `scenario`; an option given twice is still refused. The core
  logs through swift-log's API, the game sends the log to stderr, and
  `CITYLIMITS_LOG_LEVEL` sets its level, a level it can't take said rather
  than ignored. 120 tests; the headless year and every built-in scenario
  run as before, and the game opens and starts a city.
- [x] Phase 1: zone types as data over the three core zones, each tile
  recording its type and the city its list of ids, with the fallback for
  a missing type. `CityDefinitions.addZoneType` adds one on a core zone,
  refusing one whose levels or land-value classes differ from its core
  zone's until it can have drawings of its own; a zone's centre holds its
  type, and growth, the census, trips, and the tile readout read the
  type's numbers through `zone(of:on:)`. The city save's `zoneTypes`
  feature (`ZTYP`) keeps them, and a type the definitions don't have
  plays as its core zone, keeps its id, and is named on the ticker. 129
  tests, nine of them for zone types; the headless year, the C# parity
  checks, and every built-in scenario run as before.
- [x] Phase 2: the palette built from the zone definitions, a tool for
  each zone type. A stroke can name a zone type, laid at the type's price
  on the core zone it's based on; one the definitions don't have there,
  or one more than the map can name, is refused with its own reason, and
  a typed zone, like any zone, is bulldozed before it becomes another.
  The palette adds a row of zone types after the zones, residential's
  first, each by name. 133 tests; in the game, with a hotel and a suburb
  type added for the check, the row showed both, a hotel zone was laid at
  its price, and the readout named it beside a commercial zone; without
  them the palette is as before.
- [x] Phase 3: drawings: a zone type's core zone's art, or its own. A
  zone type can name an image in the grid of
  `docs/modding/templates/zone-types` (`ZoneArtLayout`), and a palette
  icon with its highlighted version. When a city opens, each type's image
  is checked for size and packed into a sheet of its own, drawn by tile
  numbers from `ZoneTypeArt.firstIndex` on; a missing or wrong image is
  named on the ticker and the type drawn as its core zone. A stroke's
  preview shows the type's empty zone. 137 tests, among them one that
  holds the templates to the size the game checks. In the game, with a
  recoloured hotel image and a suburb image of the wrong size added for
  the check: each hotel level and class drew as its commercial
  counterpart recoloured, the hotel's icon replaced its badge, the
  preview showed its empty zone, and the suburb's size was named on the
  ticker, its zones drawn as residential; without zone types the map
  draws as before.
- [ ] Phase 4: definitions and test scripts in XML, with XSD schemas,
  starting again at version 1.
- [ ] Phase 5: a test mod with a tourist zone of hotels based on
  commercial, which Hakone's second map layer reuses, and the docs.

### Hakone: City and scenario formats

Version 0.6.3xx, named for Hakone's *himitsu-bako*, the puzzle boxes with
hidden compartments: a plain Micropolis city, with CityLimits' own parts
tucked in behind it. The city and scenario formats start again at version 1,
following the forward compatibility rule rather than the C# build's habits.

What the C# formats got wrong, which Hakone is built to avoid:

- The same thing said twice: each chunk beside a features list, or a parts
  list with its own flags, which had to agree.
- Minor versions counted alongside the features they named.
- A new chunk for every new field, since a field could never join an
  existing section.
- A second encoding for every part, binary beside JSON.
- Legacy writers, reserved names, and falling back to an older version on
  save.

Settled with Tony Bark on 2026-11-19:

- **Cities are `.clc`.** A file is the 27,120-byte body of a Micropolis
  `.cty`, the map as Micropolis tile numbers with its histories, money,
  time, tax, and funding, followed by a CityLimits trailer. The body is
  the authoritative map, so CityLimits writes and reads its tiles as
  Micropolis numbers exactly; fires, floods, and radiation are part of the
  tiles, as in Micropolis. Maps are Micropolis' 120 by 100.
- **The trailer** is the signature `\x89CLC\r\n\x1a\n`, the version, 1,
  then boxes, each with a type, a flags byte (bit 0: critical), and a
  length, then one checksum over the whole file. There is no list of parts:
  the boxes are the list. A box may gain fields at its end, each with a
  default, and an older reader reads those it knows and skips the rest by
  the box's length. Only an addition that changes meaning, such as one an
  older reader would get wrong rather than lose, is a box marked critical.
- **Older readers** skip an unknown box that isn't critical and write it
  back byte for byte, and refuse a file with an unknown critical box,
  naming it. An addition that describes the map's tiles is critical, so
  kept data can't go stale against a changed map.
- **The boxes** hold what Micropolis has no place for: the name and the
  seed, the founding year, the mods, a challenge, ordinances, neighbours
  and their deals, the budget beyond the three funding levels, the
  facilities' demand caps, vehicles and menaces, and `resume`.
- **`resume`** carries the simulation's working state, its random numbers,
  traffic, pollution, coverage, and the rest, so a city opens and runs on
  step for step. Without it, as from a plain `.cty`, CityLimits works
  them out again as Micropolis does.
- **Micropolis** refuses any file that isn't exactly 27,120 bytes, so a
  `.clc` doesn't open there; Export for Micropolis writes the body alone
  as a `.cty`. A plain `.cty` opens in CityLimits as a city with no boxes.
- **Challenges are `.scn`**, the same container with the signature
  `\x89CLS\r\n\x1a\n` and its own version, 1: a city with a critical
  `scenario` box holding the challenge as XML. One file a challenge,
  its city inside. SimCity 2000's scenarios share the extension, and the
  signature tells them apart.
- **Test scripts and mod definitions stay text**, in XML from Kobe: the
  seed-and-strokes runs agents and the tests use, and the files mods
  change. Both start again at version 1, with optional parts that have
  defaults and a `requires` attribute for an extension an older reader
  must not skip.
- **A JSON mirror** of `.clc` and `.scn` is for debugging only: the
  body's fields and an object per box, with an unknown box kept as
  base64.
- **`settings.json` stays as it is**, shared with the C# build, and may
  move to TOML later.
- **The 0.5 formats** (city saves 2.0, scenarios 3.0, definitions 2.x)
  are no longer read. The built-in challenges and the tests' fixtures are
  converted once.
- **Packages**, approved by Tony Bark: swift-argument-parser for the
  command line, swift-log, and swift-configuration for debug switches,
  brought in by Kobe's phase 0.

Settled with Tony Bark on 2026-11-19, after the plan:

- **Logging.** The core logs through swift-log's API, so it is no longer
  free of packages; the game and the command line choose where the log
  goes.
- **The checksum** is CRC-32, over the whole file.
- **A second map layer.** The body holds each zone as its core zone, a
  hotel as commercial, so an exported `.cty` still makes sense, and a box
  beside it lists the zones whose type differs from their core zone's.
  After Kobe, that fallback is the design rather than a misreading, so the
  box isn't critical: an older CityLimits, or one without the zone's mod,
  plays the zone as its core zone and keeps the box. An entry applies only
  while its zone is still there, of the same core zone, so one left by a
  version that bulldozed the zone is dropped. Kobe's tourist test mod
  tests it.

Phases:

- [ ] Phase 1: the map as Micropolis tile numbers, written and read back
  with nothing lost, proved by a round-trip test over built cities;
  `GitVersion.txt` at 0.6.300.
- [ ] Phase 2: the container: the signature, boxes and the critical flag,
  unknown boxes kept byte for byte, the checksum, and the JSON mirror.
- [ ] Phase 3: `.clc` version 1, with `resume`, Export for Micropolis,
  and plain `.cty` opening as a city; Load Game and saving use it.
- [ ] Phase 4: `.scn` version 1, the editor saving it and the built-in
  challenges converted; the 0.5 formats' readers, the features list, and
  the minor versions removed.
- [ ] Phase 5: `saving.md`, `scenarios.md`, a written spec of `.clc` and
  `.scn`, and their schemas.

### Yokohama: Online play

Version 0.6: a region of cities, after SimCity 2000 Network Edition's way
of playing together and the region of SimCity (2013) and Cities:
Skylines, as Tony Bark set it out. Each player keeps a city of their
own, and neighbouring cities meet at their edges through the connections
Senri's N5 brings. The server comes first, and online neighbours with
it. This is a draft, settled when the milestone starts.

- [ ] `CityLimits.Server`: cities run headless on a host, taking
  strokes, steps, queries, and saves as JSON lines and answering in
  kind, with a digest of each city every so many steps, so two runs can
  be compared and a client that drifts is caught. SimsCraft's oracles
  are the starting point, since they are proven. Bots may drive the
  server, never the client.
- [ ] Online neighbours: other players' cities as the neighbours at a
  city's edges, with the deals N5 makes between them.
- [ ] The region view: neighbouring cities shown beyond a map's edges,
  and visited by opening them; optional offline, always there online.
- [ ] Regions that scale up to hold more cities, the map sizes goal
  that came from Happy Isle, repurposed by Tony Bark. A city keeps
  Micropolis' map size, which is already big at SimCity Classic's
  scale.
- [ ] Hosting and joining over a network, clients sending their strokes;
  the library or protocol is Tony Bark's to approve.
- [ ] The host's controls: speed, disasters, saving and loading, and the
  players; and chat.
- [ ] The formats for 0.4 written from the command line rather than the
  settings.

## Critical path

The engine, the alpha gate, and the beta's scenarios, their editor, and its
first challenges are done, and 0.4 with them.

Senri's N1, done, settled the formats 0.5 keeps for the long term and 0.6
builds online play on; every spec after it costs a feature name, not a
format version. With N5, neighbours, done, Senri has only its
oversights left. N1's dual writing lasts through 0.6 and comes out
in 0.7, so it stays thin: one save model, written two ways.

Yokohama waits on Senri, and on Tony Bark settling its design from the
2KNet manual.

## Risks most likely to push estimates up

- The tick is the design center of the game. A demand model, a growth  
  model, and an economy that all read one set of numbers is a shape  
  decision, and shape decisions cost more than code.
- A city builder grows faster than it can be drawn. The chunk cache draws  
  a 120 by 100 map at 60 FPS today; overlays and animated tiles are drawn  
  over it, and each has to stay off the per-frame allocation path.
- The rule that the simulation never touches Raylib is easy to state and  
  easy to break. A single `Raylib.GetFrameTime()` in the tick code makes  
  every test flaky.
- Determinism is cheap to keep and expensive to recover: one  
  `Random.Shared` call in the simulation makes saved cities irreproducible  
  and tests unreliable.
- Art is a hidden cost. The tile sheet and the tool icons are the  
  Micropolis art under the GPL, so CityLimits is under the GPL too; new art  
  has to be the owner's own work or GPL-compatible, and the owner may want  
  to redo what is here more than once.
- Everything here is one person's evenings. Estimates assume that.

## Revision history

| Date | Change | Summary |
|---|---|---|
| 2026-12-04 | minor | Kobe, phase 3: a zone type's own drawings, from one image in the template's grid packed into a sheet when the city opens, and its own palette icon; a missing or wrong image is named and drawn as the core zone. Kobe is 67% done. |
| 2026-12-04 | minor | Kobe's phase 3 settled with Tony Bark: one image a zone type in a fixed grid, levels and classes kept to the core zone's, the base game's houses, an optional icon, and phase 3 before phase 4. Art templates for each core zone added to the modding docs. |
| 2026-12-04 | minor | Kobe, phase 2: a palette tool for each zone type, in a row after the zones with its core zone's icon and a letter, as Tony Bark chose; strokes lay zone types at their price, refusing a type the definitions don't have. Kobe is 50% done. |
| 2026-12-04 | minor | Kobe, phase 1: zone types as data over the three core zones, on each zone's centre, saved as the city save's `zoneTypes` feature, and played as their core zone when missing. Tony Bark settled the type on the centre, types from code until phase 4's XML, and a small feature in the 2.0 save. Kobe is 33% done. |
| 2026-11-19 | minor | Kobe, phase 0: the command line moves to its own target on swift-argument-parser, keeping its options, its refusals of a repeated option, and its exit codes; the core logs through swift-log, which the game sends to stderr; and `CITYLIMITS_LOG_LEVEL`, read through swift-configuration, is the first debug switch. The 0.6.2xx band starts. 120 tests. |
| 2026-11-19 | minor | Tony Bark brought swift-argument-parser, swift-log, and swift-configuration forward to a phase 0 of Kobe, which now starts the 0.6.2xx band, and settled the debug mirror of `.clc` and `.scn` as JSON. Hakone's phases are renumbered 1 to 5. |
| 2026-11-19 | minor | Kobe planned with Tony Bark, as 0.6.2xx before Hakone, which moves to 0.6.3xx: residential, commercial, and industrial stay the engine's own, and zone types over them are data, each tile recording its type, sharing its core zone's demand and drawings, and falling back to its core zone when its mod is missing; the palette is built from them; and mod definitions, test scripts, and the scenario inside a `.scn` move to XML, read with `FoundationXML`, with XSD schemas. Hakone's second map layer becomes the zone types, not critical, since the core zone is the fallback. |
| 2026-11-19 | minor | Hakone planned with Tony Bark: `.clc` cities and `.scn` challenges at version 1, each the body of a Micropolis `.cty` followed by a CityLimits trailer of boxes with a critical flag and one checksum; maps stay 120 by 100; a `resume` box for running on step for step; test scripts and mod definitions JSON at version 1; the 0.5 formats no longer read; swift-argument-parser, swift-log, and swift-configuration approved. The port's forward compatibility review is done, as this plan. |
| 2026-11-12 | minor | The port to Swift, phase 5c: the C# projects, their packaging and CI, and the C# skills leave `main` for `legacy/csharp`, and CI builds and tests the Swift package on Linux. The port is complete; the forward compatibility review is next. 117 tests. |
| 2026-11-12 | major | 0.6 begins as the port to Swift, as Tony Bark chose: the C# build to `legacy/csharp`, the 0.5 formats only, Linux only for now, and play and the scenario editor as sessions over one screen rather than a loop with a mode flag. Ported and checked against the C# build through phase 5b; saving is held off while a disaster is under way, with "Saving disabled" on the ticker. Where Yokohama falls is left to Tony Bark. 117 tests. |
| 2026-10-28 | minor | Senri, N6d: the tornado and the monster, after Micropolis' sprites, each with a row on the Disasters tab and a scenario event, the helicopter chasing them, and the `menaces` feature. Micropolis' disasters are all in; N6 has the `--headless` change left. 969 tests. |
| 2026-10-28 | minor | Senri, N6c: planes, helicopters, and ships, after Micropolis' sprites, with air crashes and shipwrecks on the Disasters tab, scenario events for each, and the `vehicles` feature. 958 tests. |
| 2026-10-28 | minor | Senri, N6b: nuclear meltdowns, after Micropolis', and the radioactive ground they leave for decades, with a switch on the Disasters tab, a scenario event, and the `radiation` feature. 946 tests. |
| 2026-10-28 | minor | Senri, N6a: a Debug build keeps its settings beside itself, as Tony Bark asked. N6 takes in the rest of Micropolis' disasters, meltdown, aircraft and ships with their crashes, tornado, and monster, under the master switch with rows of their own, and no format's version moving. 938 tests. |
| 2026-10-28 | minor | Senri, N5b, closing N5: a neighbour's offer in a window of its own, a Neighbours page in the city panel where a deal can be broken after asking, the budget's deal line, and the neighbours' news in blue on the ticker. Senri has only N6, oversights, left. 937 tests. |
| 2026-10-28 | minor | Senri, N5a: four neighbours from the seed, connections read from the map's edges, roads and rail lifting demand, and power deals offered every six months, with a term, a yearly price, and a cost for breaking one; saved as `connections`, which 0.5.100 reserved and nothing is now. 937 tests. |
| 2026-10-28 | minor | Senri, N4b, closing N4: the city panel's Ordinances page, each ordinance a button with its rate and, under the pointer, what it does; the budget's ordinance line; and ordinance news on the ticker in blue, as Tony Bark chose, opening the page when clicked. 929 tests. |
| 2026-10-28 | minor | Senri, N4a: Tony Bark added ordinances, after SimCity 3000's, as N4, before neighbours, which become N5, with oversights N6. Ten ordinances, any enacted at any time, earn or cost money by population and nudge demand, crime, pollution, fires, power, or traffic; the city asks for the one it most wants each quarter. `ordinances.json` in definitions 2.2; saved as the `ordinances` feature. 928 tests. |
| 2026-10-28 | minor | Senri, N3: every window has a unified title bar, macOS-style, after Tony Bark's idea: a red close button, the title in the middle, and a toolbar for the settings' tabs and the help's pages, which frees the room the tabs took. Every window moves by it, the start menu's too. The city panel's title is the city's name, edited in place; other windows can turn that on, and none does yet. Help has an Editing scenarios page. 908 tests. |
| 2026-10-28 | minor | GitInfo counts every commit from 0.5.103, not only the game project's, as Tony Bark chose, bringing forward what was planned for 0.6, so a library-only change gets its own version. |
| 2026-10-28 | minor | Senri, N2, in one release as Tony Bark asked: power reaches the zones and buildings along a road without a line beside every street, roads using no capacity, and when it runs short the buildings nearest the plant keep power whole; and the stadium, seaport, and airport influence the land value, crime, or pollution around them, the base game setting its own: +20, -20, and -30 land value. `carriesPower` on road and rail, and `influences` on facilities, are definitions 2.1. Parks neither carry power nor have influences, as Tony Bark chose, after SimCity 3000's parks. 908 tests. |
| 2026-10-28 | minor | Tony Bark reordered Senri: N2 is influences and power along roads, as SimCity (2013) carries it, N3 the title bar and help page, N4 neighbours, with deals offered as SimCity 3000 offers them, after the title bar so their window has it, and N5 oversights. The Mac app stays signed ad hoc. |
| 2026-10-28 | minor | Senri, N1d, closing N1: packaging after Photocraft's, a shared setup and a script for each platform, building an AppImage and a `.tar.gz` for Linux, a zip for Windows, and an app for each kind of Mac, all carrying the .NET runtime; and `scenario --verbose`, listing each tile an action changed. 884 tests. |
| 2026-10-27 | minor | Tony Bark moved influences into Senri's N2: the stations' coverage made general, so facilities and parks raise or lower land value, crime, and pollution around them, with the base game setting its own values; roads, rail, and power lines stay out. N1 is down to packaging and `scenario --verbose`. |
| 2026-10-27 | minor | Senri, N1c: definitions are format 2.0, with services' strength and reach and new specs for the facilities, the infrastructure's prices, and the economy; `plants.json` is `power.json`, and still reads. The base game's spec files go in `common/` beside the settings, written by each new build and read before the mods; a mod's spec files may sit in folders. Disasters and terrain stay in code, as Tony Bark chose; a city keeps Micropolis' map size, and the map sizes goal becomes Yokohama's regions that scale up. `--headless` only reading `common/` goes to N4. 883 tests. |
| 2026-10-27 | minor | Senri, N1b: scenarios are format 3.0, 2.2's fields under the next major version, as every format rounds up with 0.5; every 2.x and 1.x file still reads. With Save for 0.4 on, the editor writes 2.2 with its city as 1.10, which 0.4.111 itself opened. Definitions move to 2.0 with the specs, where their contents change. 875 tests. |
| 2026-10-27 | minor | Tony Bark simplified a save's features to a list of names, with a part an older version doesn't know left out, and reserved `connections` for neighbours, which come in Senri's N2 after SimCity 3000, trading what the game already has. Yokohama becomes a region of player cities that meet at their edges, after Network Edition, SimCity (2013), and Cities: Skylines, its server first; land ownership and district budgets go. |
| 2026-10-27 | minor | Senri, N1a, the first of 0.5: city saves are format 2.0. A save names its features rather than counting minor versions, fills in any it leaves out, lists its mods by name rather than carrying definitions, and runs on the base game and the mods installed, saying when they differ. Save for 0.4, in the settings, writes 1.10 from the same model, which 0.4.111 itself opened. Tony Bark settled that the old writers last through 0.6, on the command line there, and go in 0.7; 0.5.101 drops nothing. 875 tests. |
| 2026-10-27 | minor | Happy Isle, P4: three built-in challenges made with the editor's machinery, Smokestack, Hard Times, and Aftershock, beside First Town; each grown on a seeded map, saved with its city, and lost when left alone. Happy Isle is complete, and with Kyoto, 0.4. 873 tests. |
| 2026-10-27 | major | Release lines, as Tony Bark set them: 0.5, Senri, is the first long-term line, kept on its own branch with ordinary patches; 0.6 is Yokohama's online play; 0.7 the next long-term line. Senri's N1 joins the save rework and the specs, rounds every format up to its next major, writes the old formats beside the new in 0.5.100 and drops them in 0.5.101, and takes in packaging. Happy Isle's new-city flow is checked off, its map size moved to Senri's terrain spec; P4 is its last item. Milestones from Senri on are named after Japanese places. 867 tests. |
| 2026-10-27 | minor | Tony Bark made Senri a small milestone of its own, between Kyoto and Yokohama: the unified title bar, the Editing scenarios help page, and packaging within that phase, and room for oversights before online play. Kyoto is complete. |
| 2026-10-27 | minor | Kyoto, K4: a scenario saves to the player's scenarios folder with its city beside it, a game's own as a copy, and then starts from that city; New starts one from a seed in the New City window, which New Game shares, with the seed's map and Generate. Drafts without goals are listed to edit. A saved city's start and money move while it is at its founding. Kyoto is complete, 867 tests. |
| 2026-10-27 | minor | Tony Bark swapped Yokohama's polish checklist for online play after SimCity 2000 Network Edition, hosted by a `CityLimits.Server` that starts from SimsCraft's oracles; the old polish items are dropped, and packaging for each platform, after Photocraft's, goes after K4 in Kyoto, so one release can go out before networking. Its checklist is a draft. Milestones from here are named after Japanese cities and towns. |
| 2026-10-27 | minor | Tony Bark dropped the city score from the roadmap, as from scenario goals: CityLimits rates a city by ideas of its own. Happy Isle is at 60%, with map size on the start screen and P4's challenges left. |
| 2026-10-27 | minor | Kyoto, K3: the scenario's details in a window of three columns, from the city panel's Edit scenario, with Apply and Cancel, checked through a new writer of scenario format 2.2; a seeded scenario's start year moves its city's founding, keeping what is built, as Tony Bark suggested. Scenarios are 2.2, with a disaster that repeats. Tony Bark asked for a New City window like the OLPC port's, for K4, and a Help page and a unified title bar after it. 861 tests. |
| 2026-10-27 | minor | Kyoto, K2b, added by Tony Bark: the Scenarios and Load windows show what is picked under their lists, the briefing or a city's stats beside a map of its city, and the Load window picks before it opens. A scenario's editor keeps the tool in hand when it goes back or starts over. After reading the OLPC port's scenarios, Tony Bark chose repeating disasters for K3, no city score as a goal, and our own challenges rather than importing Classic's, whose details are written into its code. 839 tests. |
| 2026-10-27 | minor | Kyoto, K2, as Tony Bark clarified it: a scenario is edited in the game itself, the view play uses, as SimCity began as a map editor turned into a game. The Scenarios panel's Edit opens its city paused, with everything free; playing tests it from a checkpoint, the scenario's actions, events, and goals running as for a player, and the Escape menu goes back to before play or starts over. K4's trying it came with it. The confirm panel wraps a long message. Kyoto is at 65%, 839 tests. |
| 2026-10-27 | minor | Kyoto, K1: `CityView` in the interface library holds the camera, the map's drawing and the overview, what moves on the map, and the stroke with its preview, for play and the editor to share; `GameLoop` keeps what input means, the bar, and the windows. Tony Bark's new plans moved the scenario's details into the city panel: its mods column is gone, a challenge's column (name, end, standing, disasters to come) takes its place, and a free city's panel is narrower. A city that starts later counts its age from its founding year, saved from 1.10 in a `founding` part an older version leaves out. An unfinished attempt at K1 and K2 by other agents was set aside. Kyoto is at 45%, 833 tests. |
| 2026-10-23 | minor | Kyoto's checklist, as Tony Bark settled it: K0 the buildings the alpha missed, K1 a shared city view, K2 editing a map from the Scenarios panel (free building, no terrain tools yet), K3 the scenario's details, and K4 saving it with its city as `.fcl` and trying it. K0 is in: a stadium, a seaport, and an airport, at Micropolis' sizes and prices, and Micropolis' demand caps with them, which hold a big city's residential, industrial, or commercial demand at zero until it has one. Saves are 1.9, with a `facilities` part an older version leaves out; scenarios are 2.1, with the three tools and counts; Micropolis' cities import them. The built-in scenarios' figures didn't move. Kyoto is at 33%, 28–50 h left in total, 828 tests. |
| 2026-10-23 | minor | Scenarios, P3: the start menu's Scenarios lists the challenges, the game's own and the player's, with unreadable files listed with why, and plays one: its strokes and disasters are made on their dates, checks are left out, random disasters follow the player's settings, and a seeded challenge runs on the base game's definitions, as Tony Bark chose. The city panel shows its goals, a pop-up gives the result at the end, and the city plays on. A challenge is saved with its city in a part of its own (save 1.8, ignorable and keepable). The demo-town fallback is gone: a scenario that can't be read fails with why. `first-town` is an example challenge. 28–50 h left in total, 803 tests. |
| 2026-10-23 | minor | The interface library: `Rendering/`, `UI/`, and the tools moved out of the game into `CityLimits.Interface`, as Tony Bark chose, so a scenario editor can share them; a pure move, with the start menu given the game's version. Tony Bark added Kyoto, the scenario editor, as a milestone, and settled the order: P3, then Kyoto, then P4's challenges made with it; and dropped the demo-town fallback, a relic of when only agents ran scenarios. 33–58 h left in total, 793 tests. |
| 2026-10-23 | major | Scenarios, P2: format 2.0, the scenario format's first major version, as Tony Bark asked, so players needn't know what a tick is. Times are dates, a month and an optional week; a scenario starts in a year of its own or from a saved `.fcl` or `.cl` city beside it; `events` strike disasters on dates whatever the switches say (`CitySimulation.Strike`); `goals` (population, funds, pollution, crime, traffic) are judged at `ends`, and the report says `won` apart from `passed`, so a lost challenge isn't a failed run. Format 1 files are still read; every built-in is rewritten in 2.0, with `zones-and-bulldozer`'s checks a step before its bulldozing moved to the year's last week. The report gains dates, events, and goals. 23–42 h left in total, 793 tests. |
| 2026-10-22 | major | Tony Bark marked CityLimits a beta: the version's base is 0.4.100, and the changelog sums up everything since 0.3.100. Polish begins with scenarios to play, in four phases Tony Bark settled (format 2.0 with dates, goals, and events; the start page; built-in challenges); P1 is in: a city can start in a later year, counted from 1900 in steps, so saves are unchanged. 27–48 h left in total, 764 tests. |
| 2026-10-22 | minor | Deadwood, D3, and with it Deadwood, is complete, as in Micropolis: floods (two disaster kinds in nine) rise from a shore, spread for 30 cycles over any land but a fire, and drain to bare ground, a flooded centre taking its whole building, as Tony Bark chose; earthquakes (one in nine) shake 300 to 1 000 tiles, wreck the outer tiles of buildings among them to rubble or their own fires, and shake the view. Micropolis' repair: plants and stations every 8 counts, hospitals and churches every 16, redraw holes of bare ground. Each disaster has a switch on the Disasters tab; an off disaster rolls as if it harmed nothing. A small movable pop-up with an Okay button, which Tony Bark asked for, says fullscreen waits for a restart. Hole logic moved to `World/Hazards.cs`. Saves move to 1.7 with floods a part of their own; scenarios to 1.3 for `Refused:Flooded`. Deadwood is at 100%; 16–30 h left in total, 758 tests. |
| 2026-10-22 | minor | Deadwood, D2, as in Micropolis: fire. A disaster roll each cycle (1 in 481 on Easy, a fire 2 times in 9) starts a fire on a building's outer tile; it spreads one visit in four to each side one time in eight, burns out sooner under fire coverage, leaves holes in buildings that are redrawn as they grow, and takes a building's furnished tiles when it reaches the centre, as Tony Bark chose; industry, plants, and stations explode, at once. The ticker reports fires and explosions in red, and, as Tony Bark asked after SimCity 3000, hints at zones out of an engine's reach, cut fire funding, and homes against the woods. The settings gain a Disasters switch on Gameplay and a Disasters tab with Fires, the player's and never a city's; the dice are rolled either way. Fullscreen now applies only at launch, after Tony Bark found going back to a window at runtime left a screen-sized window. Saves move to 1.6 with fire a part of its own and buildings written whole; scenarios to 1.2 with `disasters`, off by default. The new roll shifts every later one, so the demo town ends $4 richer. Deadwood is at 60%; 19–35 h left in total, 746 tests. |
| 2026-10-22 | minor | A detour before Deadwood's D2, at Tony Bark's request: a movable settings window with tabs, from the start menu or the Escape menu, holding fullscreen (a borderless window the size of the monitor) and autosave (now with Off), applied at once and written when it closes; the Escape menu becomes a single column of buttons with Save, Load, and Settings added. Fullscreen is now really saved, which the foundation's checklist had claimed. The disasters switch Tony Bark wants, a player's setting rather than a city's, comes with D2, when it has something to switch. 724 tests. |
| 2026-10-22 | minor | Deadwood, D1, as in Micropolis: pollution from industry, coal plants, and busy roads, every tile of a building counting as in Micropolis' core (Tony Bark's choice over the Java port), lowering land value and homes' worth and stopping homes above 128; crime from land value, density, and police coverage, taking 20 off land value above 190; messages above averages of 60 and 100; Pollution and Crime overview modes. Saves move to format 1.5 with two parts older versions may leave out or keep, and 0.3.106 opened one. Tony Bark settled Deadwood's phases: fire (D2, with SimCity 3000-style hints on the ticker), then floods and earthquakes (D3); no tornado, monster, or meltdown yet; no warnings before a disaster beyond fire's hints; Micropolis' free repairs. The built-in scenarios' and the headless town's coal plants moved up power lines out of their homes' pollution; small town's industry now holds back its neighbours. Deadwood is at 40%; 23–41 h left in total, 722 tests. |
| 2026-10-22 | patch | A save that kept a newer save's parts but fell back to this version opens again with them; before, the flat format refused it and the binary one dropped them. 0.3.100 to 0.3.102 got backports that open saves from 0.3.103 on, 0.3.100.1 to 0.3.102.1, on release branches, and a save from each is a fixture. 705 tests. |
| 2026-10-22 | minor | Radial, R3, and with it Radial, is complete, as in Micropolis: rail at $20 a tile, tunnels at $100, crossings with roads and lines, trips on road and rail alike with traffic only on roads, rail serving zones, each rail tile two road tiles of upkeep, crumbling underfunded rail, and the inadequate-rail message past 50 zones; the commuter train wanders the track, drawn by the game alone with its own generator, as Tony Bark chose. Saves move to format 1.4, with rail a part an older version can leave out, and scenarios to 1.1 for the Rail tool and count; a built-in `rail` scenario. Imports bring rail in as rail. The palette's buttons became switches and the number keys were dropped. Radial is at 100%; 28–50 h left in total, 697 tests. |
| 2026-10-22 | minor | An interface update of its own before Radial's R3, after Tony Bark's revised mock-up and SimCity 3000's ticker: the bar moves to the bottom, over a news ticker that never stops (white headlines, some reacting to the city and some flavour; yellow notices and the city's messages; red for disasters to come), replacing the notice line; the key hints become a movable help window behind a green question mark or F1; build results and refusals, and the Inspect tool's tile readout in place of its old panel, show beside the pointer in black on yellow; the ticker stands still while the city is paused; the palette and the overview move to the top corners; and the loading screen's phrases scroll like the ticker. 673 tests. |
| 2026-10-22 | minor | Radial, R2, as in Micropolis: the scan shows each road light traffic from 64 and heavy from 192, drawn over the map from the sheet's four-frame animations at Micropolis' pace; a road that showed heavy traffic counts twice toward upkeep, which leaves the demo town $6 poorer after two years; the year's traffic average reports jams above 60; and the overview gains a Traffic mode, its buttons in two rows. Saves move to format 1.3. Radial is at 75%; 34–60 h left in total, 657 tests. |
| 2026-10-22 | minor | An update of its own before Radial's R2, settled with Tony Bark: from 0.3.103 a newer save opens in an older version when every part it doesn't know is ignorable, by a parts list each save carries with two flags a part, as PNG does, and the keepable parts are written back in their own format; saves move to format 1.2 for the list. Autosaves follow their city's format. Each setting falls back on its own, so one bad value keeps the rest. 640 tests. |
| 2026-10-22 | minor | Radial, R1: the traffic map, as in Micropolis. A trip that arrives lays 50 on each road tile it remembered, on 2 by 2 blocks, capped at 240 always (Micropolis caps only one time in six; Tony Bark chose always), and phase 10 fades it. Saves move to format 1.1 with a `traffic` section and a `TRAF` chunk; 1.0 saves upgrade to quiet roads. The headless run logs the busiest road. Traffic has no effect until R2. Radial is at 50%; 38–67 h left in total, 626 tests. |
| 2026-10-22 | minor | Radial begins, phase R0, settled with Tony Bark: saves, scenarios, and mod files carry major.minor format versions (a minor version only adds; each new Micropolis edition takes the next), every JSON format reads through source-generated code with reflection-based JSON off in the game and tests, Core is trim-analysed, and `docs/schemas/` holds JSON Schemas generated from the readers and checked by a test. Radial's checklist becomes R0 to R3, rail included, and the congestion item is dropped. Radial is at 25%; 41–72 h left in total, 618 tests. |
| 2026-10-21 | major | Tony Bark marked CityLimits an alpha: the version's base is 0.3.100, and the changelog sums up everything since 0.2.100. Every row of the alpha gate passes. Traffic, Deadwood, the city score, and polish are left; 40–70 h in total. |
| 2026-10-21 | minor | Saving, S5, and with it saving, is complete: Micropolis' and SimCity Classic's `.cty` files in the Cities folder are listed and imported, never written. Tiles come in by Micropolis' tile numbers, with the owner's approval, and buildings whole from their centres; what CityLimits doesn't have yet becomes bare ground, as the owner chose, and is listed. The date, money, tax, funding, populations, demand, and history come across, the seed is made from the file, and power is traced at once. Bridgeport is a fixture in `.cty` too, made by a writer that lives only in the tests. 40–70 h left in total, 599 tests. |
| 2026-10-21 | minor | Saving, S4: autosave every 15 minutes of play, counted only while the city runs, to `Joffburg (autosave).cl` beside the city's own file, skipped when the city is as it was last saved. `AutosaveSlots` in the settings keeps one or two, the newer replacing the older. Load Game marks autosaves, and saving a city opened from one goes to its own file without asking. 43–76 h left in total, 571 tests. |
| 2026-10-21 | minor | Saving, S3: the binary city format, `.cl`, after Micropolis' city files: a header, then tagged chunks with CRC-32 checksums, the map as a 16-bit word a tile, column by column, and the other sections written field by field from the same model as `.fcl`. An unknown chunk is skipped and noted; a damaged one refuses the file. Ctrl+S writes `.cl` unless a city came from `.fcl`, and Load Game lists both. Bridgeport, a city the owner built, is a test fixture in both formats. 45–79 h left in total, 566 tests. |
| 2026-10-21 | minor | Saving, S2c: cities save and load. A save holds everything that affects the steps to come, the cycle's half-done figures included, so a city saves at any step, even paused, and runs on exactly as it would have; a test runs a saved and a loaded town in step for two years. The flat city format, `.fcl`, is one JSON file with the map as rows of characters, read strictly. Ctrl+S saves under the city's name, asking before replacing another city's file; Load Game and Ctrl+O list the saved cities; leaving a city with unsaved changes asks first. The save-and-load checklist item is done, Happy Isle is at 50%, and every row of the alpha gate passes; calling it alpha is the owner's call. 47–83 h left in total, 551 tests. |
| 2026-10-21 | minor | Saving, S2b, a phase the owner added: a click on the city's name opens the city panel, paused and movable, with the name to rename on Enter, the city at a glance (date and age, population, demand, funds and tax, this year's and last year's cash flow), the mods in the order applied, and the seed, which a click copies. The owner swapped the new phase in ahead of the save model, which becomes S2c; the rows below use the new letters. The budget, demand, and city panels share `IMovableWindow`. 51–90 h left in total, 513 tests. |
| 2026-10-21 | minor | Saving, S2a, with the start menu folded in at the owner's request: after the owner's mock-up of loading, start, and game, the window opens on a loading screen and a start menu (New Game, Load Game dimmed until S2c, Quit). New Game names the city and takes a seed, Escape in a city opens a menu that leads back, and clicking the name in the bar renames the city. The play button turns blue. The legal section of AGENTS.md was reframed with the owner beforehand. 52–92 h left in total, 513 tests. |
| 2026-10-21 | minor | The owner settled how cities are saved: one save model and three formats (`.cl`, CityLimits' binary form after Micropolis' layout with its own chunks; `.fcl`, the same as flat JSON; and `.cty` import only), saves under Documents with no file dialog, the cycle's half-done figures saved so a city saves at any moment, and autosave every 15 minutes, skipped when nothing changed. S1 is done: `GameFolders` puts the settings in the per-user config folder and mods and saves under `Documents/CityLimits`, keeping a writable copy with settings beside it portable. Before, an AppImage could never save its settings. Mods move, which the modding guide now says. Saving grows to 14–26 h; 54–96 h left in total, 500 tests. |
| 2026-10-21 | patch | At the owner's request, the budget and demand panels are windows the player drags by their titles, which remember where they were left and stay on the screen, and the demand panel leads with a chart of plain lines for R, C, and I over the ten years of demand history the city now keeps. No milestone moves; 491 tests. |
| 2026-10-21 | minor | Happy Isle, ahead of saving, as the owner chose, since it is cosmetic: the top bar follows the owner's mock-up in `docs/design/`. It has a pause and play button, the month, speed buttons that fill up like a meter, the city's name (`CitySimulation.Name`, "CityLimits" until saves can name it), an R, C, I meter, the funds, and the population, with the steps and the frame rate on the right. The meter opens a demand panel, a liberty the owner chose since Micropolis has only the meter: each demand against its limit, what moved it, and the census behind it. The held tool's name and the mouse position leave the bar; the palette's header still names the tool. The panels item notes power as the overview's mode. 489 tests. |
| 2026-10-21 | minor | Joffburg, phase J4, and with it Joffburg, is complete: the overview map, as in Micropolis, shows the whole city in the top-right corner with the main view outlined, moves the view where it is clicked or dragged, and switches between the city, power, fire and police coverage, land value, and population density. The owner chose the overview and its modes. The alpha gate's read-the-city row passes; 46–82 h left in total, 481 tests. |
| 2026-10-21 | patch | The owner settled the power-demand item: demand follows the grid, every zone and line tile drawing power whether anyone lives there or not, as in Micropolis (a coal plant carries about 50 zones), not population. The item is reworded and checked off; Joffburg is at 80%, with the power overlay left. 48–86 h left in total. |
| 2026-10-21 | patch | Housekeeping, at the owner's request: the current focus is put in order (the power overlay, saving, traffic, then crime, pollution, and disasters), Happy Isle's palette and HUD are checked off (33%), Joffburg's and Kowloon's notes and the critical path are brought up to date, and the ranked list gains traffic. 49–88 h left in total. |
| 2026-10-21 | minor | Joffburg, phase J3c, and with it J3, services, is complete: hospitals and churches, as in Micropolis, one of each needed for every 256 residents; an empty residential zone becomes one a time in four when it would grow, and one too many turns back now and then. The owner chose to fix Micropolis' quirk that loses a hospital when both are needed. The modding doc is now `docs/modding/`, a player's guide and `tuning.md`, and AGENTS.md says how docs are written. 481 tests. |
| 2026-10-21 | minor | Joffburg, phase J3b: parks, as in Micropolis: $10 a tile, laid as a rectangle on clear ground or rubble, never trees; woods or, one time in five, a fountain, chosen from the tile's place as the owner chose. A wooded park adds to land value as trees do; a fountain counts as built. The services checklist item is done; Joffburg is at 60%. 470 tests. |
| 2026-10-21 | minor | Joffburg, phase J3a: police and fire stations, as in Micropolis: 3 by 3, $500 and $100 a year, a `ServiceSpec` a mod can change in `services.json`. Each adds its funding effect to its 8 by 8 block, halved without power or a road, and the maps are smoothed at phases 13 and 15; coverage acts on crime and fires in Deadwood. The budget pays their upkeep, and the city asks for stations past 60 people and for their funding below 70%. A plant now has power from the moment it is placed, and an unpowered station blinks the bolt. The owner chose parks' look by position and fixing Micropolis' hospital-then-church quirk. 462 tests. |
| 2026-10-21 | minor | Joffburg, phase J2b, and with it J2, taxes and the budget, is complete: the budget panel shows the year as it stands, last year, and the tax rate and funding with buttons to change them. It opens by itself when a year's upkeep outran its taxes or funding was cut, saying why, and with B or a click on the funds; the game pauses while it is open. The funds show red below zero. Joffburg is at 40%; 444 tests. |
| 2026-10-21 | minor | Joffburg, phase J2a: taxes and upkeep, as in Micropolis, with its numbers taken by the owner's leave. Each count estimates the year and sets a 48th aside; the year is settled into the treasury, which can go below zero. Taxes come from population and average land value at the tax rate; roads cost 0.7 a tile, a bridge five tiles, and stations $100, at their funding levels, roads paid first. The tax rate pushes demand, underfunded roads crumble, and the city warns of high taxes and underfunded roads. The owner chose a panel that pauses the game, opens itself on a deficit or a cut, and opens with B or the funds. 443 tests. |
| 2026-10-20 | minor | Joffburg, phase J1d, and with it J1, power, is complete: the tool palette is laid out as Micropolis', a header with the name and price of the tool under the pointer or the held one, over centred rows of icon buttons in Micropolis' order, with the held tool's highlighted icon. The number keys still pick tools. A missing icon now falls back to a labelled box, as it was meant to: `GameAssets.IconFor` never returned null. 417 tests. |
| 2026-10-20 | minor | Joffburg, phase J1c: the power grid, as in Micropolis. The scan counts plants and gives each zone its power, kept on its centre; phase 11 traces power from the plants through lines, zones, and plants until their pooled capacity (700 tiles coal, 2 000 nuclear, every plant counted) runs out. An unpowered zone scores -500 and never grows. The city sends brownout, blackout, and need-power messages; the game blinks a lightning bolt over unpowered zones and the readout says "no power". Plant prices and capacities move into a `PlantSpec` a mod can change in `plants.json`, and scenario tile checks gain `powered`. Every built-in scenario and the headless demo town gain a coal plant. Joffburg is at 20%; 61–105 h left, 417 tests. |
| 2026-10-20 | minor | Joffburg, phase J1b: power lines, as in Micropolis. $5 a tile and $25 under water, strung in a straight line; under water only from something beside it that carries power, as a bridge needs a road. A line over a straight road, or a road over a straight line, makes a road-and-line tile that joins roads only along its road and lines only along its line. Lines join zones and plants, and the bulldozer clears them for $1. 397 tests. |
| 2026-10-20 | minor | Joffburg begins, phase J1a: coal and nuclear power plants, 4 by 4 at $3,000 and $5,000, as in Micropolis, placed one at a time centred on the pointer and knocked down through their centre. `Footprint` generalises the zone's 3 by 3 layout to any size. The plan, from the owner: services follow Micropolis, the budget is always automatic and opens only when spending outpaces income, and the palette takes Micropolis' layout. No milestone moves yet; 375 tests. |
| 2026-10-20 | major | Neat Map is complete, and with it step 5 and the whole baseline refactor: the terrain is laid out as in Micropolis, on its 120 by 100 map. One map in ten is an island; the rest have two wide rivers and a narrow one, and up to ten lakes. Woods are scattered and thinned, and shores and wood edges are drawn from the sheet's edge tiles, chosen from the ground beside each tile. Rock is gone. The built-in scenarios move onto the new map. The version becomes 0.2.100. The focus moves to Joffburg; 64–110 h left, 360 tests. |
| 2026-10-20 | patch | The land value, pollution, and disasters milestone is renamed from Bad News to Deadwood, another of the cities Micropolis ships with, like the other milestones' names. No change to its scope. |
| 2026-10-20 | major | Kowloon is complete, and with it step 4 of the baseline refactor: zones grow and decline as in Micropolis. Each zone takes trips, and demand plus its worth against a roll decide each step; residential zones grow houses and then buildings where they cluster, commerce is held to what land value carries, and zones without a road decline. Land value comes from distance to the city's centre and nearby trees and water, and population density from the zones around. A new built-in scenario, `small-town`, grows twelve zones for ten years. The alpha gate's growth row passes; 70–120 h left, 343 tests. |
| 2026-10-20 | patch | Step 4d: zones' trips, as in Micropolis. A trip sets out from the first road along a zone's edge and drives up to 30 road tiles, picking its way with the seeded generator, looking for a zone of a kind the zone's spec lists, which a mod can change. Growth uses trips from 4e. 76–130 h left, 331 tests. |
| 2026-10-20 | minor | Step 4c: the census and demand, as in Micropolis. The scan counts each zone's population, the census is recorded monthly with ten years of history, and residential, commercial, and industrial demand move every second count from employment, births, and the market. The HUD shows the population and an R, C, I demand panel; the headless run logs both monthly. Kowloon is at 75%, 79–135 h left, 319 tests. |
| 2026-10-20 | minor | Step 4b: zones keep their state as Micropolis does. A residential zone grows up to 8 single houses on its outer tiles, then a building; buildings have 4 levels (5 for commercial) in land-value classes, drawn from the sheet, with each level's population in the zone's spec, which a mod can change. Growth still comes on a flat chance until 4e. Kowloon is at 63%, 82–140 h left, 312 tests. |
| 2026-10-20 | minor | Step 4 begins with zones as data: a `ZoneSpec` holds each zone's name and price, the base game's definitions are JSON read by the same loader as a mod's, and data mods in `Mods/` change them, checked first and skipped whole when broken. Scenarios run on the base game. `docs/modding.md` is the guide. 295 tests; no milestone moves until growth lands. |
| 2026-10-20 | minor | Scenarios, phase 1: `CityLimits.Core/Scenarios/` reads and checks scenario files, runs them deterministically, and reports in a versioned JSON format; `citylimits scenario` runs one by id or file with `--json`, falls back to the demo town when one can't be loaded, and exits 0 to 3. Three built-in scenarios (`demo-town`, `bridges`, `zones-and-bulldozer`) run as tests. Kowloon is at 50%, 85–145 h left, 278 tests. |
| 2026-10-20 | patch | The scenario spec is revised for the Micropolis baseline: actions are tool strokes (`tool`, `from`, `to`) shaped and priced as in the game, ticks are phases (64 a month, 768 a year), zone checks read the zone's centre, counts give zones for the three zone kinds, and the example is the demo town, checked against the engine. Scenarios, phase 1, can now be built. |
| 2026-10-20 | minor | Step 3 of the baseline refactor: time runs as in Micropolis. A tick is one phase of a 16-phase cycle; phase 0 moves the calendar on by a 48th of a year, from January 1900, and phases 1 to 8 scan the map in bands. A month takes 16 seconds and a year about 3 minutes at Normal, with Fast and Super fast at 5 and 50 times that. The headless run defaults to a year. Kowloon is at 38%, 91–155 h left, 219 tests. |
| 2026-10-20 | major | Step 2 of the baseline refactor: Line City meets Micropolis. Roads bridge water at $50 a tile from a road beside them; zones are 3 by 3, laid as a grid, served by a road along their edge, and drawn from the sheet with their buildings; the bulldozer costs $1 a tile, refunds nothing, and knocks a zone down to rubble through its centre; a tool clears trees and rubble for $1. The palette is sized to its text and picks a tool when clicked, instead of building on the map under it. Line City is complete again (100%), 97–165 h left, 201 tests. |
| 2026-10-20 | minor | Step 1 of the baseline refactor: tools are strokes. Pressing starts a `BuildStroke`, dragging stretches it (roads in a straight line, other tools in a rectangle), the map previews its tiles and its total cost, and releasing applies it all at once or refuses it whole. Escape cancels. The per-tile rules and prices are unchanged until step 2. Line City is at 50%, 107–181 h left, 170 tests. |
| 2026-10-20 | major | The Micropolis baseline: the owner set the first goal as an engine that plays like Micropolis, with creative liberties later. A comparison with the Java port found that tools, roads, zones, the bulldozer, growth, time, and terrain were built to other rules. Neat Map (83%) and Line City (38%) reopen, Kowloon gains the calendar and cycle (25%), and the focus becomes the five-step refactor, starting with tool strokes. The map becomes 120 by 100, Micropolis' size, with the terrain step. 113–191 h of work left in total. |
| 2026-10-20 | patch | The map is drawn from a chunk cache: `TileMap.TileChanged` reports each changed tile, `MapChunkCache` redraws only the 32 by 32 tile chunks that changed, and a frame draws the visible chunks. It falls back to tile-by-tile drawing when render textures can't be made, and both give the same pixels. 152 tests. |
| 2026-10-20 | patch | Roads are drawn from the tile sheet: `RoadNetwork.ConnectionsAt` tells which sides of a road join another, and `TileAtlas` turns that into the sheet's straights, corners, junctions, and crossroads. The hand-drawn road shapes are gone. The owner decided that zones become 3 by 3, like Micropolis, at $100 a zone, centred on the click, one per click, and refused unless all nine tiles are clear; that work is next. |
| 2026-10-20 | patch | Groundwork for scenarios, phase 1: the default map size moves into `CityLimits.Core/World/MapSize.cs`, `ExitCodes.ChecksFailed` (3) is added, and `scenario --json` moves the log to stderr. Kowloon's checklist item stays open until the runner lands. |
| 2026-10-20 | minor | `--headless` is a global flag again, not a `headless` command: `citylimits --headless` runs the city with no window, any command can declare that it supports the flag, and the dispatcher refuses it for one that doesn't. Scenarios need the flag until they can open a window, so a script written now keeps its meaning later. 140 tests, no milestone moves. |
| 2026-10-20 | minor | Scenarios join Kowloon: [docs/scenarios.md](./scenarios.md) specifies phase 1, a read-only, deterministic run from a file, with timed build actions, checks, and a versioned JSON report, for players' challenges later and for debugging now. It is ranked first because it is how population and demand will be watched as they are built. Kowloon is at 29% with 21–35 h left, and 58–107 h are left in total. |
| 2026-10-20 | minor | The command line is strict: every option is checked, and a bad one is refused with exit code 2 instead of being ignored. The `play` command is gone, because the game is what runs with no command, and the old `--headless` flag points to the `headless` command. `scenario` refuses to report success for work it does not do. 133 tests, no milestone moves, and the focus stays on Kowloon. |
| 2026-10-20 | major | Line City is complete: the tools change the world. Roads can be drawn and bulldozed, land can be zoned by dragging, the city charges for the work and refuses what it cannot pay for, the bulldozer gives half the money back, and a zoned tile that touches a road grows a building drawn from the tile's own state. 52–97 h of work left in total, and the focus moves to Kowloon. |
| 2026-10-20 | major | Neat Map is complete: the terrain is drawn from a tile sheet loaded once at startup, the tile under the mouse is highlighted and read out, the tool palette shows the icon of each tool, and the game can be run with no display and logged to the console. 64–117 h of work left in total, and the focus moves to Line City. |
| 2026-10-20 | major | New Dullsville is complete: the solution, the core library, the tests, a resizable "CityLimits" window, a fixed timestep, pause and 1x–3x, a camera that pans, zooms, and clamps, a tool palette, and settings that survive a session. Neat Map is at 60%: the tile grid, the seeded terrain, and the terrain on screen are in. 68–125 h of work left in total. |
| 2026-10-20 | minor | The solution, `CityLimits.Core`, and `CityLimits.Tests` are in. New Dullsville moves to 20%: the projects exist, but the test project is not wired to the core library and the game project's folders are not created yet. 13–21 h left in New Dullsville. |
| 2026-10-20 | major | First CityLimits roadmap: an alpha gate around a playable little city, nine milestones (New Dullsville to Yokohama) from foundation to release, a ranked list of the next work, and estimates. The project is a Raylib-cs window that draws "Hello, world!", so every row is open. |
