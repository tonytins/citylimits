# Saving cities

CityLimits saves a city to a file and loads it back exactly: a loaded city runs on, step for step, as if it had never stopped. This page describes where saves go, how the game saves and loads them, and what else it opens. [The city file](./city-file.md) describes the format itself.

| File | What it is | Opens | Saves |
|---|---|---|---|
| `.ctyx` | [A city](./city-file.md), version 1 | yes | yes |
| `.scn` | [A challenge](./scenarios.md#the-challenge-file), with the city it starts from inside | from Scenarios | by the scenario editor |
| `.cty` | [A Micropolis city](#micropolis-cities) | yes | by Export for Micropolis |
| `.ctyf` | [A city as JSON](#a-city-as-json), for looking into | no | by [`citylimits-converter`](#a-city-as-json) |
| `.cl`, `.fcl` | [An older save](#older-saves), from before version 1 | no, only in 0.5 or 0.6 | no |

## Where saves go

Saved cities are files in `Documents/CityLimits/Cities`, or in a `Cities` folder beside the game when the game is portable (see `GameFolders` in `citylimits-core/Sources/CityLimitsCore/Settings/`). A city is saved under its own name, such as `Joffburg.ctyx`; characters a file name can't hold become underscores (`CityFiles.fileName(for:)`). There is no file dialog: the game lists the folder's cities itself, newest first.

CityLimits doesn't write over a file it can't open, such as one that's damaged, from a newer version, or from [before version 1](#older-saves). The first time a city is saved to a name one has, that file is copied to an `Old saves` folder inside `Cities` first, and the news ticker says so. Load Game doesn't list the copies. If the copy can't be made, the city isn't saved and the old file stays. A `.cl` or a `.fcl` isn't replaced at all: the city is saved as a `.ctyx` beside it. An autosave is replaced without a copy, as the next autosave would replace it anyway.

Each city has an id, a UUID, which stays the same through every save and autosave, whatever the city or its file is called. A city from before 0.7.133 gets one when it's opened and keeps it from its next save. In a copy that's a city of its own, as in a region kept from before it was hosted, the id is new. Copying a file by hand keeps the id. A city copied out of a region has made-up neighbours on every side once it's opened.

## Saving and loading in the game

- **Ctrl+S** saves the city under its name. Saving over the file it was opened from or last saved to is plain saving; replacing another city's file of the same name asks first.
- **Ctrl+O**, or **Load Game** on the start menu, lists the saved cities with their date, population, money, and when they were saved, marking Micropolis cities. A file that can't be opened is listed by its name, and picking it says why. A click picks one and shows its stats beside a map of it; Open, Enter, or a second click opens it. Load Game is dimmed while there are none.
- **Leaving a city** for the menu, for another city, or to quit asks first when the city has changes since it was last saved. A city has changes when its save would read differently from the last one.
- **Opening a city** runs it on the base game, as `common/` holds it, with the mods installed now. A city played with other mods opens anyway, and the news ticker says so: `It was played with Cheap commerce 2.0, and opens with no mods, so it may play differently.` A city whose buildings the installed definitions can't hold, such as a level a mod added, is refused, naming the mods to install.
- **No saving during a disaster.** While a disaster is under way, the city isn't saved: not by Ctrl+S, the Escape menu, or an autosave, since a save would keep the city mid-disaster. A disaster is under way while anything burns or is flooded, or while a monster or a tornado is on the map; radiation, which lasts decades, doesn't count. Trying to save opens a notice that says so; the disaster itself doesn't. An autosave that falls due waits until it's over, without a notice (`CitySimulation.holdsSaving`). Export for Micropolis waits too.
- **Export for Micropolis**, in the Escape menu, writes the city as [Micropolis opens it](#micropolis-cities). It isn't a save.
- **No saves for earlier versions.** 0.5's Save for 0.4 setting does nothing here; its value is kept in `settings.json` for 0.5.
- A save is written to a temporary file first and then takes the file's place, so a failure partway leaves the save before it as it was.

## Autosave

A city saves itself every 15 minutes of play, counting only time it runs: paused, or with a window holding it, the clock stops. An autosave sits beside the city's own file, such as `Joffburg (autosave).ctyx`, and holds all the city's own file would. It is skipped when the city is as it was last saved, by the player or by an autosave. The news ticker says when one is written.

- **Off, one slot, or two.** The Game tab of the settings sets `AutosaveSlots` in `settings.json`: `1` by default, `0` for no autosaves, or `2`: with two, `Joffburg (autosave 2).ctyx` joins the first, and each autosave replaces the older of the two, so the one before is still there if the last went wrong. A version from before 0.3.109 reads `0` as out of range, warns, and keeps one.
- **Opening one.** Load Game marks autosaves. Saving a city opened from its autosave goes to its own file, `Joffburg.ctyx`, without asking.
- **It isn't the player saving.** Leaving a city still asks when it has changes since the player last saved it.
- **It waits out a disaster.** One that falls due while saving is disabled is written once the disaster is over.
- `Autosave` in `citylimits-core/Sources/CityLimitsCore/Saving/` decides when one is due and where it goes, and `AutosaveTests` covers it.

## A city from a newer version

A later CityLimits can add to the city file without shutting this one out. When it has, the city opens and the news ticker says what becomes of the addition: a whole part this version doesn't know is kept, and is there again when the city goes back to the newer version, while a field added to a part it does know is lost once the city is saved here.

A city this version would get wrong is refused, naming the part or the version it needs. So is a damaged file, saying what's wrong and where. A city is never half loaded. [The city file](./city-file.md#newer-and-older-versions) has the rules.

## Micropolis cities

CityLimits opens the city files of Micropolis and SimCity Classic, `.cty`. Put one in the `Cities` folder, and Load Game lists it as a Micropolis city. Ctrl+S then saves it as a CityLimits city, `<name>.ctyx`, and leaves the `.cty` as it was.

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

It's built from the source for now: `swift run --package-path citylimits-converter citylimits-converter …`, from the repository.

It doesn't write over a file unless given `--replace`. It doesn't read a `.cty`, which the game makes its own when it opens one: open it there and save it. A `.ctyx` and its JSON hold the same file, byte for byte. A [challenge](./scenarios.md#the-challenge-file) converts the same way. JSON changed by hand has to have the shape of a city file; whether its city makes sense is for the game to say when it opens it. It exits 0 when it's done, 1 when a file couldn't be read or written, and 2 for a wrong command line.

It's for people working on CityLimits: the game doesn't list it, and says what it is if asked to open it. [The city file](./city-file.md#as-json) says what's in it.

## Older saves

`.cl` and `.fcl` are the saves CityLimits wrote up to early 0.6, in format 2.0 from 0.5 on: `.cl` the binary kind and `.fcl` the same city as JSON. `.ctyx` and `.ctyf` belong to version 1, which replaced them.

**A few 2.0 saves have the new names.** 0.6 was the move from one format to the other, and the names changed shortly before the format did. So 0.6.215 to 0.6.301 wrote 2.0 saves as `.ctyx` and `.ctyf`, and version 1 arrived in 0.6.302. CityLimits tells them apart by what's inside, and treats them as it does a `.cl` or a `.fcl`.

A 2.0 save doesn't open from 0.7 on, whatever it's called. Load Game lists a `.ctyx`, a `.cl`, or a `.fcl` as one that can't be opened, and picking it says why. Open it in 0.6 and save it there, or run 0.6's `citylimits convert old.cl new.ctyx`, and it's a version 1 city. A save from 0.4 or before opens in 0.5, the C# build on the `legacy/csharp` branch, which saves it again as 2.0.

The old formats are described in [the archive](./archive/saves-2.0.md).

## For contributors

[The city file](./city-file.md) specifies the file, and says [where its code is](./city-file.md#in-the-code). `CityFiles.swift` beside it reads and writes files by extension, names them, and lists a folder; `MicropolisImport.swift` opens `.cty` files; and `Autosave.swift` decides when one is due.

**New state goes in the save.** Anything that lasts from one step to the next and isn't saved makes a loaded city drift from the one it was saved from. To add some:

1. Add a field to the end of a box, with a default (`added` in `BoxShape`), or a box of its own in `CityBoxes`. A box an older version would get wrong, not just miss, is critical. Leave the version alone.
2. Add it to [the city file's page](./city-file.md) and to [its schema](./schemas/city-file.v1.schema.json). `CitySchemaTests` fails until both have it.
3. Have a test save a city that uses it, open it, and run both. `CityFileTests` does so with a busy port at several steps, and catches what's left out as long as it changes what the city does.

A city file is laid over the sections of a new city (`CitySave.swift`), and the whole is checked as it's restored. The same sections as text are a city's snapshot (`CityFiles.snapshot(_:)`), which tells whether it has changed since it was saved, and puts it back after the editor's test.
