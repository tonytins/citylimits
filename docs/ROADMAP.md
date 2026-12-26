# CityLimits roadmap

> **Last reviewed:** 2026-12-24 · **Last updated:** 2026-12-26 · **Change:** minor (City Limits of Tomorrow moves to 1.1) · **Stage:** beta

Where CityLimits stands and what comes next. What works today, and how it was checked, is in the [scorecard](./scorecard.md). The C# build's milestones, 0.1 to 0.5, are in [the archive](./archive/roadmap-0.5.md).

Keep it current: when work lands, tick it or take it off the list, and add a line to the revision history.

## Now: 1.0

0.8 is done: files, a new look, and polish, ending with [the Query window](#next-the-city-finds-its-voice). [0.9](#09-the-advisors-and-the-petitioners) caps 0.x. The advisors, the petitioners, a photo album, Meet redrawn, new cities, and a map of the neighbours are in, and so is its last band, [polish](#09-the-advisors-and-the-petitioners), which gave the city a new budget, loans, and a mayor's rating. 1.0 is a new cycle, begun on 2026-12-24 with [1.0.1xx](#10-a-new-cycle).

What's known to be open, in no order:

- [ ] **The game's voice.** The rules are in [AGENTS.md](../AGENTS.md#game), and the text has had a first pass, for Tony Bark to judge.
- [ ] **Online play between two computers**, at home and over the internet, the last step of [Yokohama](#yokohama-online-play). It's Tony Bark's to try. Online play is a beta, so 1.0 doesn't wait for it.
- [ ] **An AI model watching a region** through `citylimits-agent`. MCP's own clients have, and no model yet.
- [ ] **What the C# build did and this one doesn't**, or neither does: [the scorecard's rows](./scorecard.md#the-c-builds-rows) that aren't done, for Tony Bark to decide on.
- [ ] **Packaging**, left over from 0.9.9xx's phase 5 and in no band yet: a Linux package only runs where glibc is as new as on the machine that built it, and the Mac app hasn't been tried on macOS 15. The Linux packages carry libxml2 without its licence. A GitHub job to build and try the packages is written, and put aside. Windows is left out for now. `citylimits-converter` stays out of the downloads, as Tony Bark chose.

## Next: the city finds its voice

Settled with Tony Bark on 2026-12-17: the news, the advisors, and the petitioners of his earlier Godot builds come back, in the spirit of SimCity 3000's ticker and with lore of their own. The citizens are animals. It's split into [feature bands](../AGENTS.md#versions-and-feature-bands):

**0.8.2xx: The news**

- [x] Phase 1: the local papers, the *Pawprint Press* and its rival the *Scratching Post*, a raccoon's column, and the headlines gone over for who lives here: animals who are people, with no pets.
- [x] Phase 2: running stories, told in order between the other headlines (`_23_stories.cst`, `NewsDesk`): the masked hero Ishard, whose real name is never told; a toilet paper shortage; and the tycoon Draxon Tigerpaw. Kit Welsh wins medical prizes nobody explains.
- [x] Phase 3: foreshadowing for every disaster (`DisasterRisk`), from the city's real risks, and half a year ahead of a scenario's dates, with false alarms for those that are pure chance. The simulation doesn't change.
- [x] Phase 4: FNN, the Furry News Network, which covers a region (`RegionDesk`, `_24_fnn.cst`): cities founded, renamed, growing, and passing each other, and between them, the trouble of filling every hour. It knows only what anyone in the region can see, so the protocol doesn't change.

Settled with Tony Bark later the same day: ordinances become data a mod can add to, and the settings are redesigned, before the advisors and the petitioners. CityLimits is meant to be a framework others can build an expansion or a mod on, so each band leaves its part open to mods.

**0.8.3xx: Ordinances as data**

- [x] Phase 1: a mod adds ordinances of its own, from the effects the game has, each in a category: money, safety, environment, business, or other. There's room for 64, and the city panel's list scrolls past ten. A city with one its mods no longer give keeps it, switched off, says so, and writes it back. A mod with a mistake is still skipped whole; the Mods page in 0.8.4xx will show it.
- [x] Phase 2: when residents ask for an ordinance, as data beside it: a `<petition>` with a condition, how far it has to go, and a priority. The base game's order is in its own files, `common/ordinances.xml`, and asks as it did before.
- [x] Phase 3: an ordinance's text, its name, what it does, and its petition, from a mod's `.cst` table, or else from its XML. It becomes part of the definitions, so a region's players get it with the rules.
- [x] Phase 4: the modding guide, the schema, and an example mod, `docs/modding/examples/bylaws`, which the tests load as a player's. The band is done.

**0.8.4xx: Settings**, after The Sims 4's options

- [x] Phase 1: a sidebar of pages, Game, Display, and Disasters, each with headings, and every setting's explanation shown under it. Off and On stay, and a change applies at once, as Apple's guidelines have it. A page longer than the window scrolls.
- [x] Phase 2: Restore Defaults, for every page's settings at once, which asks first. Mods are left alone.
- [x] Phase 3: a Mods page: what's installed, what's wrong with it, and a switch for each mod. A new mod is on, and a switch takes effect from the next city opened, in runs with no window too. The band is done.

**0.8.5xx: Polish**

Settled with Tony Bark on 2026-12-22: this band is polish, and the advisors and the petitioners move to [0.9](#09-the-advisors-and-the-petitioners). The mayor, done first for them, stays.

- [x] Phase 1: the mayor. New City asks for the player's name, filled in with the last one used, which regions share, and the city panel changes it. It's kept in the city's `CITY` box, out of its checksum; a city from before, or from Micropolis, has none, and is "Mayor" alone. A region's cities go by its players. Residents petition the mayor, and headlines and a mod's petitions name them with `{mayor}`.
- [x] Phase 2: Hudini brought up to date, with its fixes, and the game's windows made forms: Enter in a field does what the window's main button does.
- [x] Phase 3: the ticker trimmed. A neighbour's offer that lapses, and a deal that's signed, are no longer news.

**0.8.6xx: The Query window**, 0.8's last band

Settled with Tony Bark on 2026-12-22, from SimCity 3000's and SimCity 4's query windows. Pointing at a tile says what it is, as before, and clicking something the city has built, a zone, a building, a road, rail, a power line, or a park, opens a window about it. Bare land has none.

- [x] Phase 1: the tool is called Query, and its window opens, with a picture, the name, the readings everything shares, and an architect, who is only for fun and picked by where the building stands, so nothing is saved. Under the hood, the advisors and their topics become data, as ordinances are, and a run with no window logs what each would raise.
- [x] Phase 2: each kind of building's own readings, such as what a power plant supplies and what a station costs, with a link to the budget.
- [x] Phase 3: a description and readings from mods, for what they add or change, with a guide and an example.
- [x] Phase 4: the player's time apart from the city's, settled with Tony Bark later that day. Offers, petitions, and warnings go by minutes of play, kept by the game or a region's host, while the city runs by its calendar as before. A disaster brings the game back to normal speed, unless that's turned off or the speed is shared.

### 0.9: the advisors and the petitioners

Moved from 0.8 by Tony Bark on 2026-12-22, and planned with him that day. SimCity 3000 gives them their characters, their petitions, and the window they share; SimCity 4, advice that links to the place it's about.

- **One window, Meet.** The advisors are on top and the open petitions below, so one missed on the ticker is still there.
- **Biased, but never wrong.** Each advisor has a view of their own, and the numbers they give are the city's. Kit Welsh counts the cost, Ciara Diamond thinks of the city as a whole and the world beyond it, and Zack Casey is fond of public transit. They share every topic for now, and an advisor a mod adds can take topics over.
- **Worth hearing.** An advisor speaks up about a problem that has lasted, by the player's time and not the city's, and that the mayor can act on, and has good news too. None advise in another mayor's city.
- **Turned down means a year's quiet.** It's a year at normal speed, 192 seconds of [the player's time](../AGENTS.md#game-rules), however fast the city runs. The city keeps the refusal in its save, and the next petition in line is heard meanwhile. It costs nothing else.
- **The portraits** are Tony Bark's own, from the Godot prototype on `archives/classic-v2`, with a plain silhouette only where one is missing.

**0.9.1xx: The advisors**

Their data comes first, in [0.8.6xx](#next-the-city-finds-its-voice).

- [x] Phase 1: the Meet window, with their portraits, where each says who they are.
- [x] Phase 2: what they say of the city, as headlines that open into advice, with links to the spot on the map or the window that does something about it: Kit Welsh on its finances and its police and fire funding, Ciara Diamond on its planning, its power, and its pollution, and Zack Casey on its transportation. They ask to be heard from the ticker. Each has good news for a city of 5,000 or more: safe streets, clean air, and clear roads.
- [x] Phase 3: advisors and advice from mods, with the city's figures in their words, and a guide and an example, `docs/modding/examples/parks-advisor`. The band is done.

**0.9.2xx: The petitioners**, who ask for ordinances and tax cuts

- [x] Phase 1: petitions in the Meet window, opened from there or from the ticker, never by themselves, to enact or turn down, and refusals remembered for a year. Each issue has its own petitioner, as data a mod can add to: Otis Mole for power, Margo Heron for crime, Dr. Priya Salamander for pollution, Fern Hedgehog for fire safety, Clement Magpie for money, Rosa Otter for business, Hank Moose for industry, and Doris Goose for taxes.
- [x] Phase 2: asking an advisor what they think of a petition. Each of the three has a view of each of the game's ordinances, and judges a mod's by what it does. A mod can give an advisor views of its own.
- [x] Phase 3: asking for a tax cut, but not when taxes are already low. Doris Goose asks for two points less from 9% up, never below 7%, and rests for a year of play once she's answered, either way.
- [x] Phase 4: buildings as data, the way in for TPaw's warehouse and for mods. A `<building>` has a name, a price, yearly money, and effects on the land around it, and stands on a hospital's plot, which is all an older version sees. It can be placed, bulldozed, saved, and played in a region, and the Query window tells of it. There's no button for one yet.
- [x] Phase 5: Draxon Tigerpaw, whose company, TPaw, offers a city short of money a deal it may regret: a warehouse that pays each year, while crime and pollution rise around it. The mayor takes it by placing the warehouse, and backs out by bulldozing it, for a fee. A deal is data, so a mod can add one. The band is done.

**0.9.3xx: The photo album**, after SimCity 4's

- [x] Phase 1: the camera. A button and P save the view of the city, with no windows or bar, as a PNG that says whose city it is and how it stood. The ticker says so.
- [x] Phase 2: the album, with the photos of each city and what they say of it, opened from the main menu and from the ticker's line. Pictures that don't say whose city they are have an album of their own.
- [x] Phase 3: the tool strip's right end. A gear opens the settings, wherever they already open in play, and the camera opens a row with Take A Photo and Photo Album.
- [x] Phase 4: captions, kept in the photo, and deleting one, with the question as a sheet over the album. The hover text Query uses is the tool strip's too, and names a held tool that's cut short. The band is done.

**0.9.4xx: The Meet window redrawn**

The Meet window, the petitions, and the advisors modelled after SimCity 3000's, as Tony Bark chose: Meet as the way in, with the portraits over a list of what's asked for, and a petition and an advisor each in a window of their own, with what an advisor thinks of a petition over it. Hudini has the parts it needs. Saves, mods, and online play don't change.

- [x] Phase 1: the petition window. The petitioner's portrait and plea, what it would do, and the answers, with what each advisor thinks of it in a panel over it. Meet's list and the ticker open it.
- [x] Phase 2: the advisor window. Meet's portraits and the ticker open it, and headlines open into advice in place.
- [x] Phase 3: Meet as the way in, the portraits over a list of petitions that scrolls. An advisor's headline is on the ticker without their name, as Tony Bark asked.

**0.9.5xx: The ticker opens up**

The news ticker made for mods to change, as Tony Bark asked, so that only what depends on the game's code needs a new build of it. In a region the ticker shows each player's own lines, a mod with nothing but lines leaves no mark on a city, and a mod can silence the game's headlines, stories, and tips. The city's own messages can be reworded and not taken away, and the hints of disasters are always told.

- [x] Phase 1: tables of words for every mod: ordinances, zones, what's built, advisors, topics, and petitioners.
- [x] Phase 2: lines and stories. A mod's own headlines, running stories, tips, and FNN's news, in tables named as the game's are, and the city's messages in its words.
- [x] Phase 3: news with a trigger of its own, by the conditions petitions and topics go by, with a few more of them.
- [x] Phase 4: the game's own triggers and pacing in `common/`, as a mod would write them, with an example mod and its docs. What takes a look over the map or ahead, such as fires out of reach and the hints of disasters, stays in code.

**0.9.6xx: New cities**

Planned with Tony Bark on 2026-12-23, after SimCity 3000's: New City asks who and how, then opens the land to shape before anyone lives on it, and accepting it starts the city. The land is flat and one size, so there are no hills to raise and no size to pick.

- [x] Phase 1: difficulty and a start year in New City. Difficulty is starting money only, as Tony Bark chose: $20,000, $10,000, or $5,000, or the same shares of what a mod starts a city with. The year is 1900, 1950, or 2000, and only sets the calendar.
- [x] Phase 2: the generator's settings, for which edges are sea, what's in the middle, and how much water and how many trees. With none chosen, a seed grows the land it always has, and each choice changes only its own part of it. Nothing in the game sets them until phase 3.
- [x] Phase 3: the land screen, with those settings, Generate, and tools for water, trees, and clearing, in three sizes. The seed and the map moved there from New City, and New scenario has it too. The land follows the settings as they change, and paint stays where it was put until Generate, which asks first.
- [x] Phase 4: the same screen when a region is made, or moved from before its cities shared a land, over all four quarters. The region keeps the land itself and the host sends it, where it was grown again from the seed, as it still is in regions made before. It's fixed once the region begins, and founding a city still only asks for its name. The band is done.

**0.9.7xx: The Neighbours Map**

After SimCity 3000's too. It takes the place of the region view, as Tony Bark chose, and of the city panel's Neighbours tab, so deals, power contracts, and sending money are in one place.

- [x] Phase 1: the window, opened from the tool strip, with the city in the middle, its four neighbours around it, and the chosen one's deals below. The land past the border is only for show, and the water at the city's edge runs on into it. The tab is gone, in regions too, so the window has a region's contracts and sending money already.
- [x] Phase 2: the rest of a region in the same window: its cities as they stand on the land they share, the one past the corner too, with who their mayors are and whether they're there, and the ways to visit one, play one, go back, found one, and chat. Past the region's edge the land suits the whole region, so its cities all see the same.
- [x] Phase 3: the map takes over. The region view and the Region and City switch are gone, and the map's button is where the switch was, in every kind of game. A player with no city, such as a new mayor or a spectator, has the region's four quarters in a window like it, to found a city on, visit from, chat, or leave.
- [x] Phase 4: Online. The main menu's Regions and Join Region are one item with one window: a list of the player's own regions and those they've joined, a field for an invite, and one button that hosts or joins, whichever goes with what's picked. A new region is named in a small window of its own. A host goes straight into the region and plays while waiting for others, with the host's window beside their city. There's no way left to play a region alone, and its code has gone since.

The host's window has a button of its own on the strip since, beside the map's, while hosting. The band is done.

**0.9.8xx: Nine Cities**

Planned as phases 5 to 7 of 0.9.7xx, and a band of its own since 2026-12-23.

- [x] Phase 1: land for nine cities, three by three, with its folder and the server. The quarters are named by the way they lie from the one in the middle, and a region of four keeps its names, its land, and its files as they were. The land already on the map around a city is the right size to be the real thing. The server makes one with `--new --cities 9` and runs it from its lines, and nobody could join one until phase 3.
- [x] Phase 3: a region online has room for four or nine, as chosen when it's made, and the window for a player with no city shows either. The map sends a city whole once, and after that only the tiles that changed. Nine cities of 40,000 people were measured on one host first.

Phase 2, playing the neighbours offline, was dropped on 2026-12-23, and the code left from playing a region alone went with it. The band is done.

Settled with Tony Bark on 2026-12-23, during 0.9.7xx's phase 4:

- **Neighbours work as SimCity 3000's do.** Offline there are only cities, and the ones around a city are the game's to run: names, people, and deals, on a map over the city. A region is something to host or to join, and works from the same map. In SimCity 4 the player founds and plays every city around theirs, which share demand and commuters and wait at dates of their own. That's a much larger game to build and to keep right.
- **Neighbours and regions are one idea.** SimCity 3000's neighbours and SimCity 4's regions are two takes on it, and the two words have been used for each other in planning.
- **Up to nine cities in a region.** Four was only as many as the old view had room for.
- **Playing while waiting for others is hosting.** There's no separate way to play a region alone.

**0.9.9xx: Polish**

The last band before 1.0, settled with Tony Bark on 2026-12-23.

- [x] Phase 1: the C# build's rows, gone through one by one on the Swift build. The cities come out the same, and what differs is [in the scorecard](./scorecard.md#the-c-builds-rows).
- [x] Phase 2: fixes, for what Tony Bark picks from that list, and for bugs found by playing. Bridges open for ships, which find their way to the port and out again, an advisor's window has only the advice and OK, Meet keeps its empty list, an autosave is offered after a crash, and a tool shows where it fits before a click, says why it does nothing, and is put down by Escape. The path finding, `PathField`, knows nothing of ships, for whatever needs it next. The city score became the mayor's rating, phases 14 to 16.
- [x] Phase 3: About CityLimits, from the main menu, after [PhotoCraft](https://github.com/storytold/photocraft)'s: the version and the licence; credits for the people and the AI models that worked on it, taken from Git as the game is built; and thanks to the work it's built on, with the licences. Electronic Arts' notice for Micropolis, which asks to go with every copy, comes with the game now.
- [x] Phase 4: text and docs: the game's voice, an overview of the architecture for contributors, a README that says how to build and play, and online play marked as a beta. The docs are done: [how CityLimits is put together](./architecture.md), and a README whose build was tried from a fresh clone on Ubuntu 24.04. The voice, settled with Tony Bark on 2026-12-23, is in four parts:
  - [x] Quitting and saving: quitting always asks, and offers to save when there's something to; a save that fails opens a window. An autosave is offered only after the game stopped without being asked to.
  - [x] The ticker: tips written as a tool would say them, in amber with the game's notices; blue for whatever can be clicked and nothing else; the newer of each pair of repeated jokes; and disasters that say a little more.
  - [x] The advisors' opinions of petitions, which open with what the advisor believes and end with their verdict.
  - [x] Title case for buttons, menus, and window titles.
- [x] Before phase 5, from Tony Bark:
  - [x] The main menu's skyline behind a region's windows, until there's a city on the screen.
  - [x] FNN's helicopter on the main menu, flying in front of the tower and away into the sky (`Shell/NewsHelicopter.swift`).
  - [x] FNN in a city played alone, where it covers the neighbours, and each one the city passes (`RegionDesk`). Disasters stay the game's own alerts, never FNN's.
- [x] Phase 5: packaging, as far as the Mac app. The rest is [left for later](#now-10). Windows is left out for now, as Tony Bark chose, and so is signing with a paid Apple developer account.
  - [x] The Mac app is signed and zipped, and carries what macOS 15 lacks. The script stopped at signing before, so it never made a package.

Settled with Tony Bark on 2026-12-23, after measuring what a city left alone earns. Once a city was steady, nothing it had built but its roads, rail, and stations ever cost it anything again. Power plants don't wear out, as SimCity 3000's do, since a nuclear one could melt down.

- [x] Phase 6: upkeep for power plants, parks, stadiums, seaports, and airports, as data a mod can change, and $25,000 to start with on Easy to make up for it.
- [x] Phase 7: the budget window, after SimCity 3000's: a page for income and one for expenses, each line with the year so far and what it comes to by the year's end, and sliders for taxes and funding. Its button takes the gear's place on the tool strip, as Tony Bark chose, and the settings are in the Escape menu alone.
- [x] Phase 8: loans, which a city in trouble may regret, settled with Tony Bark.
  - Three lenders, with one loan from each at a time: $1,000, $2,500, and $5,000, each paid back at 120% over ten years. They're a tab of the budget window, a card each, and a mod can change them. None during a disaster. The names are placeholders until Tony Bark's lore.
  - The first payment is at the end of the next full year, after everything else is paid, so a short year misses it. What's missed is carried over with a fee of a tenth of it, charged once, and nobody lends more until it's made up. A loan can be paid off at any time, for all that's owed. After two years behind in a row the lenders get up to half the year's income before the roads, until the city catches up, and a window says so once. It's never game over.
  - Kit Welsh warns against one before it's taken, from the city's own figures, and only backs it when nothing easier is left. He speaks up on the ticker when a year looks too short for a payment.
  - Before the first loan's money arrives, the city is backed up to a file of its own, whatever the autosave settings, and the ticker says `Backed up Joffburg`. The window that says the lenders come first offers to open it. A region has none, as its host keeps the saves.
  - A challenge's goal for funds counts what's owed against them.

Settled with Tony Bark on 2026-12-23, from a mock-up beside the windows as they were. Nearly everything was the same size and weight, so nothing in a window stood out, and several windows changed size with what was in them.

- [x] Phase 9: one look for every window, in `appearance.xml`: two weights of Figtree, three sizes for what a window says, pale panels under its facts, the accent only on what can be clicked or is chosen, and red only for a problem or money going out.
- [x] Phase 10: the city's window and the budget. The city's has tabs for an overview, its ordinances, with checkboxes, and a challenge's goals, all one size. The budget's pages are tinted for income and expenses, over one line of totals. Demand stays a window of its own.
- [x] Phase 11: windows that keep their size. Meet is the size of SimCity 3000's, with portraits the shape of its, seven to a row, so there's room for more advisors. Query has a building's own facts over what's around it. The advisors' windows, petitions, opinions, and replies have a least height.
- [x] Phase 12: tabs for the windows that hold the most: hosting has its players and its rules; Online has the regions and an invite; a scenario has its details, its goals, and its disasters. Each is one size on all its tabs. Help's and About's tabs are switched by Hudini. The windows were then looked at in 800 by 600.
- [x] Phase 13: the windows people speak in, a petition's, an advisor's, an opinion's, a reply's, and the loan's, get the look the others got: their words on a pale panel, and what a choice comes to as figures.

Settled with Tony Bark on 2026-12-24. The classic games gave the city a score, and SimCity 4 made it the mayor's. CityLimits rates the mayor, from -100 to 100, by how life is in the city and by what the mayor did. The window says what's behind it, and a city's size and growth don't count, so a small, steady town can love its mayor. It never ends the game.

- [x] Phase 14: the rating, `MayorRating`. It moves a little each month towards what residents make of crime, pollution, traffic, taxes, jobs, power, and services, and of petitions turned down, deals broken, and loan payments missed, which they forgive in time. It's kept in the city's file and nothing shows it yet. A mayor whose city empties keeps the rating they had.
- [x] Phase 15: the rating in the city's window, which is two columns now, the city and its mayor. Under the rating is which way it's going, and a bar for each thing residents judge by, the best first, rather than only the ones they like and dislike the most: a bar shows how much. A petition's figures have its rating: residents mind theirs being turned down, but a deal such as Draxon Tigerpaw's being taken.
- [x] Phase 16: what goes by it. Nothing in how a city grows does: what makes a mayor unpopular already costs the city.
  - [x] A challenge's goals, and what mods can wait for in a petition, an advisor's topic, or the news.
  - [x] The news as the rating climbs to 25, 50, and 75, or falls to -25, -50, and -75, with stories of a mayor who's liked or isn't, and the Planning Advisor's advice: what residents mind the most and what to do about it, or what they like.

The band is done.

### 1.0: a new cycle

As feature bands of their own, in this order:

- [x] **1.0.1xx: Final touches**, for how the game is to use, and the groundwork the next band builds on.
  - [x] Fixes from going through the game for lost work and friction: autosave counts paused time, quitting from painted land says it's lost, the main menu tells of settings that couldn't be read, and the ticker says when the city is paused.
  - [x] Cmd+S and Cmd+O on a Mac, beside Ctrl.
  - [x] Undo and redo for what's built, until time moves, outside a region (`StrokeHistory`).
  - [x] Help by topic, with one on getting started; a tip with the first city opened after each start; and settings to turn off that window and the tips on the ticker.
  - [x] Less friction: a disaster's headline goes to it, the budget opens by itself only when things get worse, news holds still under the pointer, `+` and `-` zoom, and damaged settings are kept.
  - [x] Data views that can be read without telling their hues apart.
  - [x] The bar redrawn, with a bigger demand meter, the year's balance, and residents' face.
  - [x] A [developer console](./console.md), alone or for a region's host, whose cheats wait for `testingcheats true`.
  - [x] People leaving count against the mayor's rating, so taxing a city empty no longer ends in a good one.
  - [x] Groundwork for 1.0.2xx: an ordinance's levels, read from a mod, checked, in the schema, and kept in a region's rules. Nothing picks one yet, so an ordinance with levels plays by its own numbers, as it does in a version that doesn't know them.
- [x] **1.0.2xx: Mods the mayor can tune** while playing, as SimCity 4's can be: an ordinance can have up to five levels, each with a name, money, and effects of its own, and the mayor picks one, with the ordinance on or off. It starts at 1.0.200.
  - [x] Phase 1: the city. Picking a level is a command, `level <ordinance> <level>`, so that replays and regions stay in step; the level's money and effects count; and it's kept in the save. Only the developer console and the server take the command yet.
  - [x] Phase 2: levels in the Ordinances tab, in a list that opens from the ordinance's row, and three each for the game's own Neighbourhood Watch and Pollution Controls. Changing the level of an ordinance that's on is a headline.
  - [x] Phase 3: levels in the bylaws example and the modding guides, and a run in a hosted region. A mod that changes an ordinance's money or effects takes its levels away unless it gives its own.
- [x] **1.0.3xx: Hudini's new parts**, in place of what CityLimits made do with, and two things it couldn't have before: windows that work from the keyboard, and a larger interface for people who can't read small text. It starts at 1.0.300.
  - [x] Phase 1: the new Hudini, with every window compared before and after. Tabs, sliders, checkboxes, scroll bars, and shadows are drawn its way, and the map leaves alone the keys a window uses.
  - [x] Phase 2: Hudini's pop-up lists, boxes, and scrolling pages in place of the game's own, for the levels of ordinances, the panels behind text and figures, and the pages in Settings.
  - [x] Phase 3: the keyboard in windows: Tab from control to control, Ctrl+Tab from tab to tab, and Enter and Escape on a window's own buttons. Enter answers no question that would cost something. Keys for the map and the tools are planned later.
  - [x] Phase 4: the main menu as a document, on Hudini's new `<Shell>`, which takes the whole screen. It looks as it did, and works from the keyboard, with the arrow keys too. The skyline, the tower, and the helicopter are still the game's to draw.
  - [x] Phase 5: a setting for the interface's size, from 100% to 200%, or what the window has room for. The city stays as it is.
  - [x] Groundwork for 1.0.4xx: a mod's public service and the buildings that provide it, read, checked, in the schema, and kept in a region's rules; and its funding, set by a command, `funding <service> <percent>`, and saved. Nothing in a city goes by a service yet, so its buildings do what they did, as they do in a version that doesn't know services.
- [x] **1.0.4xx: Services from mods**, such as education or health, over the buildings of 0.9.2xx's phase 4. A mod names a service and says which of its buildings provide it, and they share one funding. It's the way in for what Micropolis never had; the game adds none itself. Buildings stay 3 by 3. It starts at 1.0.400.
  - [x] Phase 1: services in the city. How many residents a service reaches, by its buildings' strength and reach, and by its funding, which counts for what the buildings do around them too; a condition for petitions, advisors, and the news to go by; and, once a city has the people a mod says, residents who mind being without it, in the mayor's rating. The budget window shows what it costs with the deals until phase 3.
  - [x] Phase 2: Civic, a group on the tool strip that's there only when a mod has a building with a price. Its row has each building's picture under its public service, with how many residents that reaches, and a building keeps its place in it with no drawing of its own. One drawing from the mod serves the map, the button, and the Query window.
  - [x] Phase 3: services in the budget, each with a line and a funding of its own beside fire and police, in the Query window, and in the data views. While one of its buildings is held, the map shows how far the service would reach, and the pointer how many residents. The Education example mod has a school, a library, and a college, drawn for it, and the modding guides cover all of it. Tried in a region hosted by the server and by the game.
  - [x] Phase 4: the outline for every building that does something around it, as Tony Bark asked: fire and police stations by how many residents they'd reach, and coal plants, ports, stadiums, and mods' buildings by where they'd change pollution, crime, or land value, in red where that's harm. Zones and parks have none, since many are placed at once.
  - [x] Phase 5: groundwork for 1.0.5xx: [Nightwing](https://github.com/tonytins/Nightwing), and what runs a script beside a city, in a package of its own, so the core stays free of Lua. A script is told of something, answers with commands, and has a memory. One that fails or never ends is stopped. No mod can bring one yet, and cheats are refused until it's settled whether a script may use them.
- [x] **1.0.5xx: Scripting**, in Lua, with Nightwing. A mod's script runs beside the city, never inside the simulation: once, in the session or on a region's host. It hears what happens and answers with the commands the developer console and the server take, cheats among them, with no switch to turn on first. It starts at 1.0.500.
  - [x] Phase 1: mods in saves. A city remembers the mods it has used and what each added, by name, for as long as something of theirs is in it, so one that's missing is named on the ticker, however often the city is saved without it. The settings' Mods page lists them, and takes what one left out of the city: its buildings are cleared, its zones become plain ones, and its ordinances and funding are forgotten.
  - [x] Phase 2: a mod's script in a city played alone. One `script.lua` beside `mod.xml` hears each month and year, reads the city by the names petitions go by, orders commands, and has a memory that's saved with the city. The settings say which mods have one, and one that fails is stopped and named.
  - [x] Phase 3: the rest of what a script hears: disasters, petitions, ordinances, offers, deals, loans, and what it was refused, each with its details in one table; the console's cheats; and what it prints, in the developer console. Scripts that set each other off without end are stopped.
  - [x] Phase 4: scripts in regions, run by the host, once for each city. Players who join need nothing. The region keeps the scripts with its rules, and what they remember in its log. Everyone hears of a script's cheats, once for each mod and city while the region is open.
  - [x] Phase 5: the settings' Mods page as cards, after The Sims 4's pack settings, with a switch for all mods and one for scripts, and checkboxes on every page; an example, a relief fund for a city that's short after a disaster; the modding guide; and solar panels, the game's first small building, 2 by 2 and placed by dragging, from Tony Bark's drawing. Mods get what they need too: buildings that make power, and small ones. They're the first try at buildings with more to them, ahead of unlocks.
- [x] **1.0.6xx: Scripting, further.** Scripts see and hear more of the city, change more of it without cheats, and speak to the mayor with headlines, questions, and windows of their own, so a mod can bring a way of playing the game doesn't have. The groundwork for unlocks goes in here, where nobody sees it. It starts at 1.0.600.
  - [x] Phase 1: the game's content as mods. What the base game brings is a folder for each part of it, laid out as a mod is and read by the same code, to lead by example. A copy of one in the mods folder goes over the game's own.
  - [x] Phase 2: see and hear more of the city: its name and year, its jobs, who's leaving, what the mayor is rated on, ordinances, what's built, and tiles. The city opening, zones and buildings placed, bulldozed, or lost, milestones, and blackouts.
    - [x] First, a game that opens with its own files missing: on the copy in `common/`, or on Micropolis' numbers, kept in Swift for that alone.
  - [x] Phase 3: change more of it: a script has things going in a city, such as a festival, for a time or until it's lifted, with what an ordinance can change and a line in the budget. The groundwork for unlocks is in, where nobody sees it: what it takes, and what a city has earned.
  - [x] Phase 4: speak up, with headlines, questions, and a window of a mod's own. Questions are for a city played alone at first, and wait in the save until they're answered. Nothing a mod says opens by itself.
  - [x] Phase 5: what a bigger mod needs, City Limits of Tomorrow among them: a script in several files, settings the player picks in the game, and the face of whoever is asking on a question or a mod's window. A region keeps its host's settings with the rest of its mods.
- [ ] **1.0.7xx: Unlocks**, buildings a mayor earns as the city grows or does well, and never loses once they're earned. The stadium, the airport, and the seaport start out locked. The band's final phase is 1.1.
- [ ] **1.1** introduces unlocks, and with them City Limits of Tomorrow, a pack that fleshes out TPaw, made with only what any modder gets and switched off until the player turns it on. The MultiPhone sold because it was simple, and Draxon Tigerpaw can't think how to top it, so he launches products as elaborate as his plans to win the mayor over. The mayor takes all of a launch, the sensible part, or none, and the city lives with it for a while. He's seen up to his grin, and no further.
- [ ] **1.2** brings a Film Commission, whose plan is still to be fleshed out.

Left for after that:

- **A warning** seconds before a disaster that strikes by chance. The simulation would have to hold the disaster back, which changes cities, saves, and online play.

## Releases

| Line | Milestones | What it is |
|---|---|---|
| 0.1 to 0.5 | New Dullsville to Senri | The C# build, kept on `legacy/csharp`. See [its roadmap](./archive/roadmap-0.5.md) |
| 0.6 | [the port to Swift](#the-port-to-swift-06), [Kobe](#kobe-zone-types-and-xml), [Hakone](#hakone-city-and-scenario-formats) | The game in Swift, zone types as data, definitions and scenarios in XML, and the city and scenario formats at version 1 |
| 0.7 | [Yokohama](#yokohama-online-play) | Online play: a region of up to four cities, hosted from the game or a server |
| 0.8 | [files and polish](#08-files-and-polish) | The city file finished, a program to move older files, a new icon, loading screen, and main menu, and then polish |
| 0.9 | [the advisors and the petitioners](#09-the-advisors-and-the-petitioners) | The last of 0.x: the advisors and the petitioners, and polish |
| **1.0** | [a new cycle](#10-a-new-cycle) | Current. Final touches, then mods the mayor can tune, services from mods, scripting, and unlocks |

0.x is a prerelease, and none of its lines from 0.6 on is kept for the long term, as Tony Bark chose on 2026-12-17.

Milestones from Senri on are named after Japanese cities and towns, with no theme to match. 0.8 has no name.

## Risks

- **Online play on real networks.** It has been tried on virtual displays, over a forwarded port and slowed lines, but not over the internet. Nobody outside the project has reviewed [how a connection is sealed](./network.md).
- **Determinism.** One use of the clock or the system's random numbers in the simulation, and cities in a region drift apart. The checksums catch it, but only after it has happened.
- **Art.** The tiles are Micropolis', under the GPL. New art has to be Tony Bark's own or compatible with it.
- **One person's evenings.** Nobody else reviews or tests the game.

## Milestones since 0.6

Newest first. All are done but for the open step in Yokohama's phase 3.

### 0.8: Files and polish

Version 0.8. It tidies the architecture and settles the file format, so what comes after can add to both without taking them apart, and then gives the game a look of its own from the icon to the main menu.

#### The files

Version 1 of the city file left 0.5's layout behind, but the code didn't. Until phase 3, every save was built as the sections of a 2.0 save, with the map as rows of characters, and the boxes were cut from that; opening one went the same way back. Yokohama then added a box for nearly every feature, the habit [the archive](./archive/README.md#what-happened) describes.

Settled with Tony Bark on 2026-12-17:

- **Fewer, bigger boxes.** 14 become 7. `ZTYP`, `CHAL`, and `SCEN` stay as they are, and:

  | Box | Takes in |
  |---|---|
  | `CITY` | `IDNT`, `MODS` |
  | `BUDG` | `ORDN`, and the deals' money from `NBRS` |
  | `NBRS` | `NEXT`, `MONY`, `CTRC` |
  | `RSME` | `VHCL` |

- **Everything can grow.** In early version 1 only a box could gain a field, and an older CityLimits lost it on saving. A group gets a length, so it can gain fields too, and fields a reader doesn't know are kept and written back, as unknown boxes are.
- **Names are reserved, not boxes.** A box a reader doesn't know is already kept, so an empty one would hold a place nothing needs. The format's page lists the names set aside for later, and a prefix for boxes mods may add. The header, whose places are fixed, gets a few spare bytes.
- **It's still version 1**, as Tony Bark chose: CityLimits is a prerelease, and this finishes the format rather than starting another. The spare bytes come right after the version, where an early version 1 file has its first box. They're zeros, which no box's type is, so a reader can tell the two apart, and 0.7 refuses the new file rather than misreading it.
- **Moving files between versions leaves the game.** `citylimits-files` is a package below the core that knows the files and nothing of the simulation, and `citylimits-converter`, a program on that package alone, moves early version 1 files to the finished layout by rearranging what they hold. It keeps the originals. That takes the last of the older formats out of the game, as far as it can go.
- **It reads early version 1 and nothing older.** A 2.0 save still goes through 0.6 first. Its map would have to be translated, not moved, which would bring its old reader back for good.

Phases, each leaving the game working:

- [x] Phase 1: the package. The container, the boxes' shapes, JSON, and the Micropolis city's words move to `citylimits-files`, and the core depends on it. No file changes: the built-in challenges, Bridgeport, and a region run for 3,000 steps came out byte for byte as the build before wrote them, but for the ids, which are new each time.
- [x] Phase 2: the program, `citylimits-converter`, in a package of its own. It takes over from `citylimits convert` between a city or a challenge, its JSON, and to a `.cty`; `FileConversionTests` covers it, and the built-in challenges and Bridgeport came out byte for byte as the game's command wrote them. Making a `.scn` from XML stays with the game, as `citylimits challenge`, since it grows a city, and so does opening a `.cty`, since it mends one. The game knows a 0.5 city only to say where to turn. Any file it can't open is listed, and kept when a city is saved over it, which phase 4 needs for early version 1 files.
- [x] Phase 3: the city reads and writes its boxes itself, and the 2.0 sections are gone, from checksums and the check for unsaved changes too. `CityWriting.swift` and `CityReading.swift` do it, and `CitySnapshot` is a city in memory. 392 files came out byte for byte as the build before wrote them: cities of every kind, after each disaster, in a region, opened again and run on, and with each box missing in turn. The built-in challenges gave the same reports.
- [x] Phase 4: the finished version 1, its [page](./city-file.md) and schema, and the program's move to it, all at once: cities, challenges, and the cities of a region, a folder at a time. The built-in challenges are moved, and gave the same reports. The game refuses an early version 1 file, naming the program that moves it, and never saves over one without keeping a copy. 84 early cities came out of the program byte for byte as the game writes the same cities, and a region from 0.7's layout was moved, opened, and run on.

Breaking, and in the changelog:

- 0.8 doesn't open a city or a challenge from 0.6 or 0.7 until it's been moved.
- A region's log is checked against checksums, which changed in phase 3, so 0.8 can't replay one from 0.7. A region has to be closed in 0.7, with no city in a disaster, before it's moved.

#### The new look

The icon was drawn for a game about one building, and the loading screen only passes the time. Settled with Tony Bark on 2026-12-17:

- **The icon's tower becomes a landmark**: stepped, with a water tower on its roof and a skyline behind it, keeping its blue windows by day on one side and lit ones by night on the other.
- **The start menu becomes the main menu**, with its options on the left, the same tower on the right, and a skyline scrolling behind it in layers, the near ones faster.
- **The loading screen loads the game**, over that skyline, and one of its phrases tows the main menu in.

Phases, each leaving the game working:

- [x] Phase 1: the tower and the icon, with a simpler drawing for the smallest sizes. `icon.svg` is the icon and `icon-small.svg` the one for 24 pixels and under, and `packaging/icons.sh` cuts the tower out for the menu, as `Assets/tower.png`.
- [x] Phase 2: the main menu and its skyline, which a setting can hold still. `Shell/Skyline.swift` draws the city from a seed, behind the loading screen too, and `MainMenuLayout` places the rest for any size of window; `MainMenuTests` covers both. It was looked at from 800 by 600 to 1920 by 1080, still and moving, and without its tower.
- [x] Phase 3: loading, in steps between frames, with the images, and the lists of cities and scenarios, read in the background (`InBackground`, `GameAssets.loadMore`). The window was blank for the 0.15 to 0.3 seconds the images took, and stopped for up to 0.18 more before the menu with 200 saved cities; now the skyline shows first, and the longest stop is 0.04. Those are a release build's times on a virtual display.
- [x] Phase 4: the tow, and a setting to skip it. One of the loading screen's phrases brings the menu in, with more behind it (`LoadingPhrases`, `Tow`). `MainMenuTests` covers how it moves, and it was looked at frame by frame, cut short by a click, and turned off.

### Yokohama: Online play

Version 0.7: a region of two to four players, each with a city of their own, on land they share, whose cities meet at their edges through the connections Senri's N5 brought. A region is hosted from the game, or by a server with no window that can stay up.

Settled with Tony Bark on 2026-12-16:

- **The server has the final word.** It checks every command, gives it the step it runs at, and sends it out. Each client runs its own copy of the city from those commands, since the same seed and the same actions make the same city. No city state is sent after joining.
- **Drift is caught, not trusted away.** The server sends a checksum of each city every so many steps. A client whose copy differs loads the city again from the server.
- **Cities meet once a month.** What one city means to another, its population, connections, and deals, goes out as a notice from the server that takes effect at a set step. A client runs only the cities it's looking at, and neighbours may be a month behind.
- **Joining is the last save and the commands since.** A city can't be saved during a disaster, so a newcomer gets the last calm save and replays the rest. The server recovers from a crash the same way.
- **Every client runs the server's version and definitions.** One that doesn't is told what differs and turned away, since its copy would drift. The disaster switches aren't in a save, so the server sends them.
- **The region pauses when nobody is connected.** At normal speed a year takes 192 seconds, so a region left running overnight would age 150 years. While someone is connected, every city runs on one clock at the host's speed, and an absent player's city runs on with random disasters off.
- **The protocol follows VentureOS' `vdb`**: lines of text with size limits, a hello that lists features, `ok` or `error` and a reason, a newcomer the host chooses to trust, sealed lines, and recorded conversations the tests replay. Where `vdb` has one connection that asks and is answered, a region has several, and the server also sends without being asked.
- **Trust starts with an invite, and needs no certificates.** The host and each player have a long-term key pair, and only the public halves are sent. The host gives a player a line to paste, with the address, the fingerprint of the host's key, and a code that works once. The host still clicks Trust, and after that each side remembers the other's key. This replaces `vdb`'s pairing, which sends a computer's secret once in plain text.
- **Connections are sealed with a hybrid key exchange where the system has one.** X-Wing pairs X25519 with the lattice-based ML-KEM-768, so traffic recorded today should stay closed while either holds. Both the long-term keys and a fresh pair for each connection go into it, so a key stolen later doesn't open earlier sessions. The lines are then sealed with ChaCha20-Poly1305, as `vdb`'s are. The handshake follows the Noise protocol's design, and has a version name of its own, since X-Wing is still a draft.
- **A Mac older than macOS 26 uses X25519 alone**, through the same handshake, since Apple's CryptoKit has no X-Wing there. The packages still run from macOS 15. X25519 alone is used only when one side has nothing better: the invite says what the host can do, both sides check that the offers they saw are the ones that were sent, and a pair that has used the hybrid never drops back by itself. The game shows which one a connection uses. A host can insist on the hybrid, which is off at first: players receive the same commands and chat, so one player on X25519 alone leaves a recording open to a future quantum computer.
- **Agents get a client of their own**, apart from the game, which takes no remote control. It watches first: it reads cities, budgets, and news, and can chat. Letting an agent play a city is left for later, as each host's choice. A host has agents off, watching, or watching and talking, and they start off. An agent says a line every 10 seconds at most. Players' messages reach it marked as content, not instructions, but marking alone doesn't stop a message that's written to mislead, so what it can do at all is kept to looking and talking.
- **Packages**, approved by Tony Bark: Apple's swift-nio for networking and swift-crypto for the sealed lines. Each comes in a change of its own. swift-nio isn't known to support Windows yet, so that's checked before a Windows build is promised.

Settled with Tony Bark on 2026-12-16, before phase 4:

- **Four cities share one land**, as Tony Bark suggested. The generator that makes a city's map makes the region's, so rivers cross from one city to the next. Woods and lakes grow in number with the land, and a single city's map stays as it is. One quarter in a region may be dry, which is a reason to trade.
- **Each city is still a simulation of its own**, and touches two others. Its two outer sides keep made-up neighbours, and a disaster stops at the border.
- **A player has one city online, and may have all four offline.** An offline region is a hosted one with no port open. Its clock was settled again before phase 6, below.
- **Older regions keep everything but their land.** Players, trust, and the region's identity carry over, with the date, the settings, and each city's name, mayor, taxes, funding, and ordinances. What was built, its people, its power deals, and its graphs start again, and a city with less than $20,000 is topped up to that.
- **The tools go along the bottom in groups**: roads, zones, power, safety, leisure, and ports, with Inspect and Bulldoze on their own.
- **Claims that lapse and regions of more than four cities are dropped.** An election already replaces a mayor who's gone.

Settled with Tony Bark on 2026-12-16, before phase 6:

- **An offline region plays as SimCity 4 does**, as Tony Bark asked, until 0.9.7xx dropped it. Only the city the player is in moves on, and the others wait, each at its own date. A lone city still plays as the classic game does, since a side with no city has a made-up neighbour. Playing a single city outside a region stays as it is.
- **Online keeps one clock.** Hosting a region that was played alone brings its cities to the latest one's date, with no mayor and no disasters, after asking, and keeps a copy from before.
- **Every city and region has an id**, as Tony Bark suggested, so a region and its offline copy aren't taken for each other.
- **A waiting city still trades** on how it was left, and gets what it's owed when it's next opened. Contracts between a player's own cities are agreed at once.
- **Only power is traded.** Fire and police cover would need a design of their own. The seller's city goes short before the buyer's does. Any amount of money a city has can be sent.
- **Made-up deals run to the end of their term** when a real city comes next door, and that side offers no new ones. Roads and rail off an edge help demand whoever is there. Lines have to meet at the border only for a contract between players.

Phases:

- [x] Phase 1: commands. Everything a player does to a city, building, the budget, ordinances, deals, and its name, becomes one kind of checked command, with a log, replay, and the checksum. Offline play goes through it too, so there is one path and not two. The readers of 0.5's formats are removed: city saves 2.0, JSON scenarios 3.0, and JSON definitions 2.x. Done when a city replayed from its log matches the one that was played, on x86 and ARM alike. `CityCommand` is the command, `CitySimulation.perform` the one way in, and `CommandLog` the log; `CommandTests` replays a town's six years to the same city, from its founding and from a save, and holds its checksums to fixed numbers, which match on macOS and Linux on ARM and in an x86 build under Rosetta. The game doesn't write a log yet; the server will.
- [x] Phase 2: the server. It runs a region with no window, keeps each city's last save and log, and comes back from being stopped at any point. A host or a test drives it with JSON lines, and can compare two runs by their checksums. [The server](./server.md) describes it. It's `src/citylimits-server/`, a library the game can host with and a program over it. `RegionTests` opens regions stopped at every point, and a built server killed over and over came out the same as one left alone. It opens no network port, since an unsealed one would let anything on the computer drive it, so swift-nio waits for phase 3. So does running by the clock: with nobody to connect, a region would always be paused.
- [ ] Phase 3: joining. The server listens, with its connections sealed from the start, and runs by the clock. Network play is a session of its own beside play and the editor, joined by an invite. The game can host, with or without a city of the host's own, and players can chat. Done when a player can join mid-disaster, lose the connection, and come back to the same city.
  - [x] Step 1: the sealed line. Key pairs, invites, the handshake, and sealed lines, with no network yet, checked by recorded conversations, altered and downgraded ones among them. Adds swift-crypto. [Playing over a network](./network.md) describes it, and nobody outside the project has reviewed it.
  - [x] Step 2: the server listens. Connections, trusting a newcomer, running by the clock, and pausing when nobody's connected. A newcomer founds one city, which only their key can change, and gets its last save and the commands since. Adds swift-nio. [Playing over a network](./network.md) has the protocol, and `RegionClient` is the player's side for the game to use. A player written apart in Python, from that page, joined a built server and kept every command it was told of through 40 kills.
  - [x] Step 3: playing over the network. Every window's change goes through one place that acts at once or asks the server, so a window needn't know which. A stroke shows as pending until the server takes it. A small window in the centre, Tony Bark's idea, shows how far connecting has come with a progress bar, and stays until the region is on the screen, so a connection that breaks on the way is seen to. If one breaks later, the city freezes while the game tries again. Visiting a city in phase 4 uses the same window. On screen a player is a mayor, as Tony Bark chose. `RegionSession` is the session and `RegionLink` the connection under it, which reconnects by itself.
  - [x] Step 4: hosting from the game. The game runs the server inside itself, with a window to copy invites, let players in or remove them, and set the speed, the disasters, and whether the hybrid is required. The host can hand a city whose mayor is gone, or has lost their key, to another player, who is elected its mayor: the region hears of it in the news while it plays, as Tony Bark chose. Players chat in a window of their own, and the ticker carries what's said while it's closed. `HostSession` is the session, and `HostedRegion` the server on a thread of its own; a host who plays joins it as anyone does.
  - [ ] Step 5, after phase 4, so the guide shows the region as it will be: all of it together, two games and a server, and a guide to hosting. Players reach a host on a home network, through a forwarded port, or over a VPN; CityLimits runs no relay. [Hosting a region](./hosting.md) is the guide. Two Linux games played in a region on a server together, one through a forwarded port and a slow line, and came back after it was killed; a player on a Mac joined a server on Linux. What's left is a try between two computers, at home and over the internet.
- [x] Phase 4: the region. Its cities share one land, and a screen shows all of it.
  - [x] Step 1: the network in a package of its own, `citylimits-network`, for the server, the game, and the agent client alike, with no change in what it does.
  - [x] Step 2: shared land. A region grows one map from its seed, 240 by 200 tiles, and each quarter is a city's 120 by 100. A player founds a city by choosing a quarter. A region made before this moves to shared land when its host says so, with a copy of the old one kept. `RegionLand` is the land, and `RegionMove` takes an older region to it. A city goes by its quarter, so a region has nothing more to keep than its seed. `RegionMoveTests` moves a version 1 region, and one that a 0.7.122 server made moved on the server and in the game.
  - [x] Step 3: the region view. All four quarters on one screen, each with its city, its mayor, and its people. An empty one can be founded, and a city visited. Offline play has regions too. The screen is there, for a region over the network: `RegionView` draws it from what the host tells of each city, and a new mayor founds a city on it. Another mayor's city can be visited, to look and not to touch. `SoloSession` plays a region alone: it's hosted with no port, the player moves from city to city, and the clock waits for their windows. The same region can be hosted later.
- [x] Phase 5: the interface. The tools are grouped along the bottom, the region is a click away, and the left side of the map is clear.
  - [x] Step 1: the strip. Round buttons on top of the bar, one for each group, open a row of its tools, which stays open while the player builds, as Tony Bark chose. `ToolStrip` is the strip, in play, the editor, and a region alike, and a visitor has Inspect alone. Minimized windows wait at the right. The map scrolls clear of the strip and the bar, which used to cover its southern rows.
  - [x] Step 2: a switch between the region and the city, at the bottom left, in place of the menu's The region and the region view's way back, as Tony Bark chose. `RegionSwitch` is the switch, for a region joined, hosted, or played alone. City waits until there's a city to go to.
  - [x] Step 3: a mini map and data views, in place of the overview, after Tony Bark's idea. `MiniMap` shows the city at the bottom right, and `DataWindow` the simulation's maps in a window, with what their colours mean. `CityPicture` draws both.
  - [x] Step 4: the rest. `WholeWindows` brings a window back onto the screen when the game's own gets smaller or the window is opened again. The zones row fits as many zone types as a city can have, 255, at 800 by 600. The Help window and [the design page](./design/README.md) describe the new interface.
- [x] Phase 6: neighbours. Other players' cities stand at a city's edges in place of made-up ones, which fill the sides with no player. Players offer each other contracts, power first, as Senri's neighbours do, and can send each other money. A deal is paid and delivered by the server, so neither side can be charged for what didn't arrive.
  - [x] Step 1: offline time. In a region played alone only the open city runs, and hosting it catches the others up. Cities and regions have ids. `RegionDates` brings the cities together.
  - [x] Step 2: real neighbours. Each month the server tells a city who is next door, their people, and what meets at the border, and the city panel shows them and their mayor. It's a command only the region gives, `nextdoor`, kept in the city's log and its save.
  - [x] Step 3: money. One city can send another money, and a server stopped partway neither loses it nor pays it twice. Each city keeps the totals that crossed each side, and the region gives the other the difference. The Send button on the Neighbours tab came with it.
  - [x] Step 4: power contracts. An offer to buy or sell has an amount, a price, and years, and waits until it's answered or withdrawn. It's billed each month for what arrived. Breaking one costs a year's money, paid to the other mayor. Each city keeps its own side of the contract, and the region tells each what the other did.
  - [x] Step 5: the windows, the news, and the markers at the map's edges. Offers are made, answered, and broken from the Neighbours tab. The ticker tells what becomes of them, and of power that falls short, and the budget has a line for them. Each edge of the map has its neighbour's name, with an arrow where a road, rail, or power line leaves.
- [x] Phase 7: mods from the server. A player who joins gets what the region runs on from its host: the finished rules as one file, and the art they name, never the mods' own files. The player's mods are set aside while they're there, and nothing is put in their folder.
  - [x] Step 1: the rules file. A region writes down everything it runs on, zone types included, and keeps it with its art until the host changes it, so a mod updated or removed since doesn't stop the region opening. A mod can name its author. `RulesFile` is the file and `RegionRules` what a region keeps.
  - [x] Step 2: fetching. The rules come first, then the art the player doesn't have, each file by its hash and checked against it, and only once the host has let the player in. Without the rules a player can't join, as their game runs the city too; without some art, those zones look like their core zone. Fetched art is kept once for every region, with a limit, and the window that shows how joining goes shows the fetching too. `RulesFetch` is the player's side and `ArtCache` where the art is kept.
  - [x] Step 3: in the game. Mods, in the Regions window, shows what a closed region runs on beside what its host has, and Use my mods swaps one for the other. In an open region everyone can see its mods and who made them. `ModWindows.swift` has both windows, and `RulesChange` does the swap on a thread of its own.
  - [x] Step 4: the guides, and all of it together: two games and a server, with a connection cut partway through a fetch. [NET-11](./scorecard.md#online-play-07) has what was tried.
- [x] Phase 8: spectators and the agent client. Anyone can be invited to watch a region without playing in it, as Tony Bark asked, and `citylimits-agent`, a separate program, joins as a spectator and offers what it sees to an agent over MCP.
  - [x] Step 1: spectators, in the region, the protocol, and the server's commands. They have invites of their own, take no mayor's place, change nothing, and don't keep the clock running. An agent is a spectator that's marked as one. `RegionRole` is what someone is, and the server tests cover it.
  - [x] Step 2: the program, in a package of its own over the core and the network. A person has it join once, and it reads the region, a city, its map, and the news as JSON. Whatever players wrote is kept apart from the rest. `RegionWatch` is the agent in a region, and [the guide](./agent.md) describes it.
  - [x] Step 3: MCP, written by hand, for clients from before and after its 2026-07-28 version. Its five tools read the region, a city, part of the map, and the news, and say a line. A model has no way to join, and never sees the invite, the key, or the address. `MCPServer` is the protocol and `AgentTools` the tools.
  - [x] Step 4: in the game. The host invites spectators and agents and chooses what agents may do, players can spectate from the game, and agents are marked in the list, the chat, and the news. As Tony Bark chose, a player has a bust in silhouette beside their name and an agent a robot, drawn in the style of the tool strip's icons and not as emoji. The icons are characters in the game's font, and `RegionRole.swift` in the game puts them there.
  - [x] Step 5: the guide, and all of it together: two games, a server, and an agent. [Hosting a region](./hosting.md#spectators-and-agents) and [The agent](./agent.md) are the guides, and [NET-12](./scorecard.md#online-play-07) has what was tried.

The way of playing together comes from SimCity 2000 Network Edition, fetched mods from the SimCity 4 Multiplayer Project and [Luanti](https://www.luanti.org/), which sends a server's finished definitions and its media by their hashes, and the region from SimCity 4 and SimCity (2013).

### Hakone: City and scenario formats

Version 0.6.3xx, named for Hakone's *himitsu-bako*, the puzzle boxes with hidden compartments: a plain Micropolis city, with CityLimits' own parts tucked in behind it. The city and scenario formats start again at version 1, following the forward compatibility rule rather than the C# build's habits.

[The archive](./archive/README.md#what-happened) tells what went wrong with the formats before it.

Settled with Tony Bark on 2026-11-19:

- **Cities are `.ctyx`**, the name the 2.0 saves took in 0.6.215, as Tony Bark chose; the signature below tells the two apart. A file is the 27,120-byte body of a Micropolis `.cty`, the map as Micropolis tile numbers with its histories, money, time, tax, and funding, followed by a CityLimits trailer. The body is the authoritative map, so CityLimits writes and reads its tiles as Micropolis numbers exactly; radiation is part of the tiles, as in Micropolis, and so are the fires and floods of a `.cty`. Maps are Micropolis' 120 by 100.
- **The trailer** is the signature `\x89CTYX\r\n\x1a\n`, as Tony Bark chose to match the extension, the version, 1, then boxes, each with a type, a flags byte (bit 0: critical), and a length, then one checksum over the whole file. There is no list of parts: the boxes are the list. A box may gain fields at its end, each with a default, and an older reader reads those it knows and skips the rest by the box's length. Only an addition that changes meaning, such as one an older reader would get wrong rather than lose, is a box marked critical.
- **Older readers** skip an unknown box that isn't critical and write it back byte for byte, and refuse a file with an unknown critical box, naming it. An addition that describes the map's tiles is critical, so kept data can't go stale against a changed map.
- **The boxes** hold what Micropolis has no place for: the name and the seed, the founding year, the mods, a challenge, ordinances, neighbours and their deals, the budget beyond the three funding levels, the facilities' demand caps, vehicles, and `resume`.
- **`resume`** carries the simulation's working state, its random numbers, traffic, pollution, coverage, and the rest, so a city opens and runs on step for step. Without it, as from a plain `.cty`, CityLimits works them out again as Micropolis does.
- **Micropolis** refuses any file that isn't exactly 27,120 bytes, so a `.ctyx` doesn't open there; Export for Micropolis writes the body alone as a `.cty`. A plain `.cty` opens in CityLimits as a city with no boxes.
- **Challenges are `.scn`**, the same container with the signature `\x89SCNX\r\n\x1a\n` and its own version, 1: a city with a critical `scenario` box holding the challenge as XML. One file a challenge, its city inside. SimCity 2000's scenarios share the extension, and the signature tells them apart.
- **Test scripts and mod definitions stay text**, in XML from Kobe: the seed-and-strokes runs agents and the tests use, and the files mods change. Both start again at version 1, with optional parts that have defaults and a `requires` attribute for an extension an older reader must not skip.
- **A JSON mirror** of `.ctyx` and `.scn`, `.ctyf` for a city, is for debugging only: the body's fields and an object per box, with an unknown box kept as base64. The game neither lists nor saves it; a command converts a city to it and back. A 2.0 `.ctyf` still opens in the game, and saves as a `.ctyx`.
- **`settings.json` stays as it is**, shared with the C# build, and may move to TOML later.
- **The 0.5 formats**: city saves 2.0, JSON scenarios 3.0, and definitions 2.x are read until 0.7, the network update, and never written, as Tony Bark chose on 2026-12-15. A scenario, JSON or XML, can start from a 2.0 city, so the readers go together. The built-in challenges are converted once.
- **Packages**, approved by Tony Bark: swift-argument-parser for the command line, swift-log, and swift-configuration for debug switches, brought in by Kobe's phase 0.

Settled with Tony Bark on 2026-11-19, after the plan:

- **Logging.** The core logs through swift-log's API, so it is no longer free of packages; the game and the command line choose where the log goes.
- **The checksum** is CRC-32, over the whole file.
- **A second map layer.** The body holds each zone as its core zone, a hotel as commercial, so an exported `.cty` still makes sense, and a box beside it lists the zones whose type differs from their core zone's. After Kobe, that fallback is the design rather than a misreading, so the box isn't critical: an older CityLimits, or one without the zone's mod, plays the zone as its core zone and keeps the box. An entry applies only while its zone is still there, of the same core zone, so one left by a version that bulldozed the zone is dropped. Kobe's tourist test mod tests it.

Settled with Tony Bark on 2026-12-15, before the first phase:

- **Other map sizes.** A `.ctyx` or a `.scn` holds 120 by 100 only. A test script's map can still be 16 to 512 a side, since it is grown from a seed and never saved; saving a city of another size is refused with a message.
- **Fields an older reader doesn't know**, at the end of a box it does, are lost when it saves the city, so it says so when the city opens.
- **The old schemas stay in `docs/schemas/`**, where the files 0.5 writes link to them. Only the old formats' pages move to `docs/archive/`.

Phases:

- [x] Phase 1: the map as Micropolis tile numbers, from one table the renderer and the `.cty` importer share, written and read back with nothing lost, proved by a round-trip test over built cities; `GitVersion.txt` at 0.6.300. The table is `MicropolisTiles`, and `MicropolisTilesTests` compares every tile, its traffic, and its hazard, over eight years of a port town, every disaster in a nuclear one, Bridgeport, and twenty generated maps. It found fire and radiation sharing a tile, which a number can't hold; fire now takes radiation's place, as in Micropolis.
- [x] Phase 2: the container: the signature, boxes and the critical flag, unknown boxes kept byte for byte, the checksum, and the JSON mirror. `CityContainer` is the file, `BoxShape` a box's fields, with defaults for the ones added later, and `CityMirror` the JSON, driven by the same shapes; `CityContainerTests` checks the layout byte by byte, newer and older boxes, and damage. A list inside a box can't gain fields, only the box itself. The command that converts a file comes with phase 3, once there are files to convert.
- [x] Phase 3: `.ctyx` version 1, with `resume`, Export for Micropolis, with the flags Micropolis keeps beside each tile's number, and plain `.cty` opening as a city; Load Game and saving use it, and a 2.0 city opens and saves as version 1. The first save over an older file keeps it in `Old saves`, and `citylimits convert` makes the JSON mirror and reads it back. `CityFileTests` saves towns, opens them, and runs both on in step. All 24 of Micropolis' cities open, run a year, and survive a save; two had broken buildings, which are cleared and reported. Micropolis' own engine opened the exports of four cities with the same money, date, tax, and populations, and ran them for two years. The facilities' demand caps are in `resume`, not a box of their own. A disaster has no place in the file, as Tony Bark chose, since a city isn't saved during one: saving, exporting, and converting are refused until it's over, while a `.cty` with one under way still opens.
- [x] Phase 4: `.scn` version 1, the editor saving it and the built-in challenges converted; the 2.0 city save's writer removed. `ChallengeFile` is the file, and `ChallengeFileTests` shows `aftershock.scn` runs on in step with the JSON scenario and 2.0 city 0.5 had, and that a save that fails leaves the file before it. The four built-in challenges report what the C# build did. `citylimits convert` made them, and makes a challenge of any XML or JSON scenario. The 2.0 writer is kept in the tests, for the reader's sake, until 0.7.
- [x] Phase 5: a written spec of `.ctyx` and `.scn`, with their schemas; `saving.md` and `scenarios.md` rewritten in their own terms; and a `docs/archive/` with the older formats' pages and the changelog before 0.6. The spec is [The city file](./city-file.md), and its schema `city-file.v1.schema.json`, for the JSON; `CitySchemaTests` fails when a box or a field in the code is missing from either. A reader written in Python from the page and the schema alone read four files, the port town and the built-in Aftershock among them, to the same numbers as `citylimits convert`, tile flags included.

### Kobe: Zone types and XML

Version 0.6.2xx, named for the port city, where many kinds of cargo come through one harbour, as many zone types come through three core zones. It comes before Hakone, whose second map layer records zone types.

Settled with Tony Bark on 2026-11-19:

- **Three core zones.** Residential, commercial, and industrial stay the engine's own: demand, the census, jobs, traffic, and growth are written for them.
- **Zone types are data.** A zone type names the core zone it is based on, with its own id, name, price, populations, and drawings, after Cities: Skylines' specialisations. The engine treats it as its core zone, with its own numbers, so a mod adds one with no code. Behaviour data can't describe, such as visitors arriving by air, is engine code, added when it is designed.
- **The map holds both.** A tile keeps its core zone, and a small number for its zone type, from a list of zone ids the city keeps once. The map stays the state.
- **Demand is shared.** A zone type draws on its core zone's demand.
- **Drawings.** A zone type uses its core zone's drawings at first, and can name its own.
- **A missing zone type falls back.** A city whose zone type's mod isn't installed opens with those zones as their core zone, keeping their ids, so installing the mod again brings them back.
- **XML.** Mod definitions, test scripts, and the scenario inside a `.scn` are XML, read with Swift's own `FoundationXML`, as Hudini reads UIScript, with no new package; a document with a `DOCTYPE` is refused, so no entity can be expanded. An element or attribute a reader doesn't know is ignored, and a `requires` attribute names the extensions it must understand. Schemas are XSD. `settings.json` and the `--json` scenario report stay JSON.

- **The debug mirror** of `.ctyx` and `.scn` is JSON, `.ctyf` for a city, for a quick look with tools such as `jq`.
- **Packages first.** swift-argument-parser, swift-log, and swift-configuration come in a phase 0 of scaffolding, before the zones, so every phase after has them, as Tony Bark chose.

Settled with Tony Bark on 2026-12-04, before phase 1:

- **The type is on the zone's centre**, as its level and power are, so a zone can't disagree with itself; the map keeps the list of ids, up to 255.
- **Types come from code until XML.** Phase 1 adds them from code and tests, and the JSON definitions aren't extended for them; mods add them from phase 4, in XML.
- **The palette's zone types** sit in a row after the zones, three to a row, each with its core zone's icon and a badge of its name's first letter until it has art of its own, as Tony Bark chose before phase 2.
- **A small feature in the 2.0 save.** The city save gains a `zoneTypes` feature, with no compatibility extras, since Hakone replaces the format.

Settled with Tony Bark on 2026-12-04, before phase 3:

- **A zone type's art is one image** in a fixed grid: the empty zone in the top row, then a row for each land-value class, low to high, with the levels left to right, each building 48 pixels square. The game checks its size, and a missing or wrong image is reported and drawn with the core zone's art. Templates for each core zone are in `docs/modding/templates/zone-types`.
- **Levels and classes stay the core zone's**, so the image's size is fixed by its core zone; lifting that can come later.
- **Residential types keep the base game's single houses.**
- **A type may name a palette icon** and its highlighted version, and keeps the letter badge without one.
- **Phase 3 before phase 4.** Phase 3 loads the art, named from code; phase 4's XML names it from a mod.

Settled with Tony Bark on 2026-12-15, before phase 4:

- **A scenario may hold `<definitions>`** of its own, zone types included, on top of the base game's.
- **A later mod's zone type replaces an earlier one's** with the same id, whole.
- **A mod is a `mod.xml`**, which says who it is, and definitions in any `.xml` files beside it. It has no version of its own for now.
- **The JSON formats are still read until the network update**: definitions 2.x and scenarios 3.0, but nothing new is added to them, and nothing writes them.
- **A point is separate `x` and `y` attributes**, and a tile check names its tile with `<where>`.

Phases:

- [x] Phase 0: scaffolding: the command line on swift-argument-parser, keeping its exit codes 0, 1, 2, and 3; logging through swift-log; and debug switches through swift-configuration; `GitVersion.txt` at 0.6.200. The command line is its own target, `CityLimitsCommands`, which the tests import; `--headless` and `--ticks` are the root command's, given before or after `scenario`; an option given twice is still refused. The core logs through swift-log's API, the game sends the log to stderr, and `CITYLIMITS_LOG_LEVEL` sets its level, a level it can't take said rather than ignored. 120 tests; the headless year and every built-in scenario run as before, and the game opens and starts a city.
- [x] Phase 1: zone types as data over the three core zones, each tile recording its type and the city its list of ids, with the fallback for a missing type. `CityDefinitions.addZoneType` adds one on a core zone, refusing one whose levels or land-value classes differ from its core zone's until it can have drawings of its own; a zone's centre holds its type, and growth, the census, trips, and the tile readout read the type's numbers through `zone(of:on:)`. The city save's `zoneTypes` feature (`ZTYP`) keeps them, and a type the definitions don't have plays as its core zone, keeps its id, and is named on the ticker. 129 tests, nine of them for zone types; the headless year, the C# parity checks, and every built-in scenario run as before.
- [x] Phase 2: the palette built from the zone definitions, a tool for each zone type. A stroke can name a zone type, laid at the type's price on the core zone it's based on; one the definitions don't have there, or one more than the map can name, is refused with its own reason, and a typed zone, like any zone, is bulldozed before it becomes another. The palette adds a row of zone types after the zones, residential's first, each by name. 133 tests; in the game, with a hotel and a suburb type added for the check, the row showed both, a hotel zone was laid at its price, and the readout named it beside a commercial zone; without them the palette is as before.
- [x] Phase 3: drawings: a zone type's core zone's art, or its own. A zone type can name an image in the grid of `docs/modding/templates/zone-types` (`ZoneArtLayout`), and a palette icon with its highlighted version. When a city opens, each type's image is checked for size and packed into a sheet of its own, drawn by tile numbers from `ZoneTypeArt.firstIndex` on; a missing or wrong image is named on the ticker and the type drawn as its core zone. A stroke's preview shows the type's empty zone. 137 tests, among them one that holds the templates to the size the game checks. In the game, with a recoloured hotel image and a suburb image of the wrong size added for the check: each hotel level and class drew as its commercial counterpart recoloured, the hotel's icon replaced its badge, the preview showed its empty zone, and the suburb's size was named on the ticker, its zones drawn as residential; without zone types the map draws as before.
- [x] Phase 4: definitions and test scripts in XML, with XSD schemas, starting again at version 1. One set of rules reads both formats (`FieldSource`), so XML and JSON can't disagree. What the XML reader doesn't know is ignored and named in the log, `requires` refuses what can't be, and a `DOCTYPE` is refused. Mods add zone types with their art, scenarios hold definitions and lay zone types, and the editor, `common/`, and every built-in scenario are XML. A challenge's strokes still to come keep their zone types in a small `strokeTypes` feature of the 2.0 save. 150 tests, among them six built-in scenarios' JSON originals read beside their XML; the headless year and every built-in scenario run as before. In the game, a mod's hotel showed its own icon and drawings and was laid at its price, a missing image and a mod needing an unknown extension were named on the ticker, and the editor opened a built-in challenge and saved it as XML.
- [x] Phase 5: a test mod with a tourist zone of hotels based on commercial, which Hakone's second map layer reuses, and the docs. It is `docs/modding/examples/tourism`, so players and the tests use the same one; its art is Micropolis' commercial art recoloured, until Tony Bark's own. 152 tests: the mod loads as a player's does, its images are the size the game checks, and its hotels grow, play as commercial zones without the mod, and are hotels again with it. In the game, a hotel was laid at its price, and a city of grown hotels opened with each building in the mod's art.

### The port to Swift (0.6)

Ported in phases, each checked against the C# build, as the scorecard's [port section](./scorecard.md#the-swift-port-06) records.

- [x] Phase 1: the Swift package, beside the C# projects, with the C# build moved to `legacy/csharp`.
- [x] Phase 2: the world and the simulation, matching the C# build's terrain, towns, and disasters step for step.
- [x] Phase 3: the formats, definitions and mods, scenarios, the command line, and Micropolis imports, matching the C# build's saves and reports.
- [x] Phase 4: play on raylib-swift and Hudini: the map and tools, the HUD, the windows, the start menu, saving, loading, autosave, scenarios, and saving held off during a disaster.
- [x] Phase 5a: the scenario editor as a session of its own.
- [x] Phase 5b: the docs.
- [x] Phase 5c: the C# projects removed from `main`, with their packaging, CI, and C# skills, which stay on `legacy/csharp`; CI on `main` builds and tests the Swift package.
- [x] Afterwards: the formats reviewed against the forward compatibility rule, as Tony Bark asked, which became [Hakone](#hakone-city-and-scenario-formats).

## Revision history

[The archive](./archive/roadmap-0.5.md#revision-history) has the lines from before 0.6. Their milestones' shares and estimates, such as "Kobe is 67% done", stopped with 0.8.

| Date | Change | Summary |
|---|---|---|
| 2026-12-26 | minor | 1.0.6xx is done, ending on phase 5: mods' scripts in several files, settings for the player, and portraits on what they ask and show. 1.0.7xx is next, whose phases aren't settled yet. |
| 2026-12-26 | minor | Tony Bark changed what's next: City Limits of Tomorrow moves to 1.1, with unlocks, and the Film Commission to 1.2. 1.0.6xx ends on what a bigger mod needs instead: several script files, settings, and faces on questions. |
| 2026-12-26 | minor | 1.0.6xx, phase 4 done: mods' scripts have headlines, questions for the mayor, and a window each, in Meet and on the ticker. Questions are for a city played alone, and the rest is in regions too. What was left of the band then was City Limits of Tomorrow. |
| 2026-12-26 | minor | 1.0.6xx, phase 3 done: mods' scripts have effects going in a city, saved with it and paid from its budget, and none of it is a cheat. A city can keep what it has unlocked, though nothing is locked yet. |
| 2026-12-26 | minor | 1.0.6xx, phase 2 done: scripts read and hear more of the city. Micropolis' numbers in Swift are free to differ from the game's files, as Tony Bark meant them to, and the test for them checks that a city works on them. |
| 2026-12-26 | minor | 1.0.6xx, phase 2 begun: the game no longer stops at launch when a folder of its own files is missing. Micropolis' numbers are in Swift as a fallback, as Tony Bark asked, and roads carry power in it. Feature bands are a guide now, after how .NET uses them. |
| 2026-12-26 | minor | Tony Bark changed what's next: 1.0.6xx ends on City Limits of Tomorrow, a pack about TPaw, in place of the Film Commission, which moves to 1.1. 1.0.7xx is still unlocks, and its final phase is 1.1. |
| 2026-12-25 | minor | 1.0.6xx begins, its five phases settled with Tony Bark. Phase 1: the base game's numbers, words, and art are folders laid out as mods are, in place of tables in Swift. The seaport joins the stadium and the airport in starting out locked, in 1.0.7xx. |
| 2026-12-25 | minor | 1.0.5xx is done, ending on solar panels, and on buildings that are small or make power for mods. Tony Bark settled what's next: 1.0.6xx is a bigger band of scripting, with the groundwork for unlocks under the hood, and unlocks move to 1.0.7xx. |
| 2026-12-25 | minor | 1.0.5xx, phase 5: Relief Fund, an example mod with a script, and a fuller guide to scripts. What's left of the band is groundwork for 1.0.6xx, whose plan isn't agreed yet. |
| 2026-12-25 | minor | 1.0.5xx, phase 5 begun: the Mods page as cards, with switches for all mods and for scripts, from a mock-up Tony Bark chose, and checkboxes throughout the settings. Mods no longer say `requires="scripts"`. |
| 2026-12-25 | minor | 1.0.5xx, phase 4: a region's host runs its mods' scripts, for every city there. |
| 2026-12-25 | minor | 1.0.5xx, phase 3: a mod's script hears of disasters, petitions, ordinances, deals, and loans, may use the console's cheats, and is heard in the developer console. |
| 2026-12-25 | minor | 1.0.5xx, phase 2: a mod can bring a script, which hears each month and year in a city played alone, orders commands, and has a memory saved with the city. |
| 2026-12-25 | minor | 1.0.5xx begins, its five phases settled with Tony Bark. Phase 1: a city remembers the mods it has used, and what a missing one left can be removed. |
| 2026-12-25 | minor | 1.0.4xx is done, ending on phase 5, groundwork for 1.0.5xx: Nightwing, and a package that runs a mod's script beside a city, which nothing uses yet. |
| 2026-12-25 | minor | 1.0.4xx, phase 4: what the game's own buildings would reach or change, shown while they're placed. Tony Bark put it ahead of the groundwork for scripting, which is phase 5 now, in a package of its own. |
| 2026-12-25 | minor | 1.0.4xx, phase 3: a public service in the budget, the Query window, the data views, and on the map while its buildings are placed, with Education, an example mod. |
| 2026-12-25 | minor | 1.0.4xx, phase 2: the Civic group, for the buildings mods put up for sale, and a mod's own drawing for a building. Showing what a building would reach while it's placed joins phase 3. |
| 2026-12-25 | minor | 1.0.4xx begins. Phase 1: a mod's public service works in a city, in its costs, its cover, its conditions, and the mayor's rating. |
| 2026-12-25 | minor | Groundwork for 1.0.4xx, which 1.0.3xx ends on: public services from mods, which nothing goes by yet. Tony Bark settled 1.0.4xx's plan, and put scripting, with his library Nightwing, ahead of unlocks as 1.0.5xx. |
| 2026-12-25 | minor | 1.0.3xx, phase 5: a setting for the interface's size. |
| 2026-12-24 | minor | 1.0.3xx, phase 4: the main menu is a document that takes the whole screen, and works from the keyboard. Tony Bark put it before the interface's size, which is phase 5 now. |
| 2026-12-24 | minor | 1.0.3xx, phase 3: windows work from the keyboard, with Tab, Ctrl+Tab, Enter, and Escape. |
| 2026-12-24 | minor | 1.0.3xx, phase 2: Hudini's pop-up lists, boxes, and scrolling pages in place of the game's own. |
| 2026-12-24 | minor | 1.0.3xx begins, as Tony Bark chose: Hudini's new parts, in four phases, with services from mods and unlocks each a band later. Phase 1 is done: the new Hudini. |
| 2026-12-24 | minor | 1.0.2xx, phase 3, the last: levels in the bylaws example and the guides, and seen in a region, hosted by the game and by the server. As Tony Bark chose, levels go when a mod changes the numbers they were made for, and the band ends with no groundwork for the next. |
| 2026-12-24 | minor | 1.0.2xx, phase 2: levels are picked in the Ordinances tab, and Neighbourhood Watch and Pollution Controls have three each, with numbers and a pop-up list Tony Bark chose from a mock-up. |
| 2026-12-24 | minor | 1.0.2xx, phase 1: an ordinance's level is picked by a command, counts, and is saved. |
| 2026-12-24 | minor | 1.0.1xx is done, ending on groundwork for 1.0.2xx: ordinances can have levels, which nothing picks yet. Tony Bark settled 1.0.2xx's plan, and that a band ends on the next one's scaffold. |
| 2026-12-24 | minor | People leaving count against the mayor's rating, by up to 40 points, as Tony Bark chose. |
| 2026-12-24 | minor | A developer console, with cheats that wait for `testingcheats true`, as Tony Bark asked for. Scripting over the same commands is planned for later. |
| 2026-12-24 | minor | The bar redrawn after a mock-up Tony Bark chose, with a lettered demand meter, the year's balance, and a face for the mayor rating. |
| 2026-12-24 | patch | Data views run from dark to bright, as Tony Bark chose from a mock-up. |
| 2026-12-24 | minor | A disaster's headline goes to it, the budget opens by itself only when things get worse, and `+` and `-` zoom, with smaller fixes for friction. |
| 2026-12-24 | minor | Help sorted by topic, a tip window, and settings for tips. |
| 2026-12-24 | minor | Undo and redo for what's built, until time moves, outside a region. |
| 2026-12-24 | patch | Cmd does on a Mac what Ctrl does: save, open, and leave the map still. |
| 2026-12-24 | major | 1.0 begun, with 1.0.1xx, which Tony Bark chose for final touches and groundwork. Mods the mayor can tune, services from mods, and unlocks each move back a band. First, fixes from going through the game for lost work and friction: autosave counts paused time, quitting from painted land says it's lost, the main menu tells of settings that couldn't be read, and the ticker says when the city is paused. |
| 2026-12-24 | patch | 0.9.9xx is done, and with it the bands planned for 0.9. The rest of phase 5, packaging, is left for later. |
| 2026-12-24 | minor | 0.9.9xx, phase 16 done: the news tells of the mayor's rating, and the Planning Advisor of what's behind it. |
| 2026-12-24 | minor | 0.9.9xx, phase 16 begun: a challenge can ask for a mayor rating, and mods can go by it. As Tony Bark chose, it never changes how a city grows. |
| 2026-12-24 | minor | 0.9.9xx, phase 15: the city panel's overview is in two columns, with the mayor's rating and a bar for each topic, from a mock-up Tony Bark chose. A petition says which answer costs rating. Refusing Draxon Tigerpaw or backing out is free of that, and taking the deal is not, as Tony Bark chose. |
| 2026-12-24 | minor | 0.9.9xx, phase 14: a mayor's rating from -100 to 100, worked out each month and kept with the city, in a box of its own. Nothing shows it or goes by it yet. |
| 2026-12-24 | minor | 0.9.9xx, phase 13: petitions, advisors, opinions, replies, and the word before a loan have what's said on a pale panel, and what a petition or a loan comes to is in figures. |
| 2026-12-24 | minor | 0.9.9xx, phases 13 to 16 planned with Tony Bark: the look for the windows people speak in, and a mayor's rating in place of a city score, which petitions turned down count against. What it unlocks is for 1.0. |
| 2026-12-23 | minor | 0.9.9xx, phase 12: hosting, Online, and a scenario's details have tabs, each one size, and the windows were looked at in 800 by 600. That's the last of the phases on what windows look like. |
| 2026-12-23 | minor | 0.9.9xx, phase 11: Meet is SimCity 3000's size with room for more advisors, Query has a building's own facts over its surroundings, and the windows people speak in have a least height. |
| 2026-12-23 | minor | 0.9.9xx, phase 10: the city panel has tabs for an overview, its ordinances, and a challenge's goals, all one size, and the budget's pages are tinted over one line of totals. |
| 2026-12-23 | minor | 0.9.9xx, phase 9: headings and values are bold, and the accent and red each have one meaning. Tony Bark added phases 9 to 12, on what windows look like, their tabs, and their sizes. |
| 2026-12-23 | minor | 0.9.9xx, phase 8: loans from three lenders, one from each at a time, with a tab of the budget window, a word from Kit Welsh first, and a backup before the first. Tony Bark kept all three at 120%. |
| 2026-12-23 | minor | 0.9.9xx, phase 7: the budget window has pages, year-end figures, and sliders, and a button on the tool strip in place of the settings'. |
| 2026-12-23 | minor | 0.9.9xx, phase 6: power plants, parks, stadiums, and ports have upkeep, and a city starts with $25,000 on Easy. Tony Bark added phases 6 to 8, upkeep, a new budget window, and loans, before phase 5 is finished. |
| 2026-12-23 | patch | 0.9.9xx, phase 5 begun: the Mac app is signed, zipped, and carries the library macOS 15 lacks. Windows is left out for now. |
| 2026-12-23 | minor | 0.9.9xx: FNN covers a city played alone and its neighbours, as it does a region, and Tony Bark's drawing of its helicopter is kept in `docs/design`. Phase 5, packaging, is to be discussed next. |
| 2026-12-23 | patch | 0.9.9xx: FNN's helicopter flies past the main menu's tower. FNN in a city played alone, settled with Tony Bark, comes before phase 5. |
| 2026-12-23 | patch | 0.9.9xx: the main menu's skyline is behind a region's windows too, until there's a city on the screen. FNN's helicopter comes next, then phase 5, packaging. |
| 2026-12-23 | patch | 0.9.9xx, phase 4: the last part of the voice, title case for buttons, menus, and window titles. The phase is done; phase 5, packaging, is to be discussed first. |
| 2026-12-23 | patch | 0.9.9xx, phase 4: the third part of the voice, what the advisors think of a petition. |
| 2026-12-23 | minor | 0.9.9xx, phase 4: the second part of the voice, the ticker: its colours, its tips, its repeated jokes, and its disasters. |
| 2026-12-23 | minor | 0.9.9xx, phase 4: the voice is planned with Tony Bark in four parts, and the first is done: quitting asks, and offers to save, and a save that fails says so in a window. |
| 2026-12-23 | minor | 0.9.9xx, phase 4 begun: an overview of the architecture, how to build and play in the README, and online play marked as a beta in the docs. |
| 2026-12-23 | patch | About CityLimits and the README say who owns the SimCity and Micropolis names, the second in the words its licence asks for. |
| 2026-12-23 | minor | 0.9.9xx, phase 3: About CityLimits, with credits from Git and the licences of what it's built with. |
| 2026-12-23 | minor | Ships have somewhere to go: in to the port, a stop, and out, by the shortest way. Bridges open only for one on its way through. Shipwrecks are a rare roll by the shore. |
| 2026-12-23 | minor | 0.9.9xx, phase 2 begins with what Tony Bark found playing: ships got stuck at bridges, which now open for them and stop the traffic, as Micropolis' do, and the advisor window, laid out as SimCity 3000's, loses its list and its buttons but OK. From the list, an autosave with changes that weren't saved is offered when the game starts, and services, funding, and the ports' limits have tests of their own. |
| 2026-12-23 | minor | 0.9.9xx, Polish, planned with Tony Bark as the last band before 1.0, and its phase 1: the C# build's rows gone through on the Swift build. Mods a mayor can tune and services from mods move to 1.0, and online play is a beta. |
| 2026-12-23 | minor | Playing neighbours offline is dropped, not left for later: neighbours stay as SimCity 3000's are, as Tony Bark chose. The code for playing a region alone is gone. One from before can still be hosted. |
| 2026-12-23 | minor | 0.9.8xx is done. Playing neighbours offline, its phase 2, is left for later in 0.9. |
| 2026-12-23 | minor | 0.9.8xx, phase 3: a region online can have nine cities. Tony Bark put phase 2, neighbours played offline, on the back burner. |
| 2026-12-23 | minor | 0.9.8xx, phase 1: a region's land and folder can have room for nine cities, and the server runs one. |
| 2026-12-23 | minor | 0.9.7xx is done, with a button on the strip for the host's window. What were its phases 5 to 7 are 0.9.8xx, Nine Cities. |
| 2026-12-23 | minor | 0.9.7xx, phase 4: Online takes the place of Regions and Join Region on the main menu, a host goes straight in and plays while waiting, and a region can no longer be played alone. Tony Bark settled what comes next, as phases 5 to 7: nine cities, and neighbours that can be played offline. |
| 2026-12-23 | minor | 0.9.7xx, phase 3: the Neighbours map takes the place of the region view and its switch, and a player with no city has the region's quarters in a window. Tony Bark dropped offline regions, so phases 4, Online, and 5, the end of playing a region alone, are added. |
| 2026-12-23 | minor | 0.9.7xx, phase 2: a region's cities are on the Neighbours map, to visit, play, or found. The region view stays until phase 3. |
| 2026-12-23 | minor | 0.9.7xx, phase 1: the Neighbours map takes the place of the city panel's Neighbours tab. |
| 2026-12-23 | minor | 0.9.6xx, phase 4: a region's land is shaped before it begins, kept in its folder, and sent to its players. `region.json` goes to version 3 for new regions. The band is done. |
| 2026-12-23 | minor | 0.9.6xx, phase 3: the land is shaped on a screen of its own before a city or a scenario starts. |
| 2026-12-23 | minor | 0.9.6xx, phase 2: settings for the land a seed grows, with nothing in the game to set them yet. |
| 2026-12-23 | minor | 0.9.6xx, new cities, and 0.9.7xx, the Neighbours Map, planned with Tony Bark, and 0.9.6xx's phase 1: difficulty and a start year in New City. |
| 2026-12-22 | patch | Petitioners answer back once the mayor has. The in-universe text has all been gone over but the stories of Ishard and Draxon Tigerpaw, which are Tony Bark's. |
| 2026-12-22 | patch | The petitioners' pleas written afresh, each for a group of their own. |
| 2026-12-22 | patch | The advisors' advice and opinions written afresh as briefings, after the ticker's lines, and how advisors and petitioners speak set down in AGENTS.md. |
| 2026-12-22 | minor | 0.9.5xx, phase 4: the game's own triggers and pace as data a mod can change, with an example. Heavy traffic is news by the average alone, as Tony Bark chose. The band is done. |
| 2026-12-22 | minor | 0.9.5xx, phase 3: mods' news with triggers of its own, and more for anything to go by. |
| 2026-12-22 | minor | 0.9.5xx, phase 2: mods' own lines on the ticker, and the game's silenced. A saved city says which mods were left out. |
| 2026-12-22 | minor | 0.9.5xx begins, planned with Tony Bark in four phases, with its phase 1: tables of words for every mod. |
| 2026-12-22 | patch | The ticker's lines written afresh, the first of the in-universe text to be, with a running story about accordions. The advisors' advice and the petitioners' pleas are still to come. |
| 2026-12-22 | minor | 0.9.4xx, phase 3: Meet's petitions in a list, and advisors' headlines without their names. The band is done. |
| 2026-12-22 | minor | 0.9.4xx, phase 2: an advisor in a window of their own, which leaves Meet the portraits and the petitions. |
| 2026-12-22 | minor | 0.9.4xx begins, planned with Tony Bark in three phases, with its phase 1: a petition in a window of its own, and the advisors' opinions over it. |
| 2026-12-22 | minor | 0.9.3xx, phase 4: captions and deleting, and hover text the tool strip shares with Query, as Tony Bark asked. The band is done; the Meet window redrawn, 0.9.4xx, is next. |
| 2026-12-22 | minor | 0.9.3xx, phase 3: a gear on the tool strip, and the camera's row with the album in it. |
| 2026-12-22 | minor | 0.9.3xx, phase 2: the photo album. Planned with Tony Bark first, which made the tool strip's gear and camera row a phase of their own, phase 3, and captions and deleting phase 4. |
| 2026-12-22 | minor | 0.9.3xx begins, with its phase 1: photos of a city, each with its details inside. Tony Bark chose a photo album for this band, ahead of the Meet window redrawn, which becomes 0.9.4xx and no longer waits on Hudini. |
| 2026-12-22 | minor | 0.9.2xx, phase 5: Draxon Tigerpaw's deal for a warehouse, one for now, as Tony Bark chose. The band is done. |
| 2026-12-22 | minor | 0.9.2xx, phase 4: buildings as data, with TPaw's warehouse the first. Tony Bark chose to split it from Draxon Tigerpaw's deal, which is phase 5. |
| 2026-12-22 | minor | Bridgeport, a city Tony Bark built, comes with the game, listed in Load Game after the player's own. |
| 2026-12-22 | minor | 0.9.2xx, phase 3: residents ask for lower taxes, unless they're low already. What was left for 1.x becomes later bands of 0.9, as Tony Bark chose, with the Meet window and its petitions and advisors after SimCity 3000's first. |
| 2026-12-22 | minor | 0.9.2xx, phase 2: an advisor can be asked what they think of a petition. The band has also brought a built-in city, Bridgeport, and autosaves that only replace their own city's. |
| 2026-12-22 | minor | 0.9.2xx begins, with its phase 1: petitions in the Meet window, each brought by its issue's petitioner, to enact or turn down, and a refusal the city keeps for a year of the player's time. CityLimits' own art is under CC0, as a rule. |
| 2026-12-22 | minor | 0.9.1xx, phase 3: a mod's advisors have portraits, roles, and words, and topics of their own, with an example. The band is done; the petitioners, 0.9.2xx, are next. The tools' icons are under CC0 too. |
| 2026-12-22 | minor | 0.9.1xx, phase 2: the advisors' advice, raised on the ticker by the player's time, with the way to what it's about. The portraits are smaller, with a place each for 16, and under CC0. |
| 2026-12-22 | minor | 0.9.1xx begins, with its phase 1: the Meet window, the advisors' portraits, and a word from each. |
| 2026-12-22 | minor | 0.8.6xx, phase 4: what waits on the player goes by the player's time, so there's time to answer at any speed, and a disaster slows the game. 0.9's refusals and advice are planned by it too. |
| 2026-12-22 | minor | 0.8.6xx, phase 3: mods have a description and readings of their own in the Query window. The band is done, and with it what's planned for 0.8. |
| 2026-12-22 | minor | 0.8.6xx, phase 2: the Query window tells what only each kind of building can, with a way to the budget. The ticker loses its dots and gains tips, as Tony Bark asked. |
| 2026-12-22 | minor | 0.8.6xx begins, with its phase 1: Inspect is the Query tool, with a window about what's clicked, and the advisors and their topics are data a mod can change, which only a run with no window tells of so far. |
| 2026-12-22 | minor | 0.9 is planned with Tony Bark in two bands, the advisors and the petitioners, who share one window. 0.8 ends with 0.8.6xx, the Query window and the advisors' data. Services from mods, and mods that can be tuned in play, are left for 1.x. |
| 2026-12-22 | minor | 0.8.5xx becomes polish, as Tony Bark chose, and the advisors and the petitioners move to 0.9. Phases 2 and 3 are done: Hudini brought up to date with the windows made forms, and the ticker trimmed of lapsed offers and signed deals. |
| 2026-12-22 | minor | 0.8.5xx begins, replanned in five phases with Tony Bark: the player as mayor first, then the advisors' window, what they say, asking to be heard, and mods. Phase 1, the mayor, is done. |
| 2026-12-18 | minor | 0.8.4xx, phase 3: the Mods page. The band is done; the advisors, 0.8.5xx, are next. |
| 2026-12-18 | minor | 0.8.4xx, phase 2: Restore Defaults, which leaves mods alone, as Tony Bark chose. |
| 2026-12-18 | minor | 0.8.4xx begins, with its phase 1: the settings' pages. |
| 2026-12-17 | minor | 0.8.3xx, phase 4: the bylaws example mod, and a modding guide that covers adding ordinances. The band is done; the settings, 0.8.4xx, are next. |
| 2026-12-17 | minor | 0.8.3xx, phase 3: a mod words its ordinances, in a table or its XML. |
| 2026-12-17 | minor | 0.8.3xx, phase 2: when residents ask for an ordinance is data a mod can set. |
| 2026-12-17 | minor | 0.8.3xx, phase 1: mods add ordinances, in categories, up to 64, and a city keeps those whose mods are gone. |
| 2026-12-17 | minor | Ordinances as data (0.8.3xx) and the settings (0.8.4xx) come before the advisors (0.8.5xx) and the petitioners (0.8.6xx), whose cast is named, as Tony Bark chose. |
| 2026-12-17 | minor | 0.8.2xx, phase 4: FNN covers a region on the ticker. The band is done. |
| 2026-12-17 | minor | 0.8.2xx, phase 3: every disaster can be hinted at on the ticker before it strikes. |
| 2026-12-17 | minor | The ticker's headlines stop at the joke. Draxon Tigerpaw joins the petitioners, as Tony Bark chose. |
| 2026-12-17 | minor | 0.8.2xx, phase 2: running stories on the ticker. A city with nobody in it no longer reports shortages. |
| 2026-12-17 | minor | 0.8.2xx begins, with its phase 1: the local papers, and headlines about the animals who live here. |
| 2026-12-17 | minor | The news, the advisors, and the petitioners are planned for 0.8, in three feature bands, as Tony Bark chose. The game's text has a first pass in its new voice. |
| 2026-12-17 | major | 0.8 turns to polish with no fixed end, until 0.9 caps 0.x, as Tony Bark chose. The roadmap is cut down to what's open and the milestones since 0.6, without percentages or estimates, and the C# build's milestones, history, and scorecard go to [the archive](./archive/README.md). |
| 2026-12-17 | minor | 0.8, the new look's phase 4: the main menu is towed in by one of the loading screen's phrases, or comes straight up with Skip intro. The new look is done, and with it everything planned for 0.8. |
| 2026-12-17 | minor | 0.8, the new look's phase 3: the loading screen loads the game, with the skyline moving while it does. 0.8 is at 88%. |
| 2026-12-17 | minor | 0.8, the new look's phase 2: the start menu is the main menu, with its options on the left and the icon's tower on the right, over a skyline that scrolls by. 0.8 is at 75%. |
| 2026-12-17 | minor | 0.8, the new look's phase 1: the icon's tower is a landmark, with a water tower on its roof and a skyline behind it. 0.8 is at 63%. |
| 2026-12-17 | minor | 0.8 is no longer a long-term line, as Tony Bark chose, since 0.x is a prerelease, and its phase 5 is gone. A new icon, loading screen, and main menu take its place, in four phases. 0.8 is at 50%. |
| 2026-12-17 | minor | 0.8, phase 4: version 1 of the city file is finished, with 7 boxes that can all grow, and `citylimits-converter` moves files and folders from 0.6 and 0.7 to it. The game opens none of them until they're moved. 0.8 is at 80%, four phases of five. |
| 2026-12-17 | minor | 0.8, phase 3: the city reads and writes its boxes itself, with nothing of the 2.0 save left between, and every file compared came out the same. Checksums changed, so 0.8 can't replay a region's log from 0.7. 0.8 is at 60%, three phases of five. |
| 2026-12-17 | minor | 0.8, phase 2: `citylimits-converter` converts city and challenge files in place of the game, which keeps `citylimits challenge` and opens a `.cty` itself. The game lists and keeps any city file it can't open. 0.8 is at 40%, two phases of five. |
| 2026-12-17 | minor | 0.8 begins, with its phase 1: the files are a package of their own, `citylimits-files`, below the core. The finished city file stays version 1, as Tony Bark chose, since CityLimits is a prerelease. |
| 2026-12-17 | minor | 0.8 is planned in five phases, as Tony Bark set it out: the files in a package of their own with a program that moves older ones, the last of 0.5's layout out of the code, and the city file with 7 boxes in place of 14. |
| 2026-12-17 | minor | Yokohama, phase 8's step 5: two games, a server, and an agent were run together, through a server that died, a mayor who left, and a spectator who became a mayor. Phase 8 is done, and Yokohama is at 88%, seven phases of eight. Phase 3's try between two computers is all that's left of it. |
| 2026-12-17 | minor | Yokohama, phase 8's step 4: a host invites spectators and agents from the game and chooses what agents may do, and everyone has an icon for what they are. |
| 2026-12-17 | minor | Yokohama, phase 8's step 3: an AI model watches a region over MCP, and talks there if the host allows it. No model has tried it yet, which is Tony Bark's to do. |
| 2026-12-17 | minor | Yokohama, phase 8's step 2: `citylimits-agent` joins a region once and reads it as JSON. Tony Bark chose how players and agents are told apart in the game, for step 4. |
| 2026-12-17 | minor | Yokohama, phase 8 is planned in five steps, and watching is open to every player and not only to agents, as Tony Bark asked. Step 1 is done: spectators and agents in the region, the protocol, and the server's commands. |
| 2026-12-17 | minor | Yokohama, phase 7's step 4: the hosting and modding guides cover mods in a region, and two games and a server were run together with a connection cut partway through the art. Phase 7 is done, and Yokohama is at 75%, six phases of eight. Phase 3's try between two computers is still left; the agent client, phase 8, is next. |
| 2026-12-17 | patch | Yokohama, phase 7's step 3: the host gives a closed region their own mods from the Regions window, and everyone in a region can see its mods and who made them. |
| 2026-12-16 | patch | Yokohama, phase 7's step 2: a player who joins gets the region's rules and art from its host, and needs none of its mods. The art cache came with it, from step 3. |
| 2026-12-16 | minor | Phase 7 has four steps and its design is settled: a region sends its finished rules and their art, not its mods, after Luanti. Its step 1 is done: a region keeps its own rules. Yokohama stays at 62%. |
| 2026-12-16 | minor | Yokohama, phase 6's step 5: power contracts have their windows, their news, and a line in the budget, and the map's edges have their neighbours' names. Phase 6 is done, and Yokohama is at 62%, five phases of eight. Phase 3's try between two computers is still left; mods from the server, phase 7, are next. |
| 2026-12-16 | patch | Yokohama, phase 6's step 4: cities next door can sell each other power under contracts, paid monthly, so far by command alone. A city with no plant can live on what it buys. |
| 2026-12-16 | patch | Yokohama, phase 6's step 3: a city can send money to the one next door, from a Send button on the Neighbours tab. |
| 2026-12-16 | patch | Yokohama, phase 6's step 2: the cities of a region are each other's neighbours, with made-up ones on the sides that have none. Nothing is traded between them yet. |
| 2026-12-16 | minor | Yokohama, phase 6's step 1: a region played alone runs one city at a time, as in SimCity 4, at Tony Bark's request, and its cities come to one date before it's hosted. Cities and regions have ids. Phase 6 has five steps and its design is settled, with power as the only thing traded. Yokohama stays at 50%. |
| 2026-12-16 | minor | Yokohama, phase 5's step 4: windows stay whole on a smaller screen, the zones row fits every zone type a city can have, and Help and the design page are brought up to date. Phase 5 is done, and Yokohama is at 50%, four phases of eight. Phase 3's try between two computers is still left; neighbours, phase 6, are next. |
| 2026-12-16 | patch | Yokohama, phase 5's step 3: the overview becomes a mini map at the bottom right and a window of data views, as Tony Bark asked, and phase 5 has four steps. No milestone moves. |
| 2026-12-16 | patch | Yokohama, phase 5's step 2: a switch between the region and the city at the bottom left. No milestone moves. |
| 2026-12-16 | patch | Yokohama, phase 5 begins: the tools move from the corner to a strip of groups along the bottom, as Tony Bark chose, with icons of their own, and the map scrolls clear of the bar. No milestone moves. |
| 2026-12-16 | patch | Yokohama, part of phase 3's step 5: a guide to hosting, and two games and a server run together, with a forwarded port and the server killed. A try between two computers is left, so phase 3 stays open. |
| 2026-12-16 | minor | Yokohama, the last part of phase 4's step 3: a region can be played alone, with every city in it the player's and no port open, and the same region hosted later. Phase 4 is done, and Yokohama is at 37%, three phases of eight. Phase 3's last step, the guide to hosting, is next. |
| 2026-12-16 | patch | Yokohama, the second part of phase 4's step 3: a player visits another mayor's city from the region, sees everything, and changes nothing. Their own has no disasters until they're back. Offline regions are left, and no milestone moves. |
| 2026-12-16 | patch | Yokohama, the first part of phase 4's step 3: a region's land on one screen, with each city's buildings, mayor, and people, and whether its mayor is there. New mayors found their city on it. Visiting a city and offline regions are left, and no milestone moves. |
| 2026-12-16 | minor | Yokohama, phase 4's step 2: a region's cities share one land, grown from one seed, and a player founds a city by choosing a quarter. Regions made before move to new land when their host says so, and `region.json` goes to version 2. Phase 4 is two steps of three; no milestone moves. |
| 2026-12-16 | minor | Yokohama's region planned with Tony Bark, and its phases re-cut from six to eight: four cities on one land come before neighbours, the interface is reorganized, and fetched mods are a phase of their own. Claims that lapse and bigger regions are dropped. Yokohama is at 25%, two phases of eight; nothing was undone. |
| 2026-12-16 | patch | Yokohama, phase 3's step 4: the game hosts a region, with or without a city of the host's own, players chat, and a city whose mayor is gone can elect another. No milestone moves. |
| 2026-12-16 | patch | Yokohama, phase 3's step 3: the game joins a region, from an invite or from the regions it has been in, with a window that shows how far it has come and returns when the connection breaks. Players are mayors on screen, and Tony Bark settled that handing a city to another player is an election, in step 4. No milestone moves. |
| 2026-12-16 | patch | Yokohama, phase 3's step 2: `citylimits-server --listen` takes players over sealed connections, asks the host about newcomers, and runs the clock while anyone's there. `RegionClient` is the player's side, with no window yet. Adds swift-nio. No milestone moves. |
| 2026-12-16 | patch | Yokohama, phase 3's step 1: identities, invites, the handshake, and sealed lines, in `citylimits-server`'s `CityLimitsNetwork`, over swift-crypto. Nothing connects yet, and no milestone moves. |
| 2026-12-16 | patch | Yokohama's phase 3 planned with Tony Bark in five steps, with a window that shows how far connecting has come. A newcomer founds one city of their own, strokes wait for the server, and there's no relay. No milestone moves. |
| 2026-12-16 | minor | Yokohama, phase 2: `citylimits-server` runs a region of up to four cities with no window, driven by JSON lines, and comes back from being killed with every command it answered. Its network port and swift-nio move to phase 3, so there's never an unsealed one. Tony Bark settled that a host can insist on the hybrid key exchange, off at first. Yokohama is at 33%, two phases of six. |
| 2026-12-16 | minor | Trust for online play, settled with Tony Bark: an invite with the host's fingerprint and a code that works once, keys remembered in place of certificates, and a hybrid of X25519 and ML-KEM-768, with X25519 alone for Macs older than macOS 26. The server stays on its own computer until phase 3 seals its connections. No milestone moves. |
| 2026-12-16 | minor | The repository holds packages side by side, as Tony Bark chose before the server starts: the core in `citylimits-core/`, with the text tables, the built-in scenarios, and the command line, and the game in `citylimits-client/`. The server and the agent client get packages when their phases begin. No milestone moves. |
| 2026-12-16 | minor | Yokohama, phase 1: every change a player makes goes through one checked command, offline too, with a log, replay, and a checksum that comes out the same on ARM and x86. The readers of 0.5's formats are gone, and an old file is refused by name. Yokohama is at 17%, a phase of six. |
| 2026-12-16 | minor | Yokohama's plan, settled with Tony Bark: the server orders commands and each client runs the city itself, the region pauses when nobody is connected, and agents get a client of their own, watching first. Six phases replace its draft checklist. swift-nio and swift-crypto are approved for it. In a trial, five saved cities reopened and ran ten years in step with the originals, and three of them matched between macOS and Linux, both on ARM; x86 is untested. |
| 2026-12-16 | minor | The interface has a look of its own, as Tony Bark chose: one appearance for every window, the Figtree font, and a news strip a disaster takes over. Every icon is drawn from `icon.svg`, which replaces a source that was lost. No milestone moves. |
| 2026-12-15 | minor | Hakone, phase 5: the city file is specified in [The city file](./city-file.md), with a schema, `saving.md` and `scenarios.md` describe today's files alone, and the older formats and the changelog before 0.6 are in [the archive](./archive/README.md). Hakone is complete, and what is left before Yokohama is Senri's oversights and settling its design. |
| 2026-12-15 | minor | Hakone, phase 4: a challenge is one file, `.scn`, with its city inside. The editor saves it, the game's own challenges are converted, and nothing writes 2.0 cities any more. Hakone is at 85%, with 3–6 h left. |
| 2026-12-15 | minor | Hakone, phase 3: cities are saved as `.ctyx` version 1 and exported for Micropolis, whose own engine opens the exports. As Tony Bark chose, the first save over an older file keeps a copy of it, and the file holds no disaster under way. Hakone is at 70%, with 7–13 h left. |
| 2026-12-15 | minor | Hakone, phase 2: the container cities and challenges will be kept in, a Micropolis city and then boxes, and its JSON mirror. Tony Bark renamed its signatures `CTYX` and `SCNX`, after the extensions. |
| 2026-12-15 | minor | Hakone, phase 1: one table of Micropolis' tile numbers in the core, shared by the renderer, the `.cty` importer, and the new reading and writing of a whole map, which a round-trip test shows loses nothing but zone types. |
| 2026-12-15 | minor | Tony Bark moved Yokohama to 0.7 and the next long-term line to 0.8, and settled Hakone's open points: 2.0 cities are read until 0.7 with the JSON scenarios that start from them, `.ctyf` leaves the game for the command line, the old schemas stay where 0.5's files link to them, and the older formats' pages and the changelog before 0.6 go to `docs/archive/`. |
| 2026-12-15 | minor | Kobe, phase 5: the tourism example mod, a zone of hotels on commercial land, in the modding docs and run by the tests. Kobe is complete, and Hakone is next. |
| 2026-12-15 | patch | Hakone's plan names its cities `.ctyx`, with `.ctyf` as their JSON debug mirror, in place of `.clc`, as Tony Bark chose. |
| 2026-12-15 | minor | Kobe, phase 4: definitions and scenarios in XML, version 1, with XSD schemas; mods add zone types, and a scenario can hold definitions of its own. Tony Bark settled the format, and that the JSON ones are read until the network update, which Hakone's plan now says. Kobe is 83% done. |
| 2026-12-15 | minor | City files are renamed, as Tony Bark chose: `.ctyx` for the binary format, `.cl` before, and `.ctyf` for the flat one, `.fcl` before. The formats inside are unchanged, the game writes only the new names, and the old ones still open. |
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
