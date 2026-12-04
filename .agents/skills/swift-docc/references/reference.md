# Swift-DocC reference tables

Lookup material for [SKILL.md](../SKILL.md). Taken from the `DocCDocumentation.docc`
catalog and the directive sources in [swiftlang/swift-docc](https://github.com/swiftlang/swift-docc),
and from the [swift-docc-plugin](https://github.com/swiftlang/swift-docc-plugin) sources.
The toolchain's `swift package plugin generate-documentation --help` overrides anything
here.

## Contents

- [Link disambiguation suffixes](#link-disambiguation-suffixes)
- [Asides](#asides)
- [Lists, tables, and escapes](#lists-tables-and-escapes)
- [Code listings](#code-listings)
- [Images](#images)
- [Directives](#directives)
- [Info.plist keys](#infoplist-keys)
- [Plugin flags](#plugin-flags)
- [Useful docc flags](#useful-docc-flags)

## Link disambiguation suffixes

Append to the last path component, as in ` ``Color/red-type.property`` `. DocC's ambiguity
warning lists the shortest suffix for each candidate. A language prefix such as
`-swift.enum` is accepted but doesn't help disambiguate.

| Symbol kind | Suffix | Symbol kind | Suffix |
| --- | --- | --- | --- |
| Enumeration | `-enum` | Method | `-method` |
| Enumeration case | `-enum.case` | Type method | `-type.method` |
| Protocol | `-protocol` | Subscript | `-subscript` |
| Type alias | `-typealias` | Type subscript | `-type.subscript` |
| Associated type | `-associatedtype` | Initializer | `-init` |
| Structure | `-struct` | Deinitializer | `-deinit` |
| Class | `-class` | Global variable | `-var` |
| Function | `-func` | Instance variable | `-ivar` |
| Operator | `-func.op` | Macro | `-macro` |
| Property | `-property` | Module | `-module` |
| Type property | `-type.property` | Namespace | `-namespace` |

Type-based suffixes (Swift-DocC 6.1 and later), used when the kinds match, as with
overloads:

| Form | Example | Meaning |
| --- | --- | --- |
| Parameter types | `-(Int,_,_)` | Three parameters, the first an `Int` |
| No parameters | `-()` | Takes no parameters |
| Return type | `->String` | Returns a `String` |
| Both | `-(Bool)->()` | One `Bool` parameter, returns nothing |
| Hash | `-4gcpg` | Hash of the symbol's unique identifier; last resort |

Headings: `<doc:Page#Heading-Text>`. Whitespace runs become `-`, and punctuation may be
kept or dropped. Links to Topics groups need 6.0. A leading `#` for same-page headings
needs 5.9. If an article and a tutorial share a name, `<doc:Name>` picks the article, and
`<doc:tutorials/Name>` picks the tutorial.

## Asides

Write as `- Kind: text` or `> Kind: text`. Kind is case-insensitive.

| Kind | Use for |
| --- | --- |
| `Note` | General information that applies to some readers |
| `Important` | A requirement |
| `Warning` | Data loss or an unrecoverable state |
| `Tip` | Shortcuts and suggestions |
| `Experiment` | Something for the reader to try, mostly in tutorials |

For more than one paragraph, indent continuation lines to the item's text (list form) or
start every line, including blank ones, with `>` (quote form).

DocC also recognizes older Swift callouts, kept for backward compatibility. Its source
discourages new use: `Attention`, `Author`, `Authors`, `Bug`, `Complexity`, `Copyright`,
`Date`, `Invariant`, `LocalizationKey`, `MutatingVariant`, `NonMutatingVariant`,
`Postcondition`, `Precondition`, `Remark`, `Remarks`, `Requires`, `SeeAlso`, `Since`,
`Tag`, `ToDo`, `Version`, `Keyword`, `Recommended`, `RecommendedOver`.

## Lists, tables, and escapes

- Bulleted lists use `*`, `-`, or `+`. Numbered lists use `1.`. Lists need two or more
  items, and no images or code listings between items.
- Term lists: `- term Ice: Ice sloths thrive below freezing.`
- Tables are GitHub-style: a header row, a `---` separator row, and body rows. Cells
  needn't be padded. `^` in a cell continues the cell above (row span). An empty cell
  between two pipes, `||`, extends the cell to its left (column span).
- Escape Markdown with `\`. HTML entities such as `&#xa9;` are translated.

## Code listings

Fence with three backticks and a lowercase language name. Indent with spaces.

| Language | Aliases |
| --- | --- |
| `bash` | `sh`, `zsh` |
| `c` | `h` |
| `cpp` | `cc`, `c++`, `h++`, `hpp`, `hh`, `hxx`, `cxx` |
| `css` | |
| `diff` | `patch` |
| `http` | `https` |
| `java` | `jsp` |
| `javascript` | `js`, `jsx`, `mjs`, `cjs` |
| `json` | |
| `llvm` | |
| `markdown` | `md`, `mkdown`, `mkd` |
| `objective-c` | `mm`, `objc`, `obj-c`, `objectivec` |
| `perl` | `pl`, `pm` |
| `php` | |
| `python` | `py`, `gyp`, `ipython` |
| `ruby` | `rb`, `gemspec`, `podspec`, `thor`, `irb` |
| `scss` | |
| `shell` | `console`, `shellsession` |
| `swift` | |
| `typescript` | `ts`, `tsx`, `mts`, `cts` |
| `xml` | `html`, `xhtml`, `rss`, `atom`, `xjb`, `xsd`, `xsl`, `plist`, `wsf`, `svg` |
| `yaml` | `yml` |

Options go after the language, separated by commas: ` ```swift, showLineNumbers, highlight=[2, 4] `.
Swift 6.4.3 needs `--enable-experimental-code-block-annotations` for these. Later DocC
turns them on by default.

| Option | Effect |
| --- | --- |
| `nocopy` | Removes the copy button |
| `showLineNumbers` | Numbers the lines |
| `wrap=<width>` | Wraps at that column instead of scrolling |
| `highlight=<lines>` | Highlights `3` or `[1, 3, 5]` (1-based) |
| `strikeout=<lines>` | Strikes through the given lines |

## Images

File name: `name[~dark][@1x|@2x|@3x].png|jpg|jpeg|svg|gif`. Reference by `name` only:
`![Alt text.](name)`. Names are unique across the catalog. Supply `@2x` at least. Video
uses `@Video(source:)` with `mp4` or `mov`.

## Directives

Most page-level directives go inside `@Metadata { … }`, placed right after the page's `#`
title.

| Directive | Where | Example | Purpose |
| --- | --- | --- | --- |
| `@DocumentationExtension` | Metadata | `@DocumentationExtension(mergeBehavior: override)` | Replace the doc comment; `append` is the default |
| `@TechnologyRoot` | Metadata | `@TechnologyRoot` | Make an article the root of a catalog with no module, such as a docs-only catalog |
| `@DisplayName` | Metadata, symbol pages only | `@DisplayName("Sloth Creator")` | Show a different name for a symbol or module page. In an article it's an error; change the `#` title instead |
| `@TitleHeading` | Metadata | `@TitleHeading("Release Notes")` | Replace the "Framework" or "Article" eyebrow |
| `@PageKind` | Metadata | `@PageKind(sampleCode)` | `article` or `sampleCode`; sets icon and heading |
| `@PageImage` | Metadata | `@PageImage(purpose: icon, source: "sloth-icon", alt: "A sloth.")` | `icon` (square, small) or `card` (16:9, up to 640×360) |
| `@PageColor` | Metadata | `@PageColor(orange)` | `blue`, `gray`, `green`, `orange`, `purple`, `red`, `yellow` |
| `@CallToAction` | Metadata | `@CallToAction(url: "https://…/sample.zip", purpose: download)` | Needs `url` or `path`, and `purpose` (`download`, `link`) or `label` |
| `@Available` | Metadata | `@Available(macOS, introduced: "15.0")` | Availability for an article, or a symbol whose language has no `@available` |
| `@SupportedLanguage` | Metadata | `@SupportedLanguage(swift)` | Languages an article belongs to |
| `@Redirected` | Metadata (6.0+) | `@Redirected(from: "old/path")` | Keep an old URL working |
| `@Options` | Top level | `@Options(scope: global) { @AutomaticSeeAlso(disabled) }` | Page or catalog behavior; see below |
| `@Snippet` | Content | `@Snippet(path: "feeding", slice: "feed")` | Embed a compiled snippet |
| `@Links` | Content | `@Links(visualStyle: compactGrid) { - <doc:A> }` | Show link cards without changing curation |
| `@Row` / `@Column` | Content | `@Row { @Column { … } @Column(size: 2) { … } }` | Side-by-side layout |
| `@TabNavigator` / `@Tab` | Content | `@TabNavigator { @Tab("Swift") { … } }` | Tabbed content |
| `@Small` | Content | `@Small { Copyright … }` | Fine print |
| `@Image` / `@Video` | Content | `@Image(source: "sloth", alt: "A sloth.")` | Media with captions inside other directives |
| `@Comment` | Anywhere | `@Comment { Not rendered. }` | Author notes |

`@Options` children: `@AutomaticSeeAlso(enabled|disabled)`,
`@AutomaticTitleHeading(enabled|disabled)`, `@AutomaticArticleSubheading(enabled|disabled)`,
`@TopicsVisualStyle(list|compactGrid|detailedGrid|hidden)`. `scope` is `local` (the
default, this page only) or `global` (the whole catalog, set once, usually on the landing
page).

In doc comments, `@Metadata` (6.1+) supports only `@Available`. If a symbol has
`@Metadata` in both its comment and an extension file, the extension file's wins.

Tutorials (`@Tutorials`, `@Tutorial`, `@Steps`, `@Code`, and more) have their own syntax
under `Reference Syntax/Tutorials Syntax` in the DocC catalog. Read it there when needed.

## Info.plist keys

An `Info.plist` in the catalog is optional. Each key has a command-line fallback.

| Key | Fallback flag | Purpose |
| --- | --- | --- |
| `CFBundleDisplayName` | `--fallback-display-name` | Display name |
| `CFBundleIdentifier` | `--fallback-bundle-identifier` | Unique identifier |
| `CDDefaultModuleKind` | `--fallback-default-module-kind` | Landing page eyebrow, such as `Package` or `SDK` |
| `CDDefaultCodeListingLanguage` | — | Language for listings that don't name one |

## Plugin flags

From the plugin's `--help`. SwiftPM options go **before** the verb.

| Flag | Position | Effect |
| --- | --- | --- |
| `--allow-writing-to-directory <dir>` | before verb | Let the sandboxed plugin write to `dir` |
| `--allow-writing-to-package-directory` | before verb | Let it write anywhere in the package |
| `--disable-sandbox` | before verb | Needed for `preview-documentation` |
| `--target <name>` | after | Document one target; repeatable |
| `--product <name>` | after | Document one product, which may come from a dependency |
| `--disable-indexing`, `--no-indexing` | after | Skip the Xcode navigator index, for hosting |
| `--enable-experimental-combined-documentation` | after | Link across targets and build a combined archive |
| `--verbose` | after | More output |
| `--include-extended-types` / `--exclude-extended-types` | after | Document extensions to other modules' types; included by default with Swift 5.9 and plugin 1.3 |
| `--experimental-skip-synthesized-symbols` | after | Drop compiler-synthesized symbols |
| `--symbol-graph-minimum-access-level <level>` | after | `open`, `public`, `internal`, `fileprivate`, or `private` |

## Useful docc flags

Pass after the verb, and the plugin forwards them to `docc convert`.

| Flag | Effect |
| --- | --- |
| `-o`, `--output-path <dir>` | Where to write the archive |
| `--transform-for-static-hosting` | Write an `index.html` per page for static hosts |
| `--hosting-base-path <path>` | The URL path the site lives under, such as the repository name |
| `--warnings-as-errors` | Fail on any warning |
| `--analyze` | Include note-level diagnostics too |
| `--diagnostics-file <file>` | Write diagnostics as JSON |
| `--source-service github\|gitlab\|bitbucket` | Link declarations to source; needs the next two |
| `--source-service-base-url <url>` | For example `https://github.com/org/repo/blob/main` |
| `--checkout-path <abs-path>` | Absolute path to the checkout |
| `--platform name=macOS,version=16.0,beta=true` | Mark symbols introduced in that version as beta |
| `--enable-inherited-docs` | Inherit docs for symbols inherited from other modules |
| `--enable-experimental-code-block-annotations` | Code listing options, where they aren't on by default |

The standalone `docc` CLI has `convert`, `preview`, `init`, `merge`, `process-archive`, and
`process-catalog` subcommands. It does the plugin's work on a catalog plus symbol graphs,
so reach for it only outside SwiftPM, such as for a docs-only catalog or to merge archives.
