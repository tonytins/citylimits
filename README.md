<p align="center">
    <picture>
      <img alt="City Limits" src="Screenshot.png" width="450">
    </picture>
</p>

<h1 align="center">City Limits</h1>

<p align="center">
  <b>An open source city simulation based on Micropolis</b><br>
</p>

City Limits is a re-imagining of SimCity Classic that brings modern city building concepts to the classic game.

You zone the land, lay roads, rail, and power, and set the taxes, and the city grows, or doesn't, by itself. On top of what Micropolis does, there are ordinances, advisors and petitioners, neighbours to trade with, a news ticker, challenges and an editor to make your own, and [mods](docs/modding/README.md). It opens Micropolis' cities, too.

## 🏗️ Building

There are no downloads yet, so CityLimits is built from its source. Every change is built and tested on Linux. It also runs on a Mac, with macOS 15 or later. It hasn't been built on Windows.

You need [Swift 6.3](https://www.swift.org/install/) or later and Git. On Linux, raylib also needs the X11 and OpenGL headers, which on Ubuntu and Debian are:

```sh
sudo apt-get install libx11-dev libxrandr-dev libxinerama-dev libxcursor-dev libxi-dev libxext-dev libgl1-mesa-dev
```

Then get the source and run the game:

```sh
git clone https://github.com/tonytins/citylimits.git
cd citylimits
swift run -c release --package-path src/citylimits-client citylimits
```

The first build fetches what the game is built with and takes a few minutes. Clone the whole history, not `--depth 1`: the version number and the credits come from it.

## 🏙️ Playing

Choose **New Game**, shape the land, and start. A city needs three things to get going:

1. A power plant.
2. Residential, commercial, and industrial zones, each beside a road.
3. Power lines from the plant to the zones. Zones that touch pass power along.

The three bars on the status bar show which kind of zone the city wants. F1 opens the help, with every key and what each button does. To look around a city that's already going, open Bridgeport or Gingerbread Village, which is younger and smaller, from **Load Game**.

Your cities, mods, and scenarios are kept in `Documents/CityLimits`.

**Online play is a beta.** Up to nine mayors can build side by side in [a region one of them hosts](docs/hosting.md). It has been tried with several games on one computer, and not yet between two, so keep a copy of a region you care about.

## 🔧 Contributing

- [How CityLimits is put together](docs/architecture.md) is the place to start: the packages, how a city runs, and where a change goes.
- [The review guide](REVIEW.md) is what a change is checked against. Each package has its own tests, such as `swift test --package-path src/citylimits-core` for the simulation's.
- [AGENTS.md](AGENTS.md) is the rules for coding agents working on CityLimits. If you use one, have it read that first.
- [The roadmap](docs/ROADMAP.md) says what's open, and [the rest of the documentation](docs/README.md) covers modding, scenarios, and the file formats.

Bugs and ideas are welcome in [the issues](https://github.com/tonytins/citylimits/issues). For a city that misbehaves, attach its `.ctyx` file.

## ⚖️ License

I license this project under the GPL-3.0 license - see [LICENSE](LICENSE) for details. CityLimits' own art is in the public domain, under [CC0 1.0](https://creativecommons.org/publicdomain/zero/1.0/); [the assets' README](src/citylimits-client/Sources/CityLimits/Resources/Assets/README.md#licensing) says which that is. Micropolis' notice and additional terms, and the licences of everything else the game is built with, are in [its licences](src/citylimits-client/Sources/CityLimits/Resources/Licences) and in About CityLimits.

SimCity is a trademark of Electronic Arts, who didn't make CityLimits and don't endorse it. Micropolis is a registered trademark of [Micropolis Corporation (Micropolis GmbH)](https://www.micropolis.com) and is licensed here as a courtesy of the owner under the [Micropolis Public Name License](src/citylimits-client/Sources/CityLimits/Resources/Licences/Micropolis.txt).
