# Scripts

A mod can bring a script: a small program that hears how the city is doing each month and year, and gives it orders, as a mayor would. It's for what [numbers alone](./tuning.md) can't do, such as raising taxes only while money is short. Scripts are in [Lua](https://www.lua.org/manual/5.5/), run by [Nightwing](https://github.com/tonytins/Nightwing).

A script runs in a city played alone. In a region, in the scenario editor, in a challenge started from the menu, and with no window, it doesn't.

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

A mod can be a script and nothing else. It has the one script; other `.lua` files are left alone, and the log names them. Settings, under Mods, says which mods have one, and switching a mod off switches off its script too.

## What it hears

The game calls a function by its name, if the script has one.

| Function | When |
|---|---|
| `on_month(now)` | A month has begun, with its census done and its petitions and offers in |
| `on_year(now)` | A year has begun, with the last one's money settled. It comes before that January's `on_month` |

`now` is a table with the date: `now.year`, and `now.month`, from 1 to 12. The month and the year a city is founded in aren't told of.

## What it can do

| | |
|---|---|
| `city.read(name)` | How the city stands on something, by [the names conditions have](./tuning.md#when-residents-ask-for-one): `funds`, `population`, `taxRate`, `crime`, `cover:education`, and so on. A number, or true or false for `brownout`, `budgetTrouble`, and `loanTrouble`. It's the city as it was when the function began |
| `city.order(line)` | Orders something, as a line [the server](../server.md#lines) and [the developer console](../console.md) take: `tax 9`, `funding 100 60 60`, `ordinance bikeLanes on`, `build Road 10 10 12 10` |
| `print(...)` | Writes a line to the game's log |

Orders are carried out once the function is done, in turn, by the rules a mayor plays by. One the city can't do, such as a road through a building, is left out, and the log says why. Only orders given in a function the game calls count: `city.order` anywhere else is a mistake.

A script can't order cheats, `undo`, `redo`, `mayor`, or `removemod`. It has Lua's `string`, `table`, `math`, and `utf8`, and nothing that reaches files, the network, or another script.

## What it remembers

What's in the global `memory` is saved with the city, and is there again when the city is opened. It can hold numbers, text, true or false, and tables of them, up to 64 KB. Other variables last until the city is left. Start with `memory = memory or {}`, since a new city has none.

When the mod is missing, the city keeps the memory for when it's back. Remove from City forgets it.

## When it goes wrong

A script that has a mistake is stopped until the city is opened again, and the city goes on. The ticker names the mod, and Settings, under Mods, says what went wrong and on which line. Nothing it ordered in the function that failed is done, and `memory` stays as it was before.

One that does too much is stopped too: more than 100,000 steps in one function, a step being about one thing Lua does, more than 1 MB of memory, or more than 100 orders at once. Of what it prints, 100 lines count each time.

`pcall` catches a mistake, for an order that may be written wrong:

```lua
local ok, why = pcall(city.order, "tax " .. rate)
```

## Older versions

A version before 1.0.501 plays the mod without its script. If the mod is no use like that, put `requires="scripts"` in its `<mod>`, and they skip it with a message.
