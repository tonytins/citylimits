---
name: raylib-swift
description: Patterns and anti-patterns for raylib-swift, the Swift package that wraps raylib, covering package setup, main-actor isolation, Int and typed enums, RawValue renames, strings and TextFormat, input queues, resource lifetime, bundled assets, cameras, render textures, shaders, pointers, and porting raylib's C examples. Use this whenever Swift code imports Raylib or calls raylib functions, including writing, reviewing, debugging, or porting such code, or fixing errors like "has been renamed to 'DrawTextRawValue'", "main actor-isolated", or "unable to type-check this expression", even if nobody names raylib-swift.
---

# raylib-swift

[raylib-swift](https://github.com/tonytins/raylib-swift) is raylib written the way Swift is
written. Function names, argument order, and program shape stay raylib's, so raylib's
examples and cheatsheet carry over. Where C's types fight Swift, the Swift layer uses
Swift's own: `Int` for `int`, enums and option sets for `#define`d constants, `String` for
C strings, and the main actor for raylib's single-threaded state.

[raylib-swift-examples](https://github.com/tonytins/raylib-swift-examples) ports raylib's
examples line by line. Every place Swift differs from C has a comment saying why, so the
closest example is the best reference for a task.

This file is organized as patterns and the anti-patterns they replace. Each anti-pattern
is something that compiles in C, or compiled against an older raylib-swift, and now fails
or misbehaves.

## Check the version first

raylib-swift tracks `main` and changes shape between releases. Recent changes include
`Int` struct fields, `RawValue` renames, typed results, `String` results, and main-actor
isolation. Before relying on an API:

- Read `RAYLIB_VERSION` and `README.md` in `.build/checkouts/raylib-swift/`. The README's
  "Swift and C" table is the authoritative list of differences.
- Check the pinned revision in `Package.resolved`. Code written against an older pin may
  use `Int32` fields or call C names that are now `RawValue` forms.
- Use the raylib C example at the same tag as `RAYLIB_VERSION`, or better, its port in
  raylib-swift-examples.
- After `scripts/update-raylib.sh` or a dependency bump, if enum cases look stale, run
  `swift package clean`. Clang's module cache doesn't track `.apinotes` files.

## Package setup

**Pattern:** depend on the `Raylib` product and put the target on the main actor.

```swift
// swift-tools-version: 6.2
let package = Package(
    name: "MyGame",
    platforms: [.macOS(.v15)],
    dependencies: [
        .package(url: "https://github.com/tonytins/raylib-swift", branch: "main"),
    ],
    targets: [
        .executableTarget(
            name: "MyGame",
            dependencies: [.product(name: "Raylib", package: "raylib-swift")],
            resources: [.copy("resources")],
            swiftSettings: [.defaultIsolation(MainActor.self)]
        ),
    ]
)
```

- Swift 6.1 is the minimum for the library itself. It's the first Clang that reads API
  notes for struct fields. `defaultIsolation` needs 6.2; on 6.1, mark game types and
  functions `@MainActor` by hand.
- macOS 15 is the minimum, for `Mutex` in `SetTraceLogCallback`.
- On Linux, install the X11 and GL development headers listed in raylib-swift's README.
  Linux builds use X11 and run on Wayland through XWayland. Windows is untested.

**Anti-pattern:** a `platforms` entry below macOS 15, or no `defaultIsolation` on 6.2 with
`@MainActor` sprinkled over every type instead.

## Types: Int, enums, and RawValue

**Pattern:** write `Int` everywhere raylib takes or returns a C `int`, including struct
fields such as `Texture.width`, `Font.baseSize`, and `Model.meshCount`.

```swift
let texture = LoadTexture(path)
DrawTexture(texture, screenWidth/2 - texture.width/2, screenHeight/2 - texture.height/2, .white)
let sw = GetScreenWidth()   // Int
```

**Anti-pattern:** wrapping in `Int32(...)` or `Int(...)` out of habit. It either fails to
compile or picks the C function:

```text
error: 'DrawText' has been renamed to 'DrawTextRawValue'
```

That error means an argument is `Int32` or `nil` where the Swift overload takes `Int` or a
non-optional value. Convert the argument. Call the `RawValue` form only on purpose, for
example to pass a C value through unchanged.

**Pattern:** convert between `Int` and `Float` explicitly, once per value.

```swift
camera.offset = Vector2(x: Float(screenWidth)/2, y: Float(screenHeight)/2)
let source = Rectangle(x: 0, y: 0, width: Float(texture.width), height: Float(texture.height))
```

**Anti-pattern:** long mixed `Int`/`Float` expressions. Swift doesn't convert on its own,
and a long expression often fails with "unable to type-check this expression in reasonable
time" rather than a type error. Convert each `Int` to `Float` up front, or split the
expression into named parts.

**Pattern:** use the Swift enum and option set names from the API notes.

```swift
SetConfigFlags([.vsyncHint, .windowResizable, .msaa4xHint])
if IsKeyPressed(.space) { … }
camera.projection = .perspective
var glyphCount: Int32 = 0   // An out-pointer, so it stays a C int
let glyphs = LoadFontData(data, size, 32, nil, 0, .sdf, &glyphCount)
```

**Anti-pattern:** C spellings (`KEY_SPACE`, `FLAG_VSYNC_HINT`, `CAMERA_PERSPECTIVE`) or raw
integers. Imported enums are open, so typed fields can hold values the enum doesn't name,
such as a GL depth format in `Texture.format`. Include `@unknown default` in a `switch`
over one, and don't assume it covers every value.

**Anti-pattern:** setting an `Int` field outside `Int32`'s range. It traps on purpose,
because raylib reads memory by these sizes. Function arguments clamp instead; fields don't.

## Strings and text

**Pattern:** use string interpolation for plain values.

```swift
DrawText("Score: \(score)", 10, 10, 20, .darkGray)
```

**Pattern:** reach for `TextFormat` only for formatting that interpolation can't express,
such as padding or precision. It passes the format to `vsnprintf` unchanged.

```swift
DrawText(TextFormat("%02.02f ms", frameTime), 10, 40, 20, .gray)
DrawText(TextFormat("FRAME: %02i", Int32(frame)), 10, 70, 20, .gray)
```

**Anti-pattern:** `TextFormat("%i", someInt)`. `%i` reads a 32-bit C `int` and Swift's `Int`
is 64-bit. Pass `Int32(value)` for `%i`, or use `%ld`. `%s` wants a C string, not a Swift
`String`, so interpolate strings instead.

**Pattern:** treat string results as values you own. `TextToUpper`, `GetFileExtension`,
`GetClipboardText`, `GetKeyName`, and the other functions that return raylib's buffers return
a copied `String`, or `String?` where `NULL` has a meaning.

**Anti-pattern:** wrapping results in `String(cString:)`, or porting C code that copies a
result before the next call. Both are unnecessary now. raylib's text helpers still cut at
1023 bytes, so prefer Swift's own methods (`uppercased()`, `split(separator:)`,
`replacingOccurrences`) for anything long. `TextSplit` returns pointers into a reused
buffer; use `split` instead.

**Pattern:** keep editable text in a Swift `String`, not a fixed `char` buffer with a length
and terminator. Pass it straight to `DrawText` and `MeasureText`.

## Input

**Pattern:** drain queued input with `while let`.

```swift
while let character = GetCharPressed() {      // Unicode.Scalar?
    if character.value >= 32, character.value <= 125, name.count < maxLength {
        name.unicodeScalars.append(character)
    }
}
while let key = GetKeyPressed() { … }          // KeyboardKey?
```

**Anti-pattern:** reading `GetCharPressed()` once per frame, or comparing to `0`. Fast typing
queues several characters in one frame, and the typed result is `nil` when empty, not `0`.

- `IsKeyPressed` and `IsMouseButtonPressed` fire once. Use them for actions.
- `IsKeyDown` and `IsMouseButtonDown` hold. Use them for movement, dragging, and panning.
- `GetGestureDetected()` returns a `Gesture` option set, empty when there's no gesture.
- Escape closes the window by default. Call `SetExitKey(.null)` when the game handles Escape.

## Threads and the main actor

raylib's drawing, input, window, and GPU functions are `@MainActor`. Calling one off the
main actor is a compile error, not a crash.

**Pattern:** decode on a background task, upload on the main actor.

```swift
let image = await Task.detached { LoadImage(path) }.value   // CPU decode, any thread
let texture = LoadTextureFromImage(image)                     // GPU upload, main actor
UnloadImage(image)
```

Free to call from anywhere: collision checks, spline points, color functions, image
loading and `ImageDraw*` (except functions that read the GPU or the default font), file
and wave loading, `MemAlloc`/`MemFree`, `TraceLog`, raymath, and rcamera's math. `Image` and
`Wave` are `Sendable` for this. Copies share memory, so don't change or unload one on one
thread while another uses it.

**Pattern:** mark C callbacks `nonisolated`. An audio stream callback runs on raylib's audio
thread, and in a main-actor target Swift's runtime check stops the program otherwise.

**Anti-pattern:** `DispatchQueue.global().async { LoadTexture(…) }`, `@preconcurrency import
Raylib`, or `nonisolated(unsafe)` to quiet isolation errors. The GL context belongs to the
thread that opened the window, and on macOS GLFW needs the main thread. Fix the isolation
instead.

## Resource lifetime

**Pattern:** keep raylib's order and make ownership explicit.

1. `SetConfigFlags`, then `InitWindow`, then `SetTargetFPS` and other window state.
2. Load textures, fonts, render textures, shaders, models, and audio once, after
   `InitWindow` (and `InitAudioDevice` for audio).
3. Check each with its validity function (`IsTextureValid`, `IsFontValid`, `IsModelValid`,
   `IsRenderTextureValid`, `IsShaderValid`, `IsSoundValid`) and report a failure clearly.
4. Run the frame loop.
5. Unload everything the program owns, then `CloseAudioDevice` and `CloseWindow`.

**Anti-pattern:** unloading in `deinit`. It can run after `CloseWindow`, or never for
globals. A class wrapper is fine for grouping, but call an explicit `unload()` before
closing the window.

**Anti-pattern:** loading in the frame loop, or before `InitWindow`. The first leaks GPU
memory every frame; the second gives a blank texture with id 0.

**Pattern:** find bundled files through `Bundle.module`, so the program runs from any
working directory.

```swift
import Foundation

func resourcePath(_ name: String) -> String {
    guard let url = Bundle.module.url(forResource: name, withExtension: nil, subdirectory: "resources") else {
        fatalError("Missing resource: resources/\(name) isn't in this target's bundle")
    }
    return url.path
}

let texture = LoadTexture(resourcePath("scarfy.png"))
```

**Anti-pattern:** `LoadTexture("resources/scarfy.png")`. It only works when run from the
source folder, and fails quietly with an invalid texture everywhere else.

**Pattern:** let Swift arrays replace C's `calloc`/`free` pairs for the program's own data.
They size and free themselves, and pass straight to C pointer parameters.

**Anti-pattern:** filling `Mesh` fields from Swift arrays. raylib frees mesh data itself in
`UnloadMesh`/`UnloadModel`, so that memory must come from `MemAlloc`:

```swift
func allocFloats(_ count: Int) -> UnsafeMutablePointer<Float> {
    guard let memory = MemAlloc(count * MemoryLayout<Float>.stride) else { fatalError("MemAlloc failed") }
    return memory.bindMemory(to: Float.self, capacity: count)
}
mesh.vertices = allocFloats(mesh.vertexCount * 3)
```

## Frame structure and cameras

**Pattern:** update state and read input, then draw. World content goes inside the camera
mode; the interface goes after it.

```swift
while !WindowShouldClose() {
    update(&game, GetFrameTime())

    BeginDrawing()
    ClearBackground(.rayWhite)
    BeginMode2D(camera)
    drawWorld(game)
    EndMode2D()
    drawHUD(game)
    EndDrawing()
}
```

**Anti-pattern:** changing game state while drawing, drawing the HUD inside `BeginMode2D`
(it moves with the world), or returning early before `EndDrawing` (black window, frozen
input).

**Pattern:** convert pointer positions explicitly with `GetScreenToWorld2D` or
`GetScreenToWorldRay`, and check the result against world bounds before indexing.

**Anti-pattern:** `GetMouseRay`. It's a C macro Swift can't see; call
`GetScreenToWorldRay(GetMousePosition(), camera)`.

raylib's `typedef Camera3D Camera` means `Camera` is raylib's type. If the project has its
own `Camera`, qualify the intended one.

## Render textures

**Pattern:** draw a render texture's color buffer with a negative source height, because
OpenGL stores it upside down.

```swift
let source = Rectangle(x: 0, y: 0, width: Float(target.texture.width), height: Float(-target.texture.height))
DrawTexturePro(target.texture, source, destination, .zero, 0, .white)
```

For pixel art, render at native size into the target, call
`SetTextureFilter(target.texture, .point)`, and scale by whole numbers. The
`window-letterbox` and `smooth-pixelperfect` examples show both.

## Shaders and materials

**Pattern:** index with the Swift subscripts.

```swift
shader[.vectorView] = GetShaderLocation(shader, "viewPos")
model.materials[0].maps[.diffuse].texture = texture
```

**Anti-pattern:** raw `locs[11]` or `maps[0]` indices. Assign textures to the material the
mesh uses (`model.meshMaterial`), not always material zero.

**Pattern:** pass whole values to `SetShaderValue`.

```swift
var position = camera.position
SetShaderValue(shader, shader[.vectorView], &position, .vec3)
```

**Anti-pattern:** `&camera.position.x` to send three floats. In Swift it can point at a
copy of that one `Float`, and the shader reads garbage for y and z.

rlgl has no Swift overloads, so its functions take `Int32` and its constants need
`.rawValue`. This is the one place `Int32` belongs.

## Pointers and C idioms

- An `Int` field is a Swift property, so it can't be passed with `&`. Pass the C field:
  `&font.glyphCountRawValue`.
- Pointer parameters don't take `nil`, except where raylib gives `NULL` a meaning:
  `LoadFontEx(path, 32, nil, 0)` loads the default characters.
- A C keyframe pose is a pointer, so Swift sees it as optional. Unwrap it once where
  raylib guarantees one per keyframe.
- C's `unsigned char` wraps; Swift's `UInt8` traps. Use `&-=` when fading alpha that may
  go below zero.
- C adds bools and tests ints for truth. Compare explicitly (`(y & 1) != 0`) and convert
  with `isDown ? 1 : 0`.
- C's `static` locals become globals or properties. C's function-pointer arrays become
  arrays of Swift closures.
- Use `TraceLog(.warning, "Loaded \(count)")`, not `print`, for messages that should
  respect `SetTraceLogLevel` and log callbacks. C's `TRACELOG()` macro isn't available.
- Use `DEG2RAD` and `RAD2DEG`, and the vector operators (`a + b * 2`, `.zero`, `.one`) over
  `Vector2Add(a, Vector2Scale(b, 2))`.

## Verify it

A build proves the types line up, not that the frame looks right.

- Run the program. For visual changes, capture a screenshot on a virtual display (Xvfb
  in a container or VM) rather than the active desktop, then look at the image. A capture
  can succeed on a blank frame.
- Keep game logic in plain Swift types that tests can drive without a window. Anything
  that touches the GPU or the default font, including `MeasureText`, needs `InitWindow`
  and belongs in a run, not a unit test.
- Report what was seen and what couldn't be checked, such as GPU behavior under software
  rendering, or macOS Retina scaling from a Linux capture.

## Symptoms

| Symptom | Likely cause |
| --- | --- |
| "'X' has been renamed to 'XRawValue'" | An `Int32` or `nil` argument; convert it to `Int` or drop the `nil` |
| "main actor-isolated … cannot be called" | raylib call off the main actor; move it, or add `defaultIsolation` |
| "unable to type-check this expression" | Mixed `Int`/`Float`; convert each value and split the expression |
| Crash in an audio callback | Callback isn't `nonisolated` |
| Wrong numbers from `TextFormat` | `%i` given a 64-bit `Int`; pass `Int32` or use `%ld` |
| Blank texture | Loaded before `InitWindow`, after `CloseWindow`, or from a relative path |
| Render target upside down | Positive source height; use `-height` |
| Blurry pixel art | Bilinear filter or fractional scale |
| HUD moves with the world | Drawn inside `BeginMode2D`/`BeginMode3D` |
| Black window | Drawing never reached `EndDrawing` |
| Enum cases missing after an update | Stale module cache; `swift package clean` |
| Typed characters dropped | `GetCharPressed` read once per frame instead of drained |
