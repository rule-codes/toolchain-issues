# Record of issue #206: A distributed call through a @Resolvable stub decodes `any P` as the wrong type and crashes

### Owner

swiftlang/swift (compiler, standard library, runtime, SourceKit)

### Why this owner

One file that imports only `Distributed`, compiled with the swift.org toolchains. The wrong type is chosen in `lib/IRGen/GenDistributed.cpp`, in `decodeArguments`: the replacement of `any P` by `$P` is guarded by `Target.getThunk()`, which is empty for a protocol requirement. Read in the source of 2026-12-12; not proven by a fix.

### Upstream action

Comment on an existing open issue

It goes on the open draft pull request swiftlang/swift#94053.

### Crash signature

```
crashed: yes
phase: Program ended by signal 5
requires: Fatal error: decode Greeter
```

From `issue-reduce` on main-snapshot-2026-12-11. The signal is the program's own `fatalError`. `swift repro.swift` does not show the bug: the interpreter stops earlier with `targetAccessorNotFound`.

### Toolchain matrix

| Toolchain | `swiftc --version` | Result |
|---|---|---|
| 6.4.4 | Apple Swift version 6.4.4 (swift-6.4.4-RELEASE) | does not reproduce (refuses the program: `any Greeter` does not conform to `Codable`) |
| 6.5.x-snapshot-2026-12-11 | Apple Swift version 6.5-dev (LLVM a100509213461dd, Swift 76453fdde1c598a) | reproduces |
| main-snapshot-2026-12-11 | Apple Swift version 6.6-dev (LLVM 48f014d944eab26, Swift e1de4d705f1c0d5) | reproduces |

macOS 27.3.1 arm64, run by hand on 2026-12-30 with the program below. Linux and Windows are not tried.

### Regression range

No regression: `any P` parameters came with swiftlang/swift#89411, merged on 2026-06-24.

### Duplicate search

swiftlang/swift, 2026-12-30, open and closed:

- `gh search issues distributed Resolvable existential --repo swiftlang/swift`: none
- `gh search issues distributed Resolvable stub --repo swiftlang/swift`: 88400
- `gh search issues decodeNextArgument --repo swiftlang/swift`: 93930, 93195, 92961, 73704, 74291
- `gh search prs distributed Resolvable existential --repo swiftlang/swift`: 94053
- `gh search prs distributed Resolvable stub --repo swiftlang/swift`: 95130, 94054, 93165, 92045, 89861
- `gh search prs decodeNextArgument --repo swiftlang/swift`: 16 merged pull requests

By their titles, none of the issues is about this. Two open draft pull requests were read:

- swiftlang/swift#94053 decodes `$P` for protocol requirements too. Its test `distributed_actor_resolvable_stub_any_return.swift` passes an `any Greeter` through the stub. Its description names only containers.
- swiftlang/swift#95188 moves this code to SILGen. Its `getDistributedAccessorBodyTarget` passes over protocol requirements.

Neither was built.

Verdict: no issue; swiftlang/swift#94053 probably fixes it, so a comment there and no new issue.

### Minimal reproduction

```swift
import Distributed

final class System: DistributedActorSystem, DistributedTargetInvocationEncoder, DistributedTargetInvocationDecoder, DistributedTargetInvocationResultHandler {
  typealias SerializationRequirement = Codable
  typealias InvocationDecoder = System
  typealias ResultHandler = System

  func resolve<A>(id: Int, as: A.Type) -> A? { nil }
  func assignID<A>(_: A.Type) -> Int { 0 }
  func actorReady<A>(_: A) {}
  func resignID(_: Int) {}
  func makeInvocationEncoder() -> System { self }
  func remoteCall<A: DistributedActor, E: Error, R: Codable>(on _: A, target: RemoteCallTarget, invocation: inout System, throwing: E.Type, returning: R.Type) async throws -> R where A.ID == Int { fatalError() }
  func remoteCallVoid<A: DistributedActor, E: Error>(on actor: A, target: RemoteCallTarget, invocation: inout System, throwing: E.Type) async throws where A.ID == Int {
    try await executeDistributedTarget(on: actor, target: target, invocationDecoder: &invocation, handler: self)
  }

  func recordGenericSubstitution<T>(_: T.Type) {}
  func recordArgument<V: Codable>(_: RemoteCallArgument<V>) throws {}
  func recordReturnType<R: Codable>(_: R.Type) throws {}
  func recordErrorType<E>(_: E.Type) {}
  func doneRecording() {}

  func decodeGenericSubstitutions() -> [Any.Type] { [$Greeter.self] }
  func decodeNextArgument<A: Codable>() throws -> A { fatalError("decode \(A.self)") }
  func decodeErrorType() -> Any.Type? { nil }
  func decodeReturnType() -> Any.Type? { nil }

  func onReturn<S: Codable>(value: S) async throws {}
  func onReturnVoid() {}
  func onThrow<E>(error: E) {}
}

@Resolvable
protocol Greeter: DistributedActor where ActorSystem == System {
  distributed func meet(_: any Greeter)
}

let greeter = try $Greeter.resolve(id: 0, using: System())
try await greeter.meet(greeter)
```

```sh
swiftc repro.swift -o repro && ./repro
```

