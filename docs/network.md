# Playing over a network

> **Online play is a beta.** It has been tried with several games on one computer, over slowed and broken connections, and not yet between two computers.

This is the protocol a player and a region's host talk over: who each is, the invite that brings them together, the lines that begin a connection and seal the rest, and what's said inside the seal. [The server](./server.md) speaks the host's side. The game speaks the player's, and the host's, from Online on its main menu.

What the seal is for: nobody on the way can read what's sent, change it without its being noticed, or pass for either side. There are no certificates and no central server to trust. The code is `src/citylimits-network/Sources/CityLimitsNetwork/`, over Apple's swift-crypto.

Nobody outside the project has reviewed it. The parts are standard and the handshake is a published one, but putting them together is ours.

## Key exchanges

| Name | What it is | Public key | Locked secret |
|---|---|---:|---:|
| `hybrid` | X-Wing, [draft-connolly-cfrg-xwing-kem](https://datatracker.ietf.org/doc/draft-connolly-cfrg-xwing-kem/): X25519 and ML-KEM-768 | 1,216 bytes | 1,120 bytes |
| `classical` | X25519 alone | 32 bytes | 32 bytes |

Either way, anyone can make a secret and lock it to a public key, and only that key's private half opens it. The hybrid holds while either of its halves does, so a recording made today stays shut to a future quantum computer unless ML-KEM is broken too. X-Wing is still a draft; a change to it would make a new `hybrid` under a new protocol version.

Linux always has the hybrid. A Mac has it from macOS 26, and before that uses `classical`.

In `classical`, the side locking a secret makes an X25519 key for the occasion, and its public half is the locked secret. The secret is 32 bytes of HKDF-SHA-256, with no salt, over the X25519 result, with the info `citylimits/1 x25519`, then the locked secret, then the public key.

## Identities

A player and a host each have an identity, made once and kept in a file only they can read: an X25519 key, and an X-Wing key if their system has it. Each is kept as its 32-byte seed. The file never leaves the computer. Whoever has a copy can pass for its owner, and an identity that's lost can't be made again.

A **fingerprint** names an identity: SHA-256 of the ASCII text `citylimits/1 identity `, with its last space, then the X25519 public key, then the X-Wing one if there is one. It covers both, so a hybrid key can't be taken out on the way unnoticed.

An identity made on a Mac older than macOS 26 stays classical after the Mac is updated. Giving it a hybrid key would make it another identity.

## Invites

```
citylimits://<address>:<port>/1/<hybrid or classical>/<fingerprint>/<code>
```

The fingerprint is the host's, 64 hexadecimal digits, and is what keeps anyone from passing for the host. The code is 16 random bytes as 32 digits. An IPv6 address goes in brackets. An invite is as private as the way it's sent: whoever reads it first can use its code, which is why the host is still asked whether to trust them.

## The handshake

Lines are UTF-8 text ending with `\n`, at most 8,192 bytes without it. Four begin a connection:

| | Line | What its base64 holds |
|---|---|---|
| 1 | player: `hello citylimits/1 <hybrid or classical> <base64>` | `e` |
| 2 | host: `shake <base64>` | `ekem`, `s` |
| 3 | player: `shake <base64>` | `skem`, `s` |
| 4 | host: `shake <base64>` | `skem` |

It's `pqXX` from [Post-Quantum Noise](https://eprint.iacr.org/2022/539), by Yawning Angel, Benjamin Dowling, Andreas Hülsing, Peter Schwabe, and Florian Weber, which replaces the Diffie-Hellman of the [Noise protocol](https://noiseprotocol.org/noise.html)'s XX with locked secrets:

- `e` is a public key the player made for this connection.
- `ekem` is a secret locked to it, in the clear. The secret then goes into the state with Noise's `MixKey`.
- `s` is the sender's public identity, X25519 key then X-Wing key, sealed with `EncryptAndHash`.
- `skem` is a secret locked to the other side's identity key of the chosen kind, its bytes sealed with `EncryptAndHash`. Then the secret goes in with `MixKey`.
- Each line ends with an empty payload, as Noise has it: nothing in line 1, and a 16-byte tag in the others.

The rest is Noise's, revision 34. The name is `Noise_pqXX_XWing_ChaChaPoly_SHA256`, or `Noise_pqXX_25519_ChaChaPoly_SHA256`, and the prologue `citylimits/1 hybrid` or `citylimits/1 classical`.

What each side makes sure of:

- **The player** checks the host's identity against the fingerprint from the invite, or the one remembered, before sending anything of their own. That the host can write line 4 shows it has the private key.
- **The host** is sure of the player once their first sealed line opens, and takes nothing they say as theirs before that.
- **Neither is talked down.** The player uses the hybrid when both can. If the host's identity has a hybrid key after an invite that said `classical`, the player stops, and the host does the same for a player who has one and didn't use it. A host can also turn away anyone without it.

The throwaway key gives forward secrecy: someone who later gets both sides' identities still can't open a conversation they recorded.

## Sealed lines

Every line after those is `sealed <base64>`, in both directions: the line's text, sealed with ChaCha20-Poly1305 and followed by its 16-byte tag. A line has no line break in it and is at most 8,192 bytes before it's sealed, or 10,951 after.

The two keys come from Noise's `Split`: the first for the player's lines, the second for the host's. The nonce is four zero bytes, then how many lines went that way before, as a little-endian 64-bit number. It isn't sent, so a line that's dropped, repeated, moved, or changed doesn't open. The first that doesn't ends the connection.

What an onlooker still sees: the two addresses, when lines are sent and how long they are, and which key exchange is used.

## Inside the seal

The host has the final word. It checks each command, gives it the step it runs at, and sends it out. The player runs their own copy of the city from those commands, as the same city and the same commands always come out the same. A player has one city open at a time. It's sent whole when it's opened, and not again unless the copy drifts. Visiting another mayor's city is opening it, and going home is opening one's own again.

A line is words parted by single spaces, and the last part, such as a name, may have spaces in it. Steps and numbers are from 0 to 2,147,483,647. An empty line only says that its sender is still there. Either side says something at least every 10 seconds, and gives up on the other after 30 of silence.

The player says:

| Line | |
|---|---|
| `join <version> <person or agent> <code or -> <name>` | Always the first. The version is CityLimits' `major.minor.patch`. A program that joins by itself, such as one for an AI model, says `agent`. The code is the invite's, or `-` from a player the host already trusts. The name is 1 to 32 characters. |
| `fetch <file>` | Asks for an art file that the rules name and the player doesn't have |
| `found <number> <quarter> <name>` | Founds the player's city in a quarter of [the region's land](./server.md#the-land) that has none: `northwest`, `northeast`, `southwest`, or `southeast`, and in a region of nine, also `north`, `west`, `middle`, `east`, or `south` |
| `open <number> <city>` | Asks for any city in the region, the player's own or another's, and for what happens to it from then on. It takes the place of the city that was open. |
| `close` | Closes the open city, so nothing more comes of it. It has no number and no answer. |
| `do <number> <command>` | Asks for one of [the commands](./server.md#lines) |
| `say <number> <text>` | Says something to everyone in the region: one line, of 1 to 200 characters and at most 800 bytes |
| `look <number>` | Asks how every city in the region looks just now |
| `press <number> <mod> <button>` | Presses a button in [a mod's window](./modding/scripts.md#a-window) in the player's own city, which has to be the one that's open, by the mod's id and the button's |
| `bye` | Leaves |

The numbers are the player's own, and come back in the answer.

The host says:

| Line | |
|---|---|
| `wait` | The host is being asked whether to trust the player |
| `rules <bytes>` | What the region runs on, as [its rules file](./server.md#the-regions-rules). The bytes follow as `data`. It's the first thing a player who's in is told. |
| `art <file> <bytes>` | A file that was asked for. The bytes follow as `data`. |
| `noart <file>` | The host doesn't have that file, or has sent it on this connection already |
| `land <seed> <bytes> <region's name>` | The region's land, what it grew from, and what the region is called. The bytes follow as `data`: [`land.txt`](./server.md#the-regions-folder) as the host keeps it, or would for a region that grows its land each time, 48,200 of them for four cities, or 108,300 for nine. A player's game takes no other number, and no city on a quarter the land doesn't have. It comes before `welcome` and before any art. |
| `settled <quarter> <city's name>` | That quarter has a city, by that name. One comes for each before `welcome`, and again for a city that's new or renamed. |
| `sight <quarter> <people> <whole or count> <here, away, or none> <mayor's name>` | How a city looks, one for each after a `look`: its population, and whether its mayor is in the region. With `none`, no name follows. The first time in a connection it's `whole`, and a `picture` follows. After that it's how many tiles have changed since the last one, which follow as `tiles`, or `whole` again when that's less to send. |
| `tiles <base64>` | Tiles of that city that have changed, three bytes for each: its place, row by row from the north-west and the higher byte first, and then what stands on it, as `picture` has it. Up to 2,046 in a line. |
| `picture <base64>` | What stands on that city, a byte for each of its 12,000 tiles, row by row from the north-west, up to 6,138 in a line. 0 to 3 are grass, water, trees, and rubble with nothing built there. From 4 on it's what is built, in the order `TileUse` lists them after `none`. |
| `welcome <role> <city or ->` | The player is in, as a `mayor`, a `spectator`, or an `agent`. A city goes by its quarter. The city is their own, if they've founded it. |
| `speed <paused, normal, fast, or superFast>` | How fast the clock goes |
| `founded <city>` | The player's city is there |
| `city <city> <step> <save bytes> <log bytes>` | A city that was asked for, at the step it's at. Its last save and its log follow. |
| `data <base64>` | The next of the bytes of rules, art, or a city, up to 6,138 of them |
| `took <number>` | What was asked is done |
| `refused <number> <reason>` | It isn't, and nothing changed |
| `at <step> <command>` | The open city took a command at that step |
| `check <step> <checksum>` | The open city's checksum at that step, once a month |
| `run <step>` | The clock has come to that step, and the city with it |
| `watching <role> <name>` | A `spectator` or an `agent` is here. It comes when they arrive, and to a newcomer for each who's here already. |
| `said <role> <length> <name> <text>` | A player said that, this one included. The length is the name's, in bytes, as a name may have spaces. |
| `announced <text>` | The host said that |
| `elected <length> <name> <city's name>` | The host gave that city to that player. If it's this one, a `welcome` with the city follows. |
| `cheated <city> <command>` | The host used [a cheat](./console.md#cheats) in that city, such as `cheated northwest funds 50000` |
| `scriptcheated <city> <mod> <command>` | A mod's script used one there, such as `scriptcheated northwest thrift funds 50000`, with the mod by its id. It comes the first time for each mod and city since the region opened, and to a newcomer for each so far. |
| `headline <city> <mod> <text>` | A mod's script in the open city has a headline, up to 200 characters. A city sends the latest 16 at most each time the host's clock moves. |
| `window <city> <mod> <JSON or none>` | What a mod's window in the player's own city shows from now on, or that it's gone: `{"title": "Film Office", "text": "", "figures": [{"label": "Fees", "value": "$1,200"}], "buttons": [{"id": "invite", "text": "Invite a Crew", "enabled": true}]}`. A `from`, added in 1.0.607, is who's speaking, by a petitioner's or an advisor's id. The windows there are come after the city does, and only to its mayor. A line that has more than [a window can](./modding/scripts.md#a-window) ends the connection. |
| `no <reason>` | Ends the connection |

A command's `at` comes before its `took`. A player runs the city up to the last `run`, and does each `at` and `check` once the copy is at its step, in the order they came. A joining player does the same with the log, which is written as [the server keeps it](./server.md#the-regions-folder). If a checksum differs, the player opens the city again. If a fresh copy can't follow its own log, the two computers don't play alike, and the player leaves.

The reasons to end a connection:

| Reason | |
|---|---|
| `version <the host's>` | The player's CityLimits is another version |
| `hybrid` | The host wants the hybrid key exchange, which theirs isn't |
| `invite` | The host doesn't know them, and no invite they have works |
| `role` | The invite is for an agent and a person used it, or the other way round |
| `agents` | The host lets no agents in |
| `name` | Their name isn't one |
| `busy` | Too many are connected or waiting |
| `denied`, `removed` | The host said no, or doesn't trust them any more |
| `replaced` | The same player connected again |
| `silent`, `garbled` | They went quiet, or said something that isn't in the protocol |
| `closing` | The host has stopped |

A later version may have others, so a reason a player doesn't know still ends the connection. A host may say `no` before the seal, for a protocol version or a key exchange it won't have. Anyone on the way could have written that one, so it's a hint to show and nothing to act on.

### Rules and art

Each player runs their own copy of a city, so they have to run it on the region's rules, whatever mods they have. The host sends the rules whole every time, as they're a few kilobytes. A player who can't use them leaves. They name the mods' scripts by hash too, but the host runs those and never sends them: what they do comes as commands, with an `at` like anyone's.

Art is named in the rules by its SHA-256 hash, so a player asks only for what isn't in their cache, at most 8 files at a time. They come in the order they were asked for, and before the player opens a city. A file that comes whole is kept, so after a break only the rest is fetched. One that the host doesn't have, or that doesn't match its hash, is done without, and those zones look like their core zone.

The player takes nothing over the limits, 1 MB for the rules and for each file and 16 MB of art in all, and no file that isn't a PNG of at most 512 by 512 pixels. The host's names for its files are never sent, and what's fetched goes by its hash in `~/.cache/CityLimits/art`, or a `cache` folder beside a portable game. That's apart from the player's own mods and can be deleted at any time. Past 64 MB, what went unused longest goes first.

### What a host makes sure of

- A stranger without an invite that works is told only that, and not the version. The rules and their art go only to players who are in.
- A code belongs to the first player to use it. They can come back with it while they wait, and nobody else can.
- Everyone in the region may see each city from above, with its name, its people, and its mayor. Anyone who's in may also open it, and then has a whole copy of it, with its funds, its taxes, and its news.
- A player changes only the city that's theirs, which they founded or were given, and only while it's the one they have open. Which disasters may strike is the host's to set, and none strike a city whose mayor is away or visiting another. The region alone says who's next door, with `nextdoor <side> <people> <what joins them> <name>`, or `nextdoor <side> none`. What joins them is `none`, or `road`, `rail`, and `power` with commas between. It alone says what money has arrived, with `receive <side> <total>`. A player sends some with `send <side> <total>`, where the total is everything sent there so far, so the same line twice sends it once. Players agree on power with [`power`](./server.md#power-contracts), and the region tells each city the rest with `power <side>` and one of these: `asked <offer>` or `asked none`, `declined`, `agreed <number> <offer>`, `broken <number>`, `bill <month> <tiles>` for the buyer, and `supply <tiles> <paid in all>` for the seller.
- One player can ask for about 20 commands a second, and a burst of 60. Founding, opening, or looking at cities, or saying something, counts as ten. Past that the answer is `refused <number> tooFast`. Pressing a button counts as one, and one that isn't there, or can't be pressed, is `refused <number> noButton`.
- A spectator has no city. They may open and look at any, and talk, and a command or a founding from them is refused. The clock runs only while a mayor is there.
- An agent is a spectator that says it's a program, and it's let in only with an agent's invite, while the host allows agents. It may talk only if the host allows that too: a line every 10 seconds, the first of them 10 seconds after it comes. Everyone is told that it's an agent, from what it was let in as and not from its name. A program that claims to be a person can't be told from one, so who gets an invite is still the host's to judge.
- What's said goes to the players who are in, not to those still waiting. A name in it is only what its player calls themselves.
- At most 32 are connected, 8 of them waiting for up to 10 minutes. The handshake has 10 seconds.

## Recorded conversations

`src/citylimits-network/Tests/CityLimitsNetworkTests/Conversations/` has a whole conversation of each kind, which both sides play again in the tests. In each file:

- `!` is something that was random or secret: `player` and `host` their identities' seeds, `once` the seed of the player's throwaway key, and each `lock` a locked secret, then the secret, in the order they were made.
- `>` is a line the player sent, and `<` one the host did.
- `=` is what's inside the sealed line after it.

They were recorded on a Mac, so on Linux they check swift-crypto's own cryptography against Apple's. `check.py` beside them reads them with none of CityLimits' code, to check that they are what this page says.
