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
swift build                 # build the game and its core
swift test                  # run the game's tests
swift test --package-path citylimits-core # run the core's, where most of them are
swift run citylimits        # play
swift run citylimits --help # the command line: headless runs and scenarios
packaging/linux/package.sh  # build an AppImage and a .tar.gz into dist/release
```

The simulation, the game's text, and the command line are a package of their own, in `citylimits-core/`. None of it needs a window.

[packaging/](packaging/README.md) says what the packages hold and which systems they run on.

Up to 0.5, CityLimits was written in C#; that build lives on the `legacy/csharp` branch, with its own instructions. See [the documentation](docs/README.md) for playing, modding, and the file formats.

## ⚖️ License

I license this project under the GPL-3.0 license - see [LICENSE](LICENSE) for details.
