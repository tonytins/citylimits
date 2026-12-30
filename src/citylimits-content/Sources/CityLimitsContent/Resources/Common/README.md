# The base game's files

What's in CityLimits' city, kept the way a mod is: a folder for each part of it, with its numbers in XML, its art
in `art/`, and its words in `english.dir/`. The game reads them with the same code that reads mods.

| Folder | What's in it |
| --- | --- |
| `zones/` | what homes, shops, and industry cost, and how many people each building holds |
| `infrastructure/` | roads, rail, power lines, parks, and the bulldozer |
| `power/` | the power plants |
| `services/` | the fire and police stations |
| `facilities/` | the stadium, the seaport, and the airport |
| `economy/` | the starting funds, taxes, the lenders, and the tax cut residents ask for |
| `ordinances/` | the ordinances, and what residents have to put up with before they ask for one |
| `petitioners/` | who brings the residents' petitions, and what they say |
| `neighbours/` | the towns that can be next door, how each deals, and what its mayor says |
| `advisors/` | the advisors, their portraits, and what they raise |
| `tpaw/` | Draxon Tigerpaw, his warehouse, and its deal |
| `solar-panels/` | the solar panel |
| `news/` | what the news ticker says, and when |

They're read in that order.

## Changing something

Copy a folder into the `Mods` folder, keep its name, and change the copy. It goes over the game's own, stays when the
game updates, and can be switched off in the settings like any mod. It only counts for what's different in it, and
anything taken out of it stays as the game has it, except lines for the ticker, which it replaces.

The copy of these files in the game's settings folder, `common/`, is written again with each new version, so a change
made there is lost with the next one.

[Making a mod](https://github.com/tonytins/citylimits/blob/main/docs/modding/README.md) says what each file can hold.

## Licence

The advisors' portraits and the drawing of the solar panel are CityLimits' own, under
[CC0 1.0](https://creativecommons.org/publicdomain/zero/1.0/): use them for anything. The rest is under the GPL, version 3,
as the game is, and so is the drawing of the warehouse, which is made from Micropolis' art: its industrial building at tiles
675 to 683, with the smokestacks and vents painted out and skylights put in.
