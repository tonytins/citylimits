# Tourism, an example mod

Adds a zone of hotels to CityLimits, with its own price, buildings, and button. It's small on purpose: copy it and change it to make a mod of your own.

```text
tourism/
  mod.xml                who the mod is
  zones.xml              the hotel zone
  art/hotel.png          its buildings
  art/icon.png           its button
  art/icon-selected.png  the button while the tool is held
```

## Trying it

Copy the whole `tourism` folder into your [`Mods` folder](../../README.md#installing-a-mod) and start the game. The hotel zone has a button of its own below the zones. Lay some beside a road, with power, as you would commercial zones. Click a hotel with the Query tool to read about it: how many rooms it has, when breakfast ends, and how much the city wants more shops.

Remove the mod later and the hotels in your saved cities play as commercial zones. Put it back and they're hotels again.

## Making it yours

1. Rename the folder, and give `mod.xml` the same name as its `id`.
2. In `zones.xml`, give the zone an `id` of your own. A later mod's zone type replaces an earlier one's with the same id. Then change its name and numbers; [Tuning mods](../../tuning.md#zone-types) lists what you can set.
3. Change its `<description>` and `<readings>`, or take them out. [Tuning mods](../../tuning.md#what-the-query-window-says) covers what a reading can be.
4. Draw over `art/hotel.png`, or start from a [template](../../templates/zone-types/README.md). Leave out the `<art>` line until you have some: the zone then looks like its core zone, and its button shows the first letter of its name.

The numbers are a starting point, not a balanced design.

## Licence

The art is Micropolis' commercial art, recoloured, so it's under the GPL, like the rest of CityLimits. It's a stand-in until hotels are drawn from scratch.
