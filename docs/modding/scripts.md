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

A mod can be a script and nothing else. It has the one script; other `.lua` files are left alone, and the log names them. That file is all it takes: Settings, under Mods, says `Has a script` for each mod with one. Switching a mod off switches off its script too, and switching off **Scripts** there plays every mod without its script, from the next city opened. What they remember is kept for when they're back.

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
| `on_month(now)` | A month has begun, with its census done and its petitions and offers in | `year`, and `month` from 1 to 12 |
| `on_year(now)` | A year has begun, with the last one's money settled. It comes before that January's `on_month` | The same |
| `on_disaster(it)` | A disaster has struck | `kind`: `Fire`, `Explosion`, `Flood`, `Earthquake`, `Meltdown`, `PlaneCrash`, `HelicopterCrash`, `Shipwreck`, `Tornado`, or `Monster`. `x` and `y`, its tile, for one that has a place |
| `on_petition(it)` | Residents or a business ask for something, once a quarter at most | `id`, `kind`, and `money`, what it would earn in a year, or cost below zero. An `ordinance` has its `name`, a `taxCut` has `from` and `to`, and a `deal` has its `building` and `name` |
| `on_ordinance(it)` | An ordinance has changed | `id`, `name`, and `what`: `enacted`, `repealed`, or `moved` to another level. `level`, for one that has them |
| `on_offer(it)` | A neighbour offers a power deal, which `offer accept` takes | `side`, such as `west`, the neighbour's `name`, `kind`, which is `buy` or `sell` for what the city would do, `power` in tiles, and `money` a year |
| `on_deal(it)` | A deal has begun or ended | With a neighbour, the same as an offer's, and `what`: `accepted`, `declined`, `lapsed`, `ended`, or `broken`. Over a building, its `building` and `name`, and `what`: `agreed`, `backedOut`, or `lost` to a disaster |
| `on_contract(it)` | Something about a power contract with another city, which only a region has | `side`, the city's `name`, `kind`, which is `buy` or `sell` for what this city does, `power`, `money` a year, `years`, and `what`: `asked`, `withdrawn`, `signed`, `declined`, `ended`, `broken`, `short`, with the tiles of power that `arrives`, `whole` once it all does again, or `unpaid` |
| `on_money(it)` | Money has crossed the border, which only happens in a region | `what`: `received` or `sent`, with `side`, the city's `name`, and `money` |
| `on_loan(it)` | Something about a loan | `what`: `taken` and `paidOff` have the `lender` and `money`; `paidUp`, by its yearly payments, has the `lender`; `missed` has `money` and its `fee`; `comesFirst`, when lenders are paid before anything else, and `caughtUp` have nothing more |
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
| `city.read(name)` | How the city stands on something, by [the names conditions have](./tuning.md#when-residents-ask-for-one): `funds`, `population`, `taxRate`, `crime`, `cover:education`, and so on. A number, or true or false for `brownout`, `budgetTrouble`, and `loanTrouble`. It's the city as it was when the function began |
| `city.order(line)` | Orders something, as a line [the developer console](../console.md) takes: `tax 9`, `funding 100 60 60`, `ordinance bikeLanes on`, `build Road 10 10 12 10` |
| `print(...)` | Writes a line to the developer console, and to the game's log |

Orders are carried out once the function is done, in turn, by the rules a mayor plays by. One the city can't do, such as a road through a building, is left out: `on_refused` hears why, and the console and the log say so. Only orders given in a function the game calls count: `city.order` anywhere else is a mistake.

The console's [cheats](../console.md#cheats) are a script's too, with no `testingcheats` first: `funds`, `rating`, `disaster`, and `run`. A `run` goes on after the script is done, and is refused while another is going. Nothing marks a city a script has cheated in, so say in the mod's description if yours does. In a region `run` is refused, as `notHere`, and [everyone hears](#in-a-region) of the rest.

A script can't order `undo`, `redo`, `mayor`, `disasters`, or `removemod`, nor what's only the console's, such as `stop`. It has Lua's `string`, `table`, `math`, and `utf8`, and nothing that reaches files, the network, or another script.

## Some to start from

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

## When it goes wrong

A script that has a mistake is stopped until the city is opened again, and the city goes on. The ticker names the mod, and Settings, under Mods, says what went wrong and on which line. In a region the host is told, and it's stopped in that city alone. Nothing it ordered in the function that failed is done, and `memory` stays as it was before.

One that does too much is stopped too: more than 100,000 steps in one function, a step being about one thing Lua does, more than 1 MB of memory, or more than 100 orders at once. Of what it prints, 100 lines count each time.

So is one whose orders lead to more than 100 things in a row, such as an `on_disaster` that orders another disaster. Check what happened before you answer it.

`pcall` catches a mistake, for an order that may be written wrong:

```lua
local ok, why = pcall(city.order, "tax " .. rate)
```

## Older versions

A version before 1.0.501 plays the mod without its script, and 1.0.501 itself tells one only of months and years, and stops it if it cheats. In a region, scripts run from 1.0.503.
