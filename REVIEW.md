# Review Guide

Use this checklist when reviewing a change to CityLimits. It is adapted from Hudini's review guide, by way of Distro Tycoon 2 and VentureOS, with checks for a city builder. The rules it checks against are in [AGENTS.md](AGENTS.md).

## Before reviewing

- Read the change description and the relevant code, tests, and docs. If it names a roadmap milestone, check that it does what that entry says.
- Identify what the player should see, or the problem the change addresses.
- Check the available build, test, and CI results. Run `swift build --package-path src/citylimits-client` and the packages' tests when the change or its verification warrants it.
- Run a headless city or focused scenario for simulation, save, scenario, or command-line behavior. Run the game for a screen or interaction change.
- Check a graphical change as [Visual Checks](AGENTS.md#visual-checks) says. Report checks that could not be run.

## Review checklist

- Does the behaviour match the stated intent, including empty, blank, and over-long input, the map's edges, and a city with no money?
- **Stability:** Can anything in the change crash the game? Is every new failure reported to the player, with the game carrying on?
- **Boundaries:** Are saves, scenarios, definitions, mouse positions, and tile indices validated before use? Are sizes checked before converting or slicing?
- **Forward compatibility:** Can an older save or scenario still be read after a persistent format change? Are new fields or boxes described in `docs/city-file.md` and its schema, or in `docs/scenarios.md` and its XSD, and do older readers remain safe?
- **Files:** Does `citylimits-files` still know nothing of the simulation, and depend on no other package?
- **Core:** Does `citylimits-core` still avoid raylib, the window, and the clock? Does everything random draw from the simulation's `SeededGenerator`? Does everything a player does go through a `CityCommand`?
- **Content:** Could a mod's files already say what new Swift does for one piece of the game's content? Does Swift name a story, building, or advisor of the game's that it could find in `Resources/Common`?
- **Scripts:** Does a mod's script still run beside the city, and change it only with commands? In a region, does only the host run it, and does a region that's killed open with what it remembers? Is one that fails, never ends, or takes too much stopped, with the city going on? Does what a script has going in a city play the same with the script gone, and can it always be ended? Can a question always be answered or taken back, and does nothing a script says open by itself?
- **Network:** Is nothing from the other side trusted before it's proved? Is no cryptography invented, and no secret sent, logged, or put in an error? Does a changed handshake have a new version, new recordings, and a `docs/network.md` that `check.py` agrees with? Does every line from a player count against their allowance, and touch only their city?
- **Server:** Is a command on the disk before it's answered? Does a region stopped at any point of the change still open as it was?
- **Command line:** Does a command keep its command-line, run-log, and exit-code behavior? Are failures reported as script output, without being confused with swift-log output?
- **Saving:** Is new lasting state saved and restored, as a field with a default or a box of its own, and described in `docs/city-file.md`? Does a city loaded from a save made before the change still play?
- **Sessions:** Does the change keep play and the editor apart, without a flag checked in shared code?
- **Concerns:** Does each decision have one owner? Does what's only for show, such as headlines, stay out of what steers a city, its save, and a region's rules?
- **Balance:** Does a rule change keep the city playable? Look for things that have become free or pointless, and numbers that can run away, go below zero, or overflow.
- **Interface:** Does input stop at the top window, so a click on a window doesn't also reach the map? Does the screen work at the smallest window size and after a resize? Is the layout in UIScript where the format allows?
- **Rendering:** Are textures loaded once, after `InitWindow`, and released before `CloseWindow`? Does the frame loop avoid allocating per tile?
- **Dependencies:** Are new packages or version bumps approved, called out, and in a change of their own?
- **Tests:** Do focused tests cover changed core behaviour and a failure edge case? Would a new test fail if the change were removed?
- **Visual behavior:** Does the running screen show the intended state, resize cleanly, and leave input on the top window? Report the platform checked and anything a container can't show.
- **Docs:** Are the changelog, roadmap, scorecard, README, and `AGENTS.md` accurate after the change? Do they describe only what has been shown to work?

## Writing review comments

- Report concrete correctness, stability, compatibility, balance, or missing-test concerns. Don't block changes on personal style preferences.
- Make each comment specific, constructive, and actionable. Point to the smallest relevant location and explain the impact and a useful next step.
- Prioritize findings by impact:
  - **Blocking**: stops the game from building or starting, crashes it, or loses a city in normal play.
  - **High**: breaks a common interaction or a save, or makes a city trivially exploitable.
  - **Medium**: causes a limited but meaningful behaviour, balance, or reliability issue, or leaves docs describing something that isn't true.
  - **Low**: a small edge case or non-blocking improvement.
- If no actionable issues remain, say so and note any important checks that were not run.

## Credits

This guide is adapted from [Hudini's review guide](https://github.com/tonytins/Hudini/blob/main/REVIEW.md), through Distro Tycoon 2 and VentureOS.
