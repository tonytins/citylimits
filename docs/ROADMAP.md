# CityLimits roadmap

> **Last updated:** 2026-12-29 · **Stage:** beta

What's done, what's next, and what's open. How each part was checked is in the [scorecard](./scorecard.md), what players got in each version is in the [changelog](../changelog.md), and everything before 1.0 is in the [archive](./archive/README.md).

A release is split into [feature bands](../AGENTS.md#versions-and-feature-bands), such as 1.0.7xx, and a band into phases. One band is open at a time. When it ends, it becomes a line under Done.

## Done

| Version | What it brought |
|---|---|
| 0.1 to 0.5 | The C# build, kept on the `legacy/csharp` branch. See [its roadmap](./archive/roadmap-0.5.md) |
| 0.6 to 0.9 | The port to Swift, online play, today's city files, and the advisors and petitioners. See [their roadmap](./archive/roadmap-0.9.md) |
| 1.0.1xx | Final touches: undo, help by topic, clearer data views, the bar redrawn, and a [developer console](./console.md) |
| 1.0.2xx | Ordinances with levels the mayor can pick while playing |
| 1.0.3xx | Hudini's new parts: windows and a main menu that work from the keyboard, and a larger interface |
| 1.0.4xx | Public services from mods, such as education, and what a building would reach before it's placed |
| 1.0.5xx | [Scripts](./modding/scripts.md) for mods, in Lua, and solar panels |
| 1.0.6xx | Scripts that see, change, and say more, and the base game laid out as mods are. It ended on the packages moving into `src/`, [a page for the lore](./verse.md), and advisors who speak up only when they've a stake |

The phases of 1.0's bands up to here are in [the archive](./archive/roadmap-0.9.md#10-a-new-cycle-up-to-106xx) too.

## Now: 1.0.7xx, Unlocks

Buildings a mayor earns as the city grows or does well, and never loses once they're earned. The stadium, the airport, and the seaport start out locked. What already stands in a city counts as earned.

- [x] Phase 1: earning. A building's file says what it takes, and it can't be placed until then.
- [x] Phase 2: seeing it. Locked tools say what they need and how far along the city is, and a Milestones window has it all. When something unlocks, the town's sign goes up in a window of its own.
- [x] Phase 3: rewards. Buildings that are free to place, one to a city, and some cash as the city grows. An advisor explains growth that has stalled.
- [x] Phase 4: mods and regions. Scripts hear of an unlock, with an example and a guide, and each city in a region earns its own.
- [ ] Phase 5: a second look at the interface, so that what there is to build and to earn fits a small window. The buildings are on one shelf, and Milestones and Neighbours slide in from the side. A mayor can start a deal with a neighbour, and each neighbour has a mayor and terms of its own.
- [ ] Phase 6: opens 1.1. The stadium, the airport, and the seaport lock.

The base game's locks wait for the last phase, as they change how people already play. That phase starts in 2027.

## Next

**1.1** finishes what 1.0 began, in two bands. It's the first release shaped by the game's own story, and what it adds is checked against [the meta](./design/meta.md): money, people, and land, and a mayor can't have all three.

- **1.1.1xx: Unlocks in full.** Phase 6 above opens it with the locks.
  - TPaw's warehouse gets a new drawing, for everyone.
  - Milo, a lynx who tweets about the city as if he were reviewing a film, takes the place of the Ishard stories on the ticker.
  - A yearly grant goes to a mayor the residents like, so the rating counts for something.
- **1.1.2xx: Meet slides in from the side**, as Milestones and Neighbours do.

The reward buildings come once they're drawn, in whichever version is next. Tweets that answer to what happens in the city come later too.

### Packs

A pack is made with only what any modder gets, ships with the game, and is switched off until the player turns it on. Packs aren't tied to a release: each comes out with whichever version is the latest when it's ready.

- **[City Limits of Tomorrow](./design/packs/of-tomorrow/README.md)** fleshes out TPaw. Draxon Tigerpaw launches products as elaborate as his plans to win the mayor over. The mayor takes all of a launch, the sensible part, or none, and the city lives with it for a while. It has TPaw's Tower and Store. It's also Milo's story: he reviews TPaw's gadgets, then its films. 1.1 doesn't wait for it. If it's ready first, Milo and the warehouse's drawing come with it.
- **The Film Commission**, after City Limits of Tomorrow, with Milo as a full-time critic. Its plan is still to be fleshed out.

### Not planned

- **A warning** seconds before a disaster that strikes by chance. The simulation would have to hold the disaster back, which changes cities, saves, and online play.

## Open

In no order, and in no band:

- [ ] **The game's voice.** Its world is in [City Limits Universe](./verse.md), and the text has had a first pass, for Tony Bark to judge.
- [ ] **Online play between two computers**, at home and over the internet. It's Tony Bark's to try. Online play is a beta, so 1.0 doesn't wait for it.
- [ ] **An AI model watching a region** through `citylimits-agent`. MCP's own clients have, and no model yet.
- [ ] **Packaging.** A Linux package only runs where glibc is as new as on the machine that built it, and carries libxml2 without its licence. The Mac app hasn't been tried on macOS 15. A GitHub job to build and try the packages is written, and put aside. Windows is left out for now.
- [ ] **What's unfinished in [the scorecard](./scorecard.md#standing)**, for Tony Bark to decide on.

## Risks

- **Online play on real networks.** It has been tried on virtual displays, over a forwarded port and slowed lines, but not over the internet. Nobody outside the project has reviewed [how a connection is sealed](./network.md).
- **Determinism.** One use of the clock or the system's random numbers in the simulation, and cities in a region drift apart. The checksums catch it, but only after it has happened.
- **Scripts other people write.** Once mods go by a name a script uses, changing it breaks them.
- **Art.** Most of the tiles are Micropolis', under the GPL. New art has to be Tony Bark's own or compatible with it.
- **One person's evenings.** Nobody else reviews or tests the game.
