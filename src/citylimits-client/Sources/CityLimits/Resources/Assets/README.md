# Assets

The images the game loads at startup. They are copied to the output folder
beside the executable, so the game finds them at run time.

```text
tiles.png            the sheet that holds every kind of ground, 256 by 960
tools/               the icon of each tool in its row or on the building shelf, and beside each its highlighted
                     version, named with "hi" (icqryhi.png), drawn while the tool is held
tools/icqry.png      query
tools/icroad.png     road
tools/icres.png      residential
tools/iccom.png      commercial
tools/icind.png      industrial
tools/icbulldozer.png bulldozer
tools/iccoal.png     coal power plant
tools/icnuc.png      nuclear power plant
tools/icwire.png     power line
tools/icfire.png     fire station
tools/icpol.png      police station
tools/icpark.png     park
tools/icrail.png     rail
tools/icstad.png     stadium
tools/icseap.png     seaport
tools/icairp.png     airport
groups/              the round buttons' icons, white, which the game tints: query, bulldozer, data
                     (the data views), neighbours (their map), milestones, hosting (the host's window),
                     meet (the advisors), camera (photos), album (their album), budget, and
                     the groups, lines, zones, and buildings
tower.png            the main menu's tower
fnn-helicopter.png   FNN's helicopter on the main menu, without its rotors' blades, which the game draws
sprites/obj1-0.png   the train running north or south; obj1-1 east or west, obj1-2 turning
                     between north and west, obj1-3 between north and east, obj1-4 in a tunnel
sprites/obj3-0.png   the plane heading north; obj3-1 to obj3-7 the next headings clockwise, and
                     obj3-8 to obj3-10 taking off
sprites/obj2-0.png   the helicopter heading north; obj2-1 to obj2-7 the next headings clockwise
sprites/obj4-0.png   the ship heading north; obj4-1 to obj4-7 the next headings clockwise
sprites/obj5-0.png   the monster walking northeast, obj5-0 to obj5-2; obj5-3 to obj5-11 southeast,
                     southwest, and northwest; obj5-12 to obj5-15 turning, facing north,
                     east, south, and west
sprites/obj6-0.png   the tornado; obj6-1 and obj6-2 the rest of its spin
```

## The advisors and the buildings

The advisors' portraits and the drawings of the buildings the game adds to the engine's own aren't here. They're with the
rest of what they're of, in the [base game's folders](../../../../../citylimits-content/Sources/CityLimitsContent/Resources/Common/README.md),
where a mod would have them: `advisors/art/`, `tpaw/art/`, and `solar-panels/art/`.

A portrait is 100 by 100 pixels, pixel art at twice its size. The Meet window draws them at 54 by 68, smoothed, with about a
tenth cut from each side. An advisor with no portrait has a plain silhouette. A building is 48 by 48 for its 3 by 3 tiles, or 32
by 32 for 2 by 2. One without a drawing is drawn as a hospital, or as the solar panel when it's 2 by 2 too.

## The tile sheet

`tiles.png` holds 16 by 16 pixel tiles, sixteen across and sixty down. A tile
is found by its index: the tile at index *n* is at column *n* mod 16 and row
*n* divided by 16. `MicropolisTiles`, in the core's `World/`, holds the indices CityLimits uses,
and `Rendering/TileAtlas.swift` the frames of what moves:

| Ground | Tile index | What it looks like        |
| ------ | ---------- | ------------------------- |
| Grass  | 0          | clear ground              |
| Water  | 2          | open water                |
| Trees  | 37         | woods, trees on every side |

Water and trees are drawn from the sides of them with the same ground
beside them, which `TerrainEdges.SidesAt` reads from the map; the edge of
the map counts as the same ground. Each shore and each wood edge has two
drawings, used on alternate tiles: a shore's second is the next tile, and a
wood edge's second is eight tiles on. The tables were made by measuring
where the land and the trees sit in each drawing of this copy of the sheet:

| Water has land               | Tile index | What it looks like                 |
| ---------------------------- | ---------- | ---------------------------------- |
| to the north                 | 5, 6       | a shore along the top              |
| to the north and east        | 7, 8       | a shore across the top-right       |
| to the east                  | 9, 10      | a shore down the right             |
| to the east and south        | 11, 12     | a shore across the bottom-right    |
| to the south                 | 13, 14     | a shore along the bottom           |
| to the south and west        | 15, 16     | a shore across the bottom-left     |
| to the west                  | 17, 18     | a shore down the left              |
| to the north and west        | 19, 20     | a shore across the top-left        |
| on no side, or on opposite or three or four sides | 2 | open water; the sheet has no drawing for the rest |

| Trees have trees             | Tile index | What it looks like                 |
| ---------------------------- | ---------- | ---------------------------------- |
| to the east, south, and west | 21, 29     | trees in the bottom half           |
| to the south and west        | 22, 30     | trees in the bottom-left           |
| to the north, south, and west | 23, 31    | trees in the left half             |
| to the north and west        | 24, 32     | trees in the top-left              |
| to the north, east, and west | 25, 33     | trees in the top half              |
| to the north and east        | 26, 34     | trees in the top-right             |
| to the north, east, and south | 27, 35    | trees in the right half            |
| to the east and south        | 28, 36     | trees in the bottom-right          |
| on every side, or on fewer than two sides that meet | 37 | woods; a new map has very few of the second |

