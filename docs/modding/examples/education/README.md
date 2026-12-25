# Education, an example mod

Adds a public service to CityLimits, which three buildings provide: a school, a library, and a college. It's small on purpose: copy it and change it to make a service of your own, such as health or culture.

```text
education/
  mod.xml          who the mod is
  education.xml    the service, and its buildings
  art/school.png   how each building looks
  art/library.png
  art/college.png
```

## Trying it

Copy the whole `education` folder into your [`Mods` folder](../../README.md#installing-a-mod), start the game, and open a city.

- **Civic**, among the tools after Safety, has the three buildings, with how many of the city's residents Education reaches.
- While you hold one, the map shows how far the service would reach with it there, and the pointer says how many residents that is.
- **The budget** has a line for Education under Police. All three buildings share its funding.
- **The data views** have a map of it.
- **Query** says what a building costs, how well it's funded, and how many residents the service reaches.

Once the city has 5,000 people, they mind being without it, and it counts in the mayor's rating.

Remove the mod later and the buildings in your saved cities stand as hospitals that do nothing. Put it back and they're schools again.

## Making it yours

1. Rename the folder, and give `mod.xml` the same name as its `id`.
2. In `education.xml`, give the service and its buildings each an `id` and a name of your own. Each building's `<provides>` names the service by its `id`.
3. Change the numbers. [Tuning mods](../../tuning.md#public-services) lists what you can set. While you try them out, keep the data view open: it shows what `strength` and `reach` do.
4. Draw over the pictures in `art`. Each is a PNG, 48 by 48 pixels: 3 by 3 tiles of 16. Leave out the `<art>` line until you have one. The building then looks like a hospital, with its first letter on its button.

The numbers are a starting point, not a balanced design.

## Licence

The art was drawn from scratch for this example, and is in the public domain under [CC0 1.0](https://creativecommons.org/publicdomain/zero/1.0/), as CityLimits' own art is, so use it however you like.
