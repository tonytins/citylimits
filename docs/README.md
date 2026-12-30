# CityLimits documentation

CityLimits is a SimCity-style city builder by Tony Bark, written in Swift with raylib-swift and Hudini, that plays like Micropolis, the open-source SimCity Classic, and goes its own way from there. Up to 0.5 it was written in C#; that build lives on the `legacy/csharp` branch. These pages are for anyone who wants to play it, mod it, or work on it. The project's front page is the [README](../README.md) at the top of the repository.

## Playing and modding

- [Modding CityLimits](./modding/README.md): what a mod is, where it goes, and how to write your first. Start here if you want to change how the game plays without touching its code.
- [Tuning mods](./modding/tuning.md): every number and name a mod can change, with the limits on each, and how to add a zone type.
- [Scripts](./modding/scripts.md): what a mod's script hears, reads, and can order.
- [Tourism](./modding/examples/tourism/README.md): an example mod that adds a zone of hotels, to copy and change.
- [Bylaws](./modding/examples/bylaws/README.md): another, that adds ordinances and says when residents ask for them.
- [Parks Advisor](./modding/examples/parks-advisor/README.md): a third, that adds an advisor with a portrait and advice.
- [Relief Fund](./modding/examples/relief-fund/README.md): another, that's a script, and helps a city that's short of money after a disaster.
- [Education](./modding/examples/education/README.md): another, that adds a public service, with a school, a library, and a college.
- [Zone type templates](./modding/templates/zone-types/README.md): images to draw a zone type's buildings on.
- [Building templates](./modding/templates/buildings/README.md): blank buildings to draw on.
- [Hosting a region](./hosting.md): playing with friends, which is a beta, from the first invite to what to try when someone can't get in.
- [Scenarios](./scenarios.md): challenges to play, the editor built into the game, and the scenario file itself, which agents also run from the command line to check how the game behaves.

## How the game keeps things

- [Saving cities](./saving.md): where cities are saved, autosave, saving held off during a disaster, photos and what's kept in them, opening Micropolis' cities and exporting to it, and what happens to older and newer cities.
- [The city file](./city-file.md): the format of `.ctyx` cities and `.scn` challenges, byte by byte, for reading or writing one yourself.
- [The server](./server.md): a region of cities with no window, driven by lines of JSON, letting players in, and the folder it's kept in. The game joins one, or hosts one itself, from Online on its main menu.
- [The agent](./agent.md): a program that watches a region and tells what it sees as JSON, for scripts, and for AI models over MCP.
- [The developer console](./console.md): commands to type in a running city, to try things out and test changes.
- [Playing over a network](./network.md): invites, how a connection is sealed, and what a player and a host say to each other.
- [Schemas](./schemas/README.md): for editors such as VS Code to check a file as it is written.
- [Archive](./archive/README.md): the formats and the changelog from before 0.6, and the roadmaps and scorecards from before 1.0.

## Where it's going

- [Roadmap](./ROADMAP.md): what's done, what's next, and what's open.
- [Scorecard](./scorecard.md): what 1.0 does, checked against the code, a build, or a run, with the evidence for each.
- [Changelog](../changelog.md): what changed in each version, from 0.6 on.

## Design

- [Design](./design/README.md): Tony Bark's mock-ups of how the game should look.
- [The meta](./design/meta.md): what the game rewards, to check anything new against.
- [City Limits Universe](./verse.md): the world the game takes place in, for anyone writing for it.

## Working on the code

[How CityLimits is put together](./architecture.md) is the overview: the packages, how a city runs, and where a change goes.

[Game text](./text.md) says where the game's words are kept and how to change them.

[AGENTS.md](../AGENTS.md) is the rules for coding agents working on CityLimits, with the commands they build, test, and run the game with. [The review guide](../REVIEW.md) is what every change is checked against, whoever wrote it. [packaging/](../packaging/README.md) holds the scripts that build the packages players download: an AppImage and a `.tar.gz` for Linux, and, untested so far, a zip for Windows and an app for macOS.
