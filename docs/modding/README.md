# Modding CityLimits

You can change how CityLimits plays without touching its code. A mod is a small folder of text files that you drop into your Documents folder. This page explains what a mod is, how to install one, and how to write your first.

## What a mod can do today

CityLimits keeps its rules as data: what a zone costs, how many people a building holds, how many tiles a power plant can power, how far a fire station reaches, what a road costs, how much money a new city starts with, what the city's ordinances cost and do, and so on. The base game's numbers come from Micropolis, the open-source version of the original SimCity. A mod changes some of those numbers, or the names the game shows.

A mod can:

- **Tune what's there**, such as cheaper zones, stronger power plants, cheaper roads, or a police station called a sheriff's office.
- **Add zone types**: your own kinds of residential, commercial, or industrial zone, such as hotels on commercial land, with a name, a price, a button among the zones, and, if you like, buildings you drew.
- **Add ordinances**: your own city-wide rules, such as bike lanes, with what they cost and do, when residents ask for them, and the headline when they do.
- **Write the news**: headlines, for any time or for when the city is as you say, tips, running stories, and FNN's lines for [the news ticker](./tuning.md#the-news-ticker), beside the game's or in place of them, and when and how often each is told.
- **Add buildings**, with a price, money, effects, and a drawing of their own, bought from the building shelf or offered as [a deal](./tuning.md#deals).
- **Bring [a script](./scripts.md)** that hears what happens in the city, gives it orders, has things going in it, such as a festival with a line in the budget, and speaks to the mayor with headlines, questions, and a window of its own. It can have settings for the player to pick.
- **Change the neighbours**: the towns next door, what they pay and charge for power, and what their mayors look like and say, or add towns of your own.
- **Add public services**, such as education or health, which your buildings provide, with a line in the budget and a map in the data views.
- **Hang [a sign](#a-sign-of-your-own)** under the game's own on the main menu.

It can't change how the city itself works. [Tuning mods](./tuning.md) lists everything a mod can set and the limits on each value.

Mods are plain text, so they're safe to share. A script can only read the city it's in and give it orders: it can't reach your files or the network, and one that fails or never ends is stopped. A broken mod can't crash the game.

## Installing a mod

1. Find the `Mods` folder. The game makes it the first time it opens:

   - **Linux:** `~/Documents/CityLimits/Mods` (your Documents folder may have another name if your desktop uses another language)
   - **Windows:** `Documents\CityLimits\Mods`
   - **A portable copy** (one that keeps a `settings.json` beside the `CityLimits` program): the `Mods` folder beside the program

2. Put the mod's folder inside `Mods`. Each mod is one folder, named for the mod, with its `mod.xml` at the top and its other files anywhere within it:

   ```text
   Mods/
     cheap-commerce/
       mod.xml
       zones.xml
   ```

3. Start the game, and open **Settings**, then **Mods**. It lists every mod in `Mods`, and says which have a script and which were skipped. Click one to see who made it, what it adds, and what's wrong with it. A new one is on. One with settings of its own has a **Settings** button there. **Open Mods Folder** takes you to the folder.

To play without a mod, switch it off there. **Mods** switches all of them off at once, and **Scripts** only [the scripts](./scripts.md) they bring; each mod's own switch is kept. The next city you open goes without it, and the one you're in carries on as it is. [A region](../hosting.md#its-mods) keeps the mods it has.

Older versions of CityLimits read mods from a `Mods` folder beside the program. Move any mods you had there into the new folder.

To remove a mod, delete its folder. A city that used it opens without it, and keeps what it added for when it's back: its buildings stand idle, its zones play as plain ones, its ordinances are off, [what its script had going](./scripts.md#effects) waits, and what [that remembers](./scripts.md#what-it-remembers) is kept. To clear that out for good, open the city, and choose **Remove from City** on the mod, under **Missing** on the same page. It's there for a mod that's switched off too, once you've opened the city again.

## Writing your first mod

This mod makes commercial zones cost $40, calls them markets, and adds a zone of hotels.

1. In `Mods`, make a folder called `cheap-commerce`.
2. In it, make a file called `mod.xml` that says who the mod is:

   ```xml
   <?xml version="1.0" encoding="UTF-8"?>
   <mod version="1" id="cheap-commerce" name="Cheap commerce" author="Your name"
        xmlns:xsi="http://www.w3.org/2001/XMLSchema-instance"
        xsi:noNamespaceSchemaLocation="https://raw.githubusercontent.com/tonytins/citylimits/main/docs/schemas/mod.v1.xsd">
     <description>Commercial zones cost $40 and are called markets, and there are hotels.</description>
   </mod>
   ```

3. Beside it, make a file with the changes. Any name ending in `.xml` will do, such as `zones.xml`:

   ```xml
   <?xml version="1.0" encoding="UTF-8"?>
   <definitions version="1"
                xmlns:xsi="http://www.w3.org/2001/XMLSchema-instance"
                xsi:noNamespaceSchemaLocation="https://raw.githubusercontent.com/tonytins/citylimits/main/docs/schemas/definitions.v1.xsd">
     <!-- A note to yourself goes in a comment, like this one. -->
     <zone id="commercial" name="Market" price="40"/>
     <zoneType id="hotel" on="commercial" name="Hotels" price="150"/>
   </definitions>
   ```

4. Start the game. Open the zones, along the bottom: commercial is $40, with a button for hotels below it, and the tile readout calls commercial zones markets.

For a finished mod, with hotels that have numbers, art, and a say in the Query window of their own, see the [tourism example](./examples/tourism/README.md), which you can copy and change. The [bylaws example](./examples/bylaws/README.md) does the same for ordinances, the [parks advisor example](./examples/parks-advisor/README.md) for someone who advises the mayor, the [night edition example](./examples/night-edition/README.md) for the news ticker, and the [education example](./examples/education/README.md) for a public service and its buildings. The [relief fund](./examples/relief-fund/README.md) is a script and nothing else.

A mod only lists what it changes. Everything it leaves out keeps the base game's value, so a small mod stays small.

The two `xsi` lines are optional. They tell an editor such as VS Code where the file's schema is, so it can check your file and suggest what can go in it. The game ignores them.

## Playing with friends

Only [a region's host](../hosting.md#its-mods) needs the mod. Everyone who joins gets its rules and art from the host, and sees its name and author under Mods. The host runs [the scripts](./scripts.md#in-a-region).

Art has limits in a region, as everyone fetches it:

- PNG only, at most 1 MB a file, and 16 MB for all of the region's mods together
- A building's drawing is 48 by 48 pixels anywhere
- Icons and portraits at most 512 by 512 pixels, though an advisor's portrait is 50 by 50 or 100 by 100 anywhere. The [tourism example](./examples/tourism/README.md)'s are 34 by 50, like the game's own

Art over them is left out, the host's log says so, and the zone type looks like its core zone, the building like a hospital or, when it's small, a solar panel, or the advisor is a silhouette.

A region keeps the mod as it was when it took it. To try a change in one, close it and press Use My Mods again.

## `mod.xml`

Every mod needs one. It names the mod; the changes go in the other files.

| In `<mod>` | Required | Meaning |
|---|---|---|
| `version` | yes | The version of the file format, `1`. It isn't your mod's version |
| `id` | yes | The mod's id: lowercase letters, digits, and single hyphens, such as `cheap-commerce`. The mod's folder must have the same name |
| `name` | yes | The mod's name, 1 to 80 characters |
| `author` | no | Who made it, 1 to 80 characters. A region that uses the mod keeps this with it |
| `order` | no | Where the mod comes among the others, from `MOD1` to `MOD999`. Zeros in front don't count, so `MOD01` is `MOD1`. It's `MOD100` when left out. See [How mods are applied](#how-mods-are-applied) |
| `sign` | no | The path of a PNG in the mod's folder, such as `art/sign.png`, for [a sign of your own](#a-sign-of-your-own) |
| `requires` | no | For later: parts of the format a mod can't do without. There are none yet, so a mod that names one is skipped, with a message |
| `<description>` | no | What the mod does, up to 500 characters |
| `<setting>` | no | Something the player picks, for [the mod's script](./scripts.md#settings). 8 at most |

### A sign of your own

The main menu has the game's name on a road sign, and a mod can hang its own sign under it:

```xml
<mod version="1" id="cheap-commerce" name="Cheap commerce" sign="art/sign.png"/>
```

The sign is a PNG you draw whole, its board and all. What's transparent in it shows the skyline behind.

- It's fitted into 354 by 104 units, just inside the game's sign, or 266 by 78 in a small window, and keeps its shape. Draw it at 1020 by 300 pixels, so it's sharp at the largest interface size.
- It has to be from 1 to 10 times as wide as it's tall, and at most 2048 pixels each way.
- There's room for one. When several mods have a sign, the last in [their order](#how-mods-are-applied) hangs.
- It's for show. A city doesn't keep it, and a mod with nothing else doesn't count as one of a city's mods.

If the image is missing or the wrong size, the menu goes without it, the log says why, and the rest of the mod works.

### Mods written in JSON

Mods made for 0.5, with a `mod.json` and files such as `zones.json`, stopped working in 0.7. The game skips one and says why. To bring one up to date, [move its values into XML](./tuning.md#older-files). JSON files beside a `mod.xml` are left alone, so a mod can keep them for CityLimits 0.5.

## How mods are applied

- **In order.** Mods apply one after another, each on top of the last, from `MOD1` to `MOD999` by the `order` in their `mod.xml`. Those with the same number go by id, and one that doesn't say is `MOD100`. When two mods change the same value, the later one wins, so give yours a high number, such as `MOD200`, if it's meant to go over others. `GP` and a number, such as `GP01` or `GP1`, is for packs that come with the game, and a mod that uses it is skipped, with a message. Versions before 1.1 ignore `order` and go by id alone.
- **Checked first.** Every file is checked before the game uses it, and every number must be within its limits. Files over 1 MiB are refused, and at most 64 mods are read.
- **Unknown parts are ignored.** An element or attribute the game doesn't know, because it's misspelt or meant for a later version, is left out and named in the log; the rest of the mod still works. If a change does nothing, look there first, or check the file in an editor, whose schema catches misspellings as you type.
- **Only those switched on.** One switched off in Settings is left out, with no window too: `--headless` and `citylimits-server` read the same switches, kept in `settings.json` as `ModsOff`, with `Mods` and `Scripts` for the two over them all. A mod that builds on it, such as one that words an ordinance it adds, is skipped until it's back on.
- **Whole or not at all.** A mod with any problem is skipped entirely, never half-applied, and the game carries on with the rest. Settings shows which mod was skipped, and why, and the log says why and in which file, as in `zones.xml: line 4, <zone> price: needs a number from 0 to 1000000, not -5.`
- **Zone types replace each other whole.** When two mods add a zone type with the same id, the later mod's takes the earlier one's place, with nothing of the earlier one left in it. Pick an id of your own, such as `seaside-hotel`, if you don't mean to.
- **A building changes piece by piece.** When two mods give a building with the same id, the later one changes only what it lists, as with an ordinance. An ordinance's [levels](./tuning.md#levels) go when its money or effects change.
- **Words may be apart.** Names, descriptions, headlines, and what advisors, petitioners, and neighbours say can sit in tables in `english.dir` instead of the XML; see [Words in tables](./tuning.md#words-in-tables). Other `.cst` files are ignored, and the log names them.
- **Found in folders.** A mod's spec files are every `.xml` file in it but `mod.xml`, whatever their names. They may sit in folders of their own within it, up to 8 deep, and are read in the order of their paths; at most 64 are read from one mod. Files whose names start with a dot are left alone.
- **A city keeps its mods.** A city runs on the mods it started with. The same mods, the same map seed, and the same building give the same city. Open one without a mod whose zone type it uses, and those zones play as the core zone they're based on until the mod is back, and its buildings stand idle.
- **A region keeps its own copy.** [A region](../server.md#the-regions-rules) takes the installed mods when it begins, and stays on them whatever is in `Mods` later, until its host presses [Use My Mods](../hosting.md#its-mods). Players who join get the region's rules and art from its host, and their own mods wait until they leave.
- **The ticker is the player's own.** Lines for [the news ticker](./tuning.md#the-news-ticker) come from the mods installed on the player's computer, whatever the city or region runs on, and no city keeps them.
- **Scenarios don't use mods**, but for the ticker's lines. A scenario always runs on the base game, so it gives the same result on every machine, whatever is in `Mods`. A scenario can hold definitions of its own, zone types included. See [Scenarios](../scenarios.md#its-own-definitions).

## The base game's files

The base game is laid out as mods are, so it's the best example there is: a folder for each part of it, such as `ordinances`, `advisors`, or `solar-panels`, with its `mod.xml`, its numbers in XML, its art, and its words. [What each holds](../../src/citylimits-content/Sources/CityLimitsContent/Resources/Common/README.md) is listed in a `README.md` beside them. The game puts a copy in a folder called `common` beside the settings:

- **Linux:** `~/.config/CityLimits/common`
- **Windows:** `%APPDATA%\CityLimits\common`
- **A portable copy:** the `common` folder beside the program

**To change the game, copy one of the folders into `Mods`**, keep its name, and change the copy. It's a mod like any other: it has a card in the settings, can be switched off, and stays when the game updates. What sets it apart is that it goes over the game's own folder:

- Only what's different in it counts. You can delete what you don't mean to change, and the game's own stands.
- The ticker's lines are the exception. A set of headlines, or a story, that you change takes the place of the game's, where another mod's lines would join them, and one you delete isn't told. The hints of a disaster are always told.
- An update may change a number you left as it was. Your copy still has the old one, so it wins. Delete what you don't need from the copy to keep up with the game.

You can also change the files in `common` itself, to try something out. The game reads them when it starts, before any mod. But it writes them again each time a new version or build of it starts, so a change there lasts only until you update.

If a folder in `common` has a problem, they're all skipped, the game plays with its own, and the log says why. Anything there that isn't the game's is left out, and the log names it: before 1.0.600, a spec file put there was read. Deleting `common` is safe; the game writes it again the next time it starts with a new version, and plays with its own until then.

Scenarios read neither `common` nor your copies: they always run on the game's own numbers.

## Drawing zone types

A zone type uses its core zone's buildings until you give it its own. The [zone type templates](./templates/zone-types/README.md) show the image each one needs, with the base game's art laid out in the same grid, and [Tuning mods](./tuning.md#zone-types) says how to name it.

## Drawing buildings

The [building templates](./templates/buildings/README.md) have blank buildings to draw on, and show the angle the map is drawn from.

## For developers

The definitions live in `src/citylimits-core/Sources/CityLimitsCore/Definitions/`:

- `Specs.swift` holds the specs a city runs on (`ZoneSpec`, `PlantSpec`, `ServiceSpec`, `FacilitySpec`, `BuildingSpec`, `InfrastructureSpec`, `EconomySpec`, `OrdinanceSpec`), and `CityDefinitions.swift` gathers them. `CityDefinitions.base` is the base game's; a city keeps the definitions it was made with (`CitySimulation.definitions`).
- `BaseGame.swift` reads the base game from the folders in `src/citylimits-content/Sources/CityLimitsContent/Resources/Common`, once, in the order of `GameContent.baseGameFolders`, with the code that reads mods. `BaseGame.bundled` has it whole, words and art included, and `CityDefinitions.base` leaves those out, so a mod's are told from the game's. `CityDefinitions.engine` is what's there before any file is read: Micropolis' numbers, for the zones, plants, stations, facilities, infrastructure, and economy. It's a fallback, so change the game in the files; the numbers there needn't follow. If a file is missing or damaged, `BaseGame.problem` says which. The game then plays with the copy in `common/`, if this build wrote it, or else on `engine` alone, while challenges, Online, `--headless`, and the server refuse to run. `ModAdditions.games` lists what the files add, so a city never takes it for a missing mod's; a new building or ordinance of the game's goes there too.
- `SpecFiles.swift` reads and checks every spec file (`SpecFile`), reporting the first problem with where it is. `CityDefinitions.applying(_:folder:)` puts files on top of definitions, each setting only what it lists, and `specFiles()` writes definitions back as spec files.
- `ModText.swift` reads a mod's tables of words (`ModTable`), and puts them in the definitions after its XML, so a region's rules carry them.
- `ModTicker`, in `src/citylimits-core/Sources/CityLimitsCore/News/ModTicker.swift`, reads what a mod has the ticker say, apart from the definitions, as no city or region keeps it. `TickerText`, in `CityLimitsText`, puts it together with the game's own lines. `NewsTrigger.games` and `TickerPace`, in `Headlines.swift`, are what the game goes by, from `Common/news/ticker.xml`. `taking(_:brings:over:)` has a copy of `news` replace what it changed. An occasion only code can find is in `HeadlineOccasion`.
- `XMLFields`, in `src/citylimits-core/Sources/CityLimitsCore/Formats/XML.swift`, gives a file's values by name, and keeps what wasn't read, for the log.
- `SpecFolders.swift` reads a mod's `mod.xml` (`ModManifest`), and finds a folder's spec files, however deep, in path order (`read`); copies the base game's folders into `common/` once for each build, by the stamp in `version.txt` (`refreshBase`), and applies them without counting them as a mod (`loadBase`); and reads a mods folder, applying each valid mod by its `order` and then its id, and returning the problems it found (`loadMods`). `installedMods` also says which are on, off, or skipped, for the settings' Mods page.
- `RulesFile.swift` writes definitions whole, zone types and mods included, as the one file a region keeps, and reads it back. `RegionRules`, in `citylimits-network`, gathers and checks the art that goes with it.
- The game reads the folders `GameFolders` works out (`src/citylimits-core/Sources/CityLimitsCore/Settings/GameFolders.swift`, whose `installed(build:mods:switches:)` does all of the above): `common/` in the config folder, then `Documents/CityLimits/Mods`, or both beside the executable in a portable copy. A new city, a saved city opened, and `--headless` use them; `ScenarioRunner` and the challenges never do.

To make something moddable:

1. Put the value in a spec instead of a constant.
2. Give it an attribute on the element it belongs to, its base value in the base game's folder it belongs to, in `citylimits-content`, and a line in `specTags()`, or `numbers(of:)` for a zone, so a region's rules have it; add it to `docs/schemas/definitions.v1.xsd` too.
3. Check it where `SpecFiles.swift` reads it, with a range and a message that says where the problem is.
4. Let the mod's patch change it, so a mod sets only what it lists.
5. Add tests: that a mod can change it, and that a bad value is refused with the right message.
6. Document it in [Tuning mods](./tuning.md), in words a player can follow.
