# How CityLimits is put together

An overview for anyone about to change the code: what the parts are, how a city runs, and where a change goes. [The review guide](../REVIEW.md) is what a change is checked against, and [AGENTS.md](../AGENTS.md) is the rules for coding agents.

## The idea

The simulation is plain Swift that knows nothing of the window, the network, or the clock. Give it a seed and the same commands, and it makes the same city every time. Everything else is built around that: the game draws a city, the server runs several, a scenario checks one from the command line, and none of them changes how a city works.

## The packages

Nine Swift packages sit side by side in `src/`, each using the ones its arrows point to.

```mermaid
graph TD
    client[citylimits-client<br>the game] --> server[citylimits-server<br>regions, and hosting them]
    client --> network
    client --> core
    server --> network[citylimits-network<br>connections and the protocol]
    server --> core
    agent[citylimits-agent<br>watches a region] --> network
    agent --> core
    network --> core[citylimits-core<br>the simulation]
    server --> scripts
    scripts[citylimits-scripts<br>mods' scripts] --> core
    client --> scripts
    core --> files[citylimits-files<br>the city file]
    core --> content[citylimits-content<br>numbers, words, art, scenarios]
    client --> content
    converter[citylimits-converter<br>turns one file into another] --> files
```

Only the game uses raylib, for the window and drawing, and [Hudini](https://github.com/tonytins/Hudini), for its interface. The rest builds and runs with no display.

`citylimits-content` is what isn't code. Its `GameContent` says where each kind of thing is, and knows nothing of what's in them: the core reads the base game's folders with the code that reads mods, and finds out there if any are missing.

## A city

`CitySimulation` is one city, in `src/citylimits-core/Sources/CityLimitsCore/Simulation/`. It holds the map and the parts that work on it, such as power, traffic, the budget, and the ordinances.

- **The map is the state.** `TileMap` is a grid of tiles, 120 by 100, and the only record of what is where. There's no second list of buildings: the simulation and the drawing both read the tiles.
- **`perform` is the way in.** Whatever a player does is a `CityCommand`, such as a stroke of road or a new tax rate. `perform` checks it, since it may have come over a network, and does it or says why not.
- **`tick` is the way on.** Each call runs one step.
- **Undo holds values, not cities.** `StrokeHistory` keeps each tile a stroke changed, as it was and as it became, with its cost. `undo` and `redo` are commands that put the one or the other back, so they replay from a log. The history ends when time moves.
- **`onEvent` is the way out.** Messages, disasters, and offers are told as they happen, for the ticker or a log to put into words.

### A step

As in Micropolis, a step does one part of the work, not all of it. Sixteen steps make a *count*:

| Steps | What happens |
|---|---|
| 0 | Demand is worked out every other count, and the tallies start again |
| 1 to 8 | The scan: an eighth of the map each, where zones grow, roads wear, and fires burn |
| 9 to 15 | One job each: the census, taxes, and neighbours; traffic and messages; power; land value and pollution; police and crime; density; and fire cover and disasters |

Trains, ships, and aircraft move on every step. Four counts are a month, so a year is 768 steps. `CitySimulation.tick()` is the whole of it, and reads in that order.

### Keeping it the same every time

Everything random draws from the city's own `SeededGenerator`. Nothing in the core asks for the time: whoever runs the city decides how many steps to run and when. That's what lets a saved city go on exactly as it would have, a region be rebuilt from its log, and each player in a region run a copy that matches the host's.

What waits on a person, such as a neighbour's offer, goes by minutes of play instead. `PlayerTime` counts them, outside the city, and what comes of it is a command like any other.

## The game

`CityLimits.swift` in `citylimits-client` opens the window, shows the main menu, and runs whichever session the player chose, a frame at a time:

1. `update()` reads the mouse and keys, gives the city its orders, and runs as many steps as the speed asks for.
2. `draw()` draws the city and the windows, and changes nothing.

Each way to play is a session of its own, with its own windows and rules:

| Session | For |
|---|---|
| `LandSession` | Shaping the land before a city is on it |
| `PlaySession` | Playing a city: saving, autosave, and leaving |
| `EditorSession` | Making a scenario, where building is free |
| `RegionSession` | Playing in someone's region |
| `HostSession` | Hosting one, and playing in it |

They share pieces, not a loop. `CityScreen` is the city as it's seen and touched, with its tools, windows, and ticker. `CityOrders` is where it sends commands: to the city here, or to a region's host. So a window needn't know which it is.

A window is a UIScript document in `Resources/Interface/` and a type in `Windows/` that fills it in. Its words are in [tables](./text.md), and its colours in `appearance.xml`. The player picks how large the interface is drawn, and `Interface` in `Play/` keeps that size, apart from the map's zoom.

## A region

Online play is a beta: it hasn't been tried between two computers yet.

A region is several cities on one land. The host has the real ones, and the only clock. A command goes like this:

1. A player's game sends it to the host.
2. `Region` performs it on the real city, writes it to that city's log on the disk, and only then answers.
3. The host tells the player at which step it was done, and the player's copy does the same at the same step.

Only commands are sent, not the city as it changes. The two are compared as they go, and a copy that has drifted is fetched again. If the server stops, a region opens from its last saves and the logs since.

`HostedRegion` runs a region inside the game, and `citylimits-server` runs one without it. [The server](./server.md) and [Playing over a network](./network.md) have the details.

## Scripts

A mod's script is a `CityScript`, in `citylimits-scripts`. It runs beside a city and never inside it: it's told what happened, and gives back commands for whoever runs the city to give to `perform`. So only one computer runs the script, and a replay or another player's copy has only its commands. A script that fails, never ends, or takes too much memory is stopped, and nothing it asked for as it failed is done.

`CityScripts` runs all of a city's, for whoever runs its clock. It listens to the city's events, which come in the middle of a step, and keeps them until `onStep`, between steps, or `catchUp`, which the session calls each frame, so nothing is left untold when a city is saved. `ScriptReads.swift` has what a script may read, and `ScriptEvents.swift` what it's told; both are names mods go by, so they stay. Each script is told in turn, and its commands are done before the next hears of it. What those bring about is told too, up to 100 things in a row, after which the script that's ordering is stopped. A `run` goes to the developer console, which has the clock. The core reads `script.lua`, and the files it may `require`, as text, and keeps what a script remembers as text too, in the save, so it has no Lua in it. `PlaySession` has them for a city played alone, and `Region`, in `citylimits-server`, has one for each city, so the server and a game that hosts both run them. A region writes what a script ordered and what it remembers to the city's log together. What a script remembers is no command and in no checksum, so players needn't have it.

What a script has going, such as a festival, is a `ModEffect`, and it's the city's own once a command sets it: it's paid, runs out, and is saved with no script there, so a player's copy of a region's city needs none. It's the ordinances' effects under another owner, and `CitySimulation.effect(_:)` adds the two up for whatever asks. Only a script gives those commands, with its mod's id put on by `CityScript`, so one mod can't reach another's. `CityScripts` lifts those of a mod that's on with no script. [Scripts](./modding/scripts.md) is the page for modders.

What a script says to the mayor changes nothing in the city, so it's no command. A question and a mod's window are both a `ModSheet`, in the core: a title, words, figures, buttons, and the id of whoever is speaking, whose portrait the game finds. `CityScripts` has the windows and the questions that wait, and takes what the mayor presses, with `answer` and `press`. A question is saved with the city beside its script's memory, and out of the checksum, and a window isn't. In the game, `ModDesk` shows them, given a `ModTalk` by whoever runs the scripts: the session of a city played alone, or, in a region, the link to the host, who sends headlines and windows as lines of [the network's](./network.md#inside-the-seal) own.

## Unlocks

A building's `<unlock>` says what a city has to be to build it, in the conditions petitions use. That's an `UnlockSpec`, kept in `CityDefinitions.unlocks` by name, so a mod can lock the engine's own buildings as well as its own. `CityUnlocks` keeps what a city has unlocked, and looks at the rest once a month. `CityBuilder` refuses what's locked as it plans a stroke, so a player's click, a region, and a replay are all held to it, and the scenario editor, which builds for free, isn't. The base game's own locks are in its `facilities/` folder. A challenge is played without them (`withoutGameLocks`), and a region has only those its rules list.

`unlockProgress(of:)` says how far along a city is, for the tools, the bar, and Milestones. What's earned in a month is one `unlocked` event, and `CityScreen` decides what comes of it: a headline, and for growth the town's sign too, in `MilestonesDrawer`, which slides in beside the city without holding it. The sign waits until the mayor isn't drawing, typing, or answering a window, the tools and `NeighboursDrawer` are closed, and no disaster is under way. A reward is an unlock with `isReward`: `CityBuilder` waives its cost, and refuses a second while one stands, which it asks the map. The sign and the headlines are all for show, so a region's host sends nothing for it, and each player's game works it out from its own copy of the city. [Unlocks](./modding/tuning.md#unlocks) is the page for modders.

## Rules, files, and mods

- **The rules are data.** Prices, sizes, and effects are in `CityDefinitions`, which starts with the game's own, from the folders in `citylimits-content`'s `Resources/Common`, and takes in each [mod's](./modding/README.md) XML. A mod with a mistake is left out whole, and the player is told.
- **A saved city** is a `CitySnapshot`, all that has to last from one step to the next, which `CityWriting` and `CityReading` turn into [the city file](./city-file.md) and back. `citylimits-files` knows how the file is laid out, and nothing of what it means. A file is read whole and checked before there's a city.

## Where a change goes

| To change | Start in |
|---|---|
| How a city behaves | `src/citylimits-core/Sources/CityLimitsCore/Simulation/` |
| A price, or something else a mod can set | Its value in `citylimits-content`'s `Resources/Common/`, what reads it in `Definitions/`, the schema in `docs/schemas/`, and [Tuning mods](./modding/tuning.md) |
| What a player can do | `CityCommand`, then a window or a tool that gives it |
| What's saved | `Saving/`, [the city file](./city-file.md), and its schema |
| What the developer console does | `ConsoleLine` in the core and `CityConsole` in the client, and [its page](./console.md) |
| What the game says | [The text tables](./text.md) |
| How a window looks | Its `.uix` in `src/citylimits-client/Sources/CityLimits/Resources/Interface/` |
| How the map is drawn | `src/citylimits-client/Sources/CityLimits/Rendering/` |
| What players and a host say to each other | `src/citylimits-network/`, and [its page](./network.md) |

A rule that can't be tested without a window is in the wrong place. For the simulation, [a scenario](./scenarios.md) is the quickest way to see whether a change does what you meant: a seed, some building, and what should be true after so many months, run from the command line.
