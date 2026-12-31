# CityLimits roadmap

> **Last updated:** 2026-12-30 · **Stage:** beta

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
| 1.0.7xx | [Unlocks](./modding/tuning.md#unlocks), for mods to use first: buildings and cash a city earns as it grows. Every building on one shelf, Milestones and Neighbours in from the side, and deals a mayor can start |

The phases of 1.0's bands up to 1.0.6xx are in [the archive](./archive/roadmap-0.9.md#10-a-new-cycle-up-to-106xx) too.

## Now: 1.1.1xx, Unlocks in full

**1.1** finishes what 1.0 began, in three bands. It's the first release shaped by the game's own story, and what it adds is checked against [the meta](./design/meta.md): money, people, and land, and a mayor can't have all three. The first band is made on a branch of its own, `next-1.1`. Once it merges into `main`, the game becomes 1.1, and the other two bands follow there. Until then `main` is 1.0, and what's new is under Unreleased in the [changelog](../changelog.md). A branch named for the version alone would set the version, in place of `GitVersion.txt`.

- [x] Phase 1: Milo, a lynx who tweets about how the city is made, takes the place of the Ishard stories on the ticker.
- [x] Phase 2: the bar in two columns, with the news over the city's figures and more room for the time, in a panel with the map on either side and no mini map. While the city is paused, the ticker says only that.
- [x] Phase 3: the stadium, the airport, and the seaport start out locked. What already stands in a city counts as earned.
- [x] Phase 4: the rating counts for something. A mayor the residents like gets a yearly grant, and TPaw's warehouse weighs on the rating for as long as it stands.
- [x] Phase 5: TPaw's warehouse has a new drawing, for everyone.

The reward buildings come once they're drawn, in whichever version is next. Tweets that answer to what happens in the city come later too.

## Next

**1.1.2xx: Online play, rebuilt.** Today the host runs every city in a region, so a new feature in the game means a new version of the host and of every player's game. Instead:

- Each mayor's game runs their own city, with a date and a speed of its own. A city waits while its mayor is away.
- The host is where they meet. It lets players in, keeps a copy of each city, and passes on chat, power, and money.
- What they say to each other starts again at version 1, which is only ever added to, so players on different versions can share a region.

**1.1.3xx: Meet slides in from the side**, as Milestones and Neighbours do.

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
