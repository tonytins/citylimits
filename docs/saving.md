# Saving cities

CityLimits saves a city to a file and loads it back exactly: a loaded city runs on, step for step, as if it had never stopped. This page describes where saves go, how the game saves and loads them, and what else it opens. [The city file](./city-file.md) describes the format itself.

| File | What it is | Opens | Saves |
|---|---|---|---|
| `.ctyx` | [A city](./city-file.md), version 1 | yes, [once moved](#cities-from-06-and-07) if it's from 0.6 or 0.7 | yes |
| `.scn` | [A challenge](./scenarios.md#the-challenge-file), with the city it starts from inside | from Scenarios | by the scenario editor |
| `.cty` | [A Micropolis city](#micropolis-cities) | yes | by Export for Micropolis |
| `.ctyf` | [A city as JSON](#a-city-as-json), for looking into | no | by [`citylimits-converter`](#a-city-as-json) |
| `.cl`, `.fcl` | [An older save](#older-saves), from before version 1 | no, only in 0.5 or 0.6 | no |

## Where saves go

Saved cities are files in `Documents/CityLimits/Cities`, or in a `Cities` folder beside the game when the game is portable (see `GameFolders` in `src/citylimits-core/Sources/CityLimitsCore/Settings/`). A city is saved under its own name, such as `Joffburg.ctyx`; characters a file name can't hold become underscores (`CityFiles.fileName(for:)`). There is no file dialog: the game lists the folder's cities itself, newest first.

Load Game lists the newest 200 (`CityFiles.maxListed`). When a folder has more, the log says so.

CityLimits doesn't write over a file it can't open, such as one that's damaged, from a newer version, [from 0.6 or 0.7](#cities-from-06-and-07), or from [before version 1](#older-saves). The first time a city is saved to a name one has, that file is copied to an `Old saves` folder inside `Cities` first, and the news ticker says so. Load Game doesn't list the copies. If the copy can't be made, the city isn't saved and the old file stays. A `.cl` or a `.fcl` isn't replaced at all: the city is saved as a `.ctyx` beside it. The scenario editor does the same for a challenge.

Each city has an id, a UUID, which stays the same through every save and autosave, whatever the city or its file is called. A city from before 0.7.133 gets one when it's opened and keeps it from its next save. In a copy that's a city of its own, as in a region kept from before it was hosted, the id is new. Copying a file by hand keeps the id. A city copied out of a region has made-up neighbours on every side once it's opened.

## Saving and loading in the game

- **Ctrl+S**, or Cmd+S on a Mac, saves the city under its name. Saving over the file it was opened from or last saved to is plain saving; replacing another city's file of the same name asks first.
- **Ctrl+O**, Cmd+O on a Mac, or **Load Game** on the main menu, lists the saved cities with their date, population, money, and when they were saved, marking Micropolis cities. A file that can't be opened is listed by its name, and picking it says why. A click picks one and shows its stats beside a map of it; Open, Enter, or a second click opens it. The game's own cities come after the player's, marked as built-in: so far Bridgeport, a city Tony Bark built. One opens as a new city of the player's, with an id of its own and no file until it's saved, and the game's copy never changes. Load Game is dimmed while there are none at all.
- **Leaving a city** for the menu, for another city, or to quit asks first when the city has changes since it was last saved: save and leave, leave without saving, or stay. A city has changes when its save would read differently from the last one. During a disaster it can't be saved, so the question has no save.
- **Quitting always asks**, from the Escape menu and by the window's close button alike, except on the main menu, where there's nothing to lose. Land that's been painted can't be saved, so the question says it's lost. If the save fails, the game stays open.
- **A save that fails** opens a window that says why, an autosave's or an export's too. One that works is on the news ticker.
- **Opening a city** runs it on the base game, as `common/` holds it, with the mods installed now. A city played with other mods opens anyway, and the news ticker says so: `It was played with Cheap commerce 2.0, and opens with no mods, so it may play differently.` A missing mod never stops a city from opening. Its zones play as the plain zones they're built on, its buildings stand idle, and its ordinances are off, and the ticker names it: `Education isn't installed`. They're all back once the mod is, with what [its script](./modding/scripts.md) remembers, however often the city was saved without it.
- **Remove from City**, on the Mods page of the settings in a city played alone, takes what a missing mod left out of it: its buildings are cleared to bare ground, its zones become plain ones, and its ordinances, their levels, the petitions turned down, its services' funding, what its script had going, and what that remembers and has asked are forgotten. It costs nothing and can't be undone, though a save from before still has it all. It has to wait for a disaster to end. A mod that's installed isn't listed there: switch it off, and open the city again. A city last saved before 1.0.500 doesn't say what came from which mod, so what's left is under `Unknown mod`.
- **No saving during a disaster.** While a disaster is under way, the city isn't saved: not by Ctrl+S, the Escape menu, or an autosave, since a save would keep the city mid-disaster. A disaster is under way while anything burns or is flooded, or while a monster or a tornado is on the map; radiation, which lasts decades, doesn't count. Trying to save opens a notice that says so; the disaster itself doesn't. An autosave that falls due waits until it's over, without a notice (`CitySimulation.holdsSaving`). Export for Micropolis waits too.
- **Export for Micropolis**, in the Escape menu, writes the city as [Micropolis opens it](#micropolis-cities). It isn't a save.
- **No saves for earlier versions.** 0.5's Save for 0.4 setting does nothing here; its value is kept in `settings.json` for 0.5.
- A save is written to a temporary file first and then takes the file's place, so a failure partway leaves the save before it as it was.

## Autosave

A city saves itself every 15 minutes it's open, paused or not, since a paused city can be built on. With a window holding it, the clock stops. An autosave sits beside the city's own file, such as `Joffburg (autosave).ctyx`, and holds all the city's own file would. It is skipped when the city is as it was last saved, by the player or by an autosave. The news ticker says when one is written.

- **Off, one slot, or two.** The Game tab of the settings sets `AutosaveSlots` in `settings.json`: `1` by default, `0` for no autosaves, or `2`: with two, `Joffburg (autosave 2).ctyx` joins the first, and each autosave replaces the older of the two, so the one before is still there if the last went wrong. A city only replaces its own, which it knows by its id: when another city of the same name has `Joffburg (autosave).ctyx`, or it's damaged, the next free number is used. A version from before 0.3.109 reads `0` as out of range, warns, and keeps one.
- **Opening one.** Load Game marks autosaves. Saving a city opened from its autosave goes to its own file, `Joffburg.ctyx`, without asking, unless that's another city's by the same name.
- **It isn't the player saving.** Leaving a city still asks when it has changes since the player last saved it.
- **Offered after a crash.** When the game closes while an autosave has changes the player hasn't saved, such as in a crash or when the power goes, the main menu offers to open that autosave the next time. Open opens it, and Cancel leaves it in Load Game. Which one it is stands in `unsaved.json`, beside `settings.json`, from when it's written until the player saves the city or leaves it (`UnsavedNote`). What was done since the last autosave is lost.
- **It waits out a disaster.** One that falls due while saving is disabled is written once the disaster is over.
- `Autosave` in `src/citylimits-core/Sources/CityLimitsCore/Saving/` decides when one is due and where it goes, and `AutosaveTests` covers it.

### Before a loan

A city played alone is backed up just before it borrows, when it owes nothing yet: to `Joffburg (before loan).ctyx`, beside its own file, whatever `AutosaveSlots` says. The backup stays as it is until the city has paid off all its loans and borrows again, which replaces it. Another city's of the same name is left alone, and this one is numbered. Load Game marks it, and saving a city opened from it asks before it replaces the city's own file. When it can't be written, the game says why and asks whether to borrow anyway. A region has none, since its host keeps the saves.

`LoanBackup`, beside `Autosave`, names and finds it, and `LoanBackupTests` covers it.

## Photos

Take a Photo, in the row the camera on the tool strip opens, or P, saves a picture of the part of the city on the screen, with no windows, tools, or bar. It's a PNG in `Documents/CityLimits/Photos`, or in a `Photos` folder beside a portable game, inside a folder for its city, such as `Bridgeport/Bridgeport 2197-07.png`. A second photo from the same month is numbered, and so is the folder of another city with the same name. A photo never replaces another. The scenario editor takes none.

**A photo says whose city it is.** Its details are inside the file, so they stay with it when it's copied or renamed, and anyone it's sent to can read them, the mayor's name and the caption included. They're JSON in one of PNG's own text chunks (`iTXt`, with the keyword `CityLimits`), which other programs skip. One that saves the picture again may drop them.

| Key | What it is |
|---|---|
| `version` | 1. It only moves for a change older readers can't safely read, and they skip keys they don't know |
| `cityId` | The city's id |
| `city` | Its name |
| `mayor` | The mayor's name, left out when there's none |
| `year`, `month` | The city's date, with months from 1 to 12 |
| `people`, `funds` | Its population and treasury |
| `caption` | What the player wrote about it, at most 300 characters, left out when there's nothing |

**Photo Album**, on the main menu and in the camera's row, has an album for each city, oldest photo first by the city's date. It goes by `cityId`, so a renamed city keeps its album, under the name in its last photo, wherever its files are in `Photos` or a folder inside it. A click on the news ticker's line about a new photo opens it there. Any other PNG in those folders, or a photo whose details were dropped or damaged, is under Other Photos. One over 64 MB or 64 million pixels isn't shown, and the album says so.

A caption is saved when the player goes to another photo or closes the album, and changes nothing else in the file, not even its date, or details a later version added. Deleting a photo there deletes its file for good, after asking, and its city's folder once that's empty.

`PhotoFile` in `citylimits-files` reads and writes the details; `CityPhotos` in `src/citylimits-core/Sources/CityLimitsCore/Saving/` names the files and sorts them into albums.

## A city from a newer version

A later CityLimits can add to the city file without shutting this one out. When it has, the city opens, and the news ticker says this version doesn't use all of it. The addition is kept when the city is saved here, and is there again in the newer version. What was added to one building or deal goes when that does.

A city this version would get wrong is refused, naming the part or the version it needs. So is a damaged file, saying what's wrong and where. A city is never half loaded. [The city file](./city-file.md#newer-and-older-versions) has the rules.

## Cities from 0.6 and 0.7

0.8 finished the city file. A city or a challenge from 0.6 or 0.7 holds the same things in other places, so it has to be moved before 0.8 opens it. `citylimits-converter` does that. It leaves the file it reads alone, and writes the moved one somewhere else:

```sh
citylimits-converter Joffburg.ctyx Moved.ctyx        # one city, or a challenge, .scn
citylimits-converter Cities "Cities for 0.8"         # a folder, and everything in it
```

A folder is copied whole: each early city and challenge in it, however deep, is moved, and everything else is copied as it is. The new folder can't be there yet. A file that can't be read is copied too, and named, and the program ends with 1.

1. Close the game, and make the copy, as of `Documents/CityLimits/Cities`.
2. Give the old folder another name, and the new one the old one's.
3. Open your cities. Keep the old folder until you have.

**Challenges** you made are in `Documents/CityLimits/Scenarios`, and move the same way. The game's own are done.

**A region** is a folder too, and moves whole, with its mayors, its invites, and its key. First close it in the version it was played in, while no city is in a disaster, so every city is saved. 0.8 can't replay what an earlier version left in a region's logs. If it won't open because of one, close it in the old version and move it again.

Until it's moved, Load Game lists a city as one that can't be opened, and picking it says why. A region with one doesn't open. Neither is changed. 0.7 can't open a city 0.8 saved, and there's no way back.

The program is [built from the source](#a-city-as-json) for now, which needs Swift.

## Micropolis cities

CityLimits opens the city files of Micropolis and SimCity Classic, `.cty`. Put one in the `Cities` folder, and Load Game lists it as a Micropolis city. Ctrl+S then saves it as a CityLimits city, `<name>.ctyx`, and leaves the `.cty` as it was. It opens with the mods installed, as any city does, and the news ticker says it was played without them.

**Export for Micropolis** writes the city to `Documents/CityLimits/Exports/<name>.cty`, or an `Exports` folder beside a portable game, asking before it replaces one. Micropolis has no ordinances, neighbours, or mods, so they stay behind, and a zone a mod adds becomes its core zone. Exported cities were opened and run for two years in Micropolis' own engine to check them.

A `.cty` is what a CityLimits city starts with, and [The city file](./city-file.md#the-micropolis-city) describes its 27,120 bytes. Some editions of SimCity put a 128-byte header before them, which CityLimits skips.

Where a `.cty` differs from what CityLimits keeps:

- **Fires, floods, and radiation** come in as they are. Micropolis saves during a disaster, so a `.cty` can open in the middle of one, and can't be saved until it's over. Its floods have stopped rising, as the file doesn't say how long they had left.
- **A building** comes in whole from its centre. A part with no centre, and a building that runs off the map or onto another, become bare ground, and the news ticker says how many tiles did.
- **The tax rate** goes back to 7% when it's outside 0 to 20, and the funding is always full, both as in Micropolis, which writes the funding levels and then ignores them.
- **Traffic** is left to build up again.
- **The seed** is made from the file's contents, so the same file always opens as the same city. It runs on the base game.

## A city as JSON

`citylimits-converter` is a program of its own, which needs no game. It writes a city file as another kind, going by the extensions:

```sh
citylimits-converter Joffburg.ctyx Joffburg.ctyf    # as JSON, to look into or compare
citylimits-converter Joffburg.ctyf Joffburg.ctyx    # and back
citylimits-converter Joffburg.ctyx Joffburg.cty     # for Micropolis
```

It's built from the source for now: `swift run --package-path src/citylimits-converter citylimits-converter …`, from the repository.

It doesn't write over a file unless given `--replace`. It doesn't read a `.cty`, which the game makes its own when it opens one: open it there and save it. A `.ctyx` and its JSON hold the same file, byte for byte, and a [city from 0.6 or 0.7](#cities-from-06-and-07) is moved on the way. A [challenge](./scenarios.md#the-challenge-file) converts the same way. JSON changed by hand has to have the shape of a city file; whether its city makes sense is for the game to say when it opens it. It exits 0 when it's done, 1 when a file couldn't be read or written, and 2 for a wrong command line.

It's for people working on CityLimits: the game doesn't list it, and says what it is if asked to open it. [The city file](./city-file.md#as-json) says what's in it.

## Older saves

`.cl` and `.fcl` are the saves CityLimits wrote up to early 0.6, in format 2.0 from 0.5 on: `.cl` the binary kind and `.fcl` the same city as JSON. `.ctyx` and `.ctyf` belong to version 1, which replaced them.

**A few 2.0 saves have the new names.** 0.6 was the move from one format to the other, and the names changed shortly before the format did. So 0.6.215 to 0.6.301 wrote 2.0 saves as `.ctyx` and `.ctyf`, and version 1 arrived in 0.6.302. CityLimits tells them apart by what's inside, and treats them as it does a `.cl` or a `.fcl`.

A 2.0 save doesn't open from 0.7 on, whatever it's called. Load Game lists a `.ctyx`, a `.cl`, or a `.fcl` as one that can't be opened, and picking it says why. Open it in 0.6 and save it there, or run 0.6's `citylimits convert old.cl new.ctyx`, and it's a version 1 city, to be [moved](#cities-from-06-and-07) like any other from 0.6. A save from 0.4 or before opens in 0.5, the C# build on the `legacy/csharp` branch, which saves it again as 2.0.

The old formats are described in [the archive](./archive/saves-2.0.md).

## For contributors

[The city file](./city-file.md) specifies the file, and says [where its code is](./city-file.md#in-the-code). `CityFiles.swift` beside it reads and writes files by extension, names them, and lists a folder; `MicropolisImport.swift` opens `.cty` files; and `Autosave.swift` decides when one is due.

**New state goes in the save.** Anything that lasts from one step to the next and isn't saved makes a loaded city drift from the one it was saved from. To add some:

1. Add a field to the end of a box or a group in `CityBoxes`, with a default (`added` in `BoxShape`), or a box of its own. A box an older version would get wrong, not just miss, is critical. Leave the version alone.
2. Add it to [the city file's page](./city-file.md) and to [its schema](./schemas/city-file.v1.schema.json). `CitySchemaTests` fails until both have it.
3. Have a test save a city that uses it, open it, and run both. `CityFileTests` does so with a busy port at several steps, and catches what's left out as long as it changes what the city does.

A city writes its boxes in `CityWriting.swift` and reads them in `CityReading.swift`, which checks the whole before there's a city. A copy of one in memory is a `CitySnapshot`, which tells whether it has changed since it was saved, and puts it back after the editor's test.
