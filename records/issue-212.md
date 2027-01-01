# Record of issue #212: Embedded: emitting array class metadata crashes on a vtable destructor with no name

The full text of the issue before it was cut to what is wanted, found, decided and done (1 January 2027, job 12548). The issue has no `swift-issue-*/` folder yet.

**Found** on 1 January 2027 while building a web client with Swift 6.4.4-RELEASE and the SDK `swift-6.4.4-RELEASE_wasm-embedded`, on Linux x86_64. The compiler ends while emitting the class metadata of `_ContiguousArrayStorage<IETF.RFC.`8259`.Encode.Encoder.Step>`, a private enum that the JSON encoder keeps in an array.

```
LLVM ERROR: out of memory        (signal 6; other runs end with signal 11)
While emitting lazy specialized class metadata for type '_ContiguousArrayStorage<IETF.RFC.`8259`.Encode.Encoder.Step>'
While lowering address of SIL function "@".
  IRGenModule::getAddrOfSILFunction -> LinkEntity::mangleAsString
  ClassMetadataBuilderBase::addDestructorFunction -> emitEmbeddedVTable -> emitLazySpecializedClassMetadata
```

The function being lowered has an empty name, so the vtable's destructor seems to point at a function that no longer exists (an inference from the stack, not checked in a compiler build).

### Reproducer

```sh
swift build -c release --swift-sdk swift-6.4.4-RELEASE_wasm-embedded --build-system native
```

`Package.swift`

```swift
// swift-tools-version: 6.4
import PackageDescription

let package = Package(
    name: "repro",
    platforms: [.macOS(.v27)],
    dependencies: [
        .package(url: "https://github.com/rule-codes/interface", branch: "main"),
        .package(url: "https://github.com/rule-codes/json", branch: "main", traits: ["Macros"]),
        .package(url: "https://github.com/rule-codes/http", branch: "main"),
        .package(url: "https://github.com/rule-codes/cardinal", branch: "main"),
        .package(url: "https://github.com/rule-codes/ietf-rfc-9110", branch: "main"),
        .package(url: "https://github.com/rule-codes/http-router", branch: "main", traits: ["Interface", "JSON"]),
    ],
    targets: [
        .target(
            name: "Contract",
            dependencies: [
                .product(name: "Interface", package: "interface"),
                .product(name: "JSON", package: "json"),
                .product(name: "JSON Macros", package: "json"),
                .product(name: "HTTP", package: "http"),
                .product(name: "Cardinal", package: "cardinal"),
                .product(name: "HTTP Router", package: "http-router"),
                .product(name: "HTTP Router Interface", package: "http-router"),
                .product(name: "HTTP Router JSON", package: "http-router"),
                .product(name: "IETF RFC 9110", package: "ietf-rfc-9110"),
            ]
        ),
        .executableTarget(
            name: "repro",
            dependencies: ["Contract", .product(name: "HTTP Router Interface", package: "http-router")],
            linkerSettings: [.linkedLibrary("swiftUnicodeDataTables", .when(platforms: [.wasi]))]
        ),
    ],
    swiftLanguageModes: [.v6]
)

for target in package.targets {
    target.swiftSettings = [
        .enableUpcomingFeature("NonisolatedNonsendingByDefault"),
        .enableUpcomingFeature("InternalImportsByDefault"),
        .enableUpcomingFeature("MemberImportVisibility"),
    ]
}
```

`Sources/Contract/Entries.swift`

```swift
public import HTTP
public import HTTP_Router
public import HTTP_Router_Interface
public import HTTP_Router_JSON
public import Interface
import IETF_RFC_9110
public import JSON
import JSON_Macros
public import Cardinal

public enum Refusal: Swift.String, Swift.Error, Swift.Hashable, Swift.Sendable {
    case unavailable
}

extension Refusal: JSON.Coded {}

@Interface(inputConformances: ["Swift.Hashable", "Swift.Sendable", "JSON.Coded"], inputAttributes: "@Coded")
public struct Entries: Entries.Interface, Sendable {
    public protocol Interface {
        func sign(line: Swift.String) async throws(Refusal)
        func newest(limit: Cardinal) async throws(Refusal) -> Page
    }
}

extension Refusal: HTTP.Failure {
    public static func unreachable(_ error: any Swift.Error) -> Self { .unavailable }
    public static func unreadable(_ error: HTTP.Router.Error) -> Self { .unavailable }
}

extension Entries.Sign: HTTP.Acknowledged {
    public static var route: HTTP.Route<Input> {
        .post
        "entries"
        HTTP.Body.json(Swift.String.self)
    }
}

extension Entries: HTTP.Interface {}

@Coded
public struct Page: Swift.Hashable, Swift.Sendable, JSON.Coded {
    public var entries: [Entry]
}

extension Entries.Newest: HTTP.Operation {
    public static var route: HTTP.Route<Input> {
        .get
        "entries"
        HTTP.Query.Field<Cardinal>("limit")
    }
}

@Coded
public struct Entry: JSON.Coded, Swift.Hashable, Swift.Sendable {
    public let id: Cardinal
    public let line: Swift.String
    public let person: Swift.String
}
```

`Sources/repro/main.swift`

```swift
import Contract
import HTTP_Router_Interface

let entries = Entries(sending: { _ in fatalError() })
```

Dependency revisions of this run: cardinal dd33ae556, http 07dc262e1, http-router c3ef57be5, ietf-rfc-8259 6acda0899, ietf-rfc-9110 a6529c646, interface 65f7e7a59, json ceff3b423.

### What changes the result

The crash goes away when any one of these is removed or changed: the `sign` operation, the `newest` operation, the body of `sign`, `Page.entries` (or its element made `String`), or `Cardinal` (replaced by `Int`, with the fields that use it removed).

In the larger client it also crashed at `-Onone`, with `-disable-sil-perf-optzns`, and with dead function elimination or the performance specializer disabled. Changing the encoder's code does not help: with its deep path made non-generic and kept out of clients, the same crash came for `_ContiguousArrayStorage<Range<Int>>`.

**Not tried.** Development toolchains, macOS, and Embedded targets other than WebAssembly. This record has no folder with a test yet: the case needs these packages and the WebAssembly SDK.

**Wanted.** The package above compiles.

**Workaround.** None found.
