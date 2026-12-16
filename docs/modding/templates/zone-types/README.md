# Zone type art templates

Templates for drawing a zone type's buildings, such as hotels on commercial land or suburbs on residential land. Each zone type can have one image holding all its buildings, laid out in the grid these templates show.

A mod names the finished image in its zone type's `<art drawings="…"/>`. See [Tuning mods](../../tuning.md#zone-types).

The [tourism example](../../examples/tourism/README.md) has a finished image for hotels on commercial land.

## The files

For each core zone there are two images, both the exact size a zone type's image must be:

| Core zone | Guide | Base art | Size (pixels) |
|---|---|---|---|
| Residential | `residential-guide.png` | `residential-base.png` | 192 by 240 |
| Commercial | `commercial-guide.png` | `commercial-base.png` | 240 by 240 |
| Industrial | `industrial-guide.png` | `industrial-base.png` | 192 by 144 |

- **The guide** labels every cell and shows the 16-pixel tiles in faint lines. Use it as a layer under or over your drawing, and leave it out of the finished image.
- **The base art** is the core zone's current drawings, from the game's tile sheet, in the same grid. Paint over it, or use it to check that your buildings sit right beside the game's own.

## The grid

Every cell is one building: 48 by 48 pixels, which is 3 by 3 tiles of 16 pixels, the size of a zone on the map.

```text
             level 1   level 2   ...   last level
           +---------+---------+-----+-----------+
 top row   |  empty  | unused  | ... |  unused   |
           +---------+---------+-----+-----------+
 class 0   | L1 c0   | L2 c0   | ... |           |   lowest land value
 class 1   | L1 c1   | ...     |     |           |
 ...       |         |         |     |           |
 last      |         |         |     |           |   highest land value
           +---------+---------+-----+-----------+
```

- **The top row** holds the zone before anything is built on it, in its first cell. The rest of the top row is unused: leave it transparent.
- **Each row below** is one land-value class, from the lowest at the top to the highest at the bottom. A zone builds in its class's row as the land around it gains or loses value.
- **Across a row** are the building's levels, from the smallest on the left to the largest on the right. A zone moves right as it grows.

A zone type has the same number of levels and classes as its core zone: residential 4 levels and 4 classes, commercial 5 and 4, industrial 4 and 2. So a zone type's image is always the same size as its core zone's template.

Residential zone types keep the game's single houses, which stand on a zone before its first building, so the template has no cells for them.

The game checks the image's size when a city opens. An image that is missing or the wrong size is named on the news ticker, with the size it needs, and that zone type is drawn as its core zone until it's fixed.

## The button's icon

A zone type can also have an icon for its button, and a second one shown while the tool is held. A mod names them with `icon` and `selectedIcon` in `<art>`. Draw them at the size of the base game's icons: the zone icons are 34 by 50 pixels. A type with no icon shows its core zone's icon with the first letter of its name on it.

## Drawing tips

- Draw each building to fill its whole cell, edge to edge, as the base art does. Neighbouring zones sit right against each other on the map.
- Use full opacity inside the cells. Only the unused cells should be transparent.
- Keep the 16-pixel tile grid in mind. The map is drawn a tile at a time, so a building should still read well cut into its nine tiles.
- Save as PNG.

## Licence

The base art is Micropolis' tile art, under the GPL, like the rest of CityLimits. A drawing made by painting over it is derived from that art and shares its licence. A drawing made from scratch on the guide alone is yours to license as you choose.
