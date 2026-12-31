# Project Guidelines for Coding Agents

## Project structure

CityLimits is a SimCity-style city builder by Tony Bark, written in Swift with [raylib-swift](https://github.com/tonytins/raylib-swift) and [Hudini](https://github.com/tonytins/Hudini). It takes its simulation from [Micropolis](https://github.com/SimHacker/micropolis/), the open source SimCity Classic, under the GPL. CityLimits is not bound by Micropolis' design: where the two disagree, CityLimits' own decisions win. See [the roadmap](docs/ROADMAP.md) for where it's going.

This file holds the rules every change follows. Read the guide for the work at hand rather than all project documentation.

| Working on | Read |
| --- | --- |
| Finding where something lives or understanding a subsystem | [docs/architecture.md](docs/architecture.md), [Project structure](#project-structure), then [REVIEW.md](REVIEW.md) |
| Building or verifying a change | [Build and test](#build-and-test) |
| Save, scenario, definition, or format work | [docs/saving.md](docs/saving.md), [docs/city-file.md](docs/city-file.md), [docs/scenarios.md](docs/scenarios.md), and [REVIEW.md](REVIEW.md) |
| Interface, layout, input, or drawing | [Interface](#interface), [Swift and raylib](#swift-and-raylib), and [REVIEW.md](REVIEW.md) |
| The server, a region's folder, the network, or the agent | [docs/server.md](docs/server.md), [docs/network.md](docs/network.md), [docs/agent.md](docs/agent.md) |
| Trying something out in a running city, or adding a command | [docs/console.md](docs/console.md) |
| Headlines, advice, petitions, or anyone in the city | [docs/verse.md](docs/verse.md) and [Game](#game) |
| Roadmap, release, or documentation status | [docs/ROADMAP.md](docs/ROADMAP.md), [docs/scorecard.md](docs/scorecard.md), and [Keeping docs current](#keeping-docs-current) |

CityLimits is nine Swift packages side by side in `src/`, each depending by path on those before it: `citylimits-files/`, the files cities are kept in, with no simulation; `citylimits-converter/`, a program that turns one kind of them into another, over the files alone; `citylimits-content/`, what's in the game that isn't code, and where to find it; `citylimits-core/`, the simulation, which needs no window; `citylimits-network/`, what both ends of a connection share; `citylimits-scripts/`, mods' scripts in Lua, over the core alone, which the server and the game run; `citylimits-server/`, the server for online play; `citylimits-client/`, the game, which hosts with the server; and `citylimits-agent/`, which watches a region, over the core and the network alone, with only its tests using the server. The root is no package itself: it holds what they share, such as the version, the docs, and the packaging.

In `src/citylimits-files/`:

- `Sources/CityLimitsFiles` holds the city and challenge file, its boxes and their fields, its JSON, and the Micropolis city it starts with, described in [docs/city-file.md](docs/city-file.md), and what a photo of a city says of it, described in [docs/saving.md](docs/saving.md#photos). It knows what a file holds and nothing of what it means to a city: that's the core's `Saving/`. It depends on no other package, and the core passes on its `JSON` and `FormatError`.
- `Tests/CityLimitsFilesTests` covers it, and holds the page and the schema to the code's own list of fields.

In `src/citylimits-converter/`:

- `Sources/CityLimitsConverter` is the program, `citylimits-converter`, which turns one kind of city or challenge file into another, and those from 0.6 and 0.7 into today's, by moving what they hold. `EarlyFile.swift` is the only code that knows the early ones, whose examples are in its tests' `Fixtures/`. Anything that has to open a city belongs in the game.
- `Tests/CityLimitsConverterTests` covers it and its command line.

In `src/citylimits-content/`:

- `Sources/CityLimitsContent` holds the game's content in its `Resources/`, and depends on no other package. `Common/` is the base game's numbers, words, and art, [a folder for each part](src/citylimits-content/Sources/CityLimitsContent/Resources/Common/README.md), laid out as mods are and read by the same code. `Scenarios/` and `Cities/` are the built-in ones, and `Text/` the `.cst` tables. `GameContent` says where each is, and `ResourceFolder` finds a target's files. What they mean is for whoever reads them, mostly the core.
- `Tests/CityLimitsContentTests` checks that everything is where it says.

In `src/citylimits-core/`:

- `Sources/CityLimitsCore` holds the world and the simulation: plain Swift with no raylib, no window, and no clock. It logs through swift-log's API, and the program it runs in decides where the log goes. Change the game in the content's `Resources/Common`, not in Swift; `CityDefinitions.engine` has Micropolis' numbers for when the files are missing, and needn't follow them.
- `Sources/CityLimitsText` looks up the game's text in the content's `.cst` tables, those in `Resources/Text` and the ticker's in `Resources/Common/news`, described in [docs/text.md](docs/text.md), and puts the city's news, messages, and tiles into words.
- `Sources/CityLimitsCommands` holds the command line, on swift-argument-parser: the headless run, the scenario command, and making a challenge of a scenario, which need no window, and the debug switches, read through swift-configuration.
- `Tests/CityLimitsCoreTests` covers the core and the command line, and `Tests/CityLimitsTextTests` the text and its tables.

In `src/citylimits-client/`:

- `Sources/CityLimits` holds the game: the window, the sessions, and the drawing. `Play/CityScreen.swift` is the city on the screen that the sessions share; `Play/PlaySession.swift` and `Edit/EditorSession.swift` are the sessions, with `Land/LandSession.swift` for shaping the land before a city is on it, `Region/RegionSession.swift` for joining a region over a network, and `Region/HostSession.swift` for hosting one, which share `Region/RegionPlay.swift`, the city a player has open in it, their own or one they're visiting; `Windows/` the windows, and `Resources/Interface/` their UIScript documents.
- `Sources/CreditsGenerator`, run by `Plugins/CreditsPlugin` in each build, writes who worked on the game from its Git history, for About CityLimits. The licences it shows are in `Resources/Licences`, gathered by [a script](packaging/README.md#the-licences).
- `Tests/CityLimitsTests` covers what can be tested without a window: the interface documents, read as the game reads them, how people and agents are marked, and the credits and licences.

In `src/citylimits-network/`:

- `Sources/CityLimitsNetwork` holds what both ends of a connection share: identities, invites, the handshake, sealed lines, the protocol inside them, and the connections that carry them, with the player's side, `RegionClient`, and `RegionLink`, which keeps it connected for the game. It's described in [docs/network.md](docs/network.md).
- `Tests/CityLimitsNetworkTests` covers it, with conversations recorded in `Conversations/`.

In `src/citylimits-server/`:

- `Sources/CityLimitsServer` holds a region of cities, the folder it's kept in, the lines of JSON that drive it, and the host who lets players in, described in [docs/server.md](docs/server.md). It's a library, and `HostedRegion` is how the game hosts with it.
- `Sources/Main` is the program, `citylimits-server`.
- `Tests/CityLimitsServerTests` covers the region, the host and its players, and the program, a region stopped at every point among them.

In `src/citylimits-agent/`:

- `Sources/CityLimitsAgent` holds an agent that watches a region and tells what it sees as JSON, to scripts and, over MCP, to an AI model, described in [docs/agent.md](docs/agent.md). What players or a host wrote goes under `fromPlayers` and nowhere else, errors included.
- `Sources/AgentMain` is the program, `citylimits-agent`.
- `Tests/CityLimitsAgentTests` hosts a region and runs the command line against it.

In `src/citylimits-scripts/`:

- `Sources/CityLimitsScripts` runs a mod's script beside a city, in Lua, with Nightwing. `CityScript` tells one what happens and gets back orders, and `CityScripts` runs a city's, described in [docs/modding/scripts.md](docs/modding/scripts.md). No Lua goes in the core.
- `Tests/CityLimitsScriptsTests` covers it, scripts that never end or ask for nonsense among them.

At the root:

- `docs/` holds the documentation, and `packaging/` the scripts that build the packages players download (see [its readme](packaging/README.md)).

### The port from C#

As of 0.6, CityLimits is written in Swift, ported from C#. The C# build lives on the `legacy/csharp` branch, where it stays as it was at 0.5 (Senri), with its projects, packaging, and CI; look there for how the C# did something.

- Port what the game does, not how the C# did it. The C# threaded a scenario editor flag through the game loop and its menus; the Swift build doesn't.
- The Swift build should play like the C# one, but it doesn't have to match it tick for tick. Where a match comes cheap, as with the random numbers, keep it.
- It reads and writes city saves version 1, as 0.8 finished it; `citylimits-converter` makes that of one from 0.6 or 0.7. A challenge is a `.scn`, version 1, its city and its XML in one file. Test scripts and definitions are XML, version 1. 0.5's formats (city saves 2.0, scenarios 3.0, definitions 2.x) aren't read from 0.7: 0.6 reads them and saves the new ones. Meeting one, the game says so, and never skips it in silence.
- It runs on Linux and macOS 15 or later. CI builds and tests it on Linux only, so say when a change was tried on one and not the other. raylib-swift hasn't been built on Windows yet.

## Build and test

```sh
swift build --package-path src/citylimits-client   # the game and the core; must build with no new warnings
swift test --package-path src/citylimits-files     # the files' tests
swift test --package-path src/citylimits-converter # the converter's
swift test --package-path src/citylimits-content   # the content's
swift test --package-path src/citylimits-core      # the core's, nearly all of them
swift test --package-path src/citylimits-client    # the game's own tests
swift test --package-path src/citylimits-network   # the network's
swift test --package-path src/citylimits-server    # the server's
swift test --package-path src/citylimits-agent     # the agent's
swift test --package-path src/citylimits-scripts   # the scripts'
swift run --package-path src/citylimits-client     # open the window and look at it
```

The command line needs the game's name before its arguments, or SwiftPM takes them as its own. From `src/citylimits-client/`:

```sh
swift run citylimits --headless --ticks 768        # run a city for a year with no window and read the log
swift run citylimits scenario list                 # the built-in scenarios
swift run citylimits scenario demo-town --headless # run one; --json for its report, --file for your own
```

`citylimits-converter` turns one kind of city or challenge file into another, described in [docs/saving.md](docs/saving.md#a-city-as-json):

```sh
swift run --package-path src/citylimits-converter citylimits-converter Joffburg.ctyx Joffburg.ctyf
```

The build must finish without new warnings, and every package's tests must pass; none includes another's. Each package but the files' and the content's, which have no dependencies, has a `Package.resolved`: keep a dependency they share at the same version in all of them. Passing tests do not prove the game works.

A test fails because something is broken, not because a number was changed on purpose. Don't write one that holds two things equal when they're meant to change apart, such as the base game's files and the fallback in Swift: check that each works.

- Run the headless city or a focused scenario when a change affects simulation, saves, scenarios, or command-line behavior.
- Run the game when a change affects what it does or how it responds. Passing tests do not show that a screen works.
- Look at a graphical change as [Visual Checks](#visual-checks) says.
- Report checks that ran and anything important that could not be checked. Do not turn an unchecked test into a completed result.

A scenario is the way to check a mechanic without a window: a seed or a saved city, scripted strokes, disasters on set dates, and checks along the way, described in [docs/scenarios.md](docs/scenarios.md). It exits 0 when every check passes, 1 when it couldn't run, 2 for a wrong command line, and 3 when a check failed. A scenario doesn't stand in for playing: it can't show how a screen looks or whether the city is fun.

The command line lives in `CityLimitsCommands`, so tests run it as a script does; the game only opens the window when that's what was asked for. It keeps its exit codes whatever the parser would choose, and its run log, the lines a headless run or a scenario writes, is its own output, not swift-log's.

Debug switches are environment variables, read through swift-configuration, for people working on the game, never for players, whose choices live in `settings.json`. `CITYLIMITS_LOG_LEVEL` sets how much swift-log's log says, on stderr: `trace`, `debug`, `info` (the default), `notice`, `warning`, `error`, or `critical`. `CITYLIMITS_UI_SNAPSHOT` names a file the game writes what its screen shows to, described in [Checking the interface](#checking-the-interface).

The game has a [developer console](docs/console.md), opened with Ctrl+Shift+C in a city: `status` says how the city is, and after `testingcheats true`, `funds`, `rating`, `disaster`, and `run` set up what would take years to play to. A check types in it with `xdotool` and reads the replies in the snapshot below.

### Checking the interface

A scenario covers the simulation; the interface is checked by running the game. With `CITYLIMITS_UI_SNAPSHOT=path/screen.json` set, the game writes what its screen shows to that file, as JSON, each frame it changes, so a check under a virtual display, as [Visual Checks](#visual-checks) runs, reads where a control is by its name and clicks it there with `xdotool`, as a person would. The game never reads the file: it isn't a way to drive the game, and nothing should be added to make it one.

- `version` is 1, and a reader skips keys it doesn't know. `frame` counts the session's frames, and only moves in the file when the screen has changed, so a check waits for it to move after a click. `session` is `mainMenu`, `land`, `play`, `editor`, `region`, or `host`.
- `windows`, back to front, each with its `title`, place, `front`, `minimized`, and `modal`, `over` when it waits on top of another, which is that one's place in the list from 0, and its `controls`: the close button, the title, toolbar items, sidebar rows, and menus, then the document's controls.
- `panels` around them, by name: `mainMenu` (its items, with its `name` and `version`), `tools` (with the open row's tools, named as the tool is, or a zone type or a mod's building by its id, or the camera's `takePhoto` and `photoAlbum`; a locked one is `disabled`. The building shelf also has `tab.all`, `tab.power`, and so on, `tab.service.` and its id for a public service, `tabsBack` and `tabsForward` when there are too many, and `closeShelf`), `status` (with `pause`, `play`, `speed.normal`, `speed.fast`, `speed.superFast`, and `population`, which opens and closes Milestones, as `milestones` among the tools does), `minimized`, `neighbours` while that drawer is in, with each neighbour by its side, such as `north`, and `milestones` while that one is: its handle, `closeButton`, and for each plate in view, by its number, `open0`, which has its name, `summary0`, `build0`, and so on.
- A control has its `name`, `kind`, place in whole pixels (`x`, `y`, `width`, `height`), its `text`, `value`, or `rows` when it has them, and the flags `shown`, `disabled`, `selected`, and `focused`. One that isn't shown is listed anyway. A secure field's text never is.
- One on a scrolling page, or on the building shelf, has the place of the part in view, and `scrolledAway` when none of it is, until the wheel brings it back.
- A list, and a pop-up list while it's open, has `rowCount`, and `visibleRows` for the rows in view, each with its `index`, `text`, and place, so a check can click one.
- `map`, with a city open or land being shaped: a tile's corner on the screen is `originX` and `originY` plus its column and row times `tileSize`, and `visible` gives the tiles in view.
- `ticker`, the lines on it now, with their `kind` and whether they're a `link`, but not where they are: they move all the time.

Hold a click or a key for a frame, such as `mousedown 1`, `sleep 0.1`, `mouseup 1`, or `keydown`, then `keyup`; raylib misses one pressed and let go between two frames. In a region, the file holds what other players wrote, such as city names and chat, unmarked.

## Swift and raylib

- Follow the `swift-guidelines` and `raylib-swift` skills in `.agents/skills`. Where they disagree with this file, this file wins.
- Match the package's Swift 6 language mode and its existing naming and formatting.
- Use the resolved raylib-swift and Hudini sources in `src/citylimits-client/.build/checkouts` as the reference for their APIs. Both track their `main` branches.
- Read input and update state before `BeginDrawing`, and keep drawing free of game changes.
- Find a target's resources with `ResourceFolder`, never `Bundle.module`, which stops the game when their folder is missing. A test looks for it.
- Load textures and fonts once, after `InitWindow`, and unload them before `CloseWindow`. A missing asset is reported, and the game carries on.
- Keep dependencies few.

## Dependencies

Approved:

- Tony Bark's packages: raylib-swift, Hudini, GitVersion, swift-cst, and Nightwing.
- Apple's packages: swift-argument-parser, swift-log, swift-configuration, swift-crypto, and swift-nio.
- Micropolis and the code in the legacy branch remain source material and a compatibility reference, not runtime dependencies.

Anything else needs Tony Bark's approval and must build on Linux and macOS with the pinned raylib-swift. A dependency addition or version bump belongs in a change of its own and must be called out in the summary or commit message.

## Interface

- Write as much of a screen as possible in UIScript (`.uix`). Code owns what the format can't describe, such as text that comes from the city.
- The main menu is a document that takes the whole screen, a `<Shell>`, with windows over it. The game draws what's behind it, and moves its items for the window's size.
- Colours, fonts, and text styles belong in `Resources/Interface/appearance.xml`, which every window shares. A `.uix` document names a style rather than setting a colour of its own.
- New text a player reads goes in the `.cst` tables, not in Swift or a `.uix` document.
- The interface has a size of its own, `Interface.scale`, which the player picks; the city is always in the screen's pixels. For windows, panels, and text, use `Interface.screen` and `Interface.pointer`, and handle and draw them inside `Interface.update` and `Interface.scale.apply`. For the map, the camera, the skyline, and photos, use raylib's `GetScreenWidth` and `GetMousePosition`, outside them. Ask for `Interface.theme` each time, since its fonts go when the size changes. Anything wrapped or fitted to its text by hand is done again with `Interface.whenResized`.
- Each window is its own type with its own handler, run by Hudini's `WindowManager`. A window shared by more than one session, such as a confirmation, is told what to do with its answer rather than checking which session it's in.
- A window that asks for an answer names the buttons Enter and Escape press, with `default` and `cancel` on its `<Form>`. Escape keeps things as they are, and Enter never deletes, spends, or agrees to something. List controls in the order Tab should reach them.
- Keep a control specific to this game in this repository. When Hudini is missing something reusable, work around it here and raise it with Hudini rather than patching a copy.

## Art and assets

CityLimits' own sprites and assets, such as icons, portraits, and an example mod's art, are under [CC0 1.0](https://creativecommons.org/publicdomain/zero/1.0/), so anyone can use them for anything. The code stays under the GPL.

- New art made for CityLimits goes under CC0, and says so in the README beside it.
- Art from elsewhere keeps its own licence, and so does anything made from it: Micropolis' art is under the GPL, however it's been recoloured or painted over, and the Figtree font is under the SIL Open Font License. It has to be compatible with the GPL version 3.
- Say where art came from in the README beside it, and list the game's own in [its assets' README](src/citylimits-client/Sources/CityLimits/Resources/Assets/README.md#licensing).

## Sessions, not modes

Play, the scenario editor, and later network play are separate sessions over the same core. Each one chooses its own windows, tools, and rules (the editor builds for free and never autosaves, for instance). Don't add a flag that a shared loop checks to tell them apart. If two sessions need the same behaviour, share the piece, not the loop.

## Game rules

- **Keep the core free of the engine.** No raylib, window state, frame timing, or input in `CityLimitsCore`. Rendering reads the simulation and never writes it. If a rule can't be tested without a window, it's in the wrong place.
- **The simulation is deterministic.** The same seed and the same actions make the same city. Pass the simulation's `SeededGenerator` to anything random, and never use the system generator or the clock in the simulation. The date may name a save file; it may not steer a city.
- **Players change a city through commands.** Whatever a player does is a `CityCommand`, carried out by `CitySimulation.perform`, offline too, so a city replayed from its log is the one that was played. A new thing to do is a new command, and checks what it's given. The scenario editor's free building is a session's rule, not a command.
- **Ticks are fixed size.** Game speed changes how many ticks run per frame, not how long a tick is.
- **What waits on the player goes by the player's time.** A neighbour's offer stands for minutes of play, not months of the city, so there's time to answer at any speed. `PlayerTime` counts it, kept by whatever runs the clock, a session or a region's host, and never by the city. What time has run out on is a `CityCommand`, so a replay agrees. What the city does by itself, such as growth, budgets, a deal's years, and disasters, goes by its calendar.
- **The map is the state.** A tile's kind, zone, and development live in the map, and the renderer reads them from there. Don't keep a second list of buildings beside it.
- **New state goes in the save.** A field that lasts from one tick to the next is saved and restored, as a field with a default or a box of its own, described in `docs/city-file.md` and its schema; a test fails until both have it. The format's version only moves for a change older readers can't safely read.
- **Check a choice against the meta.** [The meta](docs/design/meta.md) is what the game rewards: money, people, and land, and a mayor can't have all three. A choice gives one and takes from another, for about as long as it gives. If every mayor would pick the same answer, it isn't a choice. When one way of playing beats the rest, tell Tony Bark, with figures from a city, rather than quietly evening it out.
- **The end game is a state, not an ending.** The city is a sandbox: nothing wins it, nothing finishes it, and time goes on. The end game is when a city has grown enough that the mayor's question is no longer whether it survives, but what kind of city it is. What's made for it, a pack's biggest moment too, puts the city in a state the mayor chose, can live with, and can leave at a price. It opens more to do and closes nothing. Staying out of it, or staying small, is a way to play and not a failure, so never tell a mayor they've won, finished, or missed it. Only a challenge has goals, and its city plays on after them.
- **What a mod can do, the game does the same way.** Before writing Swift for one piece of the game's content, such as a story, a headline, a building, or an advisor, look in [the modding docs](docs/modding/README.md). If a mod's files can already say it, put it in `Resources/Common` and write no Swift. If Swift is already there for it, such as an enum of the game's own names or a branch for one id, take it out, so the game's content and a mod's go by one path. Swift is for what the files can't say. A new option for mods still needs a use, and Tony Bark's say.
- **Keep data in plain text.** Definitions, scenarios, and tuning live in XML where a mod can change them, not hard-coded. A change to what those files hold changes the XSD schemas in `docs/schemas/` too.

## Golden Rules

### Design Process

- **Iterate.** A first design or name is a draft. Rebuild clumsy parts as understanding improves.
- **Ask when a decision is open**, and explain the reasoning behind what you suggest. A request that starts a discussion ("discuss", "brainstorm", a question) gets an answer, not code.
- **Do one thing.** Give each program, function, type, command, or interface one clear purpose. Split separate jobs instead of growing an old one with unrelated options.
- **Make the pieces work together.** Prefer clear boundaries, simple inputs and outputs, and composition over monolithic machinery. Keep output free of extras and don't require interaction when composition can work.
- **Start small and try it.** Build a prototype early, keep it portable and understandable, and rebuild the clumsy parts. Prefer reuse and plain formats over local efficiency or custom interfaces that trap the work.
- **Keep it simple.** When approaches meet the same need, prefer the one with fewer parts, assumptions, and special cases. Don't mistake less code or a direct first version for simplicity: choose the shape that is easiest to understand, change, and get right, such as an interface that keeps policy apart from mechanism or a table in place of a branch chain. Keep complexity when a real requirement needs it; don't add machinery for a feature the project doesn't need yet.
- **Say what you're unsure of**: assumptions, unverified behavior, and what needs testing.

### Separate Concerns

When a design gets complicated, look for two concerns that have been treated as one. Pulling them apart has made this game simpler more than once: `PlayerTime` gave the mayor time to answer without slowing the city, and sessions took the place of an editor flag checked all through the loop.

- **Give each concern one owner.** Know which part decides a thing, and have the others ask it. Two parts that both decide it will disagree.
- **Split by what changes for different reasons.** What a city does, when the player has to answer, how it looks, what it's called, and how it's kept on disk each change on their own.
- **Keep what's for show apart from what counts.** Headlines, advice, portraits, and hover text read a city and never steer it, so they can differ between players, and a mod can change them without a save or a region knowing.
- **Keep the rule apart from the means.** Whoever carries something out is told what to do, not which case it's in: a confirmation is handed what to do with the answer, and a desk its lines.
- **Pass plain values across the line.** If one side has to know how the other works, the line is in the wrong place.
- **Split when there are two concerns, not to be tidy.** One that's only ever changed, read, and tested with its neighbour belongs with it. A new layer that only passes things along separates nothing.

### Never crash (Outranks Feature Work)

A crash loses the player's city. Stability outranks features.

- Handle errors where they happen. A bad save, a click off the map, or a tool on a tile it can't use is reported to the player, and the game goes on. Don't swallow a failure, substitute a silent default, or show success for a step that was skipped.
- File contents, arguments, settings, mouse positions, save data, scenario data, and definitions must not reach code that assumes they are valid.
- A failure stays local to its boundary. Report it plainly, leave the city or document unchanged where possible, and keep the game running. A new kind of failure needs a focused test that triggers it.
- Validate everything that crosses a boundary: files, input, tile indices, and map sizes. Check sizes before converting or slicing.
- Bound every loop that depends on the outside world.
- Don't block the frame loop, and don't allocate per tile in it.

### Reduce Cognitive Complexity

- Write code so a reader can understand its behavior without carrying excessive detail in mind.
- Make the flow of behavior easy to follow; avoid unnecessary nesting, hidden control flow, or compressed logic that forces readers to reconstruct what happens.
- Keep necessary complexity visible rather than disguising it through indirection or shorter syntax.
- Refactor when the result is easier to understand in context, not merely shorter or different, and preserve behavior.

### Voice

Trust the reader. Lead with the outcome or decision, explain only what matters, and stop. Use clear, direct language and avoid padding.

- State what happened. Don't add a reason when the fact already says it.
- Give a remedy only when it is not obvious and the reader needs it.
- Explain uncertainty and trade-offs when they affect a decision.
- Keep questions for decisions the reader must make.
- Don't make software or an agent talk about itself.

#### Game

How an agent writes text a player reads. Tony Bark and other developers write it however they like.

CityLimits is a tool and a game, and each has its own voice. Both are in Canadian English: `neighbour` and `centre`, but `tire`, `apartment`, and `realtor`.

**The tool** is the windows, the tools, the settings, and the game's own notices. It reads like map-making software.

- Keep it tight: no padding, no remedies, and no advice.
- Say what the player can see happening, and add only the context they can't see. `Part of a zone or building` says why a tile won't clear, and stops there.
- Buttons, menu items, tabs, and window titles are in title case, as Apple and Gnome have it: `Start Over`, `Load a City`. Labels, descriptions, and questions are in sentence case. [Game text](docs/text.md#editing-a-table) has the rule.
- Say what a choice would lose, such as changes since the last save. That's context, not advice.
- Use the game's own words where they're part of playing, such as calling a player in a region a mayor.
- The game is called City Limits wherever a player reads it. `CityLimits` is for the code, the programs' names and `--version`, the app's file, and the folders.

**The game** is what's in-universe, where the player is the mayor and the city speaks for itself. Most of it is on the news ticker, which also carries the tool's notices, such as `Autosaved Joffburg`, and its tips. Both are plain sentences in the tool's voice, in a [colour of their own](docs/text.md#editing-a-table).

Who lives in it, and what's been going on, is in [City Limits Universe](docs/verse.md). Read it before writing a line.

- **If it's on that page, it's settled. If it's only in the game's text, it's provisional**, and nothing has to agree with it. When a line needs a fact the page doesn't have, keep it vague or ask. Don't add to the page unless Tony Bark asks, and never say what Draxon looks like above his grin. A mod needn't follow any of it.
- Treat an agent's lines as placeholders, good enough for now. Offer suggestions and advice, and leave the lore to Tony Bark.
- Write it as a newspaper's headline, in the present tense and in title case: `Police Department Underfunded; Officers Share One Car, One Hat`. That goes for the city's messages, disasters, and deals with neighbours too.
- Milo's tweets are the exception: sentence case, in his own words, after `Milo:`. He rambles, thinks out loud, and isn't good with people. He's drawn to how things are made and what's behind them, which is how he came to know tech, and it shows only in what he notices and the odd word he picks. Whether something is well made and what it means to someone are two things to him. He never says what he does for a living, or what he feels. A hashtag now and then is plenty.
- A disaster's headline is serious. It says what struck, then what it's doing or what residents are told, and has to be so wherever it strikes and for as long as it lasts.
- A headline about the mayor's action names the mayor, as in `Mayor Ann Backs Out Of Deal`, by what the game calls them, which is `Mayor` alone for one with no name. It's the mayor's action when the player chose it and could have chosen otherwise, such as taking, refusing, or breaking a deal. What follows from the choice, or happens by itself, is the city's or its residents', as in `TPaw Warehouse Opens In Joffburg`, and so is what the calendar or a disaster ends.
- An advisor briefs the mayor, and is the one voice in the game that says what to do. Two short paragraphs: what's happening and why, then what to do about it, with what each choice costs. The headline has the joke, so the advice is plain. Their character is in what they recommend, such as Zack Casey's rail lines, with a dry line at most.
- An advisor's opinion of a petition is one short paragraph that opens with what they believe or care about, says what it means for the city, and ends with their verdict: `Small change adds up, and this adds up to $60 a year. Shops will be slower to open, but we can carry that better than a shortfall. I'd sign it.` Scott Yates starts from the money, Ciara Bellum from the land, and Zack Casey from the people.
- Advisors are biased and never wrong. Check what they say against the simulation, and use the city's own figures.
- A petitioner speaks for a group, in earnest, to the mayor's face. The group's name and what they argue are the joke, not stories about themselves. Two short paragraphs again: what's wrong in the city, then what they want and what comes of not getting it.
- News that needs the player's attention says what's wrong first, and jokes after, if at all.
- Foreshadow with an ordinary story. `Campfire Season Opens In Woods Beside New Homes` never mentions a fire to come.
- The whole game is comically serious. Nobody in it knows they're funny, so nobody winks, and the joke is how seriously they take it. Disasters are only serious.
- The citizens are animals, and they're people, with jobs and mortgages. Nobody is a pet or owns one, and a species is only who someone is, as in `Penguin Arrives At Beach Party Overdressed, As Usual`.
- The world is much like ours. Being familiar matters more than being realistic.
- The mayor and the city are the player's. Never decide the mayor's character or past, or the city's history.
- Report nonsense with a straight face, in the manner of whoever is reporting it. FNN's lines are about the neighbours, or a region's cities, and about filling the time. Ordinary news is the papers', and a disaster is never FNN's, since the game's own alerts take the ticker over.
- Write new lines rather than borrowing another game's. A nod is fine.

### Credits

Document software in its own terms. Describe what it does and why it exists without repeatedly naming larger works that inspired it.

- If another work is a meaningful inspiration, give it credit once in a dedicated `Credits` section or changelog.
- Do not repeat that credit throughout documentation or code unless it remains necessary for context.
- Credit directly derived code at the relevant place, such as beside the implementation in a comment.
- Credit a comparison or adaptation separately when it is useful for understanding an edge case or a direct relationship to the larger work.

### Visual Checks

If DistroBox, Docker, or Apple Container are available, run visual checks on CityLimits (which needs a display to open its window) within a container, on a display number that's free.

```sh
Xvfb :99 -screen 0 1280x800x24 -nolisten tcp &
export DISPLAY=:99
```

If none of these environments are available, stop and say so.

## Versions and feature bands

In a version such as `1.0.213`, `1.0` is the release, the `2` is the feature band, and `13` counts the commits since the band began. Releases before 1.0 had bands too, and 0.9 used up all nine, so in a new project they start at 1.0.

A band is one part of a release, such as its scripting, that's worth having without the parts after it. Bands split a release into parts small enough to plan, try, and review one at a time. They're a guide to that, and bend when the work does: .NET, which they're after, defines a band by the quarter, but gives each release as many as it needs, and has the next release under way before the last band is out.

- **Plan in bands, then in phases.** A large piece of work is split into bands, each listed in [the roadmap](docs/ROADMAP.md) with what it's for. A band is split into phases, usually three to five, numbered from 1 in each band, and each phase leaves the game working. Work that fits in one or two commits needs no band of its own, and goes in the one that's open.
- **Bands go in order**: `1xx`, then `2xx`, and so on, with one open at a time. Set `GitVersion.txt` to the next hundred, such as `1.0.200`, in the commit that starts a band. The last band ends there, however few numbers it used, and later fixes to it go in the open one. A release has as many bands as it needs, up to nine.
- **A band ends working.** The packages' tests pass, and the game has been run. Its phases are done, or moved to another band or the next release, and the roadmap says which.
- **A band can lead into the next release.** Its final phase can be what opens that release, as 1.0.7xx's opens 1.1. `GitVersion.txt` then goes to the release's first band, such as `1.1.100`, in that phase's first commit.
- **A release can open on a branch of its own**, when its first band has to be whole before players get it, as 1.1's did. Call it `next-1.1`, never `1.1`, which GitVersion would take for the version. Only the first band goes there. `main` keeps the last release until the branch merges, and that's when the new one begins. Merge it without squashing, since GitVersion counts the commits, and put the version in place of Unreleased in the changelog. Later bands go on `main`.
- **Plans can change partway.** An open band can gain a phase, and bands that haven't begun can swap places. The roadmap changes along with them.
- **End a band on the next one's scaffold.** Once Tony Bark has agreed the next band's plan, the last phase of the open band lays its groundwork: types, formats, and checks that change nothing a player would notice. The next band then opens on its first working piece, as its phase 1. Skip it when there's nothing to lay or the next plan isn't agreed yet, and take it out if the plan changes.
- **Split a band that outgrows its theme** rather than stretch it. It has 100 numbers at most.
- **Name the band and the phase** at the end of a commit's subject, such as `(1.0.2xx, phase 1)`.
- **Tony Bark decides** what the bands are and when a new release, such as `1.1.100`, begins.

## Keeping docs current

Describe only what works today.

- [changelog.md](changelog.md): only changes a player would notice, under the version GitVersion reports for that commit, or under Unreleased while a release is on a branch of its own. `GitVersion.txt` holds the base version, and every commit counts up the patch number. See [Versions and feature bands](#versions-and-feature-bands). `GitVersion.env` makes GitVersion ignore tags, which mark old releases, so `GitVersion.txt` always names the version being built.
- `docs/ROADMAP.md` and `docs/scorecard.md`: keep both short. The roadmap lists the phases of the open band, and when a band ends, it becomes a line under Done. The scorecard has 1.0's rows, with evidence, and whatever isn't finished; one from before 1.0 is in the archive, and comes back when a change affects it. No percentages or estimates. Leave scope decisions to Tony Bark.
- `docs/verse.md`: only when Tony Bark asks.
- `docs/city-file.md`, `docs/scenarios.md`, `docs/server.md`, `docs/network.md`, `docs/agent.md`, `docs/console.md`, and the schemas when a format or a command changes, and `docs/saving.md` when the game treats its files differently. `docs/archive/` holds the formats and changelog from before 0.6, and the roadmaps and scorecards from before 1.0, and stays as it is.
- `docs/architecture.md` when a package, a session, or the way a city or a region runs changes.
- [README.md](README.md) when setup or build steps change, and this file when the layout or rules change.

State breaking changes, new dependencies, and anything you couldn't verify in the summary or commit message. If you notice a risk outside your task, report it rather than fixing it quietly.

See [REVIEW.md](REVIEW.md) for the project's review checklist.

## Personal Configuration

Keep personal preferences and machine-specific guidance in git-ignored `*.local` files or directories, such as `AGENTS.local.md`, rather than in shared project instructions. Check for relevant local guidance before environment-specific work.
