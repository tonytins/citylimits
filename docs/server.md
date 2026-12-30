# The server

> **Online play is a beta.** It has been tried with several games on one computer, over slowed and broken connections, and not yet between two computers.

`citylimits-server` runs a region: up to four cities that share one land and one clock, or [nine](#nine-cities), with no window. It's part of [online play](./archive/roadmap-0.9.md#yokohama-online-play): players join from the game, which can also [host a region itself](#hosting-from-the-game). A script, or a person typing, drives it with lines of JSON.

From the repository's root:

```sh
swift run --package-path src/citylimits-server citylimits-server my-region --new   # start a region in a folder
swift run --package-path src/citylimits-server citylimits-server my-region         # open it again
swift run --package-path src/citylimits-server citylimits-server my-region --listen 4321   # open it to players
```

`--year` sets the year a new region begins in, 1900 unless you say otherwise, and `--seed` what its land grows from, any unless you say. The cities run on [the rules the region keeps](#the-regions-rules), which it takes from the game data and mods on that computer when it begins.

## The land

A region has one map, 240 by 200 tiles, kept in its folder from the start and never changed after. The server grows it from a seed, as a city's is. In the game it's shaped first, on the same screen as a city's, and a region made there can be opened by the server. Each city has a quarter of it, the usual 120 by 100: `northwest`, `northeast`, `southwest`, or `southeast`, which is also the city's id. A river that leaves one city's map runs on into the next. A quarter can be dry, or mostly sea on an island.

Each city is still run on its own: a disaster stops at its border.

Once a month each city hears of the ones beside it: their names, their people, and which roads, rail, and power lines meet at the border. Its other sides have made-up neighbours, as a city on its own does.

Money sent to the city next door arrives at once. Each city keeps the total it has sent and received on each side, and the sender's is written down first. A region stopped between the two pays the difference when it's opened, so nothing is lost or paid twice. A treasury takes in no more than $1,000,000,000 this way, and what's left is tried again each month.

### Nine cities

```sh
citylimits-server my-region --new --cities 9
```

A region of nine has land for three cities by three, 360 by 300 tiles. Its quarters are named by the way they lie from the one in the `middle`: `northwest`, `north`, `northeast`, `west`, `east`, `southwest`, `south`, and `southeast`. Everything else goes as it does with four. How many a region has room for is settled when it's made.

With nine cities of 40,000 people each, a region at the fastest speed took about a quarter of one core of an Apple silicon Mac, on 2026-12-23, and less than a tenth for four.

### Regions from before 0.7.123

Their cities each had land of their own, which can't be put side by side, so they need new land to open. The game asks first, with the land to choose, and the server waits to be told:

```sh
citylimits-server my-region --new-land              # or with --seed, for land you've picked
```

- **Carried over:** the region's date, its identity, players, invites, and settings, and each city's name, mayor, funds, taxes, funding, and ordinances. A city with less money than a new one starts with gets that much. Nobody needs a new invite.
- **Started again:** the land and everything built on it, with its people, power deals, and graphs.

The cities fill the quarters in the order of their old ids. The old region isn't changed: it's kept beside the new one as `my-region (old land)`, and still opens in the CityLimits it was played with. Don't host both at once, as they have the same identity.

### Regions played alone

The game could play a region alone until 0.9.703. Only the city its player was in moved on, so its cities can be at different dates, and have to share one before the region is hosted. The game asks first, and the server waits to be told:

```sh
citylimits-server my-region --catch-up
```

The cities that are behind run up to the latest one's date, with no mayor and no disasters. The region as it was is kept beside it as `my-region (offline)`. The copy has ids and a key of its own and no invites, so it's another region, and both can be hosted.

You're mayor of the city you played last. The others have no mayor, and you can elect players to them.

## The region's rules

A region keeps what its cities run on: the game's numbers, its mods' zone types and their art. It takes them when it begins, or the first time it's opened in 0.7.140 or later, and they stay as they are. Mods added, changed, or removed on the computer afterwards make no difference to it, and neither do the numbers of a newer CityLimits, or what it locks.

To change them, close the region and open it with the mods in a folder, such as the game's own, whatever is switched off in Settings:

```sh
citylimits-server my-region --mods ~/Documents/CityLimits/Mods
```

It then runs on this version's numbers, the changes in [`common`](./modding/README.md#the-base-games-files), and those mods alone, so an empty folder takes every mod away. Zones of a type that's gone play as their core zone until it's back. The cities are saved first, so it's refused while one is in a disaster. In the game it's [Use my mods](./hosting.md#its-mods).

They are `rules.xml`, every value written out, as [tuning mods](./modding/tuning.md) describes each, with the mods they came from:

```xml
<rules version="1">
  <mod id="tourism" name="Tourism" author="Tony Bark" zoneTypes="hotel"/>
  <definitions>
    <zone id="commercial" name="Commercial zone" price="100" ... />
    <zoneType id="hotel" on="commercial" name="Hotel zone" price="150" ...>
      <art drawings="<hash>.png" .../>
    </zoneType>
  </definitions>
</rules>
```

Art is in `art/`, each file named by its SHA-256 hash, so no name from the mods' folders is in there. That goes for a building's drawing, and an advisor's or a petitioner's `portrait`, too. Players [get both](./network.md#rules-and-art) when they join. It has to be PNG, at most 1 MB a file and 16 MB in all, and an icon at most 512 by 512 pixels. What doesn't fit is left out with a warning, and the zone type looks like its core zone.

[Scripts](./modding/scripts.md#in-a-region) are in `scripts/`, named the same way, and a `<mod>` with one names it: `script="<hash>.lua"`. Its other files are each a `<part name="people.milo" file="<hash>.lua"/>` in the `<mod>`, and what [its settings](./modding/scripts.md#settings) were on the computer that took the mods is a `<setting id="pace" value="few"/>`. Both were added in 1.0.607. The server runs one of each for every city, and players aren't sent them. If one is missing or was changed, its mod plays without its script, and a warning says so.

## Lines

Each line in is a JSON object that asks for one thing with `do`, and gets one line back, in order. A line is at most 8,192 bytes, and empty ones are skipped. Warnings go to stderr.

| Line | Does | Answer besides `ok` |
|---|---|---|
| `{"do":"found","city":"northwest","name":"Port Town"}` | Founds a city in a quarter that has none. | `step`, `date` |
| `{"do":"command","city":"northwest","command":"tax 9"}` | Has a city do what a player can, at the step the clock is at. | `taken`, then `cost` for something built, or the `reason` it wasn't taken |
| `{"do":"run","steps":768}` | Runs every city, up to 100,000 steps. A month is 64 steps, and a year 768. | `step`, `date` |
| `{"do":"save"}` | Saves every city that isn't in a disaster. | `unsaved`, the ids of the cities that weren't |
| `{"do":"status"}` | Tells how the region is. | `step`, `date`, the land's `seed`, `definitions`, a checksum of its rules, `mods`, each with `id`, `name`, and `author` if it has one, and `cities`, each with `city`, `name`, `population`, `funds`, `disaster`, `savedStep`, and `checksum` |
| `{"do":"stop"}` | Saves and stops. Without `--listen`, the end of the input does too. | |

`"ok":false` comes with an `error`, and the server goes on. A command the city refuses, such as a road with no money for it, is still `"ok":true`, with `"taken":false`.

The commands are:

| Command | |
|---|---|
| `build <tool> <from x> <from y> <to x> <to y> [zone type or building]` | One use of a tool, named as [scenarios](./scenarios.md) name them, such as `build Road 2 10 61 10`. `Building`, and `SmallBuilding` for one that's 2 by 2 such as `solar-panel`, need the building's id. One with no price is refused, unless it's [a deal](./modding/tuning.md#deals) the city can take, which placing it does |
| `tax <percent>` | |
| `funding <roads> <fire> <police>` | Each from 0 to 100 |
| `funding <public service> <percent>` | A public service's from a mod, by its id, from 0 to 100. Its buildings cost and do that share of what they would |
| `ordinance <id> on` or `off` | |
| `level <ordinance> <level>` | Picks the level of an ordinance that has them, by its id, or `base` for its first. The ordinance can be on or off, and keeps its level either way |
| `taxcut <percent>` | Cuts taxes to the rate the residents ask for: two points less, and never below 7%. Any other rate is refused, and `tax` sets one. They don't ask again for as long as after a refusal |
| `petition <id> decline` | Turns down the residents who ask for that ordinance, with `taxCut`, for lower taxes, or, with `deal-` and a building's id, such as `deal-tpaw-warehouse`, whoever offers it. They don't ask again until the refusal is over, or once it's enacted. Bulldozing a deal's building does the same, and costs its fee |
| `petition <id> allow` | Ends the refusal. A host does it by itself, after 192 seconds of the mayor's time, a year at normal speed, counted as an offer's is. With `run`, a refusal stands until something ends it |
| `deal <side> buy` or `sell <tiles>` | Makes a deal for power with the made-up neighbour there, for ten years at [its own price](./modding/tuning.md#neighbours): around $60 a year for every 100 bought, and $40 for every 100 sold. It goes by 50s, up to 300 bought or 500 sold, such as `deal east sell 100`. Refused under 2,000 people, with no power line to it, while a deal stands, for some years after one is broken, by the neighbour, or for more than the city has to spare. An offer from that neighbour is answered by it, on these terms |
| `offer accept` or `decline` | A neighbour's offer. One that asks to renew a deal takes its place at once, and runs its ten years from that one's end. `accept` is refused when the city no longer has the power to sell, and the offer stands |
| `offer withdraw` | Lets a neighbour's offer lapse. A host does it by itself, two minutes after the mayor is told of it, not counting while the region is paused or the mayor is away or visiting. With `run`, an offer stands until something answers it |
| `breakdeal <side>` | `north`, `east`, `south`, or `west`. Breaks a power contract with the region's city there too |
| `borrow <lender>` | Borrows from `acorn`, `burrow`, or `hoard`, on [the terms](./modding/tuning.md#lenders) the region's rules give. Refused with a loan from that lender already, with a payment overdue, or during a disaster |
| `payoff <lender>` | Pays off all that's owed to a lender, when the city has the money |
| `send <side> <total>` | Sends money to the region's city there, until that much in all has gone to it |
| `power <side> offer buy` or `sell <tiles> <money a year> <years>` | Offers the region's city there [a power contract](#power-contracts), such as `power west offer buy 300 180 10`. A new offer replaces the last |
| `power <side> withdraw` | Takes the offer back |
| `power <side> accept` and the offer | Such as `power east accept sell 300 180 10`, as this city would have it, in case the offer has changed since |
| `power <side> decline` | |
| `rename <name>` | |
| `disasters none`, or the ones that may strike | Such as `disasters Fire Flood` |
| `funds <money>`, `rating <-100 to 100>`, `disaster <name>`, `unlock <name>`, and `autorenew true` or `false` | [Cheats](./console.md#cheats), for the host alone. Everyone in the region hears of each |

`undo`, `redo`, `mayor <name>`, and `removemod <id>` are for a city outside a region, and refused here.

### What scripts do

With mods that have scripts, there are lines nobody asked for between the answers, or after `listening`:

| Line | |
|---|---|
| `{"event":"scriptSaid","city":"northwest","text":"…"}` | A script printed something, or ordered something that was refused. The text begins with the mod's name |
| `{"event":"scriptStopped","city":"northwest","mod":"Thrift","reason":"…"}` | One went wrong, and doesn't run in that city until the region is opened again |

Without `--listen`, they're on stderr instead, as text, so each line in still gets one line back.

### Power contracts

Two cities side by side can sell power from one to the other, when their power lines meet at the border. Offers wait until they're answered or withdrawn.

A contract begins with the next month, and each month the buyer pays for what it gets:

- The seller's own city goes short before the buyer does. The buyer gets less only when the seller's plants make less than it has sold.
- A buyer who can't pay gets no power that month and owes nothing. The same goes when the lines no longer meet, or the seller's isn't joined to one of its power plants.
- Power comes in along the lines at the border, so a city with no plant can live on it.
- Breaking a contract costs a year's money, which goes to the other city. A city without that much can't break it.

### Comparing two runs

A checksum covers everything about a city, and the same lines make the same cities on any computer. So to see whether two builds, or two computers, play alike, give both the same script and compare what they print:

```sh
citylimits-server /tmp/a --new --seed 2000 < script.jsonl > a.txt
citylimits-server /tmp/b --new --seed 2000 < script.jsonl > b.txt
diff a.txt b.txt
```

## Letting players in

With `--listen`, players can join on that port, over [a sealed connection](./network.md). 0 takes any free port, and the first line out says which:

```
{"event":"listening","port":4321}
```

The clock then runs by itself while any mayor is there, so `run` is refused, and stops when the last one leaves. At normal speed a year takes 192 seconds. Mayors have the same time to answer a neighbour's offer at any speed. The server runs until `stop` or a signal, such as Ctrl+C or a service manager's, and the end of its input isn't one, so it can run with none. Either way it saves first.

A player gets in with an invite, and only once you trust them:

1. Ask for an invite, with the address your computer has for them, and send them the line. Each is for one person.
2. They choose Online on the game's main menu and paste it, and a `waiting` event gives their fingerprint.
3. `trust` that fingerprint. From then on they come back without an invite.

| Line | Does | Answer besides `ok` |
|---|---|---|
| `{"do":"invite","address":"192.168.1.20"}` | Makes an invite. `port` is the one to write in it, when a router forwards another. `as` is what they're to be: `mayor`, as when it's left out, or [`spectator` or `agent`](#spectators-and-agents). | `invite` |
| `{"do":"players"}` | Lists who's trusted or waiting. | `players`, each with `player`, the fingerprint, `name`, `role`, `state`, which is `here`, `away`, or `waiting`, and `city` |
| `{"do":"trust","player":"<fingerprint>"}` | Lets someone who's waiting in. | |
| `{"do":"remove","player":"<fingerprint>"}` | Turns away someone who's waiting, or stops trusting a player. Their city stays, with nobody to play it. | |
| `{"do":"elect","player":"<fingerprint>","city":"northwest"}` | Gives a city to another player, who must have none, as when its own has gone or lost their key. Not while its player is there. Everyone in the region hears that they've been elected its mayor. | |
| `{"do":"say","text":"Back in five"}` | Says something to everyone there, as the host. | |
| `{"do":"set","speed":"fast"}` | Sets any of `speed` (`paused`, `normal`, `fast`, or `superFast`), `disasters` (as the command writes them, such as `"none"` or `"Fire Flood"`), `requiresHybrid`, which turns away a Mac older than macOS 26, and `agents` (`off`, `watch`, or `chat`). | All four, as they now are |

Events come between the answers, one a line. `waiting`, `joined`, `left`, `founded`, and `said` each have `player`, `name`, `role`, `address`, and `keyExchange`. `founded` has the `city` too, and `said` the `text`, which the server doesn't keep. Only the fingerprint says who someone is: the name is what they call themselves.

Players see the whole region from above, under the name of its folder. A player founds one city, in a quarter that has none, and only their key can change it. They can visit the others' cities, where they see everything and change nothing. While they're away or visiting, their own runs on with the others, with no disasters. A region has room for four cities and four mayors.

The port is open to whatever network the computer is on. To reach it from outside your home, forward the port on your router or use a VPN, as [Hosting a region](./hosting.md#how-friends-reach-you) explains.

### Spectators and agents

A spectator watches the region without playing in it. They see every city from above, open any of them, and talk with everyone, and change nothing. An agent is a spectator that's a program, such as one that lets an AI model look at the region. Both get in as a mayor does, with an invite of their own and your trust.

- They take no mayor's place: there's room for 8 spectators and 4 agents beside the mayors, one for each city.
- The clock stops when the last mayor leaves, whoever is still watching.
- Everyone there is told when one arrives, and each is marked in what they say.
- A spectator who'd like to play needs only a mayor's invite. They stay a spectator until you trust them with it.

Agents are off until you say otherwise, for the whole region:

| `set` `agents` | |
|---|---|
| `off` | None get in, and any who are there are let go. They stay on your list. |
| `watch` | They look and don't talk. |
| `chat` | They may also say something, once every 10 seconds at most. |

What an agent sees, it may pass on to whoever runs it: the cities, the mayors' names, and what they say. Ask your players before you turn agents on.

The game joins with a spectator's invite as with any other, and [a host in the game](./hosting.md#spectators-and-agents) has the same choices. [The agent](./agent.md) is CityLimits' own, and reads a region as JSON, or for an AI model over MCP.

## Hosting from the game

[Hosting a region](./hosting.md) is the guide to this, step by step.

Online on the main menu lists your regions with the ones you've joined, and makes new ones. Pick one of yours and **Host** to open it, with no server to run beside it. Its folder is in `Documents/CityLimits/Regions`, or a `Regions` folder beside a portable game, and is the same as a server's, so either can open it, one at a time.

One window has what the host decides: an invite to copy for a mayor, a spectator, or an agent, who may come in, who leaves, who is elected mayor of a city whose own isn't there, the speed, the disasters, what agents may do, and whether the hybrid is required. It opens beside the host's own city, which they play while others come and go, under the same rules as anyone's. A host may also leave the playing to others. The region is open for as long as the game is hosting it, and closing it saves every city.

The address in the window is this computer's on its own network. Change it to the one players reach you by if they aren't on it.

## The region's folder

```
my-region/
  region.json              what the folder is, its id, the year it began in, and its land's seed
  land.txt                 the land its cities share
  rules.xml                what its cities run on
  art/                     the art its rules name
  scripts/                 its mods' scripts
  lock                     keeps a second server out
  identity.json            who the host is, once the region has listened
  host.json                the host's settings, who they trust, and the invites not used yet
  cities/northwest/3.ctyx  the city's last save
  cities/northwest/3.log   what happened to it since
```

**Keep `identity.json` to yourself.** Whoever has it can pass for your region, so leave it out of a copy you share. Without it the region is a new host to your players, who then need new invites.

A city is saved once a year, when the last player leaves, and when the server stops. The save is an ordinary [city file](./city-file.md), which the game opens if you copy it into your `Cities` folder. It's saved sooner if its log passes 8 MB, as scripts that remember a lot can make it. Saving waits until a disaster is over, and the log keeps the city until then.

The log is text. After the header it has the step it began at and the city's checksum, then each command at the step it was taken, with a checksum every month. What the region tells a city of the one next door is there too, as `nextdoor east 19660 road,power Port Town`, and the money that arrived from one, as `receive east 5000`, the total so far. What becomes of a power contract is there as well, such as `power west bill 0 300`, the month and the tiles of power the buyer pays for. No player or host can send those. What a mod's script orders is there like any command, with two only a script gives: `effect fair rides 6 -300 traffic=20 Big Rides`, which sets [something of its mod's going](./modding/scripts.md#effects), by the mod's id and its own, the months, or `none`, the money a year, what it changes, or `none`, and its name; and `lift fair rides`, which ends it. The server refuses those from anyone else. What a script remembers is after what it ordered, as `memory thrift` and then JSON, or `none`. Players aren't sent that part of the log. Steps that are run again are told to the scripts again:

```
citylimits-log 1
15360 checksum 244abfca0acecbfc
15360 disasters none
15372 tax 9
15424 checksum 3cfc1b08c0c17894
```

`land.txt` has a line of 240 characters for each of the land's 200 rows, or 360 for each of 300 when there's room for nine cities, from the north: `.` for bare land, `~` for water, and `T` for trees. A city takes its quarter when it's founded and keeps its own map from then on, so changing the file would only put the quarters still empty out of step with their neighbours. Without it, or with something else in it, the region doesn't open.

`region.json` is at version 3 for four cities, whose land is in `land.txt`. One for nine is at version 4, which adds `cities`, how many it has room for: 4 or 9. A CityLimits before 0.9.800 refuses it. A version 2 region has only the seed, which its land is grown from each time it opens. It stays at version 2, so the CityLimits it was made in can still open it. A CityLimits before 0.9.603 refuses version 3, as it would found cities on other land. Version 1 had no seed, and a folder for each city under an id of its own. The `id`, a UUID, stays with the region whatever its folder is called, and one from before 0.7.133 is given one when it's opened. `ownDates` is there, and true, in one played alone before 0.9.703, until its cities are brought together. A version before 0.7.133 ignores both, and runs the cities that are behind up to the latest without asking or keeping a copy.

A command is in the log, on the disk, before it's answered. Opening a region opens each city's last save and plays its log again, so a server that's killed comes back with every command it answered. At most it loses the last steps it ran since a command or a month's end, and running them again gives the same city. A player who was there comes back to a clock that's up to a month behind, with everything they did still done. If cities' logs end at different steps, the ones behind catch up, unless the region is played alone.

### When something goes wrong

- **A log can't be replayed.** The server won't open the region, and names the log. The city didn't come out as it was played, most likely because CityLimits changed since. One before 1.0.503 can't read what scripts remember. Open it with the version it was played with and stop the server there, which saves it. Or move the log away, which loses what happened after the last save.
- **A city is from before 0.8.** The region doesn't open, and nothing in it is changed. [Move it](./saving.md#cities-from-06-and-07).
- **`land.txt` is missing or can't be read.** The region doesn't open, and nothing in it is changed. Put back a copy of it.
- **`rules.xml` can't be read.** The region doesn't open, and nothing in it is changed. Put back a copy of it. Or move it away, for the region to take the mods installed here, which have to be the ones it was played with if a city's log goes on past its save.
- **A log can't be written**, as on a full disk. The region stops taking commands and the server ends with exit code 1. Make room and open it again.
- **A save can't be written.** The server warns, and goes on with the last save and the log.

So before updating CityLimits, stop the server while no city is in a disaster. Every city is then saved, and there's nothing to replay. A region from 0.7 also has to be [moved with `citylimits-converter`](./saving.md#cities-from-06-and-07).

The exit codes are 0 for done, 1 when the region couldn't be opened or kept, and 2 for a wrong command line.

## In the code

`src/citylimits-server/Sources/CityLimitsServer/` is a library, which the game uses to host, through `HostedRegion`, the region on a thread of its own: `Region` is the cities and the clock, `RegionRules`, in `CityLimitsNetwork`, the rules it keeps and `RulesFile` in the core their file, `RegionMove` what takes an older one to new land, `RegionDates` what brings cities at different dates together, `CityJournal` a city's save and log, `RegionConsole` the lines, and `ServerRunner` the command line. `RegionHost` is everything that happens once players connect, with no sockets or clock of its own, so a test can play both sides, and `RegionServer` gives it those. `HostedRegion` runs one on a thread of its own, for a program with a window. `HostBook` is `host.json`. The player's side is `RegionClient`, in `CityLimitsNetwork`, and `RegionLink` around it connects, and connects again. `Sources/Main` is the program. The commands and the log are the core's `CityCommand` and `CommandLog`.
