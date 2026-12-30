# Building art templates

Blank buildings to draw on or around, for a mod's own [building](../../tuning.md#buildings) or the game's. They show the angle the map is drawn from, which is the hard part.

![A building put together in four steps: an empty lot, a flat roof on it, the left and front walls below the roof, and the shadow to the right.](./steps.png)

## The angle

- **The roof** is flat, as seen from straight above. A square roof is a square.
- **The left and front walls** slant down and to the left, one pixel across for each pixel down. The other two walls are never seen.
- **Height** is how long the walls are. A taller building has longer walls, so its roof is smaller or further up and to the right, to fit the lot.
- **The light** comes from the left: the left wall is the lightest and the front wall is darker. The shadow falls to the right.

## The files

There's a folder for each size: `48x48` for most buildings, and `32x32` for a `smallBuilding`. Each file is as big as the finished drawing, so they line up as layers.

| File | What it is |
|---|---|
| `lot.png` | The ground. It's the only one that isn't see-through |
| `low.png`, `medium.png`, `tall.png` | Plain blocks |
| `l-shape.png` | A block with two wings, in `48x48` only |
| `low-shadow.png` and so on | Each block's shadow |
| `guide.png` | The 16-pixel tiles in blue, and the walls' slant in pink |

`map-colours.gpl` has the 14 colours most of the map is drawn in, for programs that open GIMP palettes.

## Drawing one

1. Stack the lot, a shadow, its block, and the guide, from bottom to top.
2. Draw on a layer of your own above the block. Windows and doors on a wall follow its slant.
3. Hide the guide, and the block if you've covered it.
4. Save it as one PNG, 48 by 48 or 32 by 32 pixels, and name it in the building's `<art drawings="…"/>`.

The blocks are only a start. Move, stretch, or join them as the building needs.

## Licence

The templates were drawn from scratch for CityLimits, and are under [CC0 1.0](https://creativecommons.org/publicdomain/zero/1.0/). What you draw on them is yours to license as you choose.