A road is drawn from the sides of it that join another road, which
`RoadNetwork.ConnectionsAt` reads from the map. The table was made by
looking at the drawings in this copy of the sheet:

| Road joins                     | Tile index | What it looks like                  |
| ------------------------------ | ---------- | ----------------------------------- |
| nothing, east, west, or both   | 66         | a straight road, east to west       |
| north, south, or both          | 67         | a straight road, north to south     |
| north and east                 | 68         | a corner                            |
| east and south                 | 69         | a corner                            |
| south and west                 | 70         | a corner                            |
| north and west                 | 71         | a corner                            |
| east, west, and north          | 72         | a junction, with a crossing north   |
| north, south, and east         | 73         | a junction, with a crossing east    |
| east, west, and south          | 74         | a junction, with a crossing south   |
| north, south, and west         | 75         | a junction, with a crossing west    |
| all four sides                 | 76         | a crossroads with a signal          |

A road over water is a bridge: tile 64 runs across, and tile 65 runs down,
used when the bridge joins a road only above or below it.

Traffic is drawn over a road, a bridge, or a road crossing a line, from
the drawing for the same road in one of four animation frames: the road's
index less 64, added to 80, 128, 112, or 96 for light traffic, and 144,
192, 176, or 160 for heavy, played in that order, as Micropolis plays
them. Tiles 79 and 95, a drawbridge's opening, aren't used.

A bridge that's up for a ship is drawn over the road: water, tile 2, on the
three tiles in the middle, and the road raised on either side. Tile 828 is
the west end's road and 829 its top, on the tile above, and 830 and 831 the
east end's. For a bridge that runs down, tile 948 is the north end's road
and 949 its top, on the tile to the right, and 950 and 951 the south end's.

Rubble, which a bulldozed zone leaves, is tiles 44 to 47, chosen by the
tile's place.

A zone is 3 by 3. Its nine tiles are nine tiles in a row in the sheet,
read across and then down, so a tile's drawing is the drawing's first
tile plus its part number (0 to 8, with 4 the centre). Each zone has an
empty-zone drawing, then a building for each development level within
each land-value class, the lowest class first, nine tiles apart:

| Zone        | Empty zone | First building | Levels | Land-value classes | Last building |
| ----------- | ---------- | -------------- | ------ | ------------------ | ------------- |
| Residential | 240        | 261            | 4      | 4                  | 396           |
| Commercial  | 423        | 432            | 5      | 4                  | 603           |
| Industrial  | 612        | 621            | 4      | 2                  | 684           |

A building's first tile is the zone's first building plus 9 times
(class times levels plus level minus 1). A residential zone with no
building shows its single houses on its outer tiles: tiles 249 to 260,
three for each land-value class. 405 and 414, after the residential
buildings, are a hospital and a church, which a residential zone becomes
when the city needs one; each is drawn as a zone is, its first tile plus
its part number.

