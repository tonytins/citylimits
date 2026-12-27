# The developer console

A line to type commands in, for trying things out in a city and testing changes to the game. Press **Ctrl+Shift+C**, or Cmd+Shift+C on a Mac, in a city you play or in your own city in a region you host. The same keys, or Escape, close it. The up and down arrows bring back what you typed before.

Players who join a region don't have it, and neither does the scenario editor.

## Cheats

A command that gives a city what no play could is a cheat, and is refused until you type:

```text
testingcheats true
```

That lasts until you leave the city, or type `testingcheats false`. On its own, `testingcheats` says which it is.

| Cheat | |
|---|---|
| `funds <money>` | Sets the city's money, from -1,000,000,000 to 1,000,000,000 |
| `rating <number>` | Sets the mayor rating, from -100 to 100. It goes on moving to where residents' opinion takes it |
| `disaster <name>` | Starts one now: `Fire`, `Flood`, `Earthquake`, `Meltdown`, `PlaneCrash`, `Shipwreck`, `Tornado`, or `Monster`. Refused when there's nothing for it to strike, such as a meltdown with no nuclear plant |
| `unlock <name>` | Unlocks a building the city has yet to earn, by its name, such as `Stadium`, or by its id for a mod's. Refused when it isn't locked |
| `autorenew true` or `false` | Has every deal with a made-up neighbour start again when its ten years are up, on the same terms. The city keeps it until you turn it off, and it's saved with the city. A contract with a region's real city still ends |
| `run <months>` | Runs the city on by as much as 1,200 months, as fast as it goes, paused or not. It waits while a window holds the city. Not in a region, whose clock is everyone's |

**A cheat can't be undone, and nothing marks the city or a challenge won with one.** Save first if you want to keep the city as it was. In a region, everyone reads in the chat which city the host cheated in, and how. They read of a script's too, once for each mod and city.

## Everything else

| Command | |
|---|---|
| `help` | Lists the commands |
| `status` | The date, the tick, people, money, taxes, and the rating, with where it's going and what each topic adds to it; and for each public service from a mod, how many residents it reaches and how well it's funded; and what [mods' scripts](./modding/scripts.md#effects) have going, with the months left |
| `stop` | Ends a run |
| `fps` | Shows or hides the frame rate, which a debug build shows from the start |
| `clear` | Empties the console |

The rest are the city's own, the same as [the server's](./server.md#lines): `tax 9`, `funding 100 60 60`, `build Road 112 10 119 10`, and so on. They follow the rules of play, so they aren't cheats. `undo`, `redo`, `mayor <name>`, and `removemod <id>`, which is the settings' Remove from City, work outside a region. `effect` and `lift` are only for mods' scripts. A command written wrong says how it's written.

Spaces and capitals don't matter, except in names and ids. A command that was refused gives the reason by its name in the code, such as `taxRateOutOfRange`.

## Mods' scripts

What [a mod's script](./modding/scripts.md) prints is shown here, with what it ordered that was refused, and why one was stopped. Each line starts with the mod's name. A script can cheat whatever `testingcheats` says, and `stop` ends a run it began. When you host a region, it's the scripts of your own city that are shown; the game's log has every city's.

## From a check

The console is for a person at the keys, and a check from outside the game uses it as one would: it types with a tool such as `xdotool`, and reads the replies in [the interface's snapshot](../AGENTS.md#checking-the-interface), where the console's rows are. To check a mechanic with no window, [a scenario](./scenarios.md) is quicker.

## Adding a command

What changes a city is a `CityCommand`, with a line of its own that logs and regions share, and a case in `isCheat` if no play could do it. What only the console does is a case of `ConsoleLine`, in the core, carried out by `CityConsole`, in the client. Add a `help` line to `_31_console.cst`, and a row here.
