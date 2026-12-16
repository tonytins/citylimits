# CityLimits documentation

CityLimits is a SimCity-style city builder by Tony Bark, written in Swift with raylib-swift and Hudini, that plays like Micropolis, the open-source SimCity Classic, and goes its own way from there. Up to 0.5 it was written in C#; that build lives on the `legacy/csharp` branch. These pages are for anyone who wants to play it, mod it, or work on it. The project's front page is the [README](../README.md) at the top of the repository.

## Playing and modding

- [Modding CityLimits](./modding/README.md): what a mod is, where it goes, and how to write your first. Start here if you want to change how the game plays without touching its code.
- [Tuning mods](./modding/tuning.md): every number and name a mod can change, with the limits on each, and how to add a zone type.
- [Tourism](./modding/examples/tourism/README.md): an example mod that adds a zone of hotels, to copy and change.
- [Zone type templates](./modding/templates/zone-types/README.md): images to draw a zone type's buildings on.
- [Scenarios](./scenarios.md): challenges to play, the editor built into the game, and the scenario file itself, which agents also run from the command line to check how the game behaves.

## How the game keeps things

- [Saving](./saving.md): where cities are saved, the city file (`.ctyx`, a Micropolis city with CityLimits' parts after it), the older 2.0 saves, autosave, saving held off during a disaster, opening Micropolis' cities and exporting to it, the JSON for debugging, and how a city saved by a newer version opens in an older one.
- [Schemas](./schemas/): a schema for every version of every file format, XSD for scenarios and mods and JSON Schema for the rest, for editors such as VS Code to check a file as it is written.

## Where it's going

- [Roadmap](./ROADMAP.md): the milestones, the release lines, what comes next, and how long it might take.
- [Scorecard](./scorecard.md): what is done, checked against the code, a build, or a run, with the evidence for each.
- [Changelog](../changelog.md): what changed in each version.

## Design

- [Design](./design/README.md): Tony Bark's mock-ups of how the game should look.

## Working on the code

[Game text](./text.md) says where the game's words are kept and how to change them.

[AGENTS.md](../AGENTS.md) holds the rules the code keeps, for people and coding agents alike: the simulation is deterministic, it never touches the engine, the game never crashes, and every format change is versioned. It also lists the commands to build, test, and run the game. [packaging/](../packaging/README.md) holds the scripts that build the packages players download: an AppImage and a `.tar.gz` for Linux, and, untested so far, a zip for Windows and an app for macOS.
