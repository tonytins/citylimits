# Game text

The words the game shows are kept in tables, apart from the code, where they can be read and edited on their own.

The tables are in [`citylimits-core/Sources/CityLimitsText/Resources/Text/english.dir`](../citylimits-core/Sources/CityLimitsText/Resources/Text/english.dir), a file for each window or kind of text. Each begins with a comment saying what it holds.

A few words stay in the `.uix` documents: the tabs on a window's title bar and the hint in the city's name, which UIScript only takes as they are, and the `+`, `-`, and `x` on small buttons.

## Editing a table

Tables are Caret-Separated Text, read with [swift-cst](https://github.com/tonytins/swift-cst), whose [specification](https://github.com/tonytins/swift-cst/blob/main/doc/CST.md) covers the whole format. What the game uses of it:

```text
// A comment, for whoever edits the text next.
1.notSavedTitle ^Not saved^
```

- The text is between the carets, and may run over several lines. It can't hold a caret.
- The number and the name before it are how the game finds the text. Change neither, and don't use a number twice.
- `%s` is filled in by the game, such as with a city's name. Keep as many as you found, in the same order: they're filled from first to last, so they can't be swapped round yet.
- A percent sign is written `%%`.

The ticker's headlines and the loading screen's lines, in `_21_headlines.cst`, are sets the game picks from, but for `tow`, the one that brings the main menu in. Lines with the same name are one set, so a line can be added or taken out: give a new one a number of its own. A headline is filled in by name rather than with `%s`: `{city}`, `{year}`, and, in the population's milestone, `{count}`.

Restart the game to see a change. In a build from source, run `swift build --package-path citylimits-client` first, which copies the tables.

Text that's missing shows as its table and name, such as `2.notSavedTitle`, or its table and number, such as `1#1`, in a `.uix` document, and the log says which. The game goes on without it.

## The voice

Dry and friendly, like a city hall that has seen it all. It follows the Voice section of [AGENTS.md](../AGENTS.md), and in the game that comes to this:

- Say what's so, and stop. `The city has no fire station` is enough.
- Don't nudge. The game reports, and the player decides. Advice would be an adviser's job, and the game has none.
- Explain when the player tried something and it didn't work, and the way round isn't obvious, such as `Bulldoze its centre to clear it`. How the city works is explained in Help.
- Put the playfulness in the choice of words, never in an extra clause. `Crime is having a very good year` still says that crime is high. A joke that needs a sentence of its own is a headline.
- Keep disasters, and anything that could cost the player their city, plain.
- Call a player of a region a mayor, as `Mayor Ann takes office in Port Town`. The server's lines and the docs say player.
- Say what a choice would cost, such as what's lost by leaving a city.

## Using text in the code

A `.uix` document asks for text by its table and number:

```xml
<String name="okLabel" table="1" index="1"/>
<Button name="ok" x="270" y="162" width="96" height="26" string="okLabel"/>
```

Swift asks by name, through a case in `citylimits-core/Sources/CityLimitsText/TextKeys.swift`:

```swift
gameText.string(AlertText.notSavedTitle)
```

A text with placeholders says how many in its key's `variables`. Given another number, the game shows what's wrong in place of the text, such as `2.saved takes 2, given 1`. `CityLimitsTextTests`, in the core's package, checks that every key has its text, with that many placeholders, and `CityLimitsTests`, in the game's, that every document's text exists.

`gameText.lines` gives every line of a set. What the city itself says, its messages and the occasions for a headline, is found by the core's own names for it, in `citylimits-core/Sources/CityLimitsText/CityText.swift`; the core holds no words for them. A new message or occasion needs its lines in the table, and the tests say so if it has none.

A headless run's log tells the city's messages in the same words as the ticker.

Logs, the rest of the command line's output, and what's wrong with a file stay in the code. A mod's or a scenario's own names and descriptions stay in its files.
