# Naming and API Design

Read this when naming anything, designing or reviewing an API, or answering a Swift naming
question. It follows Swift's [API Design Guidelines](https://www.swift.org/documentation/api-design-guidelines/),
with project defaults on top.

## Naming

Clarity at the point of use comes first, even at the cost of a few extra characters.

- Name variables, parameters, and associated types after their role, not their type. A
  `String` might be `title` or `identifier`.
- Include every word needed to remove ambiguity at the call site, and drop words that
  carry no information there.
- When a type is too weak to convey a role, such as two `Int` parameters in a row, the
  name has to do that work.
- If the natural name collides with a keyword or native type, adjust it rather than
  fight the collision. A `Bool` case naturally called `true` becomes `isTrue`.

**Anti-pattern:** naming by type (`string`, `array`, `dict`) or by Hungarian prefix
(`strTitle`, `arrItems`). The type is already in the declaration.

Raw identifiers (Swift 6.2 and later) allow any characters between backticks, such as
``func `parses an empty file`()``. Use them for test names, where they read as
sentences in the test report. Don't use them for API that other code calls.

### Terminology

- Prefer a common word over an obscure one with the same meaning. Keep terms of art for
  when they capture something that would otherwise be lost, and use them in their
  established sense.
- Avoid abbreviations, especially nonstandard ones.
- Follow Swift and platform precedent rather than simplifying a name at the cost of
  conflicting with convention.

### Protocols

- If the type *is something*, use a noun: `Sequence`, `View`, `Repository`.
- If it *is doing something*, use an `ing` adjective: `Loading`, `Generating`.
- If *something is done to* it, use an `able` or `ible` adjective: `Comparable`,
  `Codable`.

## API Design

### Names

- Favor names that read as grammatical English at the call site.
- Start factory methods with `make`: `x.makeIterator()`.
- The first argument to an initializer or factory shouldn't form a phrase with the base
  name: `x.makeWidget(cogCount: 47)`.
- Name functions after their side effects:
  - No side effects: a noun phrase, such as `x.distance(to: y)`.
  - Side effects: an imperative verb phrase, such as `x.sort()` or `x.append(y)`.
  - For mutating and nonmutating pairs, a verb operation uses the imperative for mutating
    and `ed` or `ing` for nonmutating (`sort`, `sorted`). A noun operation uses the noun
    for nonmutating and a `form` prefix for mutating (`union`, `formUnion`).
- Booleans read as assertions about the receiver: `x.isEmpty`, `line1.intersects(line2)`.

### Argument labels

- Omit labels when the arguments can't usefully be told apart: `min(a, b)`,
  `zip(first, second)`.
- Omit the first label in a value-preserving conversion: `Int64(someUInt32)`.
- When the first argument is part of a prepositional phrase, start the label at the
  preposition: `x.removeBoxes(havingLength: 12)`, `x.move(from: start, to: end)`.
- Otherwise, if it's part of a grammatical phrase, fold those words into the base name
  and omit the label: `x.addSubview(y)`.

**Anti-pattern:** a `Bool` parameter that switches behavior, like
`load(path, true)`. Use a label at minimum, and an enum when there are, or may soon be,
more than two meanings.
