# Packaging

Scripts that build CityLimits into the packages players download, one folder for each platform, after [AmtrakStatus'](https://github.com/tonytins/AmtrakStatus/tree/main/packaging), which were themselves after the C# build's. They write to `dist/release/` at the repository's root, which git ignores, and put the packages together in `dist/work/`.

| Script | Builds | Runs on |
| --- | --- | --- |
| `linux/package.sh` | `citylimits-<version>-linux-x86_64.AppImage` and `.tar.gz` | Linux |
| `windows/package.sh` | `citylimits-<version>-windows-x64.zip`, the game in a folder | Windows, in Git Bash |
| `macos/package.sh` | `citylimits-<version>-macos-universal.zip`, holding `CityLimits.app` | macOS |

```sh
packaging/linux/package.sh
```

Swift builds for the machine it runs on, so each script runs on its own platform. The Linux and macOS scripts work. Windows is left out for now: its script has never been run, and raylib-swift hasn't been built there.

## Making a release

The [Release workflow](../.github/workflows/release.yml) runs the Linux and macOS scripts on GitHub's machines and puts what they make in a draft release. Start it by hand: on the repository's Actions page, choose Release, then Run workflow.

The draft is on the Releases page, where only people who can write to the repository see it. Download the packages and open the game, add what's new to the notes, and publish it. That tags the commit that was built, as `v` and the version, such as `v1.1.124`. To build the same version again, delete its draft first.

## What they share

`env.sh` sets up every script. It builds the game in release, reads the version from the built game (`citylimits --version`, less its build metadata: the major.minor.patch GitVersion works out, the one the changelog uses), and stages a folder with:

- the game, `citylimits`;
- the folders SwiftPM makes for resources, one for each target that has any, which the game looks for beside the executable (`ResourceFolder`), holding only the files git tracks:
  - `CityLimits_CityLimits.resources/`, the game's art in `Assets/`, interface documents in `Interface/`, and the licences in `Licences/`;
  - `CityLimitsContent_CityLimitsContent.resources/`, the base game's numbers, words, and art in `Common/`, without which a city has only what's in the code, the built-in scenarios in `Scenarios/`, the cities in `Cities/`, and the game's text in `Text/`;
- the readme, the changelog, and the licence (`LICENSE`).

Each script then checks the staged resources are there and runs the staged game with no window: its version, `scenario list`, and the Aftershock scenario, which reads a scenario and a saved city from the resources. The game runs without most of them, only with less in it, so the files are checked too. The window isn't opened. Tools are downloaded only at pinned versions, and a file whose SHA-256 isn't the published one is refused.

| Variable | Default | Meaning |
| --- | --- | --- |
| `CITYLIMITS_VERSION` | the game's own | The version the packages are named for |
| `DIST` | `dist/release` | Where the packages go |
| `WORK` | `dist/work` | Where they're put together, and the downloaded tools kept |

The game keeps its settings, cities, mods, and scenarios in the player's folders, not in the package; a copy with a `settings.json` beside the executable keeps everything beside itself.

## The licences

About CityLimits shows the licence of everything the game is built with, from `src/citylimits-client/Sources/CityLimits/Resources/Licences`, so every package carries them. After adding or updating a dependency, run `packaging/licences.sh`, which gathers them from the packages' sources, and look at what changed. `Micropolis.txt` and `Figtree.txt` are kept by hand. A new dependency also needs a line in the window (`ThankedWork`), and a test fails until it has one; Apple's share theirs.

The names in its credits come from the Git history when the game is built, so build from a full clone.

## The icon

`icon.svg` is the source of every icon the packages carry, with `icon-small.svg`, a simpler drawing, for 24 pixels and under. `packaging/icons.sh` draws the rest from them: `icon.png`, `icon.ico`, `icon.icns`, and the tower on its own (`Assets/tower.png`), for the main menu. It draws the menu's helicopter too, from `docs/design/fnn-helicopter.svg`. It runs on a Mac, for `iconutil`, with `rsvg-convert` and ImageMagick from Homebrew. They're all kept in the repository, so it only needs running when a drawing changes.

## Linux

The game is built with the Swift runtime inside it (`--static-swift-stdlib`) and carries libxml2, which Hudini reads the interface documents with, and what libxml2 itself needs, such as ICU in Ubuntu's. Their licences are beside them, in `lib/licences`, copied from the system's own packages, and the script stops if it can't find one. A player's system needs glibc, X11, zlib, and the C++ runtime, and OpenGL to open the window.

**Which systems it runs on depends on where it's built.** glibc can't be carried in the package, so a package needs the glibc of the machine that built it, or newer, and the script prints that version when it finishes. A package built on this machine in November 2026 needs glibc 2.44, so it won't start on Ubuntu 24.04, which has 2.39. To reach more systems, build on an older one.

Building needs the X11 and GL headers raylib compiles against; on an atomic distribution they come from Homebrew, through `CPATH` and `LIBRARY_PATH`. The script refuses a build that links a library from Homebrew.

The AppImage carries its own runtime, so it runs without FUSE. It's built with appimagetool 1.9.1 and the type 2 runtime from 2025-11-08, the C# build's pins, downloaded on the first run. `AppRun` starts the game from inside the image, `CityLimits.desktop` is its menu entry, and `icon.png` is its icon.

## Windows

Built on Windows with the Swift toolchain, with the Swift runtime inside the game, and zipped with PowerShell. `citylimits.exe` has no icon, because SwiftPM has no step that embeds one, and it opens a console window beside the game. There's no installer.

## macOS

`CityLimits.app` is one app for Apple silicon and Intel, and runs on macOS 15 or later. An older Mac says so rather than opening it. Building it needs Xcode 27 or later. Inside `Contents` are:

- `MacOS`, the game;
- `Resources`, the folders of resources, whose names SwiftPM ends in `.bundle` on a Mac, with the docs and the icon (`icon.icns`). `codesign` refuses an app with anything beside `Contents`, so nothing goes there;
- `Frameworks`, what Swift needs that newer systems have and macOS 15 may not: `libswiftCompatibilitySpan.dylib`, from Xcode. Without it, the game doesn't open where the system has none. A system with its own uses that;
- `Info.plist`, made from `Info.plist.in`. The oldest macOS in it is the one the game was built for.

The script stops if the game would look for a library anywhere on the machine that built it. It then unzips the finished package and runs that, kept from reading the repository. It hasn't been tried on macOS 15 itself.

### Opening a downloaded copy

The app is signed ad hoc, not with a Developer ID, which needs a paid Apple developer account. macOS checks only what was downloaded or sent, so a copy opens without a word on the Mac that built it, and is stopped on anyone else's the first time. To open it, try once, then go to System Settings, Privacy & Security, and choose Open Anyway.
