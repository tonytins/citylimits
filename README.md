<p align="center">
    <picture>
      <img alt="CityLimits" src="Screenshot.png" width="450">
    </picture>
</p>

<h1 align="center">CityLimits</h1>

<p align="center">
  <b>An open source city simulation based on Micropolis</b><br>
</p>

City Limits is a re-imagining of SimCity Classic that brings modern city building concepts to the classic game.

## 🛠️ Building

CityLimits is written in Swift 6 with [raylib-swift](https://github.com/tonytins/raylib-swift) and [Hudini](https://github.com/tonytins/Hudini). For now it builds on Linux, with Swift 6.3 or later and the packages raylib needs for a window (X11 or Wayland, and OpenGL).

```sh
swift run --package-path citylimits-client   # build the game and play
swift test --package-path citylimits-files   # run the tests of the files cities are kept in
swift test --package-path citylimits-converter # and of the program that converts them
swift test --package-path citylimits-core    # run the core's tests, where most of them are
swift test --package-path citylimits-client  # run the game's
swift test --package-path citylimits-network # run the network's
swift test --package-path citylimits-server  # run the server's
swift test --package-path citylimits-agent   # run the agent's
packaging/linux/package.sh                   # build an AppImage and a .tar.gz into dist/release
```

The game is the package in `citylimits-client/`. The simulation, the game's text, and the command line are one of their own, in `citylimits-core/`, and need no window. [The files](docs/city-file.md) cities are kept in are read and written by `citylimits-files/`, which knows nothing of the simulation. `citylimits-converter/` is the program that [turns one kind into another](docs/saving.md#a-city-as-json). `swift run --package-path citylimits-client citylimits --help` shows the command line: headless runs, scenarios, and making challenges. `citylimits-server/` is [the server](docs/server.md) for online play. The game runs one itself from Regions on its start menu, to play alone or to host, and joins one from Join Region. `citylimits-agent/` is [a program that watches a region](docs/agent.md) and tells what it sees as JSON. `citylimits-network/` is [what both ends of a connection share](docs/network.md).

[packaging/](packaging/README.md) says what the packages hold and which systems they run on.

Up to 0.5, CityLimits was written in C#; that build lives on the `legacy/csharp` branch, with its own instructions. To play with friends, see [Hosting a region](docs/hosting.md). See [the documentation](docs/README.md) for playing, modding, and the file formats.

## ⚖️ License

I license this project under the GPL-3.0 license - see [LICENSE](LICENSE) for details.
