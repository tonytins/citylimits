# The server

`citylimits-server` runs a region: up to four cities on one clock, with no window. It's the second step of [online play](./ROADMAP.md#yokohama-online-play). Nobody can join a region yet, and the server opens no network port. For now a script, or a person typing, drives it with lines of JSON.

From the repository's root:

```sh
swift run --package-path citylimits-server citylimits-server my-region --new   # start a region in a folder
swift run --package-path citylimits-server citylimits-server my-region         # open it again
```

`--year` sets the year a new region begins in, 1900 unless you say otherwise. The cities run on the same game data and mods as the game does on that computer.

## Lines

Each line in is a JSON object that asks for one thing with `do`, and gets one line back, in order. A line is at most 8,192 bytes, and empty ones are skipped. Warnings go to stderr.

| Line | Does | Answer besides `ok` |
|---|---|---|
| `{"do":"found","city":"port-town","name":"Port Town","seed":2000}` | Founds a city on the land that seed makes. `city` is its id: lowercase letters, digits, and single hyphens. | `step`, `date` |
| `{"do":"command","city":"port-town","command":"tax 9"}` | Has a city do what a player can, at the step the clock is at. | `taken`, then `cost` for something built, or the `reason` it wasn't taken |
| `{"do":"run","steps":768}` | Runs every city, up to 100,000 steps. A month is 64 steps, and a year 768. | `step`, `date` |
| `{"do":"save"}` | Saves every city that isn't in a disaster. | `unsaved`, the ids of the cities that weren't |
| `{"do":"status"}` | Tells how the region is. | `step`, `date`, and `cities`, each with `city`, `name`, `population`, `funds`, `disaster`, `savedStep`, and `checksum` |
| `{"do":"stop"}` | Saves and stops, as the end of the input does. | |

`"ok":false` comes with an `error`, and the server goes on. A command the city refuses, such as a road with no money for it, is still `"ok":true`, with `"taken":false`.

The commands are:

| Command | |
|---|---|
| `build <tool> <from x> <from y> <to x> <to y> [zone type]` | One use of a tool, named as [scenarios](./scenarios.md) name them, such as `build Road 2 10 61 10` |
| `tax <percent>` | |
| `funding <roads> <fire> <police>` | Each from 0 to 100 |
| `ordinance <id> on` or `off` | |
| `offer accept` or `decline` | A neighbour's offer |
| `breakdeal <side>` | `north`, `east`, `south`, or `west` |
| `rename <name>` | |
| `disasters none`, or the ones that may strike | Such as `disasters Fire Flood` |

### Comparing two runs

A checksum covers everything about a city, and the same lines make the same cities on any computer. So to see whether two builds, or two computers, play alike, give both the same script and compare what they print:

```sh
citylimits-server /tmp/a --new < script.jsonl > a.txt
citylimits-server /tmp/b --new < script.jsonl > b.txt
diff a.txt b.txt
```

## The region's folder

```
my-region/
  region.json              what the folder is, and the year the region began in
  lock                     keeps a second server out
  cities/port-town/3.ctyx  the city's last save
  cities/port-town/3.log   what happened to it since
```

A city is saved once a year, and when the server stops. The save is an ordinary [city file](./city-file.md), which the game opens if you copy it into your `Cities` folder. Saving waits until a disaster is over, and the log keeps the city until then.

The log is text. After the header it has the step it began at and the city's checksum, then each command at the step it was taken, with a checksum every month:

```
citylimits-log 1
15360 checksum 2ff5c33b909e9449
15360 disasters none
15372 tax 9
15424 checksum 30b2cffa2422146a
```

A command is in the log, on the disk, before it's answered. Opening a region opens each city's last save and plays its log again, so a server that's killed comes back with every command it answered. At most it loses the last steps it ran since a command or a month's end, and running them again gives the same city. If cities' logs end at different steps, the ones behind catch up.

### When something goes wrong

- **A log can't be replayed.** The server won't open the region, and names the log. The city didn't come out as it was played, most likely because CityLimits or the mods changed since. Open it with the version and mods it was played with and stop the server there, which saves it. Or move the log away, which loses what happened after the last save.
- **A log can't be written**, as on a full disk. The region stops taking commands and the server ends with exit code 1. Make room and open it again.
- **A save can't be written.** The server warns, and goes on with the last save and the log.

So before updating CityLimits or changing mods, stop the server while no city is in a disaster. Every city is then saved, and there's nothing to replay.

The exit codes are 0 for done, 1 when the region couldn't be opened or kept, and 2 for a wrong command line.

## In the code

`citylimits-server/Sources/CityLimitsServer/` is a library, which the game will use to host: `Region` is the cities and the clock, `CityJournal` a city's save and log, `RegionConsole` the lines, and `ServerRunner` the command line. `Sources/Main` is the program. The commands and the log are the core's `CityCommand` and `CommandLog`.
