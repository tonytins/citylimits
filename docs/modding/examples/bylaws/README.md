# Bylaws, an example mod

Adds two ordinances to CityLimits, bike lanes and a night market, and has residents ask for a neighbourhood watch sooner. It's small on purpose: copy it and change it to make a mod of your own.

```text
bylaws/
  mod.xml                         who the mod is
  ordinances.xml                  the ordinances, and when residents ask for them
  english.dir/_1_ordinances.cst   the words for two of them
```

## Trying it

Copy the whole `bylaws` folder into your [`Mods` folder](../../README.md#installing-a-mod) and start the game. In a new city, click the city's name and open Ordinances, then scroll down for the two new ones. Pointing at one shows what it does. Bike lanes have a button beside them, which opens the levels to pick from: painted, behind a kerb, or whole streets.

Once a city has 2,000 people, its residents ask for an ordinance on the news ticker when they have a reason to:

| Ordinance | When they ask |
|---|---|
| Bike lanes | Pollution is above 40 |
| Night market | Commercial demand is below -200 |
| Neighbourhood watch | Crime is above 70, where the game waits for 100 |

Challenges run on the base game, so the mod isn't in them. Remove it later and your saved cities keep its ordinances, switched off, until it's back.

## Making it yours

1. Rename the folder, and give `mod.xml` the same name as its `id`.
2. In `ordinances.xml`, give each ordinance an `id` of your own, then change its name, its money, and its effects. [Tuning mods](../../tuning.md#ordinances) lists what you can set.
3. Give it [levels](../../tuning.md#levels), as the bike lanes have, or take out `<levels>` for an ordinance that's only on or off, like the night market.
4. Choose [when residents ask for it](../../tuning.md#when-residents-ask-for-one), or take out its `<petition>` and nobody will.
5. Write [its words](../../tuning.md#its-words), in the table or beside its numbers. The night market has them in the XML and the bike lanes in the table, so you can see both. If you change an `id`, change it in the table too, or the mod is skipped.

The numbers are a starting point, not a balanced design.
