# City and challenge files, version 1

This page specifies the two files CityLimits keeps a city in, closely enough to write a program that reads or makes one:

- `.ctyx`, a city being played;
- `.scn`, a challenge: a city, and what's asked of the player.

Both are a Micropolis city with CityLimits' own parts after it. For where the files go and how the game treats them, see [Saving cities](./saving.md) and [Scenarios](./scenarios.md). This is the finished version 1, which 0.8 writes; [an early one](#early-version-1) is what 0.6 and 0.7 wrote. `citylimits-converter city.ctyx city.ctyf` writes either as [JSON](#as-json), which is the easy way to look into one.

## Layout

Every number is big-endian. Offsets are in bytes.

| Offset | Bytes | What it is |
|---:|---:|---|
| 0 | 27,120 | [The Micropolis city](#the-micropolis-city), the same bytes a `.cty` has |
| 27,120 | 9 | The signature: `89 43 54 59 58 0D 0A 1A 0A` for a city, `89 53 43 4E 58 0D 0A 1A 0A` for a challenge |
| 27,129 | 2 | The version, `1`. Cities and challenges count theirs apart |
| 27,131 | 5 | Spare, each 0 |
| 27,136 | | [The boxes](#boxes), one after another |
| the end, less 4 | 4 | The CRC-32 of every byte before it, as PNG and zip compute it |

The signature is PNG's with `CTYX` or `SCNX` in the middle. The bytes around the name show when a file was sent as text and damaged.

A file is at most 16 MiB. A reader checks the signature, then the version, then the checksum, then that the spare bytes are 0, and only then looks at the boxes. A file that fails anywhere is refused whole.

The spare bytes are for something a reader can't do without. Anything it can is [a box](#newer-and-older-versions), so a reader refuses a file that has one in use. The first is never a capital or a digit, which is how an early file is told apart.

## The Micropolis city

13,560 words of 16 bits: six histories, 120 settings, and the map. It's the file's only record of what it holds; no box repeats it.

### Histories

Six lists of 240 words: residential, commercial, industrial, crime, pollution, and money. The first 120 of each are the last ten years by the month, the latest first, and the rest are for a longer graph.

CityLimits keeps the months of the first three, and writes the rest as a new Micropolis city has them: 0, and 128 for money, which is no gain and no loss. Residential counts people in 160s, and commercial and industrial in the scan's units, also 160 people each.

### Settings

Words are signed, and a pair is a signed 32-bit number, the high word first. CityLimits writes 0 for any word not listed, and ignores it on reading.

| Word | What it is | Read back |
|---|---|---|
| 2 | Residents, in 20s | only without a `RSME` box |
| 3, 4 | People in commerce and in industry, in 160s | only without a `RSME` box |
| 5, 6, 7 | Demand for residential (−2000 to 2000), commercial, and industrial zones (−1500 to 1500) | only without a `RSME` box |
| 8–9 | The date, in 48ths of a year since January 1900 | yes |
| 10, 13 | Average crime | no |
| 11, 14 | Average pollution | no |
| 12 | Average land value, 0 to 250 | only without a `RSME` box |
| 50–51 | Money | yes |
| 52–55 | Auto-bulldoze, auto-budget, auto-goto, and sound, each 1 | no |
| 56 | The tax rate, 0 to 20 | yes |
| 57 | Speed, 3 | no |
| 58–59, 60–61, 62–63 | Police, fire, and road funding, as a fraction of 65,536 | yes |

Real `.cty` files have leftovers in these words, so one out of range is put right rather than refused: a tax rate becomes 7%, funding becomes full, and demand and land value go to the nearest end of their range.

### The map

120 columns of 100 words, west to east, each from the north down, so the tile at `x`, `y` is word `x × 100 + y`. Other sizes aren't possible.

The low 10 bits are the tile's number, which is also its drawing's place on the tile sheet. The high 6 are flags:

| Bit | Flag | Set on |
|---|---|---|
| `8000` | Has power | The centre of a zone or building with power |
| `4000` | Conducts | Power lines and their crossings, zones, and buildings |
| `2000` | Burns | Anything built, other than over water, and trees |
| `1000` | Clears | What the bulldozer clears a tile at a time: shores, trees, rubble, parks, lines, roads, rail, houses, and the centre of a zone, a hospital, or a church |
| `0800` | Animated | Fire, traffic, the fountain, and the tile of a nuclear plant that swirls |
| `0400` | Centre | The centre of a zone or building |

CityLimits reads back the power flag and goes by the number for the rest. Micropolis goes by the flags, so a writer has to set them.

| Numbers | What they are |
|---|---|
| 0–1 | Clear ground; CityLimits writes 0 |
| 2–4 | Open water; CityLimits writes 2 |
| 5–20 | Shores |
| 21–36 | The edges of woods |
| 37–39 | Woods; CityLimits writes 37 |
| 40–43 | Parks with trees |
| 44–47 | Rubble |
| 48–51 | A flood, over clear ground; CityLimits writes 48 to 50 |
| 52–55 | Radiation, over clear ground; CityLimits writes 52 |
| 56–63 | Fire, over rubble |
| 64–79 | Roads: 64 a bridge across, 65 a bridge down, 66–76 a road by the sides it joins, 77 a road across a power line, 78 a road down along one, 79 an open bridge |
| 80–143 | The same 16 with light traffic, in four frames; CityLimits writes the first |
| 144–207 | The same 16 with heavy traffic, in four frames; CityLimits writes the first |
| 208–209 | A power line under water, down and across |
| 210–220 | Power lines, by the sides they join |
| 221–222 | Rail across and down over a power line |
| 224–225 | A rail tunnel under water, across and down |
| 226–236 | Rail, by the sides it joins |
| 237–238 | Rail across and down over a road |
| 240–248 | An empty residential zone |
| 249–260 | A house, on an outer tile of an empty residential zone |
| 261–404 | Residential buildings: 4 land-value classes of 4 levels |
| 405–413, 414–422 | A hospital, a church |
| 423–431 | An empty commercial zone |
| 432–611 | Commercial buildings: 4 classes of 5 levels |
| 612–620 | An empty industrial zone |
| 621–692 | Industrial buildings: 2 classes of 4 levels |
| 693–708 | A seaport, 4 by 4 |
| 709–744 | An airport, 6 by 6 |
| 745–760 | A coal plant, 4 by 4 |
| 761–769, 770–778 | A fire station, a police station |
| 779–794 | A stadium, 4 by 4 |
| 795–810 | The same stadium with a game on; read as a stadium, and not written |
| 811–826 | A nuclear plant, 4 by 4 |
| 828–831, 948–951 | A raised bridge; read as a bridge, and not written |
| 840–843 | A park with a fountain; CityLimits writes 840 |

Roads, lines, and rail joining sides are numbered alike: straight across, straight down, the four corners, the four tees, and all four sides. `World/MicropolisTiles.swift` has every one. CityLimits works out which piece a road is from its neighbours, so a reader may too.

A zone or building has its tiles in turn from its first number, across and then down. Its centre is the second tile of its second row, and has the centre flag. Buildings of one zone are 9 tiles each, all the levels of the lowest class first.

- **A building has to fit.** Its centre decides what it is, and every other tile is the matching part of it, a hole in it, or, on an empty residential zone, a house. A hole is clear ground, rubble, or a hazard. A part without a centre, a building off the map's edge, or two that overlap, is refused, as is a number not listed here. (A plain `.cty` is [mended](./saving.md#micropolis-cities) instead, since some real ones are broken.)
- **A zone type a mod adds** is written as its core zone, a hotel as commercial. The `ZTYP` box says which zones are more.
- **A building the game or a mod adds** is written as a hospital, which it stands on, or, when it's 2 by 2, as a square of four power lines, 220. The `BLDG` box says which hospitals and lines are more.
- **No disaster is under way** in a file CityLimits writes, since a city isn't saved during one. Fire and floods have numbers for the sake of `.cty` files, which can hold them.

## Boxes

| Bytes | What it is |
|---:|---|
| 4 | The type, of capitals and digits in ASCII |
| 1 | Flags. Bit 0 marks the box critical; a writer leaves the others 0 |
| 4 | The length of the contents |
| the length | The contents |

Boxes can be in any order, with one of each type at most. They are the only list of what the file holds. CityLimits writes them in the order of this table, with any it doesn't know at the end.

| Type | What it holds | Without it |
|---|---|---|
| [`SCEN`](#scen) | The challenge of a `.scn`, as XML. Critical | The file is refused as a challenge |
| [`CITY`](#city) | What the city is, the mods it was played with, and its mayor | The file's name, seed 0, 1900, a new id, no mods, and no mayor |
| [`BUDG`](#budg) | The budget and the ordinances | A new city's, with no ordinances |
| [`NBRS`](#nbrs) | The neighbours, made up and real | No deals, and every neighbour is made up |
| [`CHAL`](#chal) | The challenge a city is being played as | Not a challenge |
| [`ZTYP`](#ztyp) | The zones of a type a mod adds | Every zone is its core zone |
| [`BLDG`](#bldg) | The buildings the game or a mod adds | Every one is a hospital, or a square of power lines |
| [`RATE`](#rate) | What residents make of the mayor | They've no opinion yet, and hold nothing against them |
| [`UNLK`](#unlk) | What the city has unlocked | It has unlocked what stands in it |
| [`USED`](#used) | The mods the city has used, and what each adds | What a missing mod left has no name to it |
| [`RSME`](#rsme) | Where the simulation had got to | Worked out again, as when Micropolis opens a city |

`CHAL`, `ZTYP`, `BLDG`, `RATE`, `UNLK`, and `USED` are left out when there's nothing to say. Only `SCEN` is critical, so a Micropolis city with a signature, a version, the spare bytes, and a checksum after it is a whole `.ctyx`.

### Names that are taken

A type is never used again for something else. These aren't written, and a file with one in it is treated as [one with a box the reader doesn't know](#newer-and-older-versions):

| Types | Why |
|---|---|
| `IDNT`, `MODS`, `ORDN`, `NEXT`, `MONY`, `CTRC`, `VHCL` | Were boxes in [early files](#early-version-1), and are part of others now |
| `LAND`, `UNDR`, `SIGN`, `HIST` | Set aside for the land's height, what's underground, names on the map, and a longer history, if CityLimits has them one day |
| Any that starts with `X` | For boxes mods may add one day. CityLimits never gives one of its own such a name |

### How fields are written

A box's contents are its fields in order, with no names and no gaps.

| Kind | Bytes |
|---|---|
| number | A zigzag varint: `n ≥ 0` as `2n` and `n < 0` as `−2n − 1`, then seven bits a byte, the lowest first, with the high bit set on every byte but the last. −1 is `01`, and 300 is `D8 04` |
| yes or no | One byte, 1 or 0 |
| text | The length of its UTF-8 in bytes as a number, then the bytes. A length of −1 is no text |
| decimal | The 64 bits of an IEEE 754 double, as a number |
| list | The count as a number, then the items |
| group | The length of its fields in bytes as a number, then the fields. A length of −1 is no group |
| number?, yes or no? | One that may be missing: a byte, 1 or 0, then the value if it's there |

Numbers fit 32 bits signed, or 64 where a table says so. The items of a list of groups are groups, each with its own length. A box is a group without one, as it has its own.

A box or a group longer than its known fields has newer ones after them, which a reader [keeps](#newer-and-older-versions). One that ends before a field that was there from the start is damaged.

**Steps and dates.** A step is the smallest unit of the city's time. 16 make a count, which is the unit of the date at word 8, and 48 counts make a year of 768 steps. A step in a box is counted from January 1900.

### SCEN

Only in a `.scn`, and critical.

| Field | Kind | Meaning |
|---|---|---|
| `xml` | text | The challenge, as a [scenario's XML](./scenarios.md#the-xml-version-1), up to 1 MiB |

The rest of the file is the city it starts from, so the XML has no `seed`, `<map>`, `funds`, `start`, or `city`. A `.scn` has no `CHAL`, since nobody has begun it.

### CITY

| Field | Kind | Meaning |
|---|---|---|
| `name` | text | 1 to 32 characters, none of them control characters |
| `seed` | number | What its map grew from, before anything was chosen or painted, and its neighbours are picked by |
| `founded` | number | The year, from 1900 to the city's own |
| `id` | text | Which city it is: a UUID, such as `3f2b8c1e-5a77-4d0e-9b1c-2f6d8a4e7c10`. May be missing |
| `mods` | list of groups | The mods it was played with, in the order they were applied: `id`, `name`, and `version`, each text. `version` may be missing |
| `mayor` | text | What its mayor is called, 1 to 32 characters, none of them control characters. May be missing. Added in 0.8.500 |

The id tells one city from another, whatever they or their files are called, and stays the same each time the city is saved, autosaves included. A copy that goes on as a city of its own gets a new one. Nothing in the city depends on it, and a city's checksum leaves it out. A city from before 0.7.133 has none, and is given one when it's opened. A `.scn` has none, since each city begun from a challenge is one of its own.

The mayor's name is the player's, offline. A region's cities have none, since the region knows its players, and neither does a `.scn`. Like the id, it's left out of the checksum, which a region compares with older versions'.

The mods' definitions aren't in the file. The city opens with the mods installed, and the game says when they differ.

### BUDG

The tax rate and the funding levels aren't here; the settings hold them.

| Field | Kind | Meaning |
|---|---|---|
| `taxEffect` | number | The tax rate in force, 0 to 20. A change takes hold at the next count |
| `roadEffect` | number | How well the roads are kept up, 0 to 32 |
| `fireEffect`, `policeEffect` | numbers | How well each service is paid, 0 to 1000 |
| `taxFund`, `roadFund`, `fireFund`, `policeFund` | 64-bit numbers | The year's money so far. Each count adds a whole year's worth, so a year ends at 48 times the real amount |
| `ordinanceIncomeFund`, `ordinanceCostFund`, `dealIncomeFund`, `dealCostFund` | 64-bit numbers | What the ordinances have earned and cost this year, and then the neighbours' deals and [the buildings](#bldg) together, counted the same way |
| `cut` | yes or no | Whether something went unpaid this year |
| `lastYear`, `estimated` | groups | Last year, and the latest estimate of a full one: `taxRate`, `taxIncome`, `roadRequest`, `roadFunded`, `fireRequest`, `fireFunded`, `policeRequest`, and `policeFunded`, numbers; `cut`, yes or no; then `ordinanceIncome`, `ordinanceCost`, `dealIncome`, `dealCost`, `powerCost`, `venueCost`, `loanCost`, and `loanMissed`, numbers. `powerCost` and `venueCost` were added in 0.9.919, and the last two, what was paid on the loans and what was due and wasn't, in 0.9.921. `grantIncome`, added in 1.1, is what [the mayor's rating](./modding/tuning.md#a-grant-for-the-rating) earned. Last is `publicServices`, a list of groups added in 1.0.400: `service`, text, a public service's id; and `request` and `funded`, numbers, what its buildings cost at full funding and what they were paid. After it is `modPay`, added in 1.0.604: what each of the [mods' effects](./modding/scripts.md#effects) earned and cost, as the list of that name below has it, but in real amounts. All six may be missing. The groups are missing in a city too young to have one |
| `ordinances` | list of text | The ids of the ordinances in force. One that no installed definitions have, such as a missing mod's, is kept and written back, and is off until it's installed again |
| `turnedDown` | list of text | The ids of the petitions the mayor turned down, which residents don't bring until the refusal is over: an ordinance's, or `taxCut`, which is here after a cut the mayor agreed to as well. How long it has left isn't saved, so it's a whole year of play again when the city is opened. May be missing. Added in 0.9.200 |
| `powerFund`, `venueFund` | 64-bit numbers | What the power plants have cost this year, and then the parks, stadiums, seaports, and airports, counted as the other money is. May be missing. Added in 0.9.919 |
| `loans` | list of groups | What the city owes, one loan to a lender at most, in the order they were taken: `lender`, text, the [lender's](./modding/tuning.md#lenders) id; `owed`, `payment`, and `overdue`, numbers: all that's left to pay, what's paid each year, and what of it was missed, with its fees; and `waits`, yes or no: whether the year it was taken in isn't over, which has no payment. May be missing. Added in 0.9.921 |
| `yearsBehind` | number | The years in a row that ended with something overdue. From 2, up to half the year's income goes to the loans before the roads. May be missing. Added in 0.9.921 |
| `ordinanceLevels` | list of groups | The [level](./schemas/definitions.v1.xsd) each ordinance is at, in force or not, for those not at their first: `ordinance` and `level`, text, their ids. One that no installed definitions have is kept and written back, and the ordinance is at its first level until they do. May be missing. Added in 1.0.200 |
| `publicServiceFunding` | list of groups | The funding of each [public service](./schemas/definitions.v1.xsd) from a mod that isn't at full: `service`, text, its id, and `percent`, a number from 0 to 99. One that no installed definitions have is kept and written back. May be missing. Added in 1.0.306 |
| `publicServicePay` | list of groups | For each public service paid something this year or short of full funding: `service`, text, its id; `paid`, a 64-bit number, this year's money so far, counted as the other money is; and `effect`, a number from 0 to 1000, how well it was funded at the last count. May be missing. Added in 1.0.400 |
| `modEffects` | list of groups | What [mods' scripts](./modding/scripts.md#effects) have going, in the order they were set: `mod`, text, the mod's id; `id` and `name`, text, what the mod and the budget call it; `money`, a number, what it earns in a year, or costs below zero; `countsLeft`, a number that may be missing: how many counts it lasts, 4 to a month, or none for one that lasts until it's lifted; and `changes`, a list of groups with `effect`, text, one of the names an [ordinance's effects](./modding/tuning.md) have, and `amount`, a number. 10 a mod at most, with no two of its ids alike. Those of a mod that isn't installed are kept as they are, and do nothing until it's back. May be missing. Added in 1.0.604 |
| `modPay` | list of groups | What each effect has earned and cost this year, whether or not it's still going: `mod`, `id`, and `name`, text, and `income` and `cost`, 64-bit numbers, counted as the other money is. May be missing. Added in 1.0.604 |
| `mostPeople` | number that may be missing | The most people the city has had, at the end of a month. It's paid for [growing](./modding/tuning.md#cash-for-growing) past that. Without it, the city isn't paid for what it had already grown to. May be missing. Added in 1.0.702 |

`turnedDown`, here and in `BLDG`, is left out of a city's checksum while it's empty, since a region compares it with older versions'. So are `loans`, `ordinanceLevels`, `publicServiceFunding`, `publicServicePay`, `publicServices`, `modEffects`, `modPay`, and `NBRS`' `renewalsAsked` and `towns` while they're empty, and `powerCost`, `venueCost`, `powerFund`, `venueFund`, `loanCost`, `loanMissed`, `yearsBehind`, and `RSME`'s `buildingCapacity` while they're 0, and `NBRS`' `renewsDeals` while it's false. So is `grantIncome` while it's 0. [`RATE`](#rate) is only in it where [the rules have a grant](./modding/tuning.md#a-grant-for-the-rating), which a region from before 1.1 hasn't. Never in it are `mostPeople` and the mayor's name.

### NBRS

A side is `north`, `east`, `south`, or `west`. A kind is `cityBuys` or `citySells`.

| Field | Kind | Meaning |
|---|---|---|
| `deals` | list of groups | One a side at most: `side` and `kind`, text; `power`, in tiles' worth; `money` a year; and `endStep`, the step it ends at, 64-bit |
| `offer` | group | One waiting for an answer: `side`, `kind`, `power`, `money`, `years` (1 to 100), and `expiresStep`, 64-bit: three months after it was made, when versions up to 0.8.602 let it lapse. Later ones write it for them, and time an offer by the player's time, which isn't saved |
| `grudgeUntil` | list of 64-bit numbers | Four, north, east, south, and west: the step until which that neighbour won't deal |
| `nextDoor` | list of groups | The region's [cities next door](#the-cities-next-door), one a side at most |
| `money` | list of groups | The [money](#the-cities-next-door) sent to and from them, one a side at most |
| `contracts` | list of groups | The [power contracts](#power-contracts) with them, one a side at most |
| `renewsDeals` | true or false | Whether a deal whose term is up starts another on the same terms, which [a cheat](./console.md#cheats) turns on. May be missing, for false. Added in 1.0.707 |
| `renewalsAsked` | list of text | The sides whose neighbour has asked to go on with the deal there, which each asks once in its last year. May be missing. Added in 1.0.710 |
| `towns` | list of groups | Who the made-up neighbours are, one a side at most: `side`, `id`, and `name`, text. A side that isn't there has the town the seed picks from the 24 there were before this, so it's empty for a city with those. The name stays as it was when the city began, and an id nobody has, as with its mod gone, deals on the usual terms. May be missing. Added in 1.0.715 |

The made-up neighbours' sizes come from the seed, and the roads to them from the map. What the deals earn and cost is in `BUDG`.

#### The cities next door

`nextDoor`, `money`, and `contracts` are empty in a city that isn't from a region, and in a `.scn`. Opened on its own, outside a region, a city has made-up neighbours on every side again, and forgets the money and the contracts.

An entry in `nextDoor` has its `side`; its `name`, 1 to 32 characters; its `people`; and `joined`, a list of texts, which of `road`, `rail`, and `power` meet at the border. The region tells a city of these once a month, so they're as of the last time. A side with a real city offers no made-up deals, and a deal already made there runs to its end.

An entry in `money` has its `side`, and `sent` and `received`, 64-bit numbers from 0 to 1,000,000,000,000,000: all the money that has crossed there each way since the city was founded. They're totals, so a region that was stopped can tell what one city sent and the other hasn't had.

#### Power contracts

An entry in `contracts` has:

| Field | Kind | Meaning |
|---|---|---|
| `side` | text | One of the four |
| `offered`, `asked` | group | What this city has offered, and what the other has. May be missing. Each has `kind`, `cityBuys` or `citySells`, as this city has it; `power`, 1 to 10,000 tiles; `money`, 0 to 1,000,000 a year; and `years`, 1 to 100 |
| `agreed`, `broken` | number | The number of the last contract agreed here, from 1, and of the last one broken. 0 is none |
| `contract` | group | The contract in force. May be missing |

A contract has its `number`, the last one agreed; its `terms`, as an offer has them; `startStep`, the step its first month begins at; `months`, how many the buyer has been billed for, 0 in the seller's; `delivered`, the tiles of power crossing now; and `paid`, the money the buyer has paid for it so far, or the seller has received.

Both cities have the contract, each from its own side and with its own steps, as cities may be at different dates.

### CHAL

Only in a `.ctyx`.

| Field | Kind | Meaning |
|---|---|---|
| `name` | text | The challenge's name, 1 to 80 characters |
| `description` | text | May be missing |
| `endStep` | 64-bit number | When the goals are judged |
| `won` | yes or no? | Missing until then |
| `goals` | list of groups | `measure`, text; `atLeast` and `atMost`, each a number?, one of them at least there; and `text`, how it reads |
| `actions` | list of groups | The strokes still to come: `step`, 64-bit; `tool`, text; `fromX`, `fromY`, `toX`, and `toY`, each −512 to 1023; and `zoneType`, text, the zone type to lay or, for the tool `Building`, the building, which may be missing for the rest |
| `events` | list of groups | The disasters still to come: `step`, 64-bit, and `disaster`, text |

`measure`, `tool`, and `disaster` are the names a [scenario](./scenarios.md#the-xml-version-1) has for them.

### ZTYP

| Field | Kind | Meaning |
|---|---|---|
| `types` | list of groups | `id`, text; `core`, text, its core zone: `residential`, `commercial`, or `industrial`; and `zones`, a list of numbers, the x and y of each zone's centre in turn |

An entry counts only while its zone still stands on the same core zone. A version that doesn't know the box keeps it while its player bulldozes the zone, and the leftover does no harm. A type no installed mod has plays as its core zone, and stays in the file.

### BLDG

Added in 0.9.205.

| Field | Kind | Meaning |
|---|---|---|
| `kinds` | list of groups | `id`, text; `core`, text, what it stands on: `hospital`, or, added in 1.0.506, `smallBuilding`, 2 by 2; and `centres`, a list of numbers, the x and y of each building's centre in turn |
| `turnedDown` | list of text | The ids of the buildings whose [deal](./modding/tuning.md#deals) the mayor turned down or backed out of, which aren't offered until the refusal is over, as `BUDG`'s `turnedDown` has it. They're here because versions before 0.9.206 refuse a city with any but an ordinance's id there. May be missing. Added in 0.9.206 |

An entry counts only while a hospital still stands there. A version that doesn't know the box shows a hospital and counts it as one of the city's own, so it may turn it back into a zone when there are too many. A building no installed mod has stands idle, and stays in the file.

A `smallBuilding`, such as a solar panel, has its centre in its bottom-right corner. It counts while power lines on land are still at its centre and on its other tiles, or bare ground or rubble, which is a hole in it. A version before 1.0.506 has nothing 2 by 2, so it shows the lines, which carry power but make none, and saves the city with only them.

A deal in force isn't said anywhere: it's in force while its building stands.

### RATE

Added in 0.9.928.

| Field | Kind | Meaning |
|---|---|---|
| `value` | number | What residents make of the mayor, -100 to 100 |
| `petitions`, `deals`, `loans` | numbers | What they still hold against the mayor, 0 to 400, in tenths of a point: petitions turned down; deals and contracts broken, and [deals over a building](./modding/tuning.md#deals) taken that residents mind; and loan payments missed. A twentieth of each is forgiven every month, but for what a deal's building costs while it stands |
| `lowest` | number, or null | The lowest `value` has been since the year began, counting what it was then. Added in 1.1. Without it, or with null, the year counts from when the city is opened |

The rating never changes how the city grows. A version before 1.1 plays the city as well, but pays no grant for it.

### UNLK

Added in 1.0.604. By name, `unlocks`. A city that has earned nothing [locked](./modding/tuning.md#unlocks), and isn't on its way to it, has none. What stands in a city as it's opened counts as unlocked too, whether it's listed or not.

| Field | Kind | Meaning |
|---|---|---|
| `earned` | list of text | What has been unlocked, by the name the `build` command has for it, such as `Stadium`, or a building's id |
| `months` | list of groups | How the city is doing on the rest: `name`, text, and `months`, a number, for how many in a row it has met what that needs |

### USED

Added in 1.0.500. By name, `usedMods`.

| Field | Kind | Meaning |
|---|---|---|
| `mods` | list of groups | `id`, `name`, and `version`, text, as in `CITY`; then what the mod adds, each a list of text, by id: `zoneTypes`, `buildings`, `ordinances`, and `publicServices`; then `memory`, text, what [the mod's script](./modding/scripts.md) remembers. That may be missing. Added in 1.0.501. Then `questions`, a list of groups, what the script has asked the mayor and nobody has answered. Added in 1.0.605 |

It has the mods the city was last played with, and any from before that are missing, for as long as something of theirs is in the city: a zone or a building on the map, an ordinance in force, at a level, or turned down, a service's funding, an effect of its script's, a script's memory, or a question it has asked. Those but the last two are where they always were, in the other boxes; this only says whose they are. A mod that adds none of these isn't listed. 256 mods at most, with no two alike.

`memory` is JSON inside the text, up to 64 KB, and nothing in the city goes by it. A value is a group with one field, named for its type: `boolean`, `integer`, `number`, `string`, or `table`. A table is a list of entries in order of key, each with a `value`, and its key as `index`, a whole number, or `name`, text: `{"table":[{"name":"grants","value":{"integer":1}}]}`. When it can't be read, the script is stopped, and the text stays as it is.

A question has its `id`, `title`, and `text`, text; `from`, text, the id of the petitioner or the advisor who asks, which may be missing, added in 1.0.607; `figures`, a list of up to 8 groups with a `label` and a `value`, text; and `buttons`, the answers, 1 to 6 groups with an `id` and `text`, text, and `enabled`, yes or no, at least one of them yes. No two have the same `id`, and a mod has 5 at most. [Scripts](./modding/scripts.md#questions) has how long each may be. Nothing in the city goes by them.

A version that doesn't know the box keeps it as it was, so a mod can be listed that has nothing left in the city. It's dropped at the next save.

### RSME

Everything the simulation remembers from one step to the next that isn't elsewhere in the file. With it, a city runs on exactly as if it had never stopped. Every group is there.

| Field | Kind | Meaning |
|---|---|---|
| `random` | text | The random generator's state, 16 hexadecimal digits. It's SplitMix64 |
| `phase` | number | The step within the count, 0 to 15 |
| `census` | group | This count's tally so far: `residential`, `commercial`, `industrial`; then last month's people: `residentPopulation`, `commercialPopulation`, `industrialPopulation` |
| `demand` | group | `residential`, `commercial`, `industrial`, the demand itself; `taxablePopulation`; `residentialPull`, `commercialPull`, `industrialPull`, and `taxPushApplied`, what moved it last; `jobsPerResident` and `workersPerJob`, decimals; `historyCount`; then `residentialHistory`, `commercialHistory`, and `industrialHistory`, lists of 240, the latest first, of which the first `historyCount` are real |
| `power` | group | `plants`, a list of x and y in turn; `powered`, a list of 100 rows of text, `1` for a tile with power and `0` for one without, or empty before the first trace; `coalPlants`, `nuclearPlants`, `zones`, `poweredBuildings`, `unpoweredBuildings`, `capacity`, and `poweredTiles`; then `brownedOut`, yes or no; then `buildingCapacity`, a number, the tiles that buildings such as solar panels can power, which may be missing and was added in 1.0.506 |
| `services` | group | `fireStations` and `policeStations`; then `fireRaw`, `policeRaw`, `fire`, and `police`, lists of 195, the strength in each 8 by 8 block before and after it's spread |
| `community` | group | `hospitals`, `churches`; then `hospitalNeed` and `churchNeed`, 1 for too few, 0, or −1 for too many |
| `cityMaps` | group | `centerX` and `centerY`, the centre of the city; `landValueAverage`; then lists: `landValue` and `density`, 3,000 each, by 2 by 2 block; `terrain`, 750, by 4 by 4 block; and `commercialRate`, 195, by 8 by 8 block |
| `cycle` | group | `roadTiles`, this count's; then `budgetedRoadTiles`, `budgetedFireStations`, and `budgetedPoliceStations`, the last whole count's |
| `traffic` | group | `density`, a list of 3,000, by 2 by 2 block, 0 to 240 |
| `roadTraffic` | group | `average`, the year's, 0 to 576 |
| `rail` | group | `tiles`, this count's, and `budgetedTiles`, the last whole count's |
| `pollution`, `crime` | groups | `blocks`, a list of 3,000, by 2 by 2 block, up to 255 for pollution and 250 for crime; then `average` |
| `facilities` | group | `stadiums`, `seaports`, and `airports`, this count's; then `residentialCapped`, `commercialCapped`, and `industrialCapped`, yes or no, the demand held back for want of one |
| `vehicles` | group | The plane, the helicopter, and the ship, each a list of numbers, empty when there is none about. `plane`: x, y, its frame (a direction, or 9 to 11 taking off), then the x and y it's flying to. `helicopter`: x, y, its direction, the x and y it's flying to, the x and y of its airport, then the moves it has left, up to 1500. `ship`: x, y, its direction, the direction it's turning to, the direction it came from (10 for none), which the game no longer reads, then its count to its next look around, 0 to 9. `shipTrip`, added in 0.9.908, is where the ship is on its trip: 1 when it's leaving and 0 on its way in, the x and y of the tile its port's centre is on, then the moves it stays where it is, up to 128. Empty or missing with a ship about, the ship leaves |

Lists of blocks go row by row from the north-west. The vehicles' positions are in pixels, 16 to a tile, and directions are 1 to 8 from north, clockwise. Anything without a kind is a number.

## Newer and older versions

A reader meets a file from a later CityLimits in one of these ways:

| In the file | What the reader does |
|---|---|
| A box it doesn't know | Keeps it byte for byte, flags and all, and writes it back on saving |
| More fields at the end of a box or a group it does know | Reads the ones it knows, keeps the rest, and writes them back on saving |
| A critical box it doesn't know | Refuses the file, naming the box |
| A spare byte that isn't 0, or a later version number | Refuses the file |

CityLimits tells the player about each when the city opens.

What's kept is as the newer version left it, while the city may have been played on for years. The fields of a group in a list go back to the entry they came with, however much else about it has changed, and are dropped once it's gone:

| Entry | Is the same one while this is |
|---|---|
| A mod | its `id` |
| A city next door, its money, and its contracts | its `side` |
| A power contract | its `number` |
| A zone type, or a building | its `id` and `core` |
| A year in `BUDG`, a deal, an offer, the terms of a contract, and a challenge's goals, actions, and events | everything about it |

To add something to the format:

- **A field** goes at the end of a box or of a group, as `added` in `BoxFields`, with the value a file without it is read as having. An older version writes it back unread, so what it says has to be safe to find beside a city that has moved on.
- **A box** is for something with a subject of its own that an older version can leave alone. Keep the rest of the file right without it: an older version will play the city, change its map, and write the box back as it was.
- **A critical box** is for what an older version would get wrong rather than miss, as new kinds of tiles would be. A spare byte is for the same, when it's about the file rather than a part of it.
- **The version** changes only when what's already there does. No box or field changes what another means.

### Early version 1

CityLimits 0.6 and 0.7 wrote version 1 before it was finished. `.ctyx` and `.scn` files from them have the same signature and the same version, and differ in three ways:

- There are no spare bytes. The first box is at 27,131, or the checksum, if there are no boxes.
- A group starts with a byte, 1 if it's there and 0 if not, and has no length.
- There are 14 boxes: `IDNT` and `MODS` are in `CITY` now, `ORDN` in `BUDG`, `NEXT`, `MONY`, and `CTRC` in `NBRS`, and `VHCL` in `RSME`. The deals' money was in `NBRS`.

The game doesn't read one. [`citylimits-converter`](./saving.md#cities-from-06-and-07) makes a finished file of it with everything in it, and `EarlyFile.swift` there has its fields. 0.7 refuses a finished file, as it has something that isn't a box where the first one should be.

## As JSON

[`citylimits-converter`](./saving.md#a-city-as-json) writes a file of either kind as JSON, `.ctyf`, and makes the same file of it again, byte for byte:

```sh
citylimits-converter Joffburg.ctyx Joffburg.ctyf
citylimits-converter Joffburg.ctyf Joffburg.ctyx
```

```json
{
  "format": "ctyx",
  "version": 1,
  "histories": { "residential": [ … ], "commercial": [ … ], "industrial": [ … ], "crime": [ … ], "pollution": [ … ], "money": [ … ] },
  "settings": [ … ],
  "map": [ [ … ], … ],
  "boxes": [
    { "type": "CITY", "flags": 0, "city": { "name": "Joffburg", "seed": 2000, "founded": 1900, "id": "3f2b…", "mods": [], "mayor": "Ann" } },
    { "type": "ZZZZ", "flags": 0, "data": "AQID" }
  ]
}
```

- `format` is `"ctyx"` or `"scn"`.
- The histories, the settings, and the map hold the words as they are, 0 to 65,535. The map is 100 rows of 120, turned from the file's columns.
- A box has its fields under its name, which is in the table of types in lower case or spelt out: `scenario`, `city`, `budget`, `neighbours`, `challenge`, `zoneTypes`, `buildings`, `rating`, and `resume`. What may be missing is `null`.
- A box that isn't known, or wouldn't come back the same from its fields, as one with newer fields wouldn't, has its bytes as base64 in `data`.
- JSON of an early file isn't read. Make it again from the file.

[`city-file.v1.schema.json`](./schemas/city-file.v1.schema.json) describes it, and is the machine-readable list of every box's fields. JSON changed by hand is made into a file when every box this version knows reads; the game refuses it on opening if what it says is wrong.

## In the code

The file itself is the `citylimits-files` package, which knows nothing of the simulation. In its `Sources/CityLimitsFiles/`: `CityContainer.swift` is the layout, `MicropolisBody.swift` the Micropolis city's words, `BoxShape.swift` how a box's fields are written, `CityBoxes.swift` and `BoxFields.swift` which fields each has, and `CityMirror.swift` the JSON.

What it means to a city is in `src/citylimits-core/Sources/CityLimitsCore/Saving/`: `CityBody.swift` for the Micropolis city, `CityWriting.swift` and `CityReading.swift` for what goes in each box and what's made of it, and `CityFile.swift` and `ChallengeFile.swift` for the two kinds of file. `CitySnapshot.swift` is a city held in memory, with what a file can't hold, such as a tornado: the check for unsaved changes, the editor's tests, and a region's checksums go by it. `World/MicropolisTiles.swift` is the table of tiles.

The files package's `CityContainerTests` and the core's `CityFileTests` and `ChallengeFileTests` check the layout byte by byte, damage, files from newer versions, and that a saved city runs on in step with the one it was saved from. The converter's `EarlyFileTests` checks that an early file comes out as the game would write it. `CitySchemaTests` checks this page and the schema against the code's own list of fields.
