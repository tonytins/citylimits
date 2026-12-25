# Relief Fund, an example mod

Gives a city $2,500 when a disaster strikes and it has less than $5,000, once a year at most. It's a script and nothing else, and small on purpose: copy it and change it to make a mod of your own.

```text
relief-fund/
  mod.xml      who the mod is
  script.lua   the script
```

## Trying it

Copy the whole `relief-fund` folder into your [`Mods` folder](../../README.md#installing-a-mod) and open a city. To see it work without waiting for bad luck, open the [developer console](../../../console.md) with Ctrl+Shift+C and type:

```text
testingcheats true
funds 1000
disaster Fire
```

Unpause the city if it's paused. The console shows `Relief Fund's script: Gave $2500 after: Fire`, and the city has the money. Another fire within the year gets nothing.

It raises the funds with a cheat, as no command in the game's own rules gives a city money. A script needs no `testingcheats` for that. In a region, everyone reads in the chat the first time it does so in each city.

## How it works

- `local` numbers at the top are the ones to change.
- `memory` is saved with the city. The script keeps how long there is left to wait in it, so saving and opening the city again doesn't bring the next grant sooner.
- `on_month` counts the wait down, once a month.
- `on_disaster` reads the funds, leaves if there's no need, and orders the new amount. What a script reads is the city as it was when the function began, so it adds to that.

## Making it yours

1. Rename the folder, and give `mod.xml` the same name as its `id`.
2. Change the numbers, or give more after some disasters than others, by `it.kind`.
3. [Scripts](../../scripts.md) has everything else a script can hear and do.
