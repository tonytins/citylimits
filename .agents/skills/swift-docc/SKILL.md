---
name: swift-docc
description: Writing and building Swift-DocC documentation with the Swift-DocC SwiftPM plugin, covering doc comments (summaries, Parameters, Returns, Throws, asides), symbol and article links with disambiguation, .docc catalogs, landing pages, Topics groups, extension files, articles, images, snippets, directives like @Metadata and @Snippet, and the plugin's generate-documentation and preview-documentation commands, static hosting, GitHub Pages, and CI checks. Use this whenever someone writes or reviews `///` documentation comments in Swift, adds or edits a .docc catalog, runs or debugs `swift package generate-documentation` or `preview-documentation`, publishes Swift package docs online, or fixes DocC warnings such as "doesn't exist at", "is ambiguous", or sandbox permission errors, even if nobody says "DocC".
---

# Swift-DocC

[Swift-DocC](https://www.swift.org/documentation/docc/) builds documentation from Swift
doc comments plus an optional `.docc` catalog of articles, extension files, and images.
The [Swift-DocC plugin](https://swiftlang.github.io/swift-docc-plugin/documentation/swiftdoccplugin/)
is the SwiftPM command plugin that runs it, and it's the preferred way to build docs for
a Swift package, on macOS and Linux alike.

Both doc sites render with JavaScript, so a plain fetch returns an empty page. Their
sources are readable Markdown: `Sources/docc/DocCDocumentation.docc` in
[swiftlang/swift-docc](https://github.com/swiftlang/swift-docc), and
`Sources/SwiftDocCPluginDocumentation/SwiftDocCPlugin.docc` in
[swiftlang/swift-docc-plugin](https://github.com/swiftlang/swift-docc-plugin).

For lookup tables (every disambiguation suffix, code listing languages, directives, image
naming, `docc` flags), read [references/reference.md](references/reference.md).

## Check the toolchain first

DocC ships with the Swift toolchain, and its features track the toolchain version, not
the plugin version. Several features in the current docs are newer than what a project
may build with.

- Run `swift --version`. On macOS, `xcrun --find docc` shows which `docc` the plugin
  uses.
- Run `swift package plugin generate-documentation --help` after adding the plugin. It
  lists the plugin's flags and the `docc` flags this toolchain accepts, and it's the
  authority over any table here.
- The docs mark version-gated features with "Earlier Versions" asides. Notable ones:
  parameter- and return-type link disambiguation needs Swift-DocC 6.1, `@Metadata` in
  doc comments needs 6.1, short `@Snippet` paths need 6.2.1, and automatic "Mentioned
  in" links need 6.2.
- Code listing options (`showLineNumbers`, `highlight=`, and the rest) are on by default
  in DocC's `main`, but Swift 6.4.3 still needs `--enable-experimental-code-block-annotations`.
  Without the flag, the whole info string, such as `swift, showLineNumbers`, is taken as
  the language name and the listing loses its syntax coloring. Check `--help` for the
  flag before using the options.

## Package setup

**Pattern:** add the plugin as a package dependency. No target needs to depend on it.

```swift
// swift-tools-version: 6.2
import PackageDescription

let package = Package(
    name: "Sloths",
    products: [.library(name: "Sloths", targets: ["Sloths"])],
    dependencies: [
        .package(url: "https://github.com/swiftlang/swift-docc-plugin", from: "1.4.0"),
    ],
    targets: [.target(name: "Sloths")]
)
```

- Check the plugin's [tags](https://github.com/swiftlang/swift-docc-plugin/tags) for the
  current release. Snippets need 1.1, extended types need 1.2 (on by default from 1.3
  with Swift 5.9).
- `swift package add-dependency https://github.com/swiftlang/swift-docc-plugin --from 1.4.0`
  does the same from the command line.
- A `.docc` catalog needs tools version 5.5 or later. Put it beside the target's sources:
  `Sources/Sloths/Sloths.docc/`.

**Anti-pattern:** the old `https://github.com/apple/swift-docc-plugin` URL. It still
redirects, but when another dependency names the `swiftlang` URL, SwiftPM sees two URLs
for one package identity and reports a conflict.

## Build and preview

```sh
# Every compatible target in the package and its dependencies
swift package generate-documentation

# One target, or one product (which may come from a dependency)
swift package generate-documentation --target Sloths
swift package generate-documentation --product ArgumentParser

# Local preview server; it needs network access, so the sandbox must be off
swift package --disable-sandbox preview-documentation --target Sloths
```

- Without `--output-path`, the archive lands in
  `.build/plugins/Swift-DocC/outputs/<Target>.doccarchive`, and the plugin prints the
  path.
- Preview serves one target at a time, at `http://localhost:8000/documentation/<target>`
  in lowercase. DocC rebuilds on file changes only on macOS. On Linux, stop and restart
  the preview.
- Options after the plugin verb that the plugin doesn't own are passed through to `docc`,
  so `docc` flags such as `--warnings-as-errors` work directly.

**Pattern:** put SwiftPM's own options before the verb, and plugin and `docc` options after
it.

```sh
swift package --allow-writing-to-directory ./docs \
    generate-documentation --target Sloths --output-path ./docs
```

**Anti-pattern:** `--output-path` without `--allow-writing-to-directory`. The plugin runs
in a sandbox, and the build fails at the very end with an error like
`"Sloths.doccarchive" couldn't be moved because you don't have permission`. Grant the
exact directory rather than reaching for `--disable-sandbox`, which is only needed for
preview.

## Writing doc comments

Use `///` (or `/** … */`). The first paragraph is the summary; later paragraphs become
the Discussion.

```swift
/// Eats food and returns the sloth's new energy level.
///
/// Sloths digest slowly, so energy rises by the food's `energy` value and
/// nothing else. Use ``energyLevel`` to read the result later.
///
/// - Parameters:
///   - food: The food for the sloth to eat.
///   - quantity: How many portions to eat. Must be 100 or fewer.
/// - Returns: The sloth's energy level after eating.
/// - Throws: ``SlothError/tooMuchFood`` if `quantity` is more than 100.
public mutating func eat(_ food: Food, quantity: Int) throws -> Int
```

- Keep the summary to one sentence, ideally 150 characters or fewer, in plain text. DocC
  advises against links, symbol names, and technical terms in it, because it's shown in
  lists and search results.
- Document parameters by their **internal** name: `food`, not `_`, and for
  `remove(at position:)`, `position`.
- Use the plural `- Parameters:` section with nested items, or one singular
  `- Parameter name:` field per parameter. Pick one style per comment.
- Write exactly one `- Returns:` and one `- Throws:`. More than one is undefined behavior.
  For an optional return, say when it's `nil`.
- A second paragraph inside a parameter, return, or throws item must be indented to line
  up with the item's text: four spaces under a nested parameter, two under
  `- Parameter`, `- Returns`, or `- Throws`.
- Asides: `- Note:`, `- Important:`, `- Warning:`, `- Tip:`, `- Experiment:`, or the same
  with `>` instead of `-`. DocC still renders older Swift callouts such as
  `- Precondition:` and `- Complexity:`, but its source calls them kept for backward
  compatibility and discourages new use. Say it in the Discussion or an aside instead.
- Indent code listings with spaces, not tabs, or DocC loses the indentation.

**Anti-pattern:** a summary that restates the name, like `/// The eat method.` Say what it
does and anything the name can't, such as side effects or cost.

**Anti-pattern:** symbol names in code voice (`` `Sloth` ``) where a link (` ``Sloth`` `)
would do. Links are checked at build time and navigable; code voice silently goes stale.
Use code voice for parameters, literal values, and symbols from modules DocC can't link to.

## Linking

```markdown
``Sloth``                          a symbol in this module
``Sloth/eat(_:quantity:)``         a member: the full Swift name with argument labels
``/Sloths/Sloth``                  absolute, resolved from the module root
<doc:Getting-Started>              an article: file name, whitespace runs become -
<doc:Getting-Started#Feeding>      a heading on another page
<doc:#Feeding>                     a heading on this page
[Swift](https://www.swift.org)     a web link
```

- Links resolve relative to where they're written, then widen outward. Inside `Sloth`'s
  members, ` ``energyLevel`` ` finds `Sloth.energyLevel` without the prefix.
- Symbol paths are case-sensitive: ` ``Sloth/color`` ` and ` ``Sloth/Color`` ` are
  different symbols.
- When a path is ambiguous, DocC's warning lists the suffix for each candidate. Copy it.
  Suffixes are a symbol kind (`-property`, `-type.property`, `-enum.case`), parameter or
  return types (`-(Int)`, `->String`, `-(Date,_)->Forecast`), or a hash (`-4gcpg`) as a
  last resort.

**Pattern:** disambiguate overloads by type, which reads clearly and survives edits.

```markdown
- ``Sloth/update(_:)-(Power)``
- ``Sloth/update(_:)-(Int)``
```

**Anti-pattern:** hash suffixes when a kind or type suffix works. A hash is opaque to a
reader and changes when the symbol's identity changes.

## The catalog

```
Sources/Sloths/Sloths.docc/
├── Sloths.md               landing page: # ``Sloths``
├── Getting-Started.md      article: # Getting Started with Sloths
├── Sloth.md                extension file: # ``Sloth``
└── Resources/
    ├── sloth.png
    ├── sloth@2x.png
    └── sloth~dark@2x.png
```

**Landing page.** The first line is the module name as a symbol link, and it must match the
module name exactly. Then a one-sentence summary, an `## Overview`, and `## Topics`.

```markdown
# ``Sloths``

Catalog sloths you find in nature and create new virtual ones.

## Overview

Create a ``Sloth`` and feed it. Start with <doc:Getting-Started>.

## Topics

### Essentials

- <doc:Getting-Started>
- ``Sloth``

### Feeding

- ``Food``
- ``SlothError``
```

- `## Topics` replaces DocC's default grouping by kind with named `###` groups. Put the
  important symbols first.
- A symbol you don't place still appears in a generated group, so nothing is lost by
  curating only part of the module.
- An article with its own `## Topics` section becomes a collection: a page that groups
  links. Use one only when a group on the parent page would be too long.

**Articles.** Plain-text `#` title, a summary paragraph, then `## Overview` and `###`
sections. The URL comes from the lowercased file name, so renaming a file breaks
incoming links. Keep the old URL with `@Redirected(from:)` inside `@Metadata` (6.0+).
Two articles with the same file name collide, and DocC drops all but one.

**Extension files.** The `#` line is a symbol link, resolved from the module, and the file
name doesn't matter. Content is appended to the doc comment by default:

```markdown
# ``Sloth``

## Sleeping Habits

Sloths sleep curled in a ball, hanging by their claws.

## Topics

### Creating a Sloth

- ``init(name:color:power:)``
```

To replace the doc comment instead, add
`@Metadata { @DocumentationExtension(mergeBehavior: override) }` below the title.

**Anti-pattern:** an extension file whose title link doesn't resolve. DocC warns once and
then drops the **whole file**, so its Topics and sections vanish with no other sign.

**Images.** Write `![Alt text describing the image.](sloth)`, with no extension, scale,
appearance, or path. Names must be unique across the whole catalog, even in different
folders. Always write real alt text.

## Snippets

Snippets are example programs that SwiftPM compiles, so the code in the docs can't rot.

```
Sloths/
├── Package.swift
├── Snippets/
│   └── feeding.swift
└── Sources/
```

```swift
// snippet.hide
import Sloths
// snippet.show
// snippet.setup
var sloth = Sloth(energy: 1)
// snippet.feed
_ = try sloth.eat(5)
// snippet.end
print(sloth.energy)
```

```markdown
@Snippet(path: "feeding")
@Snippet(path: "feeding", slice: "feed")
```

- `swift build` compiles every snippet and fails on errors. `swift run feeding` runs one.
- A snippet can import the package's targets and its direct dependencies' products, but
  not other snippets.
- `// snippet.hide` and `// snippet.show` toggle what's shown. `// snippet.<id>` starts a
  slice, which runs until `// snippet.end` or the next slice.
- Before Swift-DocC 6.2.1 the path must be `"<package-name>/Snippets/feeding"`.

**Anti-pattern:** starting a slice while `snippet.hide` is still in effect. Swift 6.4.3
reports `Slice named 'feed' doesn't exist in snippet 'feeding'`. Close the hidden setup
with `// snippet.show` first, as above.

## Publishing

**GitHub Pages.** Choose one target per site. The hosting base path is almost always the
repository name, and it's case-sensitive in the URL.

```sh
swift package --allow-writing-to-directory ./docs \
    generate-documentation --target Sloths \
    --disable-indexing \
    --transform-for-static-hosting \
    --hosting-base-path Sloths \
    --output-path ./docs
```

The site is then at `https://<user>.github.io/Sloths/documentation/sloths`. A private
Pages site on its own `*.pages.github.io` subdomain is served from the root and takes no
`--hosting-base-path`.

- `--disable-indexing` drops the navigator index that only Xcode reads. Don't use it for
  an archive meant to be opened in Xcode.
- `--transform-for-static-hosting` writes an `index.html` per page so any static host
  works without routing rules.
- Prefer building in CI over committing `docs/`. In GitHub Actions, upload `./docs` with
  `actions/upload-pages-artifact` and publish with `actions/deploy-pages`, with the
  repository's Pages source set to "GitHub Actions". Committing the output to `/docs`
  also works, but every build rewrites hundreds of files in the history.
- Add `--source-service github --source-service-base-url https://github.com/<org>/<repo>/blob/<branch> --checkout-path "$PWD"`
  to link each declaration to its source. `--checkout-path` must be absolute.

**Anti-pattern:** omitting `--hosting-base-path` for a project site. The pages load but
every script, stylesheet, and link points at the domain root, so the site renders blank.

**Swift Package Index.** It builds and hosts DocC for packages that list their targets
in a `.spi.yml` at the repository root, with no committed output:

```yaml
version: 1
builder:
  configs:
    - documentation_targets: [Sloths]
```

## Checking docs in CI

```sh
swift package generate-documentation --target Sloths --warnings-as-errors
```

This exits non-zero on any broken link, ambiguous link, unresolved extension file, or
missing snippet slice. `--analyze` adds note-level diagnostics to the output without
failing on them.

- Pass one `--target` per documented target. Without `--target`, the plugin also builds
  dependencies' docs, and their warnings would fail your build.
- Only `public` and `open` symbols are documented by default. Use
  `--symbol-graph-minimum-access-level internal` for internal developer docs.

## Verifying

Don't trust a clean build alone: a build with no warnings can still have empty groups, a
landing page that didn't attach, or images that didn't load.

1. Build with `--warnings-as-errors`.
2. Preview the target and click through the landing page, each Topics group, every
   article, and a few symbols with extension files.
3. For a hosted build, serve the output under its base path and load it, for example
   `mkdir -p /tmp/site && ln -s "$PWD/docs" /tmp/site/Sloths && python3 -m http.server -d /tmp/site`,
   then open `http://localhost:8000/Sloths/documentation/sloths`.
4. Report what was checked, which toolchain built it, and what wasn't, such as Xcode's
   rendering when only the plugin ran.

## Symptoms and causes

| Symptom | Cause and fix |
| --- | --- |
| `'nap()' doesn't exist at '/Sloths/Sloth'` | Wrong path, missing argument labels, or a non-public symbol. Use the full Swift name, such as `nap(for:)`. |
| `'update(_:)' is ambiguous at '/Sloths/Sloth'` | Overloads or same-named members. Copy a suffix from the warning, preferring a type suffix. |
| An extension file's content is missing | Its title link didn't resolve, so the whole file was skipped. Fix the `#` line. |
| `No symbol matched 'SlothKit'` and the landing page has only default content | The landing page's `# ``Name`` ` doesn't match the module name exactly. |
| `couldn't be moved because you don't have permission` | Missing `--allow-writing-to-directory` for `--output-path`. |
| Preview fails to start or bind | Missing `--disable-sandbox`, or port 8000 is in use. |
| Hosted site is blank | Missing or wrong-case `--hosting-base-path`, or no `--transform-for-static-hosting`. |
| `Slice named 'x' doesn't exist in snippet` | Typo in the slice name, or the slice starts inside a hidden region. |
| Code listing has no coloring | Annotation options without the experimental flag on this toolchain, or an unknown language name. |
| Extended types are missing | Plugin older than 1.3, Swift older than 5.9, or `--exclude-extended-types`. |
