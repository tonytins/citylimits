# Night Edition, an example mod

Gives the news ticker the night's news: headlines, a running story, and news that waits for the city to be a certain way. It's small on purpose: copy it and change it to make a mod of your own.

```text
night-edition/
  mod.xml                         who the mod is
  ticker.xml                      when things are news, and how often
  english.dir/_21_headlines.cst   headlines
  english.dir/_23_stories.cst     a running story
  english.dir/_24_fnn.cst         a line for FNN, in a region
```

## Trying it

Copy the whole `night-edition` folder into your [`Mods` folder](../../README.md#installing-a-mod) and start the game. Open a city and watch the ticker. Its lines come between the game's own:

| Lines | When |
|---|---|
| `flavour` | Any time |
| `nightWatchman`, a story | A line every so often, once someone lives in the city |
| `longNights` | November to January, in a city of more than 500 people |
| `quietStreets` | Traffic is below 10, in a city of more than 1,000 |
| `heavyTraffic`, the game's own | Traffic is above 40, where the game waits for 60 |

It also has stories come up a little more often, and leaves out the game's story about toilet paper.

The ticker changes nothing in a city, so you can add the mod or remove it whenever you like. Open the city again for the change to show.

## Making it yours

1. Rename the folder, and give `mod.xml` the same name as its `id`.
2. Write your lines in the tables, each named for its set. [Tuning mods](../../tuning.md#the-news-ticker) lists the sets, and the placeholders a line can use, such as `{city}`.
3. In `ticker.xml`, choose [when your own news is told](../../tuning.md#news-of-its-own). If you change an `id`, change it in the table too.
4. Take out what you don't need. A mod can be one table and its `mod.xml`.