It prints `Fatal error: decode Greeter`. Right is `decode $Greeter`. The program stops by its own `fatalError`; a decoder that uses the type crashes with a bad memory access (exit status 139).

Control: with a `distributed actor Server: Greeter`, `Server.resolve` in place of `$Greeter.resolve`, and no generic substitutions, it prints `decode $Greeter`.

### Reproduces on

main-snapshot-2026-12-11

### Reduction record

- Reduced by hand, from 2,962 to 1,822 bytes.
- `issue-reduce repro.swift --keep-arguments --require 'Fatal error: decode Greeter' -- swiftly run swiftc {} -o repro +main-snapshot-2026-12-11 '&&' ./repro`: `Reduced 1822 → 1818 bytes (33 lines) in 1 steps, 291 runs, 2 passes (last pass kept nothing: fixed point)`. The step drops the last `try`, which the program keeps for its reader.
- Shorter forms not taken, since they weaken the report: `SerializationRequirement = Any`, a call of `executeDistributedTarget` with a mangled name written out, and the library's own result handler through `unsafeBitCast`.
- The same result with `-O` and with `-swift-version 6`, and with the toolchain's own `libswiftDistributed` as with that of macOS.
- Independent review: reproduced from the draft alone on both snapshots, 2026-12-30, by a third reviewer; the first two each made the program smaller. No declaration, call, constraint, conformance or argument could be removed, in 2,994 variants. `final` can go, with a warning that is an error in Swift 6 mode, and `.Type` in three signatures; both are kept. The corrections to the text are adopted, except that the list of what a 6.5 change needs is left out.
- Seen beside it, not reduced: a program that passed `some P` through the stub crashed as well, on 6.4.4 and on both snapshots, although the right type was decoded in this small program. It may be another bug.

### Upstream draft

Comment on swiftlang/swift#94053:

The requirement accessor change here also seems to fix a crash that exists today without containers, on main and 6.5.x. `distributed_actor_resolvable_stub_any_return.swift` describes it for results. It also happens for a plain `any P` parameter called through the `$P` stub; `echo` there passes one, but I think the fake decoder's `as? Argument` would not show it. `decodeNextArgument` is asked for `any P` instead of `$P`, so a decoder that calls `A(from:)` crashes on the missing conformance. Through the concrete actor type it is asked for `$P`.

```swift
import Distributed

final class System: DistributedActorSystem, DistributedTargetInvocationEncoder, DistributedTargetInvocationDecoder, DistributedTargetInvocationResultHandler {
  typealias SerializationRequirement = Codable
  typealias InvocationDecoder = System
  typealias ResultHandler = System

  func resolve<A>(id: Int, as: A.Type) -> A? { nil }
  func assignID<A>(_: A.Type) -> Int { 0 }
  func actorReady<A>(_: A) {}
  func resignID(_: Int) {}
  func makeInvocationEncoder() -> System { self }
  func remoteCall<A: DistributedActor, E: Error, R: Codable>(on _: A, target: RemoteCallTarget, invocation: inout System, throwing: E.Type, returning: R.Type) async throws -> R where A.ID == Int { fatalError() }
  func remoteCallVoid<A: DistributedActor, E: Error>(on actor: A, target: RemoteCallTarget, invocation: inout System, throwing: E.Type) async throws where A.ID == Int {
    try await executeDistributedTarget(on: actor, target: target, invocationDecoder: &invocation, handler: self)
  }

  func recordGenericSubstitution<T>(_: T.Type) {}
  func recordArgument<V: Codable>(_: RemoteCallArgument<V>) throws {}
  func recordReturnType<R: Codable>(_: R.Type) throws {}
  func recordErrorType<E>(_: E.Type) {}
  func doneRecording() {}

  func decodeGenericSubstitutions() -> [Any.Type] { [$Greeter.self] }
  func decodeNextArgument<A: Codable>() throws -> A { fatalError("decode \(A.self)") }
  func decodeErrorType() -> Any.Type? { nil }
  func decodeReturnType() -> Any.Type? { nil }

  func onReturn<S: Codable>(value: S) async throws {}
  func onReturnVoid() {}
  func onThrow<E>(error: E) {}
}

@Resolvable
protocol Greeter: DistributedActor where ActorSystem == System {
  distributed func meet(_: any Greeter)
}

let greeter = try $Greeter.resolve(id: 0, using: System())
try await greeter.meet(greeter)
```

```sh
swiftc repro.swift -o repro && ./repro
```

This prints `Fatal error: decode Greeter`; I expect `decode $Greeter`. Tried on macOS arm64 with the main and 6.5.x snapshots of 2026-12-11. I have not built this PR.

Could the non-container part go to 6.5 separately?

### Readiness

- [x] The reproduction is one file and one command, and uses no rule.codes code or third-party package.
- [x] The matrix was run with the minimal reproduction, on toolchains installed from swift.org or the stated Xcode.
- [x] The duplicate search covered open and closed issues and pull requests in the owner's repository.
- [x] An independent reviewer reproduced it from the draft alone and found nothing left to remove.

### Filing record

Approved by Coen: 2026-12-30 ("Yes", to posting this comment under his account).

Filed: https://github.com/swiftlang/swift/pull/94053#issuecomment-8226754964
