# Parks Advisor, an example mod

Adds an advisor to CityLimits: Moss, a tortoise who looks after the parks. It's small on purpose: copy it and change it to make a mod of your own.

```text
parks-advisor/
  mod.xml        who the mod is
  advisors.xml   who Moss is, and what Moss has to say
  art/moss.png   the portrait
```

## Trying it

Copy the whole `parks-advisor` folder into your [`Mods` folder](../../README.md#installing-a-mod) and start the game. Open a city, then Meet, the people button at the right end of the tools. Moss is after the game's advisors; pick the portrait for an introduction.

Moss asks to be heard on the news ticker when one of these has lasted half a minute:

| Topic | When |
|---|---|
| `greenery`, the mod's own | Crime is above 60, in a city of 2,000 people |
| `cleanAir`, taken over from Ciara Diamond | As in the game: pollution is below 50, in a city of 5,000 |

When residents have a petition, open it from Meet and choose Ask an Advisor, then Next Advisor until it's Moss, to hear what a tortoise makes of it.

Advisors change nothing in a city, so you can add the mod to one you have, or remove it, whenever you like. Open the city again for the change to show. The game says it may play differently, as it does whenever a city's mods change, but with this one it won't.

## Making it yours

1. Rename the folder, and give `mod.xml` the same name as its `id`.
2. In `advisors.xml`, give the advisor an `id` of your own, then a name, a role, and an introduction. Give each topic's `advisor` the same `id`.
3. Choose what they talk about, and when, and what they think of ordinances. [Tuning mods](../../tuning.md#advisors) lists the game's topics, what a topic can wait for, and the placeholders its words can use.
4. Draw over `art/moss.png`, or leave out `portrait`, and they're a silhouette until you have one.

Say only what's so: the figures are the city's own, and players act on them.

## Licence

The portrait was drawn for this example, and is in the public domain under [CC0 1.0](https://creativecommons.org/publicdomain/zero/1.0/), as CityLimits' own art is, so use it however you like. It's a stand-in.