A power line is drawn from the sides of it that join something carrying
power (another line, a crossing's line, a zone, or a plant), which
`PowerLines.ConnectionsAt` reads from the map. The table was made by
looking at the drawings in this copy of the sheet:

| Line joins                     | Tile index | What it looks like                  |
| ------------------------------ | ---------- | ----------------------------------- |
| nothing, east, west, or both   | 210        | a straight line, east to west       |
| north, south, or both          | 211        | a straight line, north to south     |
| north and east                 | 212        | a corner                            |
| east and south                 | 213        | a corner                            |
| south and west                 | 214        | a corner                            |
| north and west                 | 215        | a corner                            |
| east, west, and north          | 216        | a junction, branching north         |
| north, south, and east         | 217        | a junction, branching east          |
| east, west, and south          | 218        | a junction, branching south         |
| north, south, and west         | 219        | a junction, branching west          |
| all four sides                 | 220        | a crossing                          |

Rail is drawn from the sides of it that join other rail, which
`Rails.ConnectionsAt` reads from the map, in the same order as a road's:

| Rail joins                     | Tile index | What it looks like                  |
| ------------------------------ | ---------- | ----------------------------------- |
| nothing, east, west, or both   | 226        | straight track, east to west        |
| north, south, or both          | 227        | straight track, north to south      |
| north and east                 | 228        | a corner                            |
| east and south                 | 229        | a corner                            |
| south and west                 | 230        | a corner                            |
| north and west                 | 231        | a corner                            |
| east, west, and north          | 232        | a junction, branching north         |
| north, south, and east         | 233        | a junction, branching east          |
| east, west, and south          | 234        | a junction, branching south         |
| north, south, and west         | 235        | a junction, branching west          |
| all four sides                 | 236        | a crossing                          |

A tunnel is tile 224 running across and 225 running down, used when it
joins nothing across. Rail crossing a power line is tile 221 for rail
running across and 222 for rail running down; rail crossing a road is
tile 237 for rail running across and 238 for rail running down.

A line under water is tile 208 running down, used when it joins nothing
across, and 209 running across. A road crossing a line is tile 77 for a
road running across over a line running down, and 78 for a road running
down over a line running across.

A zone or a station with no power blinks tile 827, a lightning bolt, over its centre.

A burning tile is drawn from tiles 56 to 63, the flames' eight frames, played
in turn, each tile starting at a frame picked from where it is
(`TileAtlas.fire`). An explosion plays tiles 860 to 867, Micropolis'
drawings of a building blowing apart, over the building's centre. A
flooded tile is drawn from tiles 48 to 50, the flood's three drawings,
picked by where the tile is (`MicropolisTiles.flood`).
It is drawn over the map each frame, not into it, as radioactive ground
is, tile 52 (`MicropolisTiles.radiation`), Micropolis' drawing of it.

A park is one of tiles 40 to 43, four wooded drawings, or 840, a fountain
(841 to 843 are its animation, not used yet), chosen from the tile's
place by `Parks.LookAt`.

A fire station is tiles 761 to 769 and a police station 770 to 778, each
3 by 3, its nine tiles read across and then down, so a tile's drawing is
the station's first tile plus its part number (0 to 8, with 4 the centre).

A power plant is 4 by 4, its sixteen tiles in a row in the sheet, read
across and then down, so a tile's drawing is the plant's first tile plus
its part number (0 to 15, with 5 the centre):

| Plant               | Tiles      |
| ------------------- | ---------- |
| Coal power plant    | 745 to 760 |
| Nuclear power plant | 811 to 826 |

A stadium and a seaport are 4 by 4 and drawn the same way, and an airport is
6 by 6, its tile the first tile plus its part number (0 to 35, with 7 the
centre). A stadium with a game on is drawn from its own sixteen tiles, with
the game on its field from two eight-frame animations, a tile right of the
centre and the tile below that (`TileAtlas.FullStadiumIndexFor`,
`TileAtlas.FootballGameIndexFor`):

| Building                  | Tiles      |
| ------------------------- | ---------- |
| Seaport                   | 693 to 708 |
| Airport                   | 709 to 744 |
| Stadium                   | 779 to 794 |
| Stadium with a game on    | 795 to 810 |
| The game, upper tile      | 932 to 939 |
| The game, lower tile      | 940 to 947 |

## Licensing

The tile sheet and the tool icons come from Micropolis
(<https://github.com/SimHacker/micropolis>), the canonical and official
Micropolis repository, maintained by
[Don Hopkins](https://en.wikipedia.org/wiki/Don_Hopkins), which is under the
GNU General Public License version 3. CityLimits is under the same licence, so the
art can be used and redistributed here. The tile sheet is the core's
`MicropolisCore/src/images/micropolisEngine/tiles.png`, byte for byte. The
tool icons are the same drawings, converted to PNG in the same way as the
others, with their highlighted versions, the core's `*hi.png`; the
bulldozer icons are the Micropolis dozer icons, `icdozr` and `icdozrhi`. The
rail icons are the core's `icrail.png` and `icrailhi.png`; the stadium, seaport,
and airport icons are the core's `icstad`, `icseap`, and `icairp`, with their
`hi` versions, added for Kyoto with Tony Bark's approval; and the train's drawings
in `sprites/` are the core's `obj1-0.png` to `obj1-4.png`, converted to 8-bit RGBA
in the same way as the icons, added for Radial with Tony Bark's approval. The
plane's, the helicopter's, and the ship's, `obj3`, `obj2`, and `obj4`, are the
OLPC port's (micropolis-activity's `images/`), converted from XPM to 8-bit RGBA,
added for Senri's N6c with Tony Bark's approval, and the monster's and the
tornado's, `obj5` and `obj6`, the same way for N6d. The art
is the property of its authors, and CityLimits is not a SimCity product and
does not use the SimCity name or trademarks.

The TPaw warehouse's drawing, `tpaw-warehouse.png`, is made from Micropolis' art too, so it's under the same licence, not CC0:
it's the industrial building at tiles 675 to 683, with its smokestacks and vents painted out and skylights put in.

CityLimits' own art is dedicated to the public domain: the advisors' portraits, which are Tony
Bark's own from his earlier build of CityLimits in Godot; the icons in `groups/`, whose sources are in
`docs/design/icons/`; `tower.png`, from the game's icon,
`icon.svg` at the root; `solar-panel.png`, after Tony Bark's drawing, `docs/design/citylimits-solar.png`, redrawn at the game's size and in its colours;
and `fnn-helicopter.png`, after Tony Bark's drawing, from `docs/design/fnn-helicopter.svg`. They're under
[CC0 1.0](https://creativecommons.org/publicdomain/zero/1.0/). They can be used for anything, with no
credit needed. The rest of this folder is Micropolis', as above.

Art added later is under CC0 when it's made for CityLimits. Any other has to come with a licence
that is compatible with the GPL version 3, and be credited in this file.
