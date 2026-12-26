# Archive

What's been put away: the C# build's file formats, roadmap, scorecard, changelog, and first top bar, from 0.1 to 0.5, and the roadmap and scorecard of 0.6 to 0.9, the Swift build before 1.0.

**The formats' numbers look backwards.** City format 2.0 is older than version 1. Version 1 isn't an update to 2.0; it's a new format that starts its own count, with names of its own: `.ctyx` and `.ctyf` in place of `.cl` and `.fcl`. The names came in shortly before the format, so [a few 2.0 saves](./saves-2.0.md) have them too.

## What happened to the formats

Anyone who mods games knows the headache: the game updates, and everything made for it breaks. CityLimits set out to lessen that with forward compatibility, where an older version of the game can still make sense of a newer file.

These formats were Tony Bark's first try at it. They were modelled on PNG, whose files are made of chunks a reader can skip, and the coding agent took it rather literally. Nearly every feature became a new chunk and a new version, from 1.0 to 1.10 within a week. Older games couldn't tell what was safe to skip, so saves gained a list to say so, then rules for what to keep and code for writing older versions. Each fix made sense alone. By the time the pile-up was noticed, it was too late to design it away.

Format 2.0 named its features instead of counting them, but kept the rest.

Two things cleared the way. CityLimits moved from C# to Swift, mainly for [Hudini](https://github.com/tonytins/Hudini), its interface library, with the old formats one more reason to go. Then a friend suggested XML for mods and scenarios. That was the first format here built on forward compatibility as it's meant to work, with lessons from many formats, HTML most of all: a reader ignores what it doesn't know and carries on with the rest. The city file followed.

What it came down to: **compatibility comes from how a file is laid out, not from its version number.** [The city file](../city-file.md#newer-and-older-versions) has the rules that came of it.

## What's here

From 0.6 to 0.9:

- [Roadmap, 0.6 to 0.9](./roadmap-0.9.md): the port to Swift, online play, the files, and the advisors and petitioners, with 1.0's first six bands. [The roadmap](../ROADMAP.md) has what's next.
- [Scorecard, 0.6 to 0.9](./scorecard-0.9.md): what those versions did, with the evidence. [The scorecard](../scorecard.md) has 1.0's.

From 0.1 to 0.5:

- [Roadmap, 0.1 to 0.5](./roadmap-0.5.md): the milestones from New Dullsville to Senri, and their history.
- [Scorecard, 0.1 to 0.5](./scorecard-0.5.md): what that build did, with the evidence.
- [City saves, formats 1.0 to 2.0](./saves-2.0.md): the `.cl` and `.fcl` files. Formats 1.x are from before 0.5, and 2.0 from 0.5 until 0.6.301. Today's are in [The city file](../city-file.md).
- [JSON scenarios, formats 1.0 to 3.0](./scenarios-3.0.md): today's are in [Scenarios](../scenarios.md).
- [Changelog, 0.1 to 0.5](./changelog-0.5.md): the C# build. [The changelog](../../changelog.md) has 0.6 on.
- [The first top bar](./design/README.md): a mock-up from before the bar moved to the bottom.

0.6 is the last version to read 2.0 cities and 3.0 scenarios, and saves them in today's formats. Anything older opens in 0.5, on the `legacy/csharp` branch, which saves it in the last of these formats. The schemas for all of them stay in [`docs/schemas/`](../schemas/README.md), where the files link to them.
