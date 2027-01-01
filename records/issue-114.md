# Record of issue #114: Language gap: a parameter pack cannot hold noncopyable types (draft pitch)

The full text of the issue before it was cut to what is wanted, found, decided and done (20 December 2026 sweep of long issues).

A parameter pack cannot hold noncopyable types: the compiler refuses `each T: ~Copyable`. No Swift Evolution proposal covers it yet, so this is a gap in the language and not a bug. This record holds the state of things and a draft pitch for the Swift forums.

It is the second of two things that block a flat choice over a pack in coder and http-router. The first is the same-element requirement, #113.

### State, 2026-12-17

- **The language.** SE-0427 (Noncopyable Generics): "Noncopyable tuples and parameter packs are a straightforward generalization which will be discussed in a separate proposal." SE-0390 describes the wanted tuple: noncopyable if any of its elements is. No such proposal was found in the swift-evolution repository (files and pull requests), and no pitch in two searches of the forum.
- **The compiler, packs** (observed on 6.4.4 and main-snapshot-2026-12-11, macOS arm64). `func f<each C: ~Copyable>(_ c: repeat borrowing each C) {}` gives "cannot suppress '~Copyable' on type 'each C'". The same for `~Escapable` (observed on main only).
- **The compiler, tuples.** Without a flag: "tuple with non-'Copyable' element type 'N' is not supported". The experimental flag `MoveOnlyTuples` exists, and 6.4.4 accepts it. With it, a generic struct that stores `(A, B)` with `~Copyable` parameters compiles, but reading elements of a borrowed tuple fails: "'t' is borrowed and cannot be consumed" (observed on 6.4.4 and main).
- **Work in progress.** `swiftlang/swift` pull request 93185 (open) fixes borrows of noncopyable tuples behind that flag. It leaves the default rejection in place.
- **Interest.** In June 2024 Slava Pestov listed "Noncopyable packs and tuples" and "Same-element requirements" among the main remaining limitations of packs (https://forums.swift.org/t/72482). In the thread on `~Copyable` in standard library protocols a reader asked for noncopyable packs (https://forums.swift.org/t/83083).

### What has to come first

1. Noncopyable tuples. A struct stores a pack as a tuple, so packs need them.
2. An implementation. A review normally expects one; a pitch does not.

### Draft pitch

Not posted. Posting needs Coen's yes. The syntax and rules below are a proposal of this draft, and nothing here has been implemented.

# Noncopyable tuples and parameter packs

## Introduction

We propose that tuples may have noncopyable elements, and that a type parameter pack may suppress `Copyable`. SE-0427 left both to a separate proposal.

## Motivation

A result builder that combines values of different types wants one flat result:

```swift
struct Choice<each Option: Parser> {
  let options: (repeat each Option)
}
```

Today this works only if every option is copyable. A library that also supports noncopyable options has to nest pairs instead:

```swift
struct Either<A: Parser & ~Copyable, B: Parser & ~Copyable>: ~Copyable {
  let a: A
  let b: B
}
extension Either: Copyable where A: Copyable, B: Copyable {}
```

A builder with 30 options then makes a type that is 30 levels deep. That has real costs:

- The runtime checks a nested conditional `Copyable` conformance in time 2^depth (https://github.com/swiftlang/swift/issues/95605). A request router with about 30 routes made tests hang.
- `buildPartialBlock` makes a new value for each option, and each one holds all the options before it. In an unoptimized build they all stay in one stack frame. In a model with 64 options of 320 bytes, the frame was 1,994 KB for nested pairs and 84 KB for one `buildBlock` over a pack (Swift 6.4.4, macOS arm64).

The other ways out are to copy or box each value, or to write an overload for each number of options.

## Proposed solution

Allow `~Copyable` on a type parameter pack, and noncopyable elements in a tuple:

```swift
struct Choice<each Option: Parser & ~Copyable>: ~Copyable {
  let options: (repeat each Option)

  init(_ options: repeat consuming each Option) {
    self.options = (repeat each options)
  }
}

extension Choice: Copyable where repeat each Option: Copyable {}
```

## Detailed design

**Packs.** `each T: ~Copyable` removes the default requirement `repeat each T: Copyable`, as `T: ~Copyable` does for a scalar parameter. Without it nothing changes. The elements of one pack may be a mix of copyable and noncopyable types.

**Tuples.** A tuple type is `Copyable` if and only if all its elements are. `(repeat each T)` is `Copyable` if and only if `repeat each T: Copyable` holds.

**Parameters.** A parameter of type `repeat each T`, where `each T` is `~Copyable`, must state its ownership, as a scalar parameter does: `repeat borrowing each T`, `repeat consuming each T` or `repeat inout each T`. The ownership holds for each element.

**Expansion.** In `repeat f(each value)`, each element is borrowed or consumed as the parameter of `f` says. An expansion that consumes the elements consumes the whole pack or tuple.

**Elements of a tuple.** The elements of a tuple with a known shape can be borrowed, mutated and consumed independently, with the rules that SE-0429 gives for the stored properties of a struct.

**Iteration.** `for element in repeat each value` borrows each element when `each T` is `~Copyable`.

## Source compatibility

The change is additive. Code that does not write `~Copyable` on a pack keeps its meaning.

## ABI compatibility

Existing declarations do not change. To add `~Copyable` to a pack of a public declaration later has the same effect on its symbol as for a scalar parameter under SE-0427. Whether metadata for a tuple with a noncopyable element needs a new runtime is an open question; if so, the feature has a minimum deployment target where that metadata is used.

## Open questions

1. Should tuples and packs be one proposal, or tuples first?
2. Does iteration need an explicit `borrowing` or `consuming` form?
3. Should `~Escapable` be part of this? Its lifetime dependencies for a pack need a design of their own.

## Alternatives considered

- **Only packs, without tuples.** A struct could then not store the pack.
- **Keep nested pairs.** See the motivation.
- **Box each element.** It costs an allocation per element, and unique ownership is lost if the box is shared.

### Next steps

1. Check the rules above against what `MoveOnlyTuples` does now.
2. Ask on the forum whether somebody already works on this, before a full pitch.
3. Coen decides whether and when to post.

## Whether to report it (1 January 2027)

Not a compiler fault: a parameter pack of noncopyable types is a gap in the language, with no Evolution proposal. The record holds a draft pitch for the Swift forums, which is not a bug report.
