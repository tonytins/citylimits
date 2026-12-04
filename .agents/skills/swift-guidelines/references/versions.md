# Version Differences

Read this when a feature, flag, or behavior may not exist on the project's toolchain, when
raising a package's tools version, or when code behaves differently on two toolchains.

Check the project's toolchain with `swift --version` and the oldest one it claims with
`swift-tools-version` in `Package.swift`. A feature listed here for 6.3 isn't safe in a
package whose tools version says 6.2, even if your own toolchain builds it.

**Sources.** Release notes on the [Swift blog](https://www.swift.org/blog/), the
[Swift Evolution dashboard](https://www.swift.org/swift-evolution/) filtered by version,
and the Revision History in [swiftlang/swift-book](https://github.com/swiftlang/swift-book).
Entries marked **checked** were compiled or run on Swift 6.4.3, and 6.3 entries also on
6.3.3. A check shows a feature exists by that release; that it's new there comes from
the sources above. Entries without the mark are from release notes only.

## Telling versions apart

| Question | Where to look |
| --- | --- |
| Which toolchain is running? | `swift --version` |
| Which toolchains does the package claim? | `swift-tools-version` in `Package.swift` |
| How is the source interpreted? | `swiftLanguageModes`, or the tools version's default (mode 6 from 6.0) |
| Which future behaviors are on? | `.enableUpcomingFeature(…)` and `.enableExperimentalFeature(…)` in `swiftSettings` |
| Which upcoming features does this compiler know, and which mode turns each on? | `swiftc -print-supported-features`, a JSON list with `enabled_in` for each |
| Which OS does an API need on Apple platforms? | The API's availability in Apple's documentation, and a macOS build |
| Which proposals shipped in a release? | The Evolution dashboard, filtered by version |

## Swift 6.4 (September 2026)

### Language

Optional `some`, `@diagnose`, `await` in `defer`, and `withTaskCancellationShield` all fail
on 6.3.3, so 6.4 is their floor. **Checked.**

- **Optional `some` and `any` without parentheses** (SE-0521). `some Rocket?` instead of
  `(some Rocket)?`. **Checked.**
- **`@diagnose`** (SE-0522) changes a warning group's level for one declaration.
  **Checked:**

  ```swift
  @diagnose(DeprecatedDeclaration, as: error)
  func strictPath() { legacyCall() }   // error: 'legacyCall()' is deprecated

  @diagnose(DeprecatedDeclaration, as: ignored)
  func bridge() { legacyCall() }       // no diagnostic
  ```

  The group name is the bracketed tag at the end of a diagnostic, such as
  `[#DeprecatedDeclaration]`. Prefer fixing the warning; use `ignored` only with a
  comment that says why.
- **`await` in `defer`** (SE-0493). Async cleanup in a `defer` block runs to completion
  before the scope exits. **Checked.**
- **`~Sendable`** suppresses a type's inferred `Sendable` conformance. **Checked:** 6.3.3
  rejects it with `'~Sendable' requires -enable-experimental-feature TildeSendable`. On
  older toolchains, use `@available(*, unavailable) extension T: Sendable {}`.
- Module selectors and `@c` also appear in the 6.4 post, but both shipped in 6.3; see
  below.

### Standard library

New ownership-aware types for noncopyable values and borrowed memory: borrow accessors
(SE-0507), `Ref` and `MutableRef` (SE-0519), `UniqueBox` (SE-0517), `UniqueArray`
(SE-0527), the `Iterable` protocol for borrowing iteration (SE-0516), borrowing access to
optionals of noncopyable types (SE-0532), `withTemporaryAllocation` (SE-0524), and safe
`RawSpan` loads and stores (SE-0525). Noncopyable types can conform to `Equatable`,
`Comparable`, and `Hashable`. `Span` bridges to C++ `std::span`.

These are new standard library types, so on Apple platforms they need a new enough OS as
well as the 6.4 toolchain. Check availability before using them in a package with an
older `platforms` floor.

### Concurrency

- **`withTaskCancellationShield`** (SE-0504) runs a closure that ignores the surrounding
  task's cancellation, for cleanup that must finish. **Checked.**

  ```swift
  defer {
    await withTaskCancellationShield { await connection.close() }
  }
  ```

### Swift Testing

- **XCTest interop** (ST-0021). XCTest assertions inside `@Test` are now recognized. The
  `SWIFT_TESTING_XCTEST_INTEROP_MODE` environment variable sets how. **Checked**, with a failing `XCTAssertEqual` inside `@Test`:

  | Mode | Result |
  | --- | --- |
  | `limited` (default) | A warning, "Replace XCTest API such as 'XCTAssert'…", and the test **passes** |
  | `complete` | The test fails |
  | `strict` | The run stops with a fatal error |
  | `none` | Ignored, and the test passes with no warning |

  A failing `#expect` inside an `XCTestCase` fails that test in the default mode, as it
  already did on 6.3.3.

  **On 6.3 and earlier, a failing `XCTAssert` inside `@Test` passes silently**, with no
  warning. **Checked** on 6.3.3, which also ignores `SWIFT_TESTING_XCTEST_INTEROP_MODE`.
  Search a 6.3 suite for `XCTAssert` inside `@Test` functions; nothing else will find them.

  Set `SWIFT_TESTING_XCTEST_INTEROP_MODE=complete` in CI while migrating a suite, so a
  leftover `XCTAssert` can't pass silently.
- **`CustomTestReflectable`** (ST-0022) customizes the values shown in a failed expectation.
- **Repeating test cases** (ST-0024) to chase flaky tests.
- **`Transferable` attachments** (ST-0023), on Apple platforms only.

### SwiftPM

- **Swift Build is the default build system** on Linux, macOS, and Windows. **Checked:**
  build products now live under `.build/out/Products/Debug`, with `.build/debug` left as a
  symbolic link. `--build-system native` still works but warns that it's deprecated.
  Scripts should ask for the path with `swift build --show-bin-path` rather than hard-code
  `.build/<triple>/debug`.
- **SBOM generation** (SE-0509) in SPDX or CycloneDX format.
- Android builds through Swift Build without a post-install script.

### Tools and platforms

- Debug info tracks modules precisely, so LLDB no longer imports them by name, and debug
  builds and dSYM bundles are smaller.
- The Swift extension for VS Code is on Open VSX and picks toolchains through `swiftly`.
- Embedded Swift supports `any Protocol` existentials and throwing `any Error`.
- The Android SDK is built with NDK 30.

## Swift 6.3 (March 2026)

### Language

- **Module selectors** (SE-0491). `ModuleA::getValue()` picks one module's declaration
  when two imported modules share a name, where a plain `getValue()` fails with
  `ambiguous use of 'getValue()'`. `Swift::Task { … }` reaches the standard library's
  type past a local one. **Checked** on 6.3.3 with two real modules.
- **`@c` and `@implementation`** (SE-0495). `@c` exposes a Swift function or enum to C,
  and `@c(Name)` sets the C name. Only `public` declarations reach the generated header
  (`-emit-clang-header-path`); an internal `@c` function compiles but is left out.
  `@c @implementation` implements a declaration from an imported C header instead, and a
  mismatch fails with `global function 'f' of type '(Int64) -> Int64' does not match type
  '(Int32) -> Int32' declared by the header`. **Checked** on 6.3.3 and 6.4.3, which emit
  the same header.
- **Library performance attributes.** `@specialized(where T == Int)` (SE-0460) ships a
  prespecialized version of a generic API, `@inline(always)` guarantees inlining for
  direct calls, and `@export(implementation)` exposes a function body to clients of an
  ABI-stable library. **Checked** that each compiles on 6.3.3. The spelling is
  `@specialized`; `@specialize` is an unknown attribute. These trade code size and library
  evolution for speed, so use them only when profiling shows the need.

### Swift Testing

- **Warning issues** (ST-0013). `Issue.record("…", severity: .warning)` is reported but
  doesn't fail the test. **Checked** on 6.3.3.
- **Cancelling a test** (ST-0016). `try Test.cancel("reason")` stops the current test or
  argument case without failing it, for example to skip one unsupported argument.
  **Checked** on 6.3.3.
- **Image attachments** (ST-0014, ST-0015, ST-0017) on Apple platforms and Windows.
- Exit tests can capture values (ST-0012).

### SwiftPM

- A preview of Swift Build, with `--build-system swiftbuild`. **Checked:** the default on
  6.3.3 is still `native`, with products in `.build/<triple>/debug`.
- `swift package show-traits` lists a package's traits. **Checked** on 6.3.3.
- Libraries used only by macros can share prebuilt swift-syntax.

### DocC

Experimental Markdown output, per-page static HTML, and code block options such as
`highlight=` and `showLineNumbers`. Each needs a flag; the swift-docc skill covers them.

### Platforms

First official Swift SDK for Android.

## Swift 6.2 (September 2025)

- **Default isolation** per target, `.defaultIsolation(MainActor.self)` in `swiftSettings`.
  Needs tools version 6.2. **Checked.**
- **`@concurrent`** and the **`NonisolatedNonsendingByDefault`** upcoming feature
  (SE-0461). With the feature on, a `nonisolated` `async` function runs on the caller's
  actor, and `@concurrent` marks one that should always leave it. **Checked:** the feature
  is off by default in mode 6, and both 6.3.3 and 6.4.3 list it under
  `-print-supported-features` as `"enabled_in": "7"`, so it becomes the default in
  language mode 7.
- **Raw identifiers** (SE-0451). Backticks can hold any name, such as
  ``func `parses an empty file`()``. Before 6.2, backticks only let a keyword be used as a
  name. **Checked.**
- **`InlineArray`** (SE-0453), its `[3 of Int]` shorthand, and integer generic parameters
  such as `struct Vector<let count: Int>` (SE-0452). **Checked.** `InlineArray` needs
  macOS 26 or the matching OS on other Apple platforms: with an older deployment target,
  6.4.3 reports `'InlineArray' is only available in macOS 26.0 or newer`.
- TSPL added sections for implicit `Sendable`, `Copyable`, and `BitwiseCopyable`
  conformance and for `if case` patterns.

## Swift 6.1 (March 2025)

- **`nonisolated` on types and extensions** (SE-0449), so a main-actor type can opt a whole
  extension out. **Checked.**
- **Trailing commas** in parameter lists, tuples, and other comma-separated lists
  (SE-0439). **Checked.**
- Clang reads API notes for C struct fields, which C-wrapping packages such as
  raylib-swift depend on.

## Swift 6.0 (September 2024)

- **Language mode 6.** Data-race checks become errors. Tools version 6.0 makes it the
  default; set `swiftLanguageModes: [.v5]` to stay on mode 5 while migrating.
- **Typed throws** (SE-0413), `throws(SomeError)`. **Checked.**
- **Swift Testing** ships with the toolchain, so `import Testing` needs no package
  dependency.
- **`Mutex`** in the `Synchronization` module. On Apple platforms it needs macOS 15 or the
  matching OS.

## Running an older toolchain

- Run a build on one toolchain with `swiftly run swift build +6.3.3`, and keep its
  products apart with `--scratch-path` so two toolchains don't share `.build`.
- **An older toolchain with a newer Xcode SDK can fail on flags it doesn't know.** Swift
  6.3.3 with Xcode 27.2's macOS SDK failed every compile with
  `unknown argument: '-target-arch-variant'`. Pointing `SDKROOT` at an SDK of the same era
  fixed it:

  ```sh
  SDKROOT=/Library/Developer/CommandLineTools/SDKs/MacOSX26.5.sdk \
      swiftly run swift test --scratch-path .build-6.3 +6.3.3
  ```

  `ls /Library/Developer/CommandLineTools/SDKs` lists what's installed. This was seen on
  macOS; it wasn't tried on Linux.

## Older features worth knowing the floor for

| Feature | Since |
| --- | --- |
| `if` and `switch` expressions | 5.9 |
| `package` access level | 5.9 |
| `if let x` shorthand | 5.7 |
| Regex literals (`/a+/` in mode 6, `#/a+/#` in mode 5) | 5.7 |
| `some` in parameter position | 5.7 |
