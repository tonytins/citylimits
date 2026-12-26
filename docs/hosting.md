# Hosting a region

> **Online play is a beta.** It has been tried with several games on one computer, over slowed and broken connections, and not yet between two computers. [Back up](#keep-it-safe) a region you care about.

A region is four or nine cities on one land, and as many mayors, you among them. One of you hosts: the region runs on your computer, your friends connect to it, and there's no account and no server of ours in between. This page is how to host, how friends reach you, and what to do when they can't.

For the server's commands and the region's folder see [The server](./server.md), and for how a connection is sealed, [Playing over a network](./network.md).

## Before you start

- **Everyone runs the same version** of CityLimits, down to the last number. It's in the corner of the main menu.
- **The region is open while you host it.** Closing the game closes it, and nobody's city moves until you open it again.
- **It takes little of your connection**: under 1 KB a second for each mayor at play, and a little more when they join or look at the neighbours map. Mods with a lot of art add to a mayor's first join: up to 16 MB, once.

## Its mods

A region takes the mods installed on your computer when it begins, or the first time you open it in 0.7.140 or later, and keeps them. Changing yours later doesn't change the region, so you can play other cities with other mods. Your friends needn't install anything: their game gets the region's rules and art from yours when they join. Their own mods have no part in your region, and nothing is put in their Mods folder. A mod's [script](./modding/scripts.md#in-a-region) runs on your computer, for every city in the region. The art is kept for next time in `~/.cache/CityLimits/art`, which can be deleted whenever they like.

To give the region the mods you have now:

1. Close it, and on the main menu choose **Online**.
2. Pick the region and press **Mods**. It lists what the region runs on, who made each, and what you have.
3. Press **Use My Mods**. It takes those you have switched on, with their scripts if **Scripts** is on in Settings, and the prices and balance of your version with them.

Zones from a mod the region loses play as ordinary ones until it's back. It can't change while a city is in a disaster.

While a region is open, **Mods** shows what it runs on: in the host's window, and for everyone else in the menu Escape opens.

## Open it

1. On the main menu, choose **Online**, and give your name.
2. Pick one of your own regions, which say `yours`, and press **Host**. Leave the port at 4321 unless something else uses it.

For a new one, press **New Region**, name it, and choose whether it has room for 4 or 9 cities. Its land comes next: choose where the sea is and what's in the middle, paint on it, or press Generate until you like it. The lines on it are the borders between its cities. Neither the land nor the room can be changed once the region begins, which is when you press **Accept**.

If you've played the region alone, as CityLimits before 0.9.703 could, its cities may be at different dates. The game asks before it brings them together: the ones behind run up to the latest with no mayor and no disasters, and the region as it was stays in your list as `(offline)`.

You go straight in, and the region is open while you play. If you have no city there, pick an empty quarter and found one, and friends can join whenever they like.

The host's window opens beside your city. **Players** has who's in the region and the invites, and **Rules** how it runs. Its button is at the left end of the tool strip, beside the Neighbours map's, and puts it away and brings it back.

To host without playing, choose **Leave the Region** where you'd pick a quarter. The host's window stays, your place among the mayors is free for somebody else, and **Play Here Too** takes you back in. When there's a mayor for every city already, you get that window from the start.

## Let a friend in

1. On **Players** in the host's window, check the address beside **Copy an Invite**, which is where players reach you. It starts as your address on your own network, and [the next section](#how-friends-reach-you) says what to put there for a friend elsewhere.
2. Press **Copy an Invite** and send it to them, somewhere private. An invite is for one person, so make one each.
3. They choose **Online** on the main menu, give a name, paste it on the **Invite** tab, and press **Join**.
4. Their name shows up in your list. Pick it, and compare the key under the list with the one on their screen, over a call or a chat you trust. If they match, press **Let In**.

Comparing keys is worth the few seconds: whoever reads an invite first can use it, and can call themselves anything. The key can't be faked.

Your friend picks an empty quarter and founds a city. From then on they come back from **Regions** in Online, with no invite.

## Spectators and agents

Someone can come to watch. Over the address, choose who the next invite is for:

- **Mayor**: someone who plays.
- **Spectator**: they look at every city and chat, and change nothing. There's room for 8, beside the mayors.
- **Agent**: a program that watches, such as [one for an AI model](./agent.md). There's room for 4.

A spectator joins as anyone does, from Online. To play later they need a mayor's invite.

Agents stay out until you say otherwise. **Agents may**, on **Rules**, has the choice for all of them: **Stay Out**, **Watch**, or **Watch, Chat**. What an agent sees and hears, it may pass on to whoever runs it, and from there to a company whose AI it is, so ask your players first. Choosing **Stay Out** again sends away any who are there.

Everyone can tell who's who. A bust goes before the name of anyone who plays or watches, and a robot before an agent's, in your list, the chat, and the news. The game leaves those icons out of names and messages, so nobody can write one themselves.

## How friends reach you

| Your friend is | Write as your address | You need |
|---|---|---|
| In the same house | The one that's already there | Nothing, or [a hole in your firewall](#your-own-firewall) |
| On the same VPN | Your address on the VPN | A VPN you're both on |
| Anywhere else | Your public address | [A forwarded port](#forwarding-a-port) |

CityLimits runs no relay, so one of these has to work.

An invite holds the address it was made with. Change the address before you copy one, and make a new one if it was wrong.

### Over a VPN

A VPN such as Tailscale, ZeroTier, or WireGuard puts your computers on a network of their own. It's the easiest way in from outside: there's nothing to change on your router, and the port isn't open to everyone. Once you're both on it, write the address it gave *your* computer.

### Forwarding a port

This tells your router to pass a port on to your computer.

1. Find your computer's address on your network. It's the one the host's window starts with, such as `192.168.1.20`. If the router can, have it always give your computer that one.
2. On the router's page, look for port forwarding. Forward **TCP** port 4321 to that address, port 4321.
3. Find your public address, which the router shows as its internet or WAN address. Write it in the host's window, or a name that leads to it if you have one.
4. If the router takes another port from outside, such as 5000, write that one beside the address. It only goes in the invite, and the region stays on the port it opened.

Have a friend try it rather than trying from your own network: many routers won't take you back in by your public address.

**If your router's address isn't your public one**, your provider shares one address among many homes. Compare the router's WAN address with what a "what's my IP" site says. When they differ, or the router's begins with 100.64 to 100.127, forwarding can't work. Use a VPN, or ask your provider for an address of your own.

A public address can change. When it does, send each friend a new invite with the new one. They're still trusted and keep their city, so there's nobody to let in again.

### Your own firewall

If a friend on your own network can't reach you, your computer may be turning them away. On Linux, allow the port in whichever firewall it has:

```sh
sudo ufw allow 4321/tcp                                                        # Ubuntu and its relatives
sudo firewall-cmd --permanent --add-port=4321/tcp && sudo firewall-cmd --reload   # Fedora and its relatives
```

## While it's open

- **The clock** runs at your speed while anyone's there, and stops when the last mayor leaves.
- **A neighbour's offer** waits two minutes for its mayor at any speed, and longer while they're away.
- **Disasters** only strike a city while its mayor is in it. Cities whose mayors are away or visiting go on without.
- **A mayor who's gone for good**, or who lost their key, leaves a city behind. Pick someone without one and press **Elect Mayor...** to give it to them.
- **Remove** stops trusting someone. Their city stays, and they need a new invite to come back.
- **Stronger encryption only**, on **Rules**, turns away Macs older than macOS 26, whose connections have no protection against a future quantum computer.

A mayor is known by a key kept on their computer, `identity.json` beside the game's settings (`~/.config/CityLimits` on Linux). On another computer they're someone else, and need an invite and an election.

## Keep it safe

- **Back it up** by closing the region and copying its folder, in `Documents/CityLimits/Regions`. If the computer or the game stops without warning, the region still opens with everything everyone did.
- **Never share the folder whole.** `identity.json` in it is the region's own key, and whoever has it can pass for you. Leave it out of a copy you give away.
- **Update together.** Close the region while no city is in a disaster, so every city is saved, then everyone updates. A region from 0.7 has to be [moved](./saving.md#cities-from-06-and-07) before 0.8 opens it.

## With no window

`citylimits-server` hosts the same folder without the game, as on a computer that's always on. It isn't in the packages yet, so it's built from the source, which needs Swift:

```sh
swift build -c release --package-path src/citylimits-server
src/citylimits-server/.build/release/citylimits-server ~/Documents/CityLimits/Regions/Kanagawa --listen 4321
```

Close the region in the game first: only one can have it open. It keeps its mayors, its invites, and its key, so your friends need new invites only if its address changes.

It takes lines of JSON where the game has buttons. These three let a friend in:

```
{"do":"invite","address":"192.168.1.20"}
{"do":"players"}
{"do":"trust","player":"<the fingerprint of whoever is waiting>"}
```

Their key is the first 16 digits of the fingerprint. Run it in `tmux` or `screen` to come back to it later, and stop it with `{"do":"stop"}` or Ctrl+C. [The server](./server.md#letting-players-in) has the rest.

## When someone can't get in

| They see | What it is |
|---|---|
| Nobody answered at... | The region isn't open, the address or port is wrong, or a firewall or router is in the way. Try [the table above](#how-friends-reach-you) from the top. |
| Waiting for the host to let you in | They've reached you. Let them in from the host's window within 10 minutes, or they have to try again. |
| The region runs CityLimits... | One of you needs to update. |
| The invite has been used, or the host doesn't know you | Send a new invite. |
| The host isn't the one expected | Whatever answered at that address isn't your region. Check the address, and send a new invite if you've made the region again or lost its `identity.json`. |
| Fetching the region's rules, for a while | The region's mods have a lot of art, and it's the first time they've joined since it changed. If the connection breaks, it goes on with what's left. |
| The host's rules can't be used | Your region's `rules.xml` is damaged, or was changed by hand. Put back a copy from a backup. |
| An icon or a zone's drawings are missing | Your region has lost a file of its art, and the zones look like ordinary ones. Close it and [give it your mods](#its-mods) again. |
| The invite is for an agent, and this isn't one | Copy them an invite with Mayor or Spectator chosen. |
| The host has closed the region | They can press Try Again once it's open. |
| The connection broke. Trying again | Nothing to do. The game goes on trying, and picks the city up where the region has it. |

In the host's window, "The region isn't open" with a port already in use means another program has it, or another CityLimits. Choose another port, and send new invites with it.
