# Game text

The words the game shows are kept in tables, apart from the code, where they can be read and edited on their own.

The tables are in [`src/citylimits-content/Sources/CityLimitsContent/Resources/Text/english.dir`](../src/citylimits-content/Sources/CityLimitsContent/Resources/Text/english.dir), a file for each window or kind of text. Each begins with a comment saying what it holds.

What's part of the city rather than the window it's shown in is with the rest of [the base game](./modding/README.md#the-base-games-files), in [`Resources/Common`](../src/citylimits-content/Sources/CityLimitsContent/Resources/Common/README.md), kept as a mod would keep it: the ticker's lines and the city's messages in `news/english.dir`, what the advisors and petitioners say in `advisors`, `petitioners`, and `tpaw`, and the names of ordinances and buildings in their XML.

A few words stay in the `.uix` documents: the tabs on a window's title bar, the rows of its sidebar, and the hint in the city's name, which UIScript only takes as they are, and the `+`, `-`, and `x` on small buttons.

## Editing a table

Tables are Caret-Separated Text, read with [swift-cst](https://github.com/tonytins/swift-cst), whose [specification](https://github.com/tonytins/swift-cst/blob/main/doc/CST.md) covers the whole format. What the game uses of it:

```text
// A comment, for whoever edits the text next.
1.notSavedTitle ^Not Saved^
```

- The text is between the carets, and may run over several lines. It can't hold a caret.
- The number and the name before it are how the game finds the text. Change neither, and don't use a number twice.
- `%s` is filled in by the game, such as with a city's name. Keep as many as you found, in the same order: they're filled from first to last, so they can't be swapped round yet.
- A percent sign is written `%%`.

Buttons, menu items, tabs, and window titles are in title case, as Apple and Gnome have it: every word begins with a capital but `a`, `an`, `and`, `or`, `the`, and the short prepositions, such as `of` and `to`, unless it's first or last: `Copy an Invite`, `Let In`. Labels, descriptions, and questions, a window's title that asks one included, are in sentence case.

The ticker's headlines, in `_21_headlines.cst`, and the loading screen's lines, in `_32_loading.cst`, are sets the game picks from, but for `tow`, the one that brings the main menu in. Lines with the same name are one set, so a line can be added or taken out: give a new one a number of its own. A headline is filled in by name rather than with `%s`: `{city}`, `{year}`, `{mayor}`, which is `Mayor Ann` or `Mayor` alone, and, in the population's milestone, `{count}`.

The tips among the headlines are the `tip` set in the same file. One comes every few headlines, and oftener before anyone lives in the city. A tip is a plain sentence, as a tool would say it, rather than a headline: `Press Space to pause or resume.` It says how the base game works, so check that it does.

The same tips are in the tip window, which opens with the first city played after the game starts, and on Help's Tips page. The window says what each is about and draws it, which goes by the tips' order: a tip put in, moved, or taken out needs the same done to `TipTopic.ofTips`, in `TipWindow.swift`, and a test fails until their numbers agree. A mod's tips have no topic. A player can turn off the window, the tips on the ticker, or both.

A line's colour on the ticker says who's talking:

| Colour | Lines |
|---|---|
| White | The papers: headlines, stories, and news of deals |
| Amber | The game itself: tips, and notices such as `Autosaved Joffburg` |
| Yellow | What's wrong in the city |
| Red, underlined | A disaster. A click goes to where it is; one with nowhere to go isn't underlined |
| Blue, underlined | Anything else that opens when it's clicked, whoever says it |

A line that can be clicked holds still while the pointer is on it.

While the city is paused, the strip says only `Simulation Paused`, from `_14_data.cst`, in amber, and the game's own notices. It comes on behind the news, and the news comes on behind it once the city goes on. What came up meanwhile waits. The strip always moves at one speed, whatever happens.

FNN's news, of a region or of a city's neighbours, in `_24_fnn.cst`, works the same way, with `{city}`, `{other}`, and `{count}`. Its file says what each set is for.

The sets ending in `Signs` hint at a disaster before it strikes, without saying so.

The ticker's running stories are in `_23_stories.cst`. Lines with the same name are one story, told from its first line to its last, one line every few headlines. Add a line wherever it belongs, with a number of its own. A new name is a new story, as it is in a mod's table.

A mod can add to these sets and stories without a new build of the game, or leave the game's out; see [The news ticker](./modding/tuning.md#the-news-ticker).

Restart the game to see a change. In a build from source, run `swift build --package-path src/citylimits-client` first, which copies the tables.

Text that's missing shows as its table and name, such as `2.notSavedTitle`, or its table and number, such as `1#1`, in a `.uix` document, and the log says which. The game goes on without it.

## Using text in the code

A `.uix` document asks for text by its table and number:

```xml
<String name="okLabel" table="1" index="1"/>
<Button name="ok" x="270" y="162" width="96" height="26" string="okLabel"/>
```

Swift asks by name, through a case in `src/citylimits-core/Sources/CityLimitsText/TextKeys.swift`:

```swift
gameText.string(AlertText.notSavedTitle)
```

A text with placeholders says how many in its key's `variables`. Given another number, the game shows what's wrong in place of the text, such as `2.saved takes 2, given 1`. `CityLimitsTextTests`, in the core's package, checks that every key has its text, with that many placeholders, and `CityLimitsTests`, in the game's, that every document's text exists.

`gameText.lines` gives every line of a set. What the city itself says, its messages and the occasions for a headline, is found by the core's own names for it, in `src/citylimits-core/Sources/CityLimitsText/CityText.swift`; the core holds no words for them. A new message or occasion needs its lines in the table, and the tests say so if it has none.

A headless run's log tells the city's messages in the same words as the ticker.

Logs, the rest of the command line's output, and what's wrong with a file stay in the code. A mod's or a scenario's own names and descriptions stay in its files; a mod may keep its words in [tables of its own](./modding/tuning.md#words-in-tables).
