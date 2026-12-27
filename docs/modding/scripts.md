# Scripts

A mod can bring a script: a small program that hears what happens in the city, such as a new month or a disaster, and gives it orders, as a mayor would. It's for what [numbers alone](./tuning.md) can't do, such as raising taxes only while money is short. Scripts are in [Lua](https://www.lua.org/manual/5.5/), run by [Nightwing](https://github.com/tonytins/Nightwing).

A script runs in a city played alone, and [in a region](#in-a-region), where the host runs it. In the scenario editor, in a challenge started from the menu, and with no window, it doesn't.

## Your first script

Put a file called `script.lua` beside the mod's `mod.xml`. This one cuts taxes in good years, and says how often it has:

```lua
memory = memory or { cuts = 0 }

function on_year(now)
  if city.read("funds") > 50000 and city.read("taxRate") > 5 then
    city.order("tax " .. city.read("taxRate") - 1)
    memory.cuts = memory.cuts + 1
    print("Cut taxes in " .. now.year .. ", " .. memory.cuts .. " times now")
  end
end
```

A mod can be a script and nothing else, and `script.lua` is all it takes. A longer one can be in [several files](#several-files). Settings, under Mods, says `Has a script` for each mod with one. Switching a mod off switches off its script too, and switching off **Scripts** there plays every mod without its script, from the next city opened. What they remember is kept for when they're back.

## Trying it out

1. Start the game and open a city. The script is read as the city opens, so after you change it, open the city again.
2. Open [the developer console](../console.md) with Ctrl+Shift+C. What the script prints is there, and so is what went wrong.
3. Type `testingcheats true`, then `run 12` to go a year ahead, `funds 1000` to be short of money, or `disaster Fire` for a fire.

Print what you're not sure of. This shows everything a petition brings:

```lua
function on_petition(it)
  for name, value in pairs(it) do print(name, value) end
end
```

The [relief fund](./examples/relief-fund/README.md) is a whole mod made of a script, to copy and change.

## What it hears

The game calls a function by its name, if the script has one, with one table of details.

| Function | When | Details |
|---|---|---|
| `on_open(now)` | The city has been opened, in the game or with its region, before anything else is told. It's told each time, so use [`memory`](#what-it-remembers) for what should be done once | `year`, and `month` from 1 to 12 |
| `on_month(now)` | A month has begun, with its census done and its petitions and offers in | `year`, and `month` from 1 to 12 |
| `on_year(now)` | A year has begun, with the last one's money settled. It comes before that January's `on_month` | The same |
| `on_disaster(it)` | A disaster has struck | `kind`: `Fire`, `Explosion`, `Flood`, `Earthquake`, `Meltdown`, `PlaneCrash`, `HelicopterCrash`, `Shipwreck`, `Tornado`, or `Monster`. `x` and `y`, its tile, for one that has a place |
| `on_built(it)` | Zones or buildings have been placed, or the bulldozer's work undone. A drag is told of once, however many it lays | `what`, by [the word `build` has for it](#whats-built), its `type`, for a mod's or one that has an id, `count`, and `x` and `y`, the centre of the first |
| `on_bulldozed(it)` | Zones or buildings have been bulldozed, or undone. Each kind is told of once | The same |
| `on_lost(it)` | A zone or a building has gone to a disaster. One that only lost a piece hasn't | `what`, `type`, `x`, and `y`, the same |
| `on_milestone(it)` | The city has grown past 500 people, 1,000, 2,000, 5,000, 10,000, 20,000, 50,000, 100,000, 250,000, or 500,000. One that shrinks and grows back is told of it again | `people`, the milestone |
| `on_unlocked(it)` | The city has [earned a building](./tuning.md#unlocks), or a cheat unlocked it. Each is told of once, by itself. One that only counts as earned because it stands already isn't told of | `id`, as `unlock` takes it, such as `college` or `Stadium`, `reward`, whether it's free and one to a city, and its `name`, for one that has an id |
| `on_blackout(it)` | A month has begun with fewer than 7 in 10 buildings powered. It's told every month until that's put right | How many are `powered` and `unpowered` |
| `on_petition(it)` | Residents or a business ask for something, once a quarter at most | `id`, `kind`, and `money`, what it would earn in a year, or cost below zero. An `ordinance` has its `name`, a `taxCut` has `from` and `to`, and a `deal` has its `building` and `name` |
| `on_ordinance(it)` | An ordinance has changed | `id`, `name`, and `what`: `enacted`, `repealed`, or `moved` to another level. `level`, for one that has them |
| `on_offer(it)` | A neighbour offers a power deal, which `offer accept` takes | `side`, such as `west`, the neighbour's `name`, `kind`, which is `buy` or `sell` for what the city would do, `power` in tiles, `money` a year, and `renews`, which is true when it's to go on with a deal in its last year. `deal` answers with other terms, as in `deal west sell 100` |
| `on_deal(it)` | A deal has begun or ended | With a neighbour, the same as an offer's, and `what`: `accepted`, `declined`, `lapsed`, `ended`, or `broken`. Over a building, its `building` and `name`, and `what`: `agreed`, `backedOut`, or `lost` to a disaster |
| `on_contract(it)` | Something about a power contract with another city, which only a region has | `side`, the city's `name`, `kind`, which is `buy` or `sell` for what this city does, `power`, `money` a year, `years`, and `what`: `asked`, `withdrawn`, `signed`, `declined`, `ended`, `broken`, `short`, with the tiles of power that `arrives`, `whole` once it all does again, or `unpaid` |
| `on_money(it)` | Money has crossed the border, which only happens in a region | `what`: `received` or `sent`, with `side`, the city's `name`, and `money` |
| `on_loan(it)` | Something about a loan | `what`: `taken` and `paidOff` have the `lender` and `money`; `paidUp`, by its yearly payments, has the `lender`; `missed` has `money` and its `fee`; `comesFirst`, when lenders are paid before anything else, and `caughtUp` have nothing more |
| `on_over(it)` | One of this script's own [effects](#effects) has run its months. One it lifted itself isn't told of | `id` and `name` |
| `on_answer(it)` | The mayor has answered one of this script's own [questions](#questions) | `id`, the question's, and `answer`, the button's id |
| `on_press(it)` | The mayor has pressed a button in [the mod's window](#a-window) | `id`, the button's |
| `on_refused(it)` | The city didn't do what this script ordered | `order`, and `reason`, by its name in the code, such as `taxRateOutOfRange` |

A script hears of things in the order they happen, whoever did them, itself included. The month and the year a city is founded in aren't told of. What's refused as a script answers `on_refused` is only logged.

This one pays for a fire out of thin air:

```lua
function on_disaster(it)
  if it.kind == "Fire" then city.order("funds " .. city.read("funds") + 500) end
end
```

## What it can do

| | |
|---|---|
| `city.read(name)` | How the city stands on something, by [the names conditions have](./tuning.md#when-residents-ask-for-one): `funds`, `population`, `taxRate`, `crime`, `cover:education`, and so on, or by [the names below](#what-it-can-read). A number, or true or false for those with no number, such as `brownout`. It's the city as it was when the function began |
| `city.tile(x, y)` | [What's on a tile](#whats-on-a-tile), or nil off the map. This too is as it was when the function began |
| `city.order(line)` | Orders something, as a line [the developer console](../console.md) takes: `tax 9`, `funding 100 60 60`, `ordinance bikeLanes on`, `build Road 10 10 12 10` |
| `city.effect(id, what)` | Sets [something of the mod's going](#effects) in the city, for a time or until it's lifted, with a line in the budget |
| `city.lift(id)` | Ends it |
| `city.headline(text)` | Puts [a headline](#headlines) on the news ticker |
| `city.ask(id, what)` | Asks the mayor [a question](#questions), whose answer comes to `on_answer` |
| `city.withdraw(id)` | Takes a question back |
| `city.window(what)` | Shows [the mod's window](#a-window), or takes it away with `city.window(nil)` |
| `print(...)` | Writes a line to the developer console, and to the game's log |

Orders are carried out once the function is done, in turn, by the rules a mayor plays by. One the city can't do, such as a road through a building, is left out: `on_refused` hears why, and the console and the log say so. Only orders given in a function the game calls count: `city.order` anywhere else is a mistake, and so is everything else in the table that asks for something. They all wait their turn together.

The console's [cheats](../console.md#cheats) are a script's too, with no `testingcheats` first: `funds`, `rating`, `disaster`, `unlock`, `autorenew`, and `run`. A `run` goes on after the script is done, and is refused while another is going. Nothing marks a city a script has cheated in, so say in the mod's description if yours does. In a region `run` is refused, as `notHere`, and [everyone hears](#in-a-region) of the rest.

A script can't order `undo`, `redo`, `mayor`, `disasters`, or `removemod`, nor what's only the console's, such as `stop`. It has Lua's `string`, `table`, `math`, and `utf8`, and nothing that reaches files, the network, or another script.

### Effects

A script can have things going in a city, such as a festival or a strike. Each does what [an ordinance](./tuning.md#ordinances) can, and has a line of its own in the budget. It isn't a cheat.

```lua
function on_month(now)
  if now.month == 6 then
    city.effect("festival", { name = "Film Festival", money = -600, commercialDemand = 40, traffic = 15, months = 3 })
  end
end

function on_over(it)
  if it.id == "festival" then print("That's the festival over for the year") end
end
```

| In the table | What it is | Limits |
|---|---|---|
| `name` | What the budget calls it. It has to have one | 1 to 32 characters |
| `money` | What it earns in a year, or costs below zero, a bit at a time. With `months = 12`, that's what it comes to; with 3, a quarter of it. It's the same whatever the city's size | -100 000 to 100 000 |
| `months` | How long it lasts. Left out, it's until the script lifts it | 1 to 1 200 |
| `crime`, `traffic`, and the rest | What it changes, by [the names an ordinance's effects have](./tuning.md#ordinances), and in the same numbers | The same |

- **The id is the script's own**, letters and digits. Setting one that's going takes its place, months and all, so that's how to change or renew it. `city.lift("festival")` ends it early.
- **Each mod has its own**, 10 at most at once. The 11th is refused, as `tooManyEffects`, and lifting one that isn't there as `noEffect`.
- **They add to the ordinances**, and to other mods'. All the mods' together go no further than one ordinance may.
- **Money is paid last**, before the loans, so a city that runs out leaves it unpaid. The effect goes on.
- **They're the city's**, saved with it, so a script needn't set them again each time it opens. `city.read("effect:festival")` says whether one is going.

They go with the script. When the mod is missing, they wait, with the months they had left, and Remove from City lifts them. When the mod is on but its script isn't, because Scripts is off or `script.lua` is gone, they're lifted as the city opens, since nothing could end them. A script that was stopped for a mistake leaves its effects as they are until the city is opened again.

In the developer console, `status` lists what's going.

### Headlines

```lua
function on_built(it)
  if it.what == "Stadium" then city.headline("{city} Opens Stadium; {mayor} Takes Credit") end
end
```

It's 1 to 120 characters, with `{city}`, `{mayor}`, and `{year}` filled in as in [the ticker's other lines](./tuning.md#the-news-ticker). It takes its place among the other headlines, and a disaster holds it back. The ticker keeps 16 lines at most, so one that comes late in a long queue may never be seen: ask a question about what matters. When the mod has [a window](#a-window), clicking the headline opens it.

### Questions

A question waits until the mayor answers it. Its title goes on the ticker, and it's listed in the Meet window, under **Appointments**, with the petitions. It never opens by itself.

```lua
function on_milestone(it)
  city.ask("shoot", {
    title = "Film Crew Wants To Close Main Street",
    text = "{mayor}, we'd like Main Street for three weeks.\n\nWe'll put it back.",
    figures = { { label = "Fee", money = 1200 }, { label = "Traffic", value = "+15% for 3 months" } },
    buttons = { { id = "yes", text = "Let Them Shoot" }, { id = "no", text = "Turn Them Away" } },
  })
end

function on_answer(it)
  if it.id == "shoot" and it.answer == "yes" then
    city.effect("shoot", { name = "Film Shoot", money = 4800, traffic = 15, months = 3 })
  end
end
```

| In the table | What it is | Limits |
|---|---|---|
| `title` | The window's title, and the line on the ticker. It has to have one | 1 to 40 characters |
| `from` | [Who's speaking](#whos-speaking), by a petitioner's or an advisor's id. Left out, it's nobody | |
| `text` | What's said. `\n` starts a new line | 320 characters, on up to 5 lines |
| `figures` | A list, each with a `label` and a `value`, which is text or a number, or `money`, a whole number of dollars. The game puts in the commas | 8, with 24 characters for a label and 32 for a value |
| `buttons` | A list of the answers, in twos, each with an `id`, letters and digits, and its `text`. One with `enabled = false` is there but can't be picked | 1 to 6 for a question, with 24 characters each. One at least has to be enabled |

- **Closing it isn't an answer.** The question goes on waiting, so say no with a button.
- **It's saved with the city**, so don't ask again as the city opens: `city.read("question:shoot")` says whether one is waiting. When the mod is missing it waits for that too, and Remove from City forgets it.
- **Asking one by the same id** takes its place, wherever the mayor had got to. `city.withdraw("shoot")` takes it back, for one that's too late.
- **Each mod has 5 at most** waiting at once. The 6th is refused, as `tooManyQuestions`, and withdrawing one that isn't there as `noQuestion`.
- **Say who's asking**, with [`from`](#whos-speaking) or in the text. The question itself doesn't name the mod, though its line in the Meet window does.
- **Say what an answer costs** in the figures, since the game can't.

### A window

A mod can have one window of its own, for how things stand and what the mayor can do about it. It has the same table as a question, `from` included, and its buttons are optional. It's under **Appointments** too, after the petitions and questions, and stays open beside the map while the city runs.

```lua
memory = memory or { crews = 0 }

local function show()
  city.window {
    title = "Film Office",
    figures = { { label = "Crews in town", value = memory.crews } },
    buttons = {
      { id = "invite", text = "Invite a Crew" },
      { id = "throwOut", text = "Throw Them Out", enabled = memory.crews > 0 },
    },
  }
end

on_open = show

function on_press(it)
  memory.crews = it.id == "invite" and memory.crews + 1 or 0
  show()
end
```

Unlike a question, it isn't saved, so show it in `on_open`, and again whenever it changes: what's on the screen follows. Pressing a button leaves the window open.

A window looks like one of the game's own, and says nothing of mods. When a script is stopped, its window closes, and its questions wait until the city is opened again.

### Who's speaking

A question, or the mod's window, can come from somebody. Put a petitioner's or an advisor's id in `from`, and their portrait, their name, and what they do are beside the words:

```lua
function on_year()
  city.ask("launch", {
    from = "draxon",
    title = "TPaw Announces MultiPhone Seven",
    text = "{mayor}! Six did calls, mail, and maps. Seven has a drawbridge.",
    buttons = { { id = "yes", text = "Let Him Launch It" }, { id = "no", text = "Turn Him Away" } },
  })
end
```

It can be one of the game's or the mod's own, and [a petitioner](./tuning.md#petitioners) needs no issue to bring. One nobody goes by is refused, as `nobodyThere`. If they're gone by the time the city is opened again, the question is there without them.

### What it can read

These are a script's alone. The [conditions](./tuning.md#when-residents-ask-for-one) have the rest, `month` among them.

| Name | What it is |
|---|---|
| `name` | What the city is called |
| `year` | The year |
| `width`, `height` | The map's size in tiles |
| `jobs` | How many jobs there are for every 100 residents who want one, up to 200 |
| `leaving` | How many of last year's residents have gone, in percent. 0 for a city that's growing |
| `rating:crime` | What residents make of the mayor on one topic, in points, below zero for what they dislike: `crime`, `pollution`, `traffic`, `taxes`, `jobs`, `power`, `services`, `leaving`, `petitions`, `deals`, or `loans`. `mayorRating` is the whole of it |
| `ordinance:bikeLanes` | Whether an ordinance is on, by its id |
| `level:bikeLanes` | The id of the level it's at, on or off, which is `base` for its first. Nil for one with no levels |
| `effect:festival` | Whether one of this script's own [effects](#effects) is going |
| `setting:reviews` | What one of the mod's own [settings](#settings) is: true or false for a switch, or the option's id |
| `question:shoot` | Whether one of this script's own [questions](#questions) is waiting |
| `unlocked:college` | Whether the city may build something, by its id, or by a name such as `Stadium`: it has [earned it](./tuning.md#unlocks), or it was never locked. `on_unlocked` doesn't tell of what was earned before the script came, so look here in `on_open` for that |
| `count:FireStation` | How many there are, by [the word `build` has for it](#whats-built), or by a zone type's or a building's id, such as `count:solar-panel` |

A name there's nothing by is a mistake, such as an ordinance from a mod that isn't on. [`pcall`](#when-it-goes-wrong) catches it.

### What's built

Zones and buildings go by the words the `build` order has: `ZoneResidential`, `ZoneCommercial`, `ZoneIndustrial`, `CoalPowerPlant`, `NuclearPowerPlant`, `FireStation`, `PoliceStation`, `Stadium`, `Seaport`, and `Airport`. A mod's building is a `Building`, or a `SmallBuilding` for one that's 2 by 2, and its id says which. So are the game's own `tpaw-warehouse` and `solar-panel`. The city puts up a `Hospital` or a `Church` by itself, so no order builds one, and `on_built` never tells of one.

`Road`, `Rail`, `PowerLine`, and `Park` are counted by the tile. Building and bulldozing those isn't told of.

### What's on a tile

Tiles are numbered from 0 at the map's top left. `city.tile(x, y)` gives a table:

| | |
|---|---|
| `ground` | `grass`, `water`, `trees`, or `rubble` |
| `what` | What's built there, by [the same words](#whats-built), or nil for nothing |
| `crosses` | What that crosses, such as `PowerLine` for a `Road` over one |
| `type` | The id of the zone type or the building, for one that has an id |
| `x`, `y` | The centre of the zone or building it's part of |
| `powered` | Whether that has power |
| `level` | How far that zone has grown, from 0 to 5 |
| `hazard` | `fire`, `flood`, or `radiation` |

This one puts a park beside each new stadium, where there's bare ground:

```lua
function on_built(it)
  if it.what ~= "Stadium" then return end
  local x, y = it.x + 3, it.y
  local beside = city.tile(x, y)
  if beside and beside.ground == "grass" and not beside.what then
    city.order("build Park " .. x .. " " .. y .. " " .. x .. " " .. y)
  end
end
```

Looking at every tile takes more steps than [one function has](#when-it-goes-wrong), so count with `count:`, or look at part of the map a month.

## Settings

A mod can leave some of it to the player: up to 8 settings, in its `mod.xml`.

```xml
<mod version="1" id="launches" name="Launches" author="Ann">
  <setting id="reviews" name="Reviews on the ticker" default="on"/>
  <setting id="pace" name="Launches" default="year">
    <description>How often there's a new one.</description>
    <option id="few" name="Every Few Years"/>
    <option id="year" name="Every Year"/>
  </setting>
</mod>
```

| In `<setting>` | Required | Meaning |
|---|---|---|
| `id` | yes | What the script calls it: 1 to 64 letters and digits, starting with a letter |
| `name` | yes | What the player sees, 1 to 32 characters |
| `default` | yes | What it is until they pick: `on` or `off` for a switch, or an option's `id` |
| `<description>` | no | What it's for, up to 120 characters |
| `<option>` | no | One of 2 to 8 choices, each with an `id` and a `name` by the same rules. With none, the setting is a switch |

The player finds them in Settings, under Mods, with the mod's card open. The script reads one by its id: `city.read("setting:reviews")` is true or false for a switch, and `city.read("setting:pace")` is the option's id, such as `year`.

- **They're the player's**, kept in the game's settings and the same for every city. A change waits for the next city opened, so reading one gives the same answer for as long as a city is open.
- **A region keeps the host's**, as they were when it began, like the rest of its mods. **Use My Mods** brings them up to date.
- **Change one with care.** A pick the mod no longer has goes back to the default.

## Several files

`script.lua` is where a script starts. It can call in the mod's other `.lua` files with Lua's own `require`, by their names without the `.lua`, and with a period for each folder:

```
launches/
  mod.xml
  script.lua
  people/
    milo.lua
```

```lua
-- people/milo.lua
local milo = {}

function milo.review(phone) city.headline("Milo: " .. phone .. " Has Everything; I Wanted A Phone") end

return milo
```

```lua
-- script.lua
local milo = require("people.milo")

function on_year(now) milo.review("MultiPhone " .. now.year) end
```

- **Each is run once**, the first time it's asked for, and what it returns is kept. One that returns nothing gives `true`. One no other asks for isn't run.
- **They share everything**: `memory`, `city`, and any variable that isn't `local`. An `on_month` in any of them counts, but there's one of each, so the last one run is the one that's called.
- **Names are letters, digits, `-`, and `_`.** The log names any file that can't be asked for. A mod can have 32 beside `script.lua`, each up to 1 MiB, in folders up to 8 deep.
- **Two can't ask for each other** while they're being read. Ask inside a function for that.
- **A mistake names its file**, such as `people/milo.lua:3:`.

## Some to start from

Welcome the mayor once, then only say how things stand:

```lua
function on_open(now)
  if not memory then print("Welcome to " .. city.read("name")) end
  memory = true
  print(city.read("population") .. " people, " .. city.read("jobs") .. " jobs for every 100 who want one")
end
```

Sell power to any neighbour who asks, but never buy it:

```lua
function on_offer(it)
  if it.kind == "sell" then city.order("offer accept") end
end
```

Say yes to residents who want an ordinance, when it costs less than $200 a year:

```lua
function on_petition(it)
  if it.kind == "ordinance" and it.money > -200 then
    city.order("ordinance " .. it.id .. " on")
  end
end
```

Borrow when the money runs out, one loan at a time:

```lua
function on_month(now)
  if city.read("funds") < 500 and not memory then city.order("borrow acorn") end
end

function on_loan(it)
  if it.what == "taken" then memory = true end
  if it.what == "paidOff" or it.what == "paidUp" then memory = nil end
end
```

Hold an open house for a year when the city earns a building:

```lua
function on_unlocked(it)
  if it.id == "college" then
    city.effect("openHouse", { name = "College Open House", money = -120, residentialDemand = 30, months = 12 })
  end
end
```

Do something every three months, by counting them:

```lua
memory = memory or 0

function on_month(now)
  memory = memory + 1
  if memory % 3 == 0 then print("Tax rate: " .. city.read("taxRate")) end
end
```

## What it remembers

What's in the global `memory` is saved with the city, and is there again when the city is opened. It can hold numbers, text, true or false, and tables of them, up to 64 KB. Other variables last until the city is left. Start with `memory = memory or {}`, since a new city has none.

When the mod is missing, the city keeps the memory for when it's back. Remove from City forgets it.

## In a region

The host's computer runs the scripts, once for each city there, whoever its mayor is and whether or not they're in. Nobody who joins needs the mod, or gets its script: they see what it did. A region keeps the scripts it began with, [as it does the rest of its mods](../server.md#the-regions-rules), so a script you change isn't used there until the host picks **Use My Mods**. The Scripts switch is for the cities you play alone and the regions you start: one that has scripts goes on running them.

Each city's script has a `memory` and variables of its own, and only that city to read and order. It can deal with the city next door the way its mayor can, with `send` and [`power`](../server.md#power-contracts).

- **Cheats are told to everyone.** The first time a mod's script cheats in a city, the chat says which mod, where, and how. It's once for each while the region is open, however often it cheats.
- **What's printed is the host's to read**, in the server's log. When the game hosts, the developer console shows what the scripts of the host's own city print.
- **`run` is refused**, since the clock is everyone's.
- **So are questions**, as `notHere`, since the mayor may be away. Use the window there.
- **The window is the city's mayor's.** Someone visiting doesn't see it, and nobody presses its buttons for them. Everyone looking at the city sees its headlines.

## When it goes wrong

A script that has a mistake is stopped until the city is opened again, and the city goes on. The ticker names the mod, and Settings, under Mods, says what went wrong and on which line. In a region the host is told, and it's stopped in that city alone. Nothing it ordered in the function that failed is done, and `memory` stays as it was before.

One that does too much is stopped too: more than 100,000 steps in one function, a step being about one thing Lua does, more than 1 MB of memory, or more than 100 orders at once. Of what it prints, 100 lines count each time.

So is one whose orders lead to more than 100 things in a row, such as an `on_disaster` that orders another disaster. Check what happened before you answer it.

`pcall` catches a mistake, for an order that may be written wrong:

```lua
local ok, why = pcall(city.order, "tax " .. rate)
```

## Older versions

A version before 1.0.501 plays the mod without its script, and 1.0.501 itself tells one only of months and years, and stops it if it cheats. In a region, scripts run from 1.0.503. One before 1.0.603 never calls `on_open`, `on_built`, `on_bulldozed`, `on_lost`, `on_milestone`, or `on_blackout`, and stops a script that uses `city.tile` or [the names that are a script's alone](#what-it-can-read). One before 1.0.604 stops a script that uses `city.effect` or `city.lift`, and never calls `on_over`; a city with something going plays without it there, and has it again back in a newer version. One before 1.0.605 stops a script that uses `city.headline`, `city.ask`, `city.withdraw`, or `city.window`, and forgets the questions that were waiting. One before 1.0.607 has no `require`, `from`, or `setting:`, so it stops a script that uses them; it ignores the settings in `mod.xml`, and shows a question that was waiting without who asked it. One before 1.0.703 never calls `on_unlocked`, and stops a script that reads `unlocked:`.

The names on this page stay, and keep their meaning, so a script goes on working as the game is updated.
