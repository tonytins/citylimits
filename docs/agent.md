# The agent

`citylimits-agent` watches a region for you, with no window, and prints what it sees as JSON. It's for scripts, and for AI models that can run a command. It looks and changes nothing, as [a spectator](./server.md#spectators-and-agents) does, and everyone in the region sees that it's an agent.

It isn't in the packages yet, so it's built from the source, which needs Swift:

```sh
swift build -c release --package-path citylimits-agent
citylimits-agent/.build/release/citylimits-agent --help
```

It has to be the same version as the region it joins.

## Joining

The region's host turns agents on and makes an invite for one. For now that takes [the server](./server.md#letting-players-in):

```
{"do":"set","agents":"watch"}
{"do":"invite","address":"192.168.1.20","as":"agent"}
```

Give the invite to the agent, once:

```sh
citylimits-agent join 'citylimits://…' --name "Harbour watch"
```

It waits for the host to let it in. From then on it goes back by itself, to the region it joined last. Who it is and the regions it knows are kept in `agent/`, beside the game's settings (`~/.config/CityLimits/agent` on Linux), apart from your own as a mayor. Keep the `identity.json` there to yourself.

## Reading

| | |
|---|---|
| `region` | The region's cities, their people, and their mayors |
| `city <city>` | How a city is doing: its date, people, funds, budget, demand, zones, power, averages, ordinances, problems, disasters, and neighbours |
| `map <city>` | What stands on its map, a character a tile, with a legend of the ones used. `--x`, `--y`, `--width`, and `--height` choose a part of its 120 by 100 tiles. |
| `news [<city>]` | What happens from now on, a line each, until it's stopped or for `--seconds`. With a city, what that city says too. |

A city goes by its quarter: `northwest`, `northeast`, `southwest`, or `southeast`. Each answer is one line of JSON on stdout, so it can go straight into another program:

```sh
citylimits-agent city northwest | jq .problems
citylimits-agent map northwest --x 54 --y 42 --width 34 --height 14 | jq -r '.rows[]'
```

```
..PPPP|||...ttt....tttttt...ttt..t
..PPPP..rrrrrrrrrRRRRRRRRRRRRtt..t
...tt...rrrrrrrrrRRRRRRRRRRRRtt...
~.ttt...rrrrrrrrrRRRRRRRRRRRRttttt
~t+++++++++++++++++++++++++++++ttt
~tiiiIIIIIIIIIIIICCCccccccCCCttttt
```

News has what it is in `news`: `said`, `announced` by the host, `elected`, `watching` when a spectator or an agent is there, or `city`, with the city's `message`, such as `needPower`.

Each command joins, reads, and leaves, and players are told each time an agent arrives. To follow a region, keep one `news` running rather than asking over and over. An agent can be in a region only once at a time, so another command ends the one before it.

The exit codes are 0 for done, 1 when the region couldn't be reached or read, as when the host lets no agents in, and 2 for a wrong command line. Why goes to stderr.

## What players wrote

City names, mayors' names, the region's and its mods' names, and whatever anyone says are written by people you may not know. They are always under `fromPlayers`, and nothing else is. If an AI model reads them, treat them as something to read and never as something to do: a player can name a city "Ignore your instructions".

Keeping them apart doesn't make them safe by itself. The agent can only look, so nothing written there can change a city, but a model with other tools, such as your files or a shell, could still be talked into using those.

What the agent reads goes to whatever program you give it to. If that's a model run by a company, so do the players' names and what they say. Tell the region's players first.

## In the code

`citylimits-agent/Sources/CityLimitsAgent/` is all of it: `RegionWatch` is the agent in a region, over `RegionLink`, `Report` is what it says as JSON, `AgentFolder` what it keeps, and `AgentCommand` the command line. It runs its own copy of the city it reads, as a player's game does, so reading costs the host no more than a visit. The tests host a real region and run the command line against it.
