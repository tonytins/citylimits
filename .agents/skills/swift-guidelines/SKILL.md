---
name: swift-guidelines
description: Swift workflow, patterns, and anti-patterns for working in a real package, covering toolchain and tools-version choices, language modes, Apple availability on cross-platform code, naming, comments, control flow, optionals, value and reference types, protocols, extensions, API design, error handling and typed throws, concurrency and Sendable, memory safety, access control, package structure, Swift Testing, verification, and common compiler errors. Use this whenever Swift comes up in any form, including writing, editing, refactoring, reviewing, or explaining Swift code; changing or reviewing .swift files or Package.swift; fixing errors like "risks causing data races", "is not concurrency-safe", "main actor-isolated", "overlapping accesses", or "is only available in macOS"; or answering a Swift API-design or style question, even if nobody asks for "guidelines" or a "style guide".
---

# Swift Guidelines

These are defaults. When one disagrees with the project's existing conventions or
instructions, follow the project and mention the tension briefly. The examples show
patterns and aren't templates to copy.

Most sections pair a **pattern** with the **anti-pattern** it replaces. An anti-pattern
is something that compiles somewhere, often in language mode 5 or on Linux, and fails
or misbehaves somewhere else.

[The Swift Programming Language](https://docs.swift.org/swift-book/) (TSPL) is the
reference for language behavior. Its site renders with JavaScript, so a plain fetch
returns an empty page. The source is readable Markdown in `TSPL.docc` at
[swiftlang/swift-book](https://github.com/swiftlang/swift-book): `LanguageGuide/` for
concepts, `ReferenceManual/` for exact rules, and `RevisionHistory/` for what changed in
each release. The book tracks the newest Swift, so check a feature against the project's
toolchain before using it. For DocC comments and catalogs, use the swift-docc skill if
it's available.

Two references hold detail this file only summarizes:

- [references/api-design.md](references/api-design.md): naming, terminology, protocol
  names, and API design. Read it when naming something public or reviewing an API.
- [references/versions.md](references/versions.md): what changed in each release from
  Swift 6.0 to 6.4, and which features need which toolchain. Read it when a feature may
  be newer than the project's toolchain or tools version, or when behavior differs
  between toolchains.

## Workflow

### Check the toolchain first

- Run `swift --version`. Language features, diagnostics, and defaults change between
  releases, and this file was checked against Swift 6.4.3. Look up anything that may be
  newer than the project's toolchain in [references/versions.md](references/versions.md).
- Read `Package.swift`. Note the tools version, language modes, `platforms`, upcoming
  features, `defaultIsolation`, and targets.
- Check which toolchains and platforms CI covers, so you know what your own run can't
  show.

### Before changing code

- Read the code around the change and match its style. Formatting comes from the
  project's `.editorconfig`, `.swift-format`, or format script, not from this file.
- Ask when a design decision is open, such as which protocol to use or whether an
  abstraction earns its keep. Expect first drafts of APIs and names to change.

### Reviewing Swift

Beyond correctness, look for:

- New standard library or Foundation APIs that need a newer Apple OS than the package
  supports.
- Changes to public names, signatures, error types, or `Sendable` conformance that
  existing callers would notice.
- Syntax or APIs newer than the declared tools version implies.
- Force unwraps, `try!`, `try?` that drops an error worth reporting, `@unchecked
  Sendable`, `nonisolated(unsafe)`, and `@preconcurrency` without a stated reason.
- Closures stored on `self` that capture `self` strongly.

### Larger changes

Break a change that spans many files or systems into named, sequential phases, starting
with scaffolding. Leave the project working after each phase. If the project has its own
process for this, follow that instead.

## Design

- Build things to be tried early, and rebuild the clumsy parts rather than patching
  around them. Detouring to build a throwaway tool is fine when it lightens the task.
- Apply Occam's razor: don't add language features or abstractions beyond what the
  problem needs. Weigh a feature by how easily a programmer can use its power, not by its
  theoretical ceiling.
- A function or tool should do one thing well. This limits scope, not size, and matters
  less for GUIs.
- Supporting older platforms can force more complex code. That complexity is the cost of
  the constraint, not a failure of the razor.

## Toolchains and Compatibility

Three settings are easy to mix up, and they fail differently:

| Setting | Controls | When it's too new |
| --- | --- | --- |
| Tools version | Which toolchains can read the manifest | The toolchain refuses the package |
| Language mode | How the source is interpreted | Newer compilers still accept older modes |
| Apple availability | Which APIs exist on the user's OS | Compile error on Apple platforms only |

### Tools version

**Pattern:** set `swift-tools-version` to the oldest toolchain you actually build and test
against, not the newest one installed. If only one toolchain is tested, that is the
honest value.

- **Raising it drops older toolchains.** They fail with `package 'x' is using Swift tools
  version 6.2.0 but the installed version is 6.1.0`, and dependency resolution treats
  those releases as ineligible and falls back to an earlier release, or fails if none
  qualifies.
- **It also sets the default language mode.** Below 6.0 the default is mode 5, and from
  6.0 it's mode 6. Set `swiftLanguageModes` explicitly to change the mode on its own.

**Anti-pattern:** lowering the tools version and calling the package compatible. The tools
version doesn't limit syntax: a newer compiler accepts newer syntax under an older tools
version, then an older toolchain fails on it. To support an older toolchain, add it to CI
or install it with `swiftly` and run the build there.

### Language mode

Adopt a newer manifest and a newer language mode as separate steps when that's easier.
Features can differ by mode: a bare `/a+/` regex literal compiles in mode 6 but not in
mode 5, where `#/a+/#` works instead. Mode 6 turns data-race checks from warnings into
errors, so expect most of the migration work in [Concurrency](#concurrency).

Upcoming features let a package adopt one future behavior at a time, with
`.enableUpcomingFeature("Name")` in a target's `swiftSettings`. Name the feature in the
commit, since it changes how existing code compiles.

### Apple availability

On Apple platforms the standard library ships with the OS, so an API can need a newer OS
than the toolchain suggests. `Regex` is the classic case: a toolchain that has it still
reports `'Regex' is only available in macOS 13.0 or newer` for an older deployment
target. `Mutex` from `Synchronization` has the same kind of limit.

**Anti-pattern:** treating a clean Linux build as proof. Availability isn't enforced there,
so `Regex`, `Mutex`, and even `@available(macOS 99, *)` compile without complaint.
Cross-platform packages need a macOS CI job, and when you can't run one, check the API's
availability in Apple's documentation and say it's unverified. Don't state exact OS
versions from memory.

There are two ways to handle a newer API:

```swift
// Raise the floor for every Apple user of the package, in Package.swift.
platforms: [.macOS(.v13), .iOS(.v16)],
```

```swift
// Keep the floor, and guard the newer path.
if #available(macOS 13, iOS 16, *) {
  useRegex()
} else {
  useManualScan()
}
```

Raising the floor is simpler, but it's a breaking change for those users. Check whether a
simpler API already covers the need before doing either. Foundation also differs across
platforms, so test on each one a package claims to support.

## Naming and API Design

Clarity at the point of use comes first, even at the cost of a few extra characters. Name
things after their role, not their type, and make calls read as English at the call site.
For the full rules on names, terminology, protocol names, argument labels, and side
effects, read [references/api-design.md](references/api-design.md) whenever you name
something public or review an API.

**Anti-pattern:** naming by type (`string`, `array`, `dict`) or by Hungarian prefix
(`strTitle`, `arrItems`). The type is already in the declaration.

**Anti-pattern:** a `Bool` parameter that switches behavior, like `load(path, true)`. Use a
label at minimum, and an enum when there are, or may soon be, more than two meanings.

Raw identifiers (Swift 6.2 and later) allow any characters between backticks, such as
``func `parses an empty file`()``. Use them for test names, where they read as sentences in
the test report. Don't use them for API that other code calls.

## Comments

- Keep comments sparse, since well-named code needs fewer of them.
- Write DocC comments for all `public` APIs, and elsewhere only when naming can't carry
  the meaning.
- Describe what the code does now, not its history. "Renamed from X" and "previously did
  Y" belong in commit messages.
- Write plain, short sentences without em dashes.
- Document the complexity of any computed property that isn't O(1), since readers assume
  property access is cheap.

**Anti-pattern:** a comment that restates the line below it, like `// Increment count`
above `count += 1`. Say why, or say nothing.

## Control Flow

Prefer flat, linear logic over deep branching.

- Use `switch` where it fits. A `switch` over an enum you own should list every case
  rather than end in `default`, so adding a case flags every place that needs it.
- Otherwise use `if`, and invert it or use `guard` when that removes a level of nesting.
- Filter loops with `where` instead of wrapping the body in `if`:
  `for value in values where value > 500 { }`.
- Use `if` and `switch` as expressions to assign a value once (Swift 5.9 and later).

```swift
let label = switch score {
case 90...: "great"
case 50..<90: "fine"
default: "low"
}
```

**Anti-pattern:** declaring a `var` and assigning it in every branch. The expression form
keeps the value a `let`, and the compiler checks every branch produces one.

**Anti-pattern:** `default` in a `switch` over your own enum just to save typing. A new
case then falls into `default` silently. For imported C or framework enums, which can
grow, keep `@unknown default` instead.

## Optionals

**Pattern:** unwrap once, with the shorthand, at the point where `nil` stops making sense.

```swift
guard let config else {
  throw LoadError.missingConfig(path: path)
}
if let name = user?.profile?.displayName { greet(name) }
let port = settings.port ?? 8080
```

**Anti-pattern:** checking for `nil` and then force unwrapping, as in
`if value != nil { use(value!) }`. Bind it instead.

**Anti-pattern:** implicitly unwrapped properties (`var model: Model!`) to avoid writing an
initializer. They move a compile-time check to a crash. Initialize the property, make it
optional, or make it a `let` set in `init`.

**Anti-pattern:** `??` with a made-up default that hides a missing value, such as
`?? ""` for a required field. If `nil` means bad input, report it.

## Value and Reference Types

**Pattern:** start with a `struct` or `enum`. Values are copied on assignment, so no other
code can change them behind your back, and they're `Sendable` when their contents are.
Reach for a `class` when the thing has identity that must be shared, such as a cache, a
connection, or a node in a graph with cycles. Mark classes `final` unless they're
designed for subclassing.

**Anti-pattern:** a `class` by default, carried over from other languages. It brings
shared mutable state, reference cycles, and `Sendable` work that a `struct` wouldn't
need.

### Reference cycles

Swift frees a class instance when its last strong reference goes away. Two objects that
hold each other strongly are never freed, and nothing warns about it.

**Pattern:** break cycles where one side doesn't own the other. A delegate or parent link
is `weak`. A closure stored on `self` captures `self` weakly or captures only the values
it needs.

```swift
final class Loader {
  weak var delegate: LoaderDelegate?
  var onFinish: (() -> Void)?

  func start() {
    onFinish = { [weak self] in
      self?.delegate?.loaderDidFinish()
    }
  }
}
```

**Anti-pattern:** `[weak self]` on every closure by reflex. A closure that isn't stored,
such as one passed to `map` or awaited inline, can't create a cycle. **Anti-pattern:**
`[unowned self]` to avoid an optional. It crashes if the closure outlives `self`; use it
only when the lifetimes are tied by construction.

## Protocols

Compose a type's behavior from small protocols rather than sharing it through class
inheritance. Each protocol should represent one capability, and a type conforms to as
many as it needs. This gives shared behavior and interchangeable types without a forced
single lineage or a base class bloated with behavior only some subclasses use.

```swift
protocol Adoptable {
  var ownerName: String { get }
  var name: String { get }
}

protocol Protecting {
  func protect()
}

struct Cat: Adoptable, Protecting {
  var ownerName: String
  var name: String

  func protect() { print("\(name) protects the home.") }
}

func adopt(_ pet: some Adoptable) {
  print("\(pet.ownerName) adopted \(pet.name).")
}
```

Using protocols as types:

- **Pattern:** `some Protocol` for parameters and return types. It keeps the concrete type
  known to the compiler, and it works with protocols that have associated types.
- Use `any Protocol` when the concrete type really varies, such as a mixed array. It
  stores the value in a box. Write `any` explicitly even where the compiler allows a bare
  protocol name; the `ExistentialAny` upcoming feature makes the bare form a warning.
- Use `associatedtype` and `Self` sparingly.
- Group related protocols with a `typealias`: `typealias CityData = WeatherData & LocationData`.
- Take care with `Any`, `AnyObject`, and unconstrained generics, which make ambiguous
  overloads easy to create.

**Anti-pattern:** `[any Shape]` or `func draw(_ shape: any Shape)` when every element or
call has one concrete type. Use a generic or `some` and skip the box.

**Anti-pattern:** a protocol with one conforming type and no test double, written in case
a second one appears. Add the protocol when the second type does.

`Copyable`, `Sendable`, and `BitwiseCopyable` are inferred when a type meets their
requirements, so writing them out changes nothing, except for `public` types, covered
under [Concurrency](#concurrency).

## Extensions

An extension needs a reason beyond splitting a file. If pasting every extension back into
the type's main declaration would change nothing about what it does, the type shouldn't
have been split.

Good reasons:

- **Protocol defaults.** Give defaults only for the protocol's own requirements, and
  sparingly. A conforming type can implement a requirement more simply, such as a
  synchronous method satisfying an `async` requirement.
- **Public API.** When a type has both internal and public surface, put the public API in
  an extension directly below the type, marked `// MARK: - Public API`. Keep private
  members in the type, and skip the split if everything is public. Stored properties
  must stay in the type, but an extension can hold computed ones. Members of a
  `public extension` are public by default.
- **Conformances and shared utilities.** Extensions can add a conformance outside a type's
  own file, or add a utility to a type you don't own. Put the utility on the most general
  type that fits, such as `clamped(to:)` on `Comparable`.

**Anti-pattern:** a method in a protocol extension that isn't a requirement of the
protocol, with the same name as a method on a conforming type. Calls through
`some Protocol` or `any Protocol` use the extension's version, not the type's, because
only requirements are dispatched dynamically.

## Access Control

**Pattern:** keep the default `internal` and widen only what callers need. Use `private`
for details of one declaration, `package` (tools version 5.9 and later) for code shared
between targets of one package that outside users shouldn't see, `public` for API, and
`open` only for classes and members designed to be subclassed or overridden from another
module.

**Anti-pattern:** `public` on everything in a library. Every public name is a promise, and
removing it later is a breaking change. **Anti-pattern:** `@testable import` as the only
way the package's own targets reach each other. Use `package`.

## Error Handling

- Use `guard` for early exits.
- Propagate errors with `try`. Avoid `try!` and force unwraps unless failure truly can't
  happen, and say why when it isn't obvious.
- Use `defer` for cleanup that has to run on every return path.
- Validate input and report failures explicitly. Don't return a success-shaped value that
  hides one.

**Pattern:** an error enum whose cases carry what the caller needs to explain or recover.

```swift
enum ConfigError: Error {
  case missingFile(path: String)
  case invalidValue(key: String, value: String)
}
```

**Anti-pattern:** `try?` on an operation whose failure the user should hear about. It
turns a reason into `nil`. Use it only where "failed" and "absent" really mean the same
thing.

**Anti-pattern:** returning `-1`, `""`, or `nil` to mean "something went wrong". Throw.

### Typed throws

`throws(SomeError)` (Swift 6.0 and later) limits a function to one error type, so callers
can `switch` over it exhaustively and `throw .empty` works in the shorthand.

```swift
enum StatisticsError: Error, Equatable {
  case noRatings
  case invalidRating(Int)
}

func summarize(_ ratings: [Int]) throws(StatisticsError) -> Int {
  guard !ratings.isEmpty else { throw .noRatings }
  …
}

do {
  try summarize(ratings)
} catch {
  switch error {   // error is StatisticsError here
  case .noRatings: …
  case .invalidRating(let value): …
  }
}
```

TSPL limits typed throws to three cases: embedded code that can't allocate, errors that
are an internal detail of a module and always handled inside it, and generic code that
only passes along a closure's errors. Plain `throws` is the default everywhere else.

**Anti-pattern:** typed throws on public API that calls other modules or may fail in new
ways later. Adding a case to the error type, or widening it to `any Error`, breaks every
caller's exhaustive `catch`.

## Concurrency

Mode 6 checks for data races at compile time. Treat its errors as design feedback, not
noise to silence.

- Don't mark a function `async` unless it actually suspends.
- Prefer value types that are naturally `Sendable`.
- Use `@unchecked Sendable` only when you're protecting the state yourself, such as with
  a `Mutex` or lock, and say how in a comment.

### Main actor

**Pattern:** for an app, game, or tool with one thread of UI or state, set the target's
default isolation and opt work out of it, instead of marking types one by one. This
needs tools version 6.2.

```swift
.executableTarget(
  name: "App",
  swiftSettings: [.defaultIsolation(MainActor.self)]
)
```

Then mark CPU-heavy or blocking work `nonisolated`, or `@concurrent` for an `async`
function that should always leave the caller's actor. Libraries usually keep the default
`nonisolated` so callers choose.

**Anti-pattern:** `@MainActor` on most types in a target, or `DispatchQueue.main.async`
mixed with `async`/`await`. The compiler can't check work hopped through a dispatch queue.

### Where nonisolated async functions run

In Swift 6.4.3 with language mode 6, a `nonisolated` `async` function still runs off the
caller's actor by default, so passing it a main-actor object fails with
`sending 'self.box' risks causing data races`. The `NonisolatedNonsendingByDefault`
upcoming feature makes such functions run on the caller's actor instead, and the error
goes away. Check `Package.swift` for the feature before reasoning about where code runs,
since the same source behaves differently with and without it. `swiftc
-print-supported-features` lists it as enabled in language mode 7, so it will become the
default there.

### Sendable

**Pattern:** mark `public` value types `Sendable` explicitly. Swift infers `Sendable` only
for non-public types, so a public struct of `Int`s is still non-`Sendable` to other
modules.

```swift
public struct Reading: Sendable {
  public var value: Int
}
```

Without it, a client's `struct Batch: Sendable { var readings: [Reading] }` fails with
`stored property 'readings' of 'Sendable'-conforming struct 'Batch' contains non-Sendable
type 'Reading'`. Adding the conformance later is safe; removing it breaks callers.

To keep a type deliberately non-`Sendable`, such as a wrapper around a file descriptor,
write `@available(*, unavailable) extension FileDescriptor: Sendable {}`, which also
stops other code from adding the conformance. Swift 6.4 also accepts
`struct FileDescriptor: ~Sendable`, which suppresses only the inferred conformance; 6.3
rejects it without an experimental flag.

**Anti-pattern:** `@preconcurrency import`, `nonisolated(unsafe)`, or `@unchecked Sendable`
to make an error go away. Each moves the check from the compiler to you. Use them only
for a dependency that hasn't adopted concurrency yet, or state that a lock really
guards, and say which in a comment.

### Global state

**Pattern:** make global and `static` state a `let` of a `Sendable` type, isolate it to an
actor, or guard it with `Mutex`.

```swift
@MainActor var settings = Settings()
static let shared = Registry()   // Registry is Sendable
```

**Anti-pattern:** `static var shared` or a top-level `var` in a library. Mode 6 reports
`var 'x' is not concurrency-safe because it is nonisolated global shared mutable state`.

### Tasks

- Prefer structured concurrency: `async let` for a fixed number of child tasks and
  `withTaskGroup` or `withThrowingTaskGroup` for a variable number. Children are cancelled
  and awaited with their parent.
- `Task { }` inherits the current actor, priority, and task-local values. `Task.detached`
  inherits none of them. Reach for `Task.detached` only when the work must not run on the
  current actor and `@concurrent` or `nonisolated` doesn't fit.
- Check `Task.isCancelled` or call `try Task.checkCancellation()` in long loops.

**Anti-pattern:** `Task { try await save() }` in synchronous code with nothing reading the
result. The error is dropped and nobody can cancel it. Keep the task's handle, or handle
the error inside the task.

**Anti-pattern:** capturing a `var` or a non-`Sendable` object in `Task.detached` and still
using it outside. Mode 6 reports `sending value of non-Sendable type '() async -> ()'
risks causing data races`. Pass a copy, or keep the work on one actor.

## Memory Safety

Swift requires exclusive access to a variable while it's being modified, and checks it at
compile time where it can and at run time otherwise.

**Anti-pattern:** passing the same variable as two `inout` arguments, or reading an array
inside a closure while an element of it is passed `inout`.

```swift
modify(&value, &value)
// error: inout arguments are not allowed to alias each other

bump(&numbers[0]) { numbers[1] }
// error: overlapping accesses to 'numbers', but modification requires exclusive access
```

Copy the value to a local first, then write it back. Accesses to separate stored
properties of a local `struct` don't conflict, but the same accesses to a class property
or a global can, and those are caught at run time.

## Package Structure

- Library conventions, such as the public API split, assume other code will import the
  package. In an executable that nothing imports, keep them only where they aid clarity.
- A monolithic package has one library or executable target holding all of its code,
  across as many files as make sense. Small tools and GUIs are often monolithic,
  including SwiftUI apps and those using drop-in replacements such as SwiftCrossUI. This
  describes the current target structure, so revisit it as the project grows.
- When part of a package grows a purpose of its own, or other programs could use it,
  consider moving it into its own package with a library product. Other packages can then
  depend on it, and it builds and tests by itself.
- A library target in the same package is a lighter option, for code that only needs a
  module boundary or is shared between that package's own targets. Other packages can't
  import it unless a library product exposes it.
- Testing alone doesn't call for either one. A test target can depend on an executable
  target and reach its code with `@testable import`.
- `package` access stops at the package boundary. Code that moves to another package has
  to make what its callers use `public`.

### Creating and managing packages

**Pattern:** create and change packages with `swift package`, then review the manifest it
writes. Run `swift package <subcommand> --help` for what the installed toolchain supports.

```sh
# In a new, empty directory named Core
swift package init --type library

# In the package that will use it, here with an executable target named App
swift package add-dependency ../Core --type path
swift package add-target-dependency Core App --package Core
```

| Command | Use |
| --- | --- |
| `swift package init --type <type>` | Start a package: `library` (the default), `executable`, `tool` (uses Swift Argument Parser), `empty`, and others |
| `swift package add-dependency <url> --from <version>` | Depend on another package |
| `swift package add-target-dependency <product> <target> --package <package>` | Let a target import that package's product |
| `swift package add-target <name> --type <type>` | Add a `library`, `executable`, `test`, or `macro` target |
| `swift package add-product <name> --targets <target>` | Expose a target to other packages |
| `swift package resolve`, `swift package update` | Fetch dependencies, or move them to newer allowed versions |
| `swift package describe`, `swift package show-dependencies` | See the package's targets and dependency graph |

- Adding a dependency takes two steps: the package, then the target that uses it.
- `init` sets the tools version to the installed toolchain's. Lower it if the package
  supports older ones; see [Tools version](#tools-version).
- Edit `Package.swift` by hand for what the commands don't cover, such as `platforms`.

**Anti-pattern:** releasing a package that depends on another by local path. It builds
on its own, but a package that requires it by version fails to resolve, with `'lib'
depends on an unstable-version package 'core'`. Give the dependency a URL and a version
before tagging the release.

## Tests

- Use Swift Testing (`import Testing`, `@Test`) rather than XCTest for new tests, unless
  the suite already uses XCTest.
- Reduce duplication with shared helpers above the tests that use them, and generate
  cases with `@Test(arguments:)`. Two argument lists produce every combination, so pair
  them with `zip()` when you want them matched by position.
- Cover both the internals and the public API, since each can hide bugs the other misses.
  `@testable import` reaches internal code.
- Keep fixtures realistic. Hand-written samples tend to contain only the shapes their
  author already knows about, so test against real data when it's available.

```swift
@Test func `empty input throws`() {
  #expect(throws: StatisticsError.noRatings) { try summarize([]) }
}

@Test(arguments: zip([[1, 2], [3]], [3, 3]))
func `sums ratings`(ratings: [Int], expected: Int) throws {
  #expect(try summarize(ratings) == expected)
}
```

**Anti-pattern:** `XCTAssertEqual` inside an `@Test`. In Swift 6.4's default `limited`
interop mode, a failing `XCTAssert` there only adds a warning, and the test still passes.
On 6.3 it passes with no warning at all. Use one framework's assertions per test, and on
6.4 run CI with
`SWIFT_TESTING_XCTEST_INTEROP_MODE=complete` while migrating so leftovers fail. The
modes are in [references/versions.md](references/versions.md).

**Anti-pattern:** `Task.sleep` or a fixed delay to wait for async work. Await the work
directly, or use `confirmation` for callbacks.

**Anti-pattern:** a `for` loop of cases inside one `@Test`. The first failure hides the
rest; use `arguments:` so each case reports on its own.

## Verifying

A build proves the types line up and a passing suite proves the tests pass. Neither
shows the program does what was asked.

1. Run `swift build` and `swift test`. Use `swift test --filter <name>` while iterating,
   then run the whole suite.
2. Run the project's format script if it has one. `swift format` ships with the
   toolchain.
3. Run the program when the change affects what it does, and check its output against
   what was asked. For a library, call it from a small scratch package outside the
   repository, which also proves the public API is enough without `@testable`.
4. For a cross-platform package, build on each platform CI claims, or say which you
   couldn't. A Linux build doesn't check Apple availability, and a macOS build doesn't
   check Foundation's Linux gaps.
5. For a graphical program, look at it. Capture a screenshot on a virtual display rather
   than the active desktop, and look at the image, since a capture can succeed on a blank
   frame.
6. Report what was checked, which toolchain and platform ran it, and what wasn't, such as
   Apple platforms from a Linux machine or an older toolchain the tools version claims.

## Symptoms

Messages are from Swift 6.4.3; older toolchains word some differently.

| Symptom | Cause and fix |
| --- | --- |
| `package 'x' is using Swift tools version 6.2.0 but the installed version is 6.1.0` | Tools version newer than the toolchain. Install a newer toolchain, or lower the tools version and build with the older one to prove it. |
| `'Regex' is only available in macOS 13.0 or newer` | API newer than `platforms`. Raise the floor or guard with `#available`. Linux won't show this. |
| Builds on Linux, fails on macOS CI | Apple availability, or a Foundation API that differs by platform. |
| Builds on 6.2, fails on an older toolchain the package claims | Newer syntax under an older tools version. Build with that toolchain. |
| `sending 'x' risks causing data races` | A non-`Sendable` value crosses actors and is still used on this side. Make it `Sendable`, pass a copy, or keep the work on one actor. Check for `NonisolatedNonsendingByDefault`. |
| `sending value of non-Sendable type '() async -> ()' risks causing data races` | A task closure captures a `var` or non-`Sendable` object. Capture a copy, or don't detach. |
| `var 'x' is not concurrency-safe because it is nonisolated global shared mutable state` | Global or `static var`. Make it a `let`, isolate it to an actor, or guard it with `Mutex`. |
| `let 'x' is not concurrency-safe because non-'Sendable' type 'Y' may have shared mutable state` | A global or `static let` holding a class or other non-`Sendable` value. Make `Y` `Sendable`, or isolate `x` to an actor. |
| `main actor-isolated property 'x' can not be referenced from a nonisolated context` | Main-actor state read from nonisolated code. Isolate the caller, or `await` from an `async` context. |
| `stored property 'x' of 'Sendable'-conforming struct 'Y' contains non-Sendable type 'Z'` | `Z` is public from another module and not marked `Sendable`. Add the conformance in its module. |
| `expression is 'async' but is not marked with 'await'` | Missing `await`, or the call crosses to another actor. |
| `use of protocol 'P' as a type must be written 'any P'` | `ExistentialAny` is on. Write `any P`, or use `some P` or a generic. |
| `inout arguments are not allowed to alias each other` | Same variable passed as two `inout` arguments. Copy one to a local. |
| `overlapping accesses to 'x', but modification requires exclusive access` | `x` is read while it's being modified. Copy to a local, then write back. |
| `Simultaneous accesses to …, but modification requires exclusive access` at run time | Same conflict on a class property or global, which the compiler can't see. |
| Memory grows and `deinit` never runs | A reference cycle, often a stored closure capturing `self`. Capture `self` weakly. |
| An error disappears and a value is just `nil` | `try?` on a failure that needed reporting. Propagate it. |
| `unable to type-check this expression in reasonable time` | A long expression mixing literals, operators, and overloads. Split it into named parts with explicit types. |
| A test passes no matter what, with "Replace XCTest API such as 'XCTAssert'" | `XCTAssert` inside `@Test` under the default `limited` interop mode. Use `#expect` or `#require`, and `SWIFT_TESTING_XCTEST_INTEROP_MODE=complete` in CI. |
| `unknown argument: '-target-arch-variant'` on every compile | An older toolchain, such as 6.3.3, with a newer Xcode SDK. Point `SDKROOT` at an SDK of the same era; see [references/versions.md](references/versions.md). |
| `'~Sendable' requires -enable-experimental-feature TildeSendable` | Swift 6.3 or older. Use an unavailable `Sendable` extension instead. |
| A script can't find the built binary after moving to 6.4 | Swift Build is the default, and products moved to `.build/out/Products/Debug`. Use `swift build --show-bin-path`. |
| `'InlineArray' is only available in macOS 26.0 or newer` | Newer standard library types need a newer Apple OS as well as the toolchain. See [references/versions.md](references/versions.md). |
| `macro 'expect(throws:…)' requires that 'E' conform to 'Equatable'` | `#expect(throws: SomeError.case)` compares values. Make the error `Equatable`, or pass `SomeError.self`. |
| A conforming type's method is ignored through `some P` | The method lives only in a protocol extension, not in the protocol's requirements. |
