# Tuning mods

A mod changes the numbers and names of things the game already has, what they cost, how much they hold, what they're called, and can add [zone types](#zone-types), [buildings](#buildings), [public services](#public-services), and [ordinances](#ordinances) of its own. If you haven't made a mod before, start with [Modding CityLimits](./README.md), which covers installing a mod and writing `mod.xml`.

The changes go in spec files: any `.xml` file in the mod's folder but `mod.xml`, in folders of your own if you like. A file can hold every kind of change, or you can split them up:

```text
Mods/
  my-mod/
    mod.xml              who the mod is (required)
    zones.xml
    transport/roads.xml
    art/hotel.png
    english.dir/             words, if not in the XML
      _1_ordinances.cst
```

Every spec file is a `<definitions>` with one element for each thing it changes, in any order:

| Element | What it changes |
|---|---|
| [`<zone>`](#zones) | Residential, commercial, and industrial zones |
| [`<zoneType>`](#zone-types) | Adds a zone type based on one of them |
| [`<plant>`](#power-plants) | Coal and nuclear power plants |
| [`<service>`](#services) | Police and fire stations |
| [`<facility>`](#facilities) | Stadiums, seaports, and airports |
| [`<building>`](#buildings) | Buildings the engine doesn't have, or adds one |
| [`<publicService>`](#public-services) | Services such as education, which buildings provide, or adds one |
| [`<infrastructure>`](#infrastructure) | Roads, rail, power lines, parks, and the bulldozer |
| [`<ordinance>`](#ordinances) | The city's ordinances, or adds one |
| [`<economy>`](#economy) | What a new city starts with |
| [`<advisor>`, `<topic>`](#advisors) | Who advises the mayor, and what about, or adds some |
| [`<petitioner>`](#petitioners) | Who brings the residents' petitions, or adds some |
| [`<neighbour>`](#neighbours) | The towns next door and how they deal, or adds some |
| [`<ticker>`](#the-news-ticker) | News of the mod's own, and which of the game's lines the news ticker leaves out |

Any of the first seven can also say what [the Query window](#what-the-query-window-says) tells of it.

The file lists only what it changes. A value you leave out keeps the base game's, which are Micropolis' unless said otherwise. The game reads the files in the order of their paths, letter by letter, so when two files in a mod change the same value, the later path wins.

`version="1"` is the version of the file format, and is required. The [first mod](./README.md#writing-your-first-mod) shows the two optional lines that name the schema, [`definitions.v1.xsd`](../schemas/definitions.v1.xsd), so an editor such as VS Code can check the file and suggest names as you type; the examples below leave them out. A file may also say `requires`, followed by extensions to the format it can't do without. There are none yet, so a file that names one is refused.

The base game is kept in the same format, a folder for each part of it, in the `common` folder beside the settings. There you can read every value the game plays with, or copy a folder to start from. See [Modding CityLimits](./README.md#the-base-games-files).

## Words in tables

Words can go in the XML, beside the numbers, or in tables of their own, as [the game's own text](../text.md#editing-a-table) does. A table is a file in the mod's `english.dir` folder, with exactly one of these names, in UTF-8:

| Table | Whose words | What it can say |
|---|---|---|
| `_1_ordinances.cst` | An ordinance's | `name`, `description`, `petition` |
| `_2_zones.cst` | A zone's, or a zone type's | `name`, `description` |
| `_3_places.cst` | A power plant's, service's, facility's, or building's | `name`, `description`, and for a building with [a deal](#deals), `petition` |
| | Infrastructure's | `description` |
| `_4_advisors.cst` | An advisor's | `name`, `role`, `introduction`, `opinion` for any ordinance, and `opinion.` with an id for one, such as `opinion.bikeLanes`, and `aside.` with an id, such as `aside.gazebo` |
| `_5_topics.cst` | A topic's | `headline`, `advice` |
| `_6_petitioners.cst` | A petitioner's | `name`, `group`, `plea`, `thanks`, `grumble` |
| `_7_services.cst` | A [public service's](#public-services) | `name` |
| `_8_neighbours.cst` | A [neighbour's](#neighbours) | `name`, `mayor`, `greeting`, `grudge` |

```text
// Bike lanes
1.bikeLanes.name ^Bike lanes^
2.bikeLanes.description ^A lane of their own on every road^
3.bikeLanes.petition ^Cyclists Ask {mayor} For A Lane; Pedestrians Ask For It Back^
```

- Each line has a number of its own, then the id, then what it says. The limits are the same as in the XML.
- The table's words win over the XML's, and what it leaves out stays as the XML has it.
- A table only words what's there. A new ordinance, advisor, or anything else still needs its `name` in the XML, and a new topic its headline and advice. That way the mod also works in a version that doesn't know the table.
- It can word the game's own, such as `finance` or `coal`, and another mod's, if that mod's id comes first. A topic of the game's needs both its headline and its advice.
- The tax cut's headline is `taxCut.petition`, in `_1_ordinances.cst`. A headline for something nobody asks for is ignored.
- [Readings](#what-the-query-window-says) stay in the XML.
- A percent sign is written `%%`, and a text can't hold a caret.

A mistake in a table, such as an id nothing has, skips the mod, as one in its XML does. In a region, players get the words with the rules.

## Zones

```xml
<definitions version="1">
  <zone id="commercial" name="Market" price="40"/>
  <zone id="residential" houses="4" populations="20 30 40 50"/>
</definitions>
```

Each `<zone>` names a zone by its id, `residential`, `commercial`, or `industrial`. Lists, such as `populations` and `trips`, are separated by spaces.

| Attribute | What it changes | Limits |
|---|---|---|
| `id` | Which zone to change | `residential`, `commercial`, or `industrial` |
| `name` | The zone's name, as the tile readout shows it | 1 to 80 characters |
| `price` | What it costs to lay one 3 by 3 zone. The base game's is $100 | 0 to 1 000 000 |
| `populations` | How many people the zone's building holds at each level, from level 1 up | Each 0 to 100 000, and one for every level the zone has: 4 for residential, 5 for commercial, 4 for industrial |
| `houses` | How many single houses a residential zone grows before it builds its first building; each house holds one person. The base game's is 8 | 0 to 8, and only for `residential` |
| `trips` | The kinds of zone people from this zone travel to. A commercial zone whose trips find nowhere to go doesn't grow | Any of `residential`, `commercial`, and `industrial`, each once. The base game sends residents to commerce and industry, commerce to all three, and industry to residents |

A mod can't change how many building levels a zone has, or how many styles its buildings come in (`valueClasses`), because each needs its own drawings in the tile sheet.

## Zone types

```xml
<definitions version="1">
  <zoneType id="hotel" on="commercial" name="Hotels" price="150" populations="2 4 6 8 10">
    <art drawings="art/hotel.png" icon="art/hotel-icon.png" selectedIcon="art/hotel-icon-selected.png"/>
  </zoneType>
</definitions>
```

The [tourism example](./examples/tourism/README.md) is a whole mod that adds one, to copy and change.

A zone type is a zone of your own, based on residential, commercial, or industrial, its core zone. It gets a button among the zones, in a row below them. It grows, trades, and shares demand as its core zone does, with its own name and numbers.

| Attribute | Required | Meaning |
|---|---|---|
| `id` | yes | The zone type's id: lowercase letters, digits, and single hyphens. Saved cities keep it, so changing it later turns the zones in them back into their core zone |
| `on` | yes | Its core zone: `residential`, `commercial`, or `industrial` |
| `name` | yes | What the game calls it, 1 to 80 characters. Until it has an icon, its button shows the name's first letter |
| `price`, `populations`, `houses`, `trips` | no | As for a [zone](#zones), with the same limits. One left out is its core zone's, as the mods and files before have left it |

`<art>` is optional, and so is each image in it. Paths start from the mod's folder, and can't leave it.

| Attribute | What it draws |
|---|---|
| `drawings` | Its buildings, as one PNG in the grid the [templates](./templates/zone-types/README.md) show. Without it, the type looks like its core zone |
| `icon` | Its button among the zones |
| `selectedIcon` | The button while the tool is held. It needs an `icon` to go with it |

An image that is missing or the wrong size doesn't skip the mod: the news ticker names it, and the game draws the core zone's art in its place. Art in a region played with friends [has limits](./README.md#playing-with-friends).

A zone type keeps the number of levels and land-value classes its core zone has. A city can use up to 255 zone types, [buildings](#buildings) among them.

## Power plants

```xml
<definitions version="1">
  <plant id="coal" name="Coal works" price="2000" upkeep="40" capacity="900"/>
</definitions>
```

Each `<plant>` names a plant by its id, `coal` or `nuclear`.

| Attribute | What it changes | Limits |
|---|---|---|
| `id` | Which plant to change | `coal` or `nuclear` |
| `name` | The plant's name, as the tile readout shows it | 1 to 80 characters |
| `price` | What one plant costs to build. The base game's are $3,000 for coal and $5,000 for nuclear | 0 to 1 000 000 |
| `upkeep` | What one plant costs the city each year, used or not. The base game's are $60 for coal and $100 for nuclear. There's no setting to pay less, and a plant the city can't pay for runs on | 0 to 1 000 000 |
| `capacity` | How many tiles of the map one plant can power: lines, zones, and other buildings each count a tile at a time, and roads none. The base game's are 700 for coal and 2 000 for nuclear. As in Micropolis, every plant on the map adds its capacity, whether it is connected or not | 1 to 1 000 000 |

## Services

```xml
<definitions version="1">
  <service id="police" name="Sheriff" price="300" upkeep="40"/>
  <service id="fire" strength="150" reach="2"/>
</definitions>
```

Each `<service>` names a station by its id, `fire` or `police`.

| Attribute | What it changes | Limits |
|---|---|---|
| `id` | Which station to change | `fire` or `police` |
| `name` | The station's name, as the tile readout shows it | 1 to 80 characters |
| `price` | What one station costs to build. The base game's is $500 | 0 to 1 000 000 |
| `upkeep` | What one station costs the city each year at full funding, paid from taxes. The base game's is $100 | 0 to 1 000 000 |
| `strength` | How strongly one station covers the land around it, as a percentage of the base game's: 200 covers twice as well, and 0 not at all. The base game's is 100 | 0 to 1 000 |
| `reach` | How far a station's cover spreads. Each step spreads it a little further over the 8 by 8 tile blocks around the station, and thinner. The base game's is 3, as in Micropolis; at 0 a station covers only its own block | 0 to 8 |

## Facilities

```xml
<definitions version="1">
  <facility id="stadium" name="Arena" demandCap="800"/>
  <facility id="airport" pollution="40">
    <influences>
      <influence effect="landValue" strength="-40" reach="3"/>
      <influence effect="crime" strength="10" reach="1"/>
    </influences>
  </facility>
</definitions>
```

A big city wants a stadium, a seaport, and an airport. Until it has one, the demand it serves stops rising: residents want a stadium, industry a seaport, and commerce an airport. Each unlocks [as the city grows](#unlocks), before that. Each `<facility>` names one by its id, `stadium`, `seaport`, or `airport`.

| Attribute | What it changes | Limits |
|---|---|---|
| `id` | Which to change | `stadium`, `seaport`, or `airport` |
| `name` | Its name, as the tile readout shows it | 1 to 80 characters |
| `price` | What one costs to build. The base game's are $5,000 for a stadium, $3,000 for a seaport, and $10,000 for an airport | 0 to 1 000 000 |
| `upkeep` | What one costs the city each year, powered or not. The base game's are $50 for a stadium, $50 for a seaport, and $150 for an airport | 0 to 1 000 000 |
| `demandCap` | How big the city grows before it wants one, counted as the city's zones are, in the same units the census uses. The base game's, Micropolis', are 500 residential for a stadium, 70 industrial for a seaport, and 100 commercial for an airport | 0 to 100 000 |
| `pollution` | How much one pollutes the land around it. The base game's are 0 for a stadium and 100, a coal plant's, for a seaport and an airport | 0 to 255 |
| `<influences>` | What a powered one does to the land around it, an `<influence>` each; see below. The list replaces the base game's whole, and an empty `<influences/>` takes them all away | Each effect at most once |

An influence works as a fire or police station's cover does: its strength goes to the 8 by 8 tile block the building stands in, then spreads to the blocks around, thinner each step. One without power has none. While the building is held, the map shows where it would count.

| Attribute | What it changes | Limits |
|---|---|---|
| `effect` | Which of the city's maps it changes: `landValue`, `crime`, or `pollution` | One of those three |
| `strength` | How much it raises the map at the building's block, or lowers it when negative, in the map's own units: land value runs from 1 to 250, crime from 0 to 250, and pollution from 0 to 255 | -255 to 255 |
| `reach` | How many times it spreads to the blocks around | 0 to 8 |

The base game's are CityLimits' own, not Micropolis': a stadium raises land value by 20, with reach 2; a seaport's noise lowers it by 20, with reach 2; and an airport's, by 30, with reach 3. None changes crime or pollution this way.

## Buildings

```xml
<definitions version="1">
  <building id="seed-vault" on="hospital" name="Seed vault" price="1500" money="-60">
    <influences>
      <influence effect="landValue" strength="15" reach="2"/>
      <influence effect="pollution" strength="-20" reach="1"/>
    </influences>
    <description>One of every seed. Two of the sunflowers</description>
  </building>
</definitions>
```

A `<building>` is one the engine doesn't have. Give an `id` of your own to add one, or one that's there to change what you list. One with a `price` is for sale, on the building shelf the **Buildings** button opens: under its public service when it provides one, under **Power** when it makes power, or else under **Other**. A [reward](#unlocks) of no service is under **Landmarks**. One without can come by [a deal](#deals), a [scenario](../scenarios.md#actions), or [a command](../server.md). Before 1.0.401 none was among the tools, and every building looked like a hospital.

| Attribute | What it changes | Limits |
|---|---|---|
| `id` | The building's id. Saved cities keep it | Lowercase letters, digits, and single hyphens, up to 64 characters |
| `on` | What it stands on, which gives it its size: `hospital`, 3 by 3, or, since 1.0.506, `smallBuilding`, 2 by 2, which is placed as many at a time as the player drags over. It can't change once the building has it, and an older CityLimits refuses a mod with a `smallBuilding` | `hospital` or `smallBuilding`, and required each time |
| `name` | Its name, as the tile readout shows it. A new one needs one | 1 to 80 characters |
| `price` | What one costs to build. One without a price isn't for sale | 0 to 1 000 000 |
| `money` | What one earns each year, or below zero what it costs. One without power earns nothing, but costs as much. It's with the deals in the budget, or for one that provides [a public service](#public-services), what it costs is that service's. What one that makes power costs is with the power plants. 0 when left out | -100 000 to 100 000 |
| `power` | How many tiles one can power. It always has power itself, and counts as a power plant wherever the game asks for one. It's under **Power** on the building shelf, unless it provides a public service. An older CityLimits leaves this out, so its building makes none. 0 when left out. Added in 1.0.506 | 0 to 100 000 |
| `<influences>` | What a powered one does to the land around it, as [a facility's](#facilities) do. The list replaces the one there | Each effect at most once |
| `<provides>` | What it does for [a public service](#public-services) | At most one |
| `<art>` | How it looks on the map, on its button, and in the Query window: `drawings` names a PNG in the mod's folder, 48 by 48 pixels, or 32 by 32 for a `smallBuilding`, and the [templates](./templates/buildings/README.md) show how to draw one. Without one it looks like a hospital, or a small one like a solar panel, with its first letter on the button. An empty `<art/>` takes it away | At most one |
| `<deal>` | Someone's offer to put one in the city for free; see [below](#deals) | At most one |
| `<unlock>` | What a city has to be before it can build one; see [Unlocks](#unlocks) | At most one |

It isn't one of the city's hospitals, though it burns, is bulldozed, and is repaired like one. A city can use up to 255 zone types and buildings together, and the definitions hold up to 64 buildings. Without the mod, a city's buildings stand there doing nothing, and are back once it is.

The base game has two:

| `id` | Name | Price | Money a year | Power | Influences |
|---|---|---|---|---|---|
| `tpaw-warehouse` | TPaw warehouse | Not for sale, but there's a deal | +$250 | None | Crime +40 and pollution +40, both with reach 2 |
| `solar-panel` | Solar panel, a `smallBuilding` | $200 | -$4 | 50 tiles | None |

### Deals

```xml
<building id="seed-vault" on="hospital" name="Seed vault" money="120">
  <influences>
    <influence effect="landValue" strength="-15" reach="2"/>
  </influences>
  <deal petitioner="fern" fee="300" rating="-3">
    <petition when="budgetTrouble" priority="40">Hedgehog Offers {city} A Vault, Won't Say Why</petition>
  </deal>
</building>
```

A `<deal>` is somebody's offer to put a building in the city at no cost. It comes as any petition does, and the mayor takes it by placing the building, with the ground cleared for free. The deal is in force for as long as the building stands. Bulldozing it is backing out, which costs the `fee` and keeps the offer away as long as a refusal does. The game asks first, and the city has to have the money. A disaster that destroys the building ends the deal at no cost.

| In `<deal>` | What it says | Limits |
|---|---|---|
| `petitioner` | The id of the [petitioner](#petitioners) who offers it. Without one, or when nobody has the id, it's whoever has the petition's issue | 1 to 64 letters and digits, starting with a letter |
| `fee` | What backing out costs, and required | 0 to 1 000 000 |
| `rating` | What it takes off the mayor's rating for as long as the building stands, as residents mind some. Once it's gone, they forgive it over a year or two. 0 without one. Turning a deal down and backing out do nothing to it. Added in 0.9.929; before 1.1 they forgave it while the building stood | -40 to 0 |
| `<petition>` | When it's offered and its headline, as [an ordinance's](#when-residents-ask-for-one), and required. `never` takes the deal away | One |

An offer comes beside what residents ask for, so one nobody answers keeps no petition waiting. When two deals could be offered at once, the one with the higher `priority` is. A city is offered a building only while it has none of that kind, and needs 2,000 people, as for any petition. One with a `price` besides can be bought as well, and bulldozing it costs the fee either way. A `<deal>` replaces the whole of the one there.

The base game's one is Draxon Tigerpaw's, for the `tpaw-warehouse`: `budgetTrouble`, with a `priority` of 51, a fee of $500, and a `rating` of -10.

## Unlocks

```xml
<building id="clock-tower" on="hospital" name="Clock tower" price="400">
  <unlock when="population" above="4999" months="12" plate="A Year Of Very Little Crime">
    <and when="crime" below="40"/>
  </unlock>
</building>
```

An `<unlock>` keeps a building locked until the city has earned it: here, with a year of 5,000 people or more and little crime. It goes in a `<building>`, a `<plant>`, a `<service>`, or a `<facility>`. The base game locks [the stadium, the seaport, and the airport](#facilities) until the city has 8,000, 9,000, and 12,000 people. Added in 1.0.700; an older CityLimits leaves it out, so its buildings are open from the start.

| In `<unlock>` | What it says | Limits |
|---|---|---|
| `when`, `above`, `below`, `is` | What has to be so of the city | As [a petition's](#when-residents-ask-for-one), without `never`. `always` takes away a lock that's there |
| `months` | For how many months in a row | 1 to 120; 1 when left out |
| `<and>` | Something else that has to be so at the same time, with a `when` of its own | 8 conditions in all |
| `plate` | What the plate on the town's sign says once it's earned, in title case. `Clock Tower Approved` when left out. Added in 1.0.701 | 1 to 40 characters |
| `reward` | `true` for a gift: once it's earned, it's free to place, and there's one to a city. Added in 1.0.702 | `true` or `false`, which it is when left out |

The city looks once a month, and a month that falls short starts the count over. What's unlocked stays so, whatever becomes of the city. An `<unlock>` replaces the whole of the one there, and an entry without one leaves it alone.

Until then, the building's tool is grey with a padlock, and says what it needs and how the city is doing when the pointer is over it. Milestones, opened from its button beside Neighbours' or by clicking the population, has a plate for every one. When it's earned:

- One that waits only for `population` to be `above` a number, with no `months`, is a milestone of growth. The town's sign slides in by itself, once the mayor is done drawing, and there's a headline.
- Any other is only a headline. Clicking either headline opens the sign.
- It's the same in a region. Before 1.0.706, both were only a headline there.
- [A script](./scripts.md#what-it-hears) hears of either, in `on_unlocked`.

To see it without waiting, open the [console](../console.md), type `testingcheats true`, then `unlock` and the building's id, such as `unlock clock-tower`. It comes as a headline when the city hasn't the people a milestone takes.

- An empty town has no crime, pollution, or traffic, so give those an `<and when="population" above="4999"/>` too.
- A reward that's bulldozed or lost can be placed again, for nothing. What it costs a year is paid as any building's is, so give one a `money` if it should have a cost. It needs no `price`.
- A CityLimits before 1.0.702 doesn't know a `reward`. There, it's a building with a price like any other, or not for sale when it has none.
- A city that has the building when it's opened has unlocked it, so your mod doesn't lock what someone has built.
- A [deal](#deals) for a locked building waits until it's unlocked.
- The scenario editor isn't held to any of it. A challenge has none of the base game's locks, only [its own](../scenarios.md#its-own-definitions).
- Don't lock the only way to get by. A city with both power plants locked can't begin.

### Making one to earn

1. **Begin with it for sale.** Give the building a `price` and no `<unlock>`, and play with it until its numbers are right.
2. **Ask for what it's about.** A college asks for schools, and a clock tower for a quiet town. Any [condition](#when-residents-ask-for-one) will do, and `<and>` adds another.
3. **Say how big a city it's for**, with `population`, and how long it has to keep it up, with `months`. Twelve is a year. The more it asks for at once, the more often a month falls short and starts the count over.
4. **Decide whether it's a gift.** With `reward="true"` it's free, and there's one to a city. Without, the city has earned the right to buy as many as it likes.
5. **Write its `plate`** as the town would boast of it.
6. **Earn it.** Click the population for how a city stands on each thing you ask for. In the [console](../console.md), after `testingcheats true`, `run 12` goes a year ahead. If a city that's doing well never gets there, ask for less. `unlock` skips the wait, for a look at the rest.

The [education example](./examples/education/README.md) has a college made this way, with [a script](./examples/education/script.lua) that puts it in the news.

### In a region

Each city earns its own. A college earned in one is still locked next door, and a reward is one to a city, not one to a region. The host's rules say what it takes, so nobody who joins needs the mod. A region keeps [the rules it has](../server.md#the-regions-rules), so what you change waits until its host presses Use My Mods. What a city has earned by then stays earned.

## Public services

```xml
<definitions version="1">
  <publicService id="education" name="Education" expectedFrom="5000"/>
  <building id="school" on="hospital" name="School" price="500" money="-100">
    <provides service="education" strength="100" reach="3"/>
    <art drawings="art/school.png"/>
  </building>
</definitions>
```

A `<publicService>` is one the engine doesn't have, such as education or health, which [buildings](#buildings) provide. Its buildings share one funding, which the mayor sets in the budget, from 0% to 100%. The base game has none. Added in 1.0.400; older versions leave it out, and its buildings only cost money.

| In `<publicService>` | What it changes | Limits |
|---|---|---|
| `id` | The service's id. Saved cities keep its funding by it | Lowercase letters, digits, and single hyphens, with a letter in it, and not `fire` or `police` |
| `name` | Its name, in the budget, the data views, and its tab of the building shelf. A new one needs one | 1 to 80 characters, though a button has room for about 12 |
| `expectedFrom` | How many people a city has before its residents mind being without the service. Below 60% of them reached, it starts to cost the mayor's rating, up to 15 points for none. Without it, nobody minds | 0 to 10 000 000 |

| In a building's `<provides>` | What it changes | Limits |
|---|---|---|
| `service` | The id of the service it's part of, from this mod or one before it. An empty `<provides/>` takes it out of the one it was in | Required |
| `strength` | How strongly one covers the land around it, as [a station's](#services) does. 100 when left out, which is a fire station's | 0 to 1 000 |
| `reach` | How far that spreads. 3 when left out, a fire station's | 0 to 8 |

The definitions hold up to 8 public services.

A service reaches the residents who live where its cover is strong enough, which for one station's worth is about 16 tiles from the building. A building with no power covers half as strongly, and so does one with no road or rail beside it. Funding doesn't change how far a service reaches but how many it serves there: at 40%, two in five. It counts the same way for what the buildings do to the land around them.

How many residents it reaches, in percent, is `cover:` and its id, such as `cover:education`, wherever a `when` goes: [a petition](#when-residents-ask-for-one), an advisor's topic, or a headline, and for the `of` of [a reading](#what-the-query-window-says).

```xml
<ordinance id="nightClasses" name="Night classes" category="other" money="-1">
  <petition when="cover:education" below="40"/>
</ordinance>
```

The [education example](./examples/education/README.md) has a school, a library, and a college, which is [a reward](#unlocks).

## Infrastructure

```xml
<definitions version="1">
  <infrastructure id="road" price="15"/>
  <infrastructure id="rail" price="15" carriesPower="true"/>
</definitions>
```

What each tile of the city's networks costs to build, and what carries power. Each `<infrastructure>` names one by its id, and gives its `price`, from 0 to 1 000 000, its `carriesPower`, a park's `upkeep`, [what the Query window says of it](#what-the-query-window-says), or any of them together.

| `id` | What it prices | The base game's |
|---|---|---|
| `road` | A tile of road | $10 |
| `bridge` | A tile of road over water | $50 |
| `rail` | A tile of rail | $20 |
| `tunnel` | A tile of rail under water | $100 |
| `powerLine` | A tile of power line | $5 |
| `underwaterPowerLine` | A tile of power line under water | $25 |
| `park` | A tile of park. Its `upkeep`, from 0 to 1 000 000, is what every ten tiles of park cost the city each year, $5 in the base game | $10 |
| `bulldozer` | Clearing a tile, or knocking down a zone or a building, with the bulldozer, for each tile | $1 |
| `clearing` | Clearing trees or rubble from a tile a tool builds on | $1 |

Power reaches more than lines in CityLimits. `carriesPower` says how, for `road` and `rail` only:

| `id` | With `carriesPower` on | The base game's |
|---|---|---|
| `road` | A road joins every zone and building along it: once one of them has power, the rest do too, so a street needs no power line beside it. The road isn't powered itself and uses none of the plants' capacity. When the capacity runs short, the buildings nearest the plant along the road keep their power, each whole | on |
| `rail` | Rail joins the zones and buildings along it, as a road does | off |

Turn both off for Micropolis' rule, where only lines, zones, and buildings carry power. Parks never carry power.

## Ordinances

```xml
<definitions version="1">
  <ordinance id="neighbourhoodWatch" name="Night patrols" money="-3"/>
  <ordinance id="bikeLanes" name="Bike lanes" category="environment" money="-2">
    <effects>
      <effect on="traffic" amount="-5"/>
    </effects>
  </ordinance>
  <ordinance id="salesTax">
    <effects>
      <effect on="commercialDemand" amount="-20"/>
    </effects>
  </ordinance>
</definitions>
```

Ordinances are city-wide rules the player turns on and off at any time, after SimCity 3000's. While one is on, it earns the city money or costs it, by its population, and changes how the city behaves. An `<ordinance>` with the id of one the game or an earlier mod has changes what it gives; one with a new id adds an ordinance, and needs a `name` and a `category`. There can be 64 in all. The [bylaws example](./examples/bylaws/README.md) is a whole mod that does both, to copy and change.

A city with an ordinance from a mod that isn't installed keeps it, switched off, and has it again when the mod is back.

| Attribute | What it changes | Limits |
|---|---|---|
| `id` | Which ordinance to change, from the table below, or a new one's | 1 to 64 letters and digits, starting with a letter |
| `name` | Its name, as the player sees it | 1 to 80 characters |
| `category` | Where it belongs: `money`, `safety`, `environment`, `business`, or `other` | One of those |
| `money` | What it earns each year for every 1,000 people, or costs, below zero. A city of 10,000 collects about $500 a year in taxes at 7% | -1 000 to 1 000 |
| `<effects>` | What it does while it is on: an `<effect>` each, with what it's `on` and its `amount`. The list replaces the game's whole, and an empty `<effects/>` takes them all away | Each effect at most once |
| `<levels>` | The levels the mayor can take it at; see [below](#levels) | Up to four, besides its own |
| `<petition>` | When residents ask for it; see [below](#when-residents-ask-for-one) | At most one |
| `<description>` | What it does, in your words. The city panel shows it under the effects | 1 to 120 characters |

| `on` | What its `amount` changes | Limits |
|---|---|---|
| `residentialDemand`, `commercialDemand`, `industrialDemand` | That demand, added each time demand moves, as the tax rate pushes it; a percent of tax is about 20 to 30 | -2 000 to 2 000 |
| `crime` | Crime everywhere, as police take it away | -250 to 250 |
| `industrialPollution` | The pollution industry gives off, in percent: -30 leaves 70% | -100 to 900 |
| `fires` | The chance of a fire breaking out by itself, in percent: -50 halves it | -100 to 0 |
| `powerCapacity` | What the power plants can power, in percent: 15 makes it 115% | -100 to 900 |
| `traffic` | The traffic each trip leaves on the roads, in percent: -10 leaves 90% | -100 to 900 |

The game's ordinances, CityLimits' own:

| `id` | Name | Category | Money a year per 1,000 people | Effects |
|---|---|---|---|---|
| `salesTax` | Sales tax | `money` | +$6 | Commercial demand -40 |
| `incomeTax` | Income tax | `money` | +$8 | Residential demand -60 |
| `legalizedGambling` | Legalized gambling | `money` | +$10 | Crime +15 |
| `parkingFines` | Parking fines | `money` | +$2 | Traffic -10% |
| `neighbourhoodWatch` | Neighbourhood watch | `safety` | -$5 | Crime -15 |
| `smokeDetectors` | Smoke detectors | `safety` | -$3 | Fires -50% |
| `pollutionControls` | Pollution controls | `environment` | -$6 | Industrial pollution -30%, industrial demand -40 |
| `energyConservation` | Energy conservation | `environment` | -$4 | Power capacity +15% |
| `tourismPromotion` | Tourism promotion | `business` | -$5 | Commercial demand +50 |
| `industrialPromotion` | Industrial promotion | `business` | -$5 | Industrial demand +50 |

Two of them have levels the mayor can pick from. The first is the ordinance's own numbers, above:

| `id` | Level | Money a year per 1,000 people | Effects |
|---|---|---|---|
| `neighbourhoodWatch` | Volunteers | -$5 | Crime -15 |
| | Night patrols | -$9 | Crime -25 |
| | Round the clock | -$14 | Crime -35 |
| `pollutionControls` | Filters | -$6 | Industrial pollution -30%, industrial demand -40 |
| | Inspections | -$10 | Industrial pollution -45%, industrial demand -80 |
| | Strict limits | -$15 | Industrial pollution -60%, industrial demand -140 |

### Levels

An ordinance can go further than on or off. Give it `<levels>`, and the mayor picks one in the Ordinances tab:

```xml
<ordinance id="bikeLanes" name="Bike lanes" category="environment" money="-2">
  <effects>
    <effect on="traffic" amount="-10"/>
  </effects>
  <levels base="Painted">
    <level id="kerbs" name="Behind a kerb" money="-5">
      <effects>
        <effect on="traffic" amount="-20"/>
      </effects>
    </level>
    <level id="wholeStreets" name="Whole streets" money="-8">
      <effects>
        <effect on="traffic" amount="-30"/>
        <effect on="commercialDemand" amount="-20"/>
      </effects>
    </level>
  </levels>
</ordinance>
```

The ordinance's own money and effects are its first level, and `base` names it. The others follow in the order you list them, up to five in all.

| Attribute | What it is | Limits |
|---|---|---|
| `base`, on `<levels>` | The first level's name | 1 to 80 characters |
| `id`, on `<level>` | What saved cities know the level by, so keep it once people play with your mod | 1 to 64 letters and digits, starting with a letter; not `base` |
| `name` | Its name, as the player sees it. A short one fits on the button | 1 to 80 characters |
| `money` | As for an ordinance. Left out, it's the ordinance's | -1 000 to 1 000 |
| `<effects>` | As for an ordinance, in place of its effects, not on top of them. Left out, they're the ordinance's, and an empty `<effects/>` has none | Each effect at most once |

- A level can be picked with the ordinance off, for when it's enacted. When residents ask for the ordinance, it's at the level picked.
- A level's name goes in the XML, not in [a table of words](#its-words).
- A mod that changes an ordinance keeps its levels if it only changes its name, its petition, or its words. New `money` or `<effects>` take the levels away, since they were made for the old numbers, so give `<levels>` too if you want some. An empty `<levels/>` takes them away and changes nothing else.
- A city at a level your mod no longer has plays at the first one, and says so when it's opened.
- Versions before 1.0.200 don't know levels, and play the ordinance at its own numbers.

### When residents ask for one

```xml
<ordinance id="bikeLanes" name="Bike lanes" category="environment" money="-2">
  <effects>
    <effect on="traffic" amount="-5"/>
  </effects>
  <petition when="pollution" above="40" priority="65"/>
</ordinance>
```

Once a quarter, residents of a city of 2,000 people or more ask for an ordinance on the news ticker: of those that aren't on and whose `<petition>` is met, the one with the highest `priority`. The petition is in the Meet window too, where its [petitioner](#petitioners) asks, and the mayor enacts it or turns it down. One that's turned down isn't asked for again for 192 seconds of play, a year at normal speed, and the next in line is heard meanwhile. An ordinance can have one `<petition>`. A new ordinance without one is never asked for, and one that's changed without one keeps what it had.

| Attribute | What it changes | Limits |
|---|---|---|
| `when` | What has residents ask; see the table below | One of those, or `never`, so nobody asks |
| `above`, `below`, `is` | How far it has to go: past this number, up or down, or exactly one of up to 12 numbers, as in `when="month" is="12 1 2"` | One of the three, for a `when` that takes a number |
| `priority` | Which ordinance goes first. Between equals, it's the one listed first | 1 to 100; 50 when left out |

| `when` | What it looks at | Limits |
|---|---|---|
| `brownout` | The power plants can't power everything | No number |
| `budgetTrouble` | Last year the city spent more than it made, or had to cut its services | No number |
| `loanTrouble` | This year looks too short for the payments on the city's [loans](#lenders) | No number |
| `needsStadium`, `needsAirport`, `needsSeaport` | The city has grown past the `demandCap` of [one of these](#facilities) and has none, so no more homes, shops, or factories come until it does. Added in 1.0.702 | No number |
| `crime`, `pollution` | The city's average | 0 to 250 for crime, 0 to 255 for pollution |
| `fires` | Tiles on fire | 0 to 1 000 |
| `residentialDemand`, `commercialDemand`, `industrialDemand` | That demand, in the units the effects use | -2 000 to 2 000 |
| `taxRate` | The tax rate, in percent | 0 to 20 |
| `population` | The city's people | 0 to 10 000 000 |
| `traffic` | The city's average, which jams from about 60 | 0 to 1 000 |
| `roadFunding`, `fireFunding`, `policeFunding` | The share of its upkeep that service was last paid, in percent | 0 to 100 |
| `funds` | The city's money, below 0 when it owes some | -1 000 000 000 to 1 000 000 000 |
| `month` | The month, January being 1 | 1 to 12 |
| `powerPlants`, `nuclearPlants` | How many power plants the city has, and how many of them are nuclear | 0 to 10 000 |
| `fireStations`, `policeStations` | How many of them the city has | 0 to 10 000 |
| `unpowered` | Buildings with no power | 0 to 10 000 |
| `cover:` and an id, such as `cover:education` | The share of residents [a public service](#public-services) reaches, in percent. Added in 1.0.400; older versions refuse a file that has it | 0 to 100 |
| `mayorRating` | What residents think of the mayor, 0 in a new city. Added in 0.9.930; older versions refuse a file that has it | -100 to 100 |

The game's own, the most pressing first:

| Ordinance | `when` | `priority` |
|---|---|---|
| `energyConservation` | `brownout` | 90 |
| `neighbourhoodWatch` | `crime` above 100 | 80 |
| `pollutionControls` | `pollution` above 60 | 70 |
| `smokeDetectors` | `fires` above 0 | 60 |
| [`tpaw-warehouse`'s deal](#deals) | `budgetTrouble` | 51 |
| `salesTax`, `incomeTax`, `parkingFines`, `legalizedGambling` | `budgetTrouble` | 50, 49, 48, 47 |
| `tourismPromotion` | `commercialDemand` below -500 | 40 |
| `industrialPromotion` | `industrialDemand` below -500 | 30 |

A petition that's always met, with a high priority, keeps the others from being heard until its ordinance is on or it's turned down.

### Its words

An ordinance's words can go in its XML:

```xml
<ordinance id="bikeLanes" name="Bike lanes" category="environment" money="-2">
  <description>A lane of their own on every road</description>
  <petition when="pollution" above="40">Cyclists Ask {mayor} For A Lane; Pedestrians Ask For It Back</petition>
</ordinance>
```

The text inside `<petition>` is the headline on the ticker, 1 to 120 characters, with `{city}` for the city's name and `{mayor}` for its mayor, such as `Mayor Ann`, or `Mayor` for one who hasn't given a name. Without one, the game writes its own: `Residents Of Joffburg Petition Mayor Ann: Bike Lanes`. Changing a petition replaces its headline too.

Or they can go in [a table](#words-in-tables), as anything else's can.

## What the Query window says

```xml
<definitions version="1">
  <zoneType id="hotel" on="commercial" name="Hotels" price="150">
    <description>Clean sheets, and a view of the parking lot.</description>
    <readings>
      <reading label="Rooms" levels="12 24 48 72 96"/>
      <reading label="Breakfast" value="Until ten"/>
      <reading label="Shop demand" of="commercialDemand"/>
    </readings>
  </zoneType>
  <infrastructure id="road">
    <description>Resurfaced whenever the money's there.</description>
  </infrastructure>
</definitions>
```

Clicking something in the city with the Query tool opens a window about it. A mod can say more there, inside the element of what it's about: `<zone>`, `<zoneType>`, `<plant>`, `<service>`, `<facility>`, `<building>`, or `<infrastructure>`, but for `bulldozer` and `clearing`, which aren't places. They're only told, and change nothing in the city.

`<description>` is a line about it, 1 to 120 characters, at the bottom of the window.

`<readings>` adds up to four rows under what the building is and does, and over what's around it. Each `<reading>` has a `label` and one of the rest:

| Attribute | What it shows | Limits |
|---|---|---|
| `label` | What the reading is called | 1 to 20 characters, and each label once |
| `value` | Your own words | 1 to 20 characters |
| `levels` | A number for the level its building has grown to, from level 1 up. A zone with no building yet leaves the row out | `<zone>` and `<zoneType>` only. One for every level the zone has, each 0 to 1 000 000 |
| `of` | One of the city's own numbers as it stands, which helps when you're tuning a mod | Any `when` that [a petition](#when-residents-ask-for-one) can wait for, but `never` |

The window shortens words too wide for it. A later file's description or readings take the place of an earlier one's, and an empty `<readings/>` takes them away. A zone type has none until it's given some, whatever its core zone's say.

A crossing says what its rail does, or its road when there's no rail.

## Economy

```xml
<definitions version="1">
  <economy startingFunds="50000" taxRate="6">
    <taxCut when="taxRate" above="10" priority="60"/>
    <lender id="acorn" name="Honest Weasel" amount="1500" interest="35" years="5"/>
  </economy>
</definitions>
```

What a new city starts with, when residents want lower taxes, and who lends the city money. A city that already exists keeps its money and its tax rate.

| Attribute | What it changes | Limits |
|---|---|---|
| `startingFunds` | The money a new city starts with on Easy. Medium starts with half of it, and Hard with a quarter. A region's cities start with all of it. The base game's is $25,000 | 0 to 1 000 000 |
| `taxRate` | The tax rate a new city starts at, in percent. The base game's is 7 | 0 to 20 |
| `<taxCut>` | When residents ask for a tax cut, as [an ordinance's `<petition>`](#when-residents-ask-for-one) says it, `never` and a headline of its own included. The base game's is a `taxRate` above 8, with a `priority` of 45, behind the petitions of a city short of money | As a petition's |

They ask for two points less, but never at 7% or below, whatever a mod says, as a tax that low holds nothing back. Whoever has the petition's `when` for an [issue](#petitioners) asks, so it's Doris Goose's. A cut they get keeps them quiet as long as a refusal does.

### Cash for growing

```xml
<economy>
  <growthCash people="5000" money="750"/>
  <growthCash people="2000" money="0"/>
</economy>
```

What the city is paid, once, at the end of the month it first has so many people. The base game pays $500 at 2,000 people, $1,000 at 10,000, and $2,500 at 50,000. A `<growthCash>` adds one or changes the one with the same `people`, and no `money` takes it away. Added in 1.0.702.

| Attribute | What it changes | Limits |
|---|---|---|
| `people` | How many people it takes | 1 to 10 000 000 |
| `money` | What the city is paid | 0 to 1 000 000 |

There can be 16 between the game and every mod. A city that shrinks and grows back isn't paid again, and one that had already grown when it was first opened in 1.0.702 is paid only for what it grows to after that.

### A grant for the rating

```xml
<economy>
  <grant rating="50" money="20"/>
</economy>
```

What the city is paid as the year turns, when the mayor's rating was never below `rating` from one new year to the next. The base game pays $10 for every 1,000 people, for a rating of 35. It has a line of its own in the budget. There's one grant, so the last mod to change it wins, and no `money` takes it away. Added in 1.1.

| Attribute | What it changes | Limits |
|---|---|---|
| `rating` | The lowest the rating can be all year. Left out, it's what it was | -100 to 100 |
| `money` | What the city is paid for every 1,000 people. Left out, it's what it was | 0 to 1 000 |

### Lenders

There are three, `acorn`, `burrow`, and `hoard`, each with a card in the budget window. A `<lender>` changes one of them. It can't add a fourth.

| Attribute | What it changes | Limits |
|---|---|---|
| `id` | Which lender to change | `acorn`, `burrow`, or `hoard` |
| `name` | What it's called | 1 to 80 characters; the card has room for about 20 |
| `amount` | What it lends. The base game's are $1,000, $2,500, and $5,000 | 1 to 1 000 000 |
| `interest` | What's paid back over the amount, in percent of it, however long it takes. The base game's is 20 for each | 0 to 1 000 |
| `years` | How many yearly payments it's paid back in. The base game's is 10 for each | 1 to 100 |

A city has one loan from each at a time, and keeps the terms it borrowed on, whatever a mod changes later. The first payment is at the end of the next full year, after everything else is paid. What's missed is carried over with a fee of a tenth of it, once, and nobody lends to the city until it has caught up. After two years behind in a row, the lenders get up to half the year's income before the roads, until nothing is overdue. Those rules aren't a mod's to change.

## Advisors

```xml
<definitions version="1">
  <advisor id="moss" name="Moss" role="Parks Advisor" portrait="art/moss.png">
    <introduction>Hello, {mayor}. I'm {name}, and I look after the parks of {city}.</introduction>
  </advisor>
  <topic id="traffic" advisor="moss"/>
  <topic id="greenery" advisor="moss" when="crime" above="60" people="2000">
    <headline>Crime Up; Tortoise Suggests A Park</headline>
    <advice>Crime averages {figure} out of 250, {mayor}, and it's lowest where land is worth the most.</advice>
  </topic>
</definitions>
```

Advisors speak up about what's going on in the city, each about their own topics. The Meet window shows them all, and each opens in a window of their own. Each has a headline on the news ticker, without their name, that opens into advice. A [run with no window](../../AGENTS.md#build-and-test) logs what each would raise, such as `advisor Moss would raise greenery`. The [parks advisor example](./examples/parks-advisor/README.md) is a whole mod that adds one, to copy and change.

An `<advisor>` with a new id adds one, who needs a `name`. One with the id of an advisor there already changes what it gives, such as their name or portrait. The game's go by their jobs: `finance`, `planning`, and `transport`. Before 0.9.926 those were `kit`, `ciara`, and `zack`, which still work. There can be 16 in all.

| In `<advisor>` | What it changes | Limits |
|---|---|---|
| `id` | Who to change, from the table below, or a new one's | 1 to 64 letters and digits, starting with a letter |
| `name` | What they're called | 1 to 80 characters |
| `role` | What they do, under their name. A new one's is `Advisor` | 1 to 80 characters |
| `departments` | [What they look after](#departments), separated by spaces | From the table below |
| `portrait` | Their portrait, a PNG in the mod's folder. Without one, a new advisor is a silhouette | 50 by 50 or 100 by 100 pixels; it's drawn at 54 by 68 in the Meet window, where about a tenth is cut from each side, and at 100 by 100 in their own and beside their opinion |
| `<introduction>` | What they say when they have no advice open, with `{name}`, `{mayor}`, and `{city}` | 1 to 400 characters |
| `<opinions>` | [What they think of ordinances](#what-they-think-of-a-petition), an `<opinion>` each | 1 to 400 characters each, 65 in all |
| `<asides>` | [What they say in passing](#what-they-say-in-passing), an `<aside>` each, with an `id` | 1 to 400 characters each, 16 in all |

In what an advisor or a petitioner says, a blank line starts a new paragraph, and any other line break is a space.

A portrait that is missing or the wrong size doesn't skip the mod: the news ticker names it, and the game's own, or a silhouette, stands in.

A `<topic>` is something one of them raises once it has lasted 30 seconds of play, whatever the speed; in a run with no window, that's two months. The same one isn't raised again for 192 seconds, a year at normal speed, and only if it stopped in between. One with the id of a topic there already changes what it gives, so the example's first hands `traffic` to Moss, who says what Zack Casey would, unless it gives words too. One with a new id adds a topic, and needs a `department` or an `advisor`, a `when`, a `<headline>`, and `<advice>`. There can be 64 in all.

| In `<topic>` | What it changes | Limits |
|---|---|---|
| `id` | Which topic to change, from the table below, or a new one's | 1 to 64 letters and digits, starting with a letter |
| `department` | Whose it is, by [department](#departments) | One in the table below |
| `advisor` | Whose it is, by name | An advisor's id |
| `when`, `above`, `below`, `is` | When it's raised | As [a petition's](#when-residents-ask-for-one), without `never` |
| `people` | The fewest people a city has before it's raised, so a village with no crime isn't news. A new topic's is 0 | 0 to 10 000 000 |
| `<headline>` | What's on the ticker, and in the advisor's window, which shortens one too wide for it. It goes with `<advice>` | 1 to 120 characters |
| `<advice>` | What the headline opens into. It goes with `<headline>` | 1 to 400 characters |

The headline and the advice can tell the city's own figures, as they stand:

| Placeholder | What's there |
|---|---|
| `{mayor}`, `{city}` | What the city calls its mayor, such as `Mayor Ann`, and its name |
| `{figure}` | The number the topic goes by, or, for `brownout`, how many buildings have no power |
| `{crime}`, `{population}`, `{taxRate}`, and so on | Any other number a `when` can wait for, by its name, but `budgetTrouble` and `loanTrouble`, which are only so or not |
| `{income}`, `{spent}` | What the city made last year, and what it spent, as `$1,200` |
| `{payment}`, `{short}` | What's due on the city's loans at the end of this year, overdue money included, and how much of it there won't be the money for |

Three more go in the advice, about the mayor's rating:

| Placeholder | What's there |
|---|---|
| `{grievance}` | What residents mind the most, such as `traffic`, or `how things used to be` when they mind nothing now |
| `{remedy}` | What to do about it, a sentence or more |
| `{praise}` | What residents like the most, such as `the clean air`, or `how things are going` |

Anything else in braces is left as it is.

### Departments

An advisor looks after some departments, and each department's topics go to whoever has it. Giving yours one is all it takes to hand them its topics, and its petitions:

```xml
<advisor id="moss" name="Moss" departments="environment"/>
<topic id="noSchools" department="education" when="cover:education" below="40">
  <headline>Pupils Sent Home; No Home Room Found</headline>
  <advice>Schools reach {figure}% of residents, {mayor}. Build one where the most people go without.</advice>
</topic>
```

| Department | The game's topics | Whose it is |
|---|---|---|
| `finance` | `loan`, `budget`, `taxes` | Scott Yates |
| `utilities` | `power` | Scott Yates |
| `planning` | `unpopular`, `jobs`, `popular` | Ciara Bellum |
| `environment` | `pollution`, `cleanAir` | Ciara Bellum |
| `police` | `policeFunding`, `crime`, `safeStreets` | Ciara Bellum |
| `fire` | `fireFunding` | Zack Casey |
| `transportation` | `traffic`, `roads`, `clearRoads` | Zack Casey |
| `community` | `housing`, `shops` | Zack Casey |
| `health`, `education` | None. They're for mods' [public services](#public-services) | Zack Casey |

- A department has one advisor. Whoever is given one takes it, and with two mods, the later has it. `departments` never takes one away from the advisor it's on.
- They say the game's words on its topics unless your mod has its own.
- `advisor` still gives a topic to one person, who keeps it whoever has its department.
- Each attribute takes the other's names too, after its own: `advisor="police"` is the department, as no advisor has that id, and `department="moss"` is Moss.
- Departments were added in 1.0.611, and older versions ignore them. For a new topic to load there, give it an `advisor` the game has as well: with both, the department counts from 1.0.611 on.

`safeStreets`, `cleanAir`, `clearRoads`, and `popular` are good news, for a city of 5000 people or more.

An advisor's window has one piece of advice at a time: what the headline was about, or, opened from Meet, the first of their topics that holds, in the order they're written, the game's before a mod's. With none, they introduce themselves.

### What they say in passing

```xml
<advisor id="moss">
  <asides>
    <aside id="snail">I raced a snail once, {mayor}. We're still not sure who won.</aside>
  </asides>
</advisor>
```

An advisor with nothing to advise on sometimes says one of these instead of introducing themselves, about one visit in six. It never happens the first time they're met, or during a disaster. An `<aside>` can use `{name}`, `{mayor}`, and `{city}`. It joins those the advisor has, or replaces the one with its `id`. The base game's are in `advisors/english.dir`.

### What they think of a petition

With a petition open, the mayor can ask an advisor about it. The first is whoever looks after its issue. Next Advisor brings in anyone else with a stake in it, and isn't there when nobody has one:

| Department | Has a stake in |
|---|---|
| `finance` | Money, when the city is losing it, or would be after a yes |
| `utilities` | What the power plants can power |
| `planning` | Industry's demand, and land value |
| `environment` | Pollution |
| `police` | Crime |
| `fire` | Fires |
| `transportation` | Traffic |
| `community` | Homes' and shops' demand, and a tax cut |

So does anyone a mod gives an opinion on it. An opinion with no `on` counts for every petition.

```xml
<advisor id="finance">
  <opinions>
    <opinion on="bikeLanes">I've nothing against bicycles, {mayor}. This is {money} a year for paint, and I'd save it.</opinion>
    <opinion>I'd have to see the receipts for {ordinance}.</opinion>
  </opinions>
</advisor>
```

An `<opinion>` is `on` an ordinance, by its id, a tax cut, as `taxCut`, or [a building's deal](#deals), as `deal-` and the building's id, such as `deal-seed-vault`, or, without `on`, on any petition they have no other words for. It can use `{name}`, `{mayor}`, `{city}`, `{ordinance}`, `{taxRate}`, `{money}`, what the petition would earn or cost the city in a year, and `{fee}`, what backing out of a deal costs. It's added to those the advisor has, or replaces the one on the same ordinance. An ordinance that isn't there is no mistake, as it may be another mod's, so check the id if an opinion is never heard.

An opinion reads best when it starts with what the advisor believes or cares about, and ends with where they stand on this one, as the game's do.

The game's three have words on each of its ten ordinances, for as long as those do what they do in the game. They have words on the game's one deal, too. Any other is judged by what it does, in the words of the first department of an advisor's with something to say of it, so a mod's ordinance, deal, or advisor needs no opinions of its own. An advisor with no department that has a say, or only `health` and `education`, has no strong view.

Advisors change nothing in a city.

## Petitioners

```xml
<definitions version="1">
  <petitioner id="moss" name="Moss" group="Pedestrians In No Hurry" issue="traffic">
    <plea>No hurry, {mayor}, but I'd like to cross the road this year. {ordinance} would help.</plea>
    <thanks>Much obliged, {mayor}. I'll set off at once.</thanks>
    <grumble>I'll wait, {mayor}. I'm good at it.</grumble>
  </petitioner>
</definitions>
```

A petitioner speaks for the residents when they ask for an ordinance, over one issue: the `when` of its `<petition>`. Whoever has an issue brings every petition over it, a mod's too, and one for [a tax cut](#economy). An issue nobody has is brought by The Residents.

A `<petitioner>` with a new id adds one, who needs a `name`, and takes their `issue` over if the game has someone for it. One with no `issue` brings only [the deals](#deals) that name them. One with the id of a petitioner there already changes what it gives. There can be 32 in all.

| In `<petitioner>` | What it changes | Limits |
|---|---|---|
| `id` | Who to change, from the table below, or a new one's | 1 to 64 letters and digits, starting with a letter |
| `name` | What they're called | 1 to 80 characters |
| `group` | Who they speak for, under their name, with `{city}`. A new one's has none | 1 to 80 characters |
| `issue` | What they ask about | One of [a petition's](#when-residents-ask-for-one) `when`s, without `never` |
| `portrait` | Their portrait, as [an advisor's](#advisors). Without one, they're a silhouette, as all the game's are for now | 50 by 50 or 100 by 100 pixels; it's drawn at 100 by 100 |
| `<plea>` | What they say when they ask, with `{name}`, `{mayor}`, `{city}`, and `{ordinance}` for what they want, and for a deal, `{money}` for what it earns or costs in a year and `{fee}` for what backing out costs | 1 to 400 characters |
| `<thanks>`, `<grumble>` | What they say once the mayor agrees, and once they're turned down, with what a plea can use. Without them, they say what The Residents do | 1 to 400 characters each |

Under the plea, the window has the ordinance's description, its effects, and what it earns or costs the city in a year.

| Petitioner | `issue` |
|---|---|
| `otis`, Otis Mole | `brownout` |
| `margo`, Margo Heron | `crime` |
| `priya`, Dr. Priya Salamander | `pollution` |
| `fern`, Fern Hedgehog | `fires` |
| `clement`, Clement Magpie | `budgetTrouble` |
| `rosa`, Rosa Otter | `commercialDemand` |
| `hank`, Hank Moose | `industrialDemand` |
| `doris`, Doris Goose | `taxRate`, for a tax cut |
| `draxon`, Draxon Tigerpaw | None: they offer [TPaw's warehouse](#deals) |

Petitioners change nothing in a city. The ordinance does, or the building.

## Neighbours

```xml
<definitions version="1">
  <neighbour id="saltmarsh" name="Saltmarsh" mayor="Mayor Heron" portrait="art/heron.png" pays="44" charges="62" grudgeYears="8">
    <greeting>Mind the step, {mayor}. It's under water twice a day. Saltmarsh pays well for power that stays on.</greeting>
    <grudge>{city} left us in the dark, {mayor}, and the tide was in.</grudge>
  </neighbour>
</definitions>
```

A new city has four towns next door, picked by its seed from all there are, the game's 24 and any a mod adds. A player can [deal in power](../design/README.md#neighbours) with one a power line runs to from a power plant. A region's real cities take their place on the sides they're on.

A `<neighbour>` with a new id adds a town, which needs a `name`. One with the id of a town there already changes what it gives. There can be 128 in all.

| In `<neighbour>` | What it changes | Limits |
|---|---|---|
| `id` | Which to change, or a new one's | 1 to 64 letters and digits, starting with a letter |
| `name` | The town's name | 1 to 32 characters |
| `mayor` | Who its mayor is. Without one, they're `Mayor of Saltmarsh`, as all the game's are for now | 1 to 80 characters |
| `portrait` | The mayor's portrait, as [an advisor's](#advisors). Without one, they're a silhouette | 50 by 50 or 100 by 100 pixels; it's drawn at 100 by 100 |
| `pays` | What it pays in a year for 100 power. A new one's is $40 | 1 to 1,000 |
| `charges` | What it charges in a year for 100 power. A new one's is $60 | 1 to 1,000 |
| `grudgeYears` | How long it won't deal after the city breaks a deal with it. A new one's is 5 | 2 to 50 |
| `<greeting>` | What the mayor says before what a deal would come to, whether the city would buy or sell. It can use `{name}`, for the town, `{mayor}`, the player's, and `{city}` | 1 to 400 characters |
| `<grudge>` | What they say while they won't deal, with the same | 1 to 400 characters |

- A city keeps the neighbours it began with, and what they were called, so a town a mod adds is only next door to cities begun with it. Without the mod, the town stays, on the usual terms.
- New prices count from the next deal, and in cities already begun. A deal that stands keeps its own.
- No town of the game's pays more than another charges. If one of a mod's does, a city can buy from one and sell to the other at a profit.
- [The game's own](../../src/citylimits-content/Sources/CityLimitsContent/Resources/Common/neighbours/neighbours.xml) come in four kinds: those on the usual terms, those careful with money, those who pay well and hold a grudge, and those who soon forget one.

## The news ticker

A mod can give the news ticker lines of its own, in tables named as [the game's](../text.md) are, in its `english.dir` folder:

| Table | What it adds |
|---|---|
| `_21_headlines.cst` | Headlines and tips, to the game's sets |
| `_23_stories.cst` | Running stories |
| `_24_fnn.cst` | FNN's lines, for a region, or a city and its neighbours |
| `_19_messages.cst` | The city's own messages, in place of the game's words |

```text
// _21_headlines.cst
1.flavour ^Lighthouse Reported Missing; Coast Guard Asks Who Had It Last^
2.winter ^Lighthouse Keeper Shovels Path To Lighthouse, Finds No Lighthouse^
```

- Each line has a number of its own, then the name of its set. Lines with the same name are one set, and join the game's. Each is 1 to 120 characters.
- **Headlines** go in one of the sets in [the game's table](../../src/citylimits-content/Sources/CityLimitsContent/Resources/Common/news/english.dir/_21_headlines.cst). `flavour` is for any time, `tip` for how the game works, told in amber as a plain sentence rather than a headline, `populationMilestone` and `newYear` for those, `ratingUp25`, `ratingUp50`, `ratingUp75`, `ratingDown25`, `ratingDown50`, and `ratingDown75` for when the mayor's rating reaches 25, or -25, and so on, and each of the rest for when the city is as its name says, such as `heavyTraffic`, `winter`, or `floodSigns`. They can use `{city}`, `{mayor}`, `{year}`, and, in `populationMilestone`, `{count}`.
- **Stories** are the lines of one name, told from first to last, a line every few headlines. A new name is a new story, and one of the game's, `milo`, `toiletPaper`, `tigerpaw`, or `accordions`, goes on where the game's leaves off.
- **FNN's** sets are `founded`, `renamed`, `milestone`, `largest`, `passed`, `flavour`, `rivals`, and `mayorAway`. A city played alone has `milestone`, `passed`, `flavour`, and `rivals`, and a region all but `passed`. [The game's table](../../src/citylimits-content/Sources/CityLimitsContent/Resources/Common/news/english.dir/_24_fnn.cst) says what each can use.
- **Messages** are each given once, by the name in [the game's table](../../src/citylimits-content/Sources/CityLimitsContent/Resources/Common/news/english.dir/_19_messages.cst). They tell the player what's wrong, so they can be reworded but not taken away. When two mods word one, the later wins.
- A set or message the game doesn't know is ignored, with a warning in the log.

### News of its own

A mod can say when something is news, with a `<news>` in any of its XML files:

```xml
<definitions version="1">
  <ticker>
    <news id="frozenPipes" when="month" is="12 1 2" rest="30">
      <and when="population" above="2000"/>
      <headline>Pipes Freeze; Plumber Seen Buying Boat</headline>
    </news>
  </ticker>
</definitions>
```

| In `<news>` | What it says | Limits |
|---|---|---|
| `id` | What it's called | 1 to 64 letters and digits, starting with a letter |
| `when`, `above`, `below`, `is` | What has to be so of the city | As [a petition's](#when-residents-ask-for-one), without `never` |
| `<and>` | Something else that has to be so, with a `when` of its own | 8 conditions in all |
| `rest` | How many headlines go by before it can be news again | 1 to 1 000; 12 when left out |
| `<headline>` | A line for it. Each time, the ticker picks one | 1 to 120 characters |

Its lines can go in `_21_headlines.cst` too, under its id, as in `1.frozenPipes ^Pipes Freeze^`. News with no lines is never told, and the log says so.

A city with nobody in it has news too, so give yours an `<and when="population" above="0"/>` if it's about people. When a later mod has news with the same id, its conditions take the place of the earlier one's, and its lines join them.

### Changing the game's news

The game's own news goes by the same conditions, written out in `ticker.xml` among [the base game's files](./README.md#the-base-games-files). To have one of its sets told at another time, give a `<news>` with its id:

```xml
<news id="heavyTraffic" when="traffic" above="40"/>
```

All of its conditions are replaced, and its rest is 12 unless you give one. Its lines stay, with any you add.

Some sets are only for the game to tell when to use, and a `<news>` with one's id skips the mod: `flavour`, `tip`, `populationMilestone`, `newYear`, those of the mayor's rating, whose names start with `rating`, the hints of disasters, whose names end in `Signs`, and `firesOutOfReach`, `fireFundingCut`, and `homesByWoods`, which take a look over the map. You can still add lines to them.

### How often

`<pace>` shares the headlines out. Give only what you want changed; when two mods change the same thing, the later wins.

```xml
<definitions version="1">
  <ticker>
    <pace stories="4" flavour="30"/>
  </ticker>
</definitions>
```

| In `<pace>` | What it says | The game's | Limits |
|---|---|---|---|
| `stories` | Every so many headlines, one is a running story's next line | 6 | 1 to 1 000 |
| `tips` | Every so many headlines, one is a tip | 9 | 1 to 1 000 |
| `tipsInEmptyCity` | The same, while nobody lives in the city | 3 | 1 to 1 000 |
| `flavour` | Of the headlines left, how many in 100 are flavour whatever goes on. The rest come from what's so of the city, when anything is | 50 | 0 to 100 |
| `fnn` | Every so many headlines, one is FNN's when nothing has happened in the region or next door | 5 | 1 to 1 000 |

A story comes before a tip when both are due, so `stories="1"` leaves room for nothing else. Milestones, the new year, and the hints of a challenge's disasters keep their own time.

### Leaving out the game's lines

To leave out the game's own lines, name their sets and stories in any of the mod's XML files, or say `all`:

```xml
<definitions version="1">
  <ticker>
    <silence headlines="flavour tip" stories="all"/>
  </ticker>
</definitions>
```

| In `<silence>` | What it leaves out |
|---|---|
| `headlines` | Sets of `_21_headlines.cst`, but for the hints of disasters, whose names end in `Signs`: they warn the player, so they're always told |
| `stories` | Stories of `_23_stories.cst` |
| `fnn` | Sets of `_24_fnn.cst` |

Only the game's lines are left out, never a mod's, so a set can be silenced and written again.

The ticker is for show and changes nothing in a city, so it's always the player's own mods that write it, in a challenge and in somebody else's region too. A city doesn't keep a mod that has nothing else, and opens the same without it. The lines are read when a city opens.

The [night edition example](./examples/night-edition/README.md) does each of these.

## Mistakes the game catches

A value outside its limits, a missing id, an id the game doesn't have, or one listed twice in a file skips the whole mod, not just the bad line. The news ticker names the mod, and the log says which file, line, and value, so you can fix it and try again.

An element or attribute the game doesn't know is ignored, with a warning in the log, and the rest of the mod still works. That lets a mod use something a later version adds and still run here, but it also means `prcie="40"` changes nothing. An editor with the schema points it out as you type.

A file with a `DOCTYPE`, or in an encoding other than UTF-8, is refused.

## Older files

Spec files in JSON, such as `zones.json` with `"format": "2.2"`, were read up to 0.6. Their field names are the XML ones, so converting a file is mostly moving its values into attributes. Their schemas stay in [`docs/schemas/`](../schemas/).
