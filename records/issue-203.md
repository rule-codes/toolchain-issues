# Record of issue #203: Compiler crashes in DCE on an inlined helper that chooses its argument behind a runtime condition

The full text of the issue before it was cut to what is wanted, found, decided and done (30 December 2026, job 11657). The program below crashed again on that day with Swift 6.4.4 (swift-6.4.4-RELEASE) on x86_64 Linux. The issue has no `swift-issue-*/` folder yet.

Swift 6.4.4 (swift-6.4.4-RELEASE), x86_64 Linux. `swift-frontend` crashes (signal 11, bad pointer dereference at 0x50) when it optimizes this file. It is standalone and shrunk by a script; a further cut by hand no longer crashed.

```
swiftc -O -wmo -parse-as-library -swift-version 6 -c crash.swift -o crash.o
```

```
While running pass SILFunctionTransform "DCE" on SILFunction "$s...7SchemasV3add_2in2to10isOptional..."
```

```swift
nonisolated(unsafe) let number = Int(CommandLine.arguments.count) - 1000
func flip(_ n: Int) -> Bool { n == number }
func flip(_ n: Int, _ v: Bool) -> Bool { n == number ? !v : v }

struct Failure: Error { var name: String }
struct Occurrence { var minimum: UInt; var maximum: UInt?
  var isOptional: Bool { minimum == 0 }
  var isRepeated: Bool { maximum.map { $0 > 1 } ?? true } }
struct Object { var members: [String: String] = [:]; subscript(_ n: String) -> String? { get { members[n] } set { members[n] = newValue } } }
struct Fields { var names: [String] = []; var schemas: [String: Object] = [:]; var required: Set<String> = []
  mutating func add(_ name: String, _ schema: Object, isRequired: Bool) {
    guard let held = schemas[name] else { names.append(name); schemas[name] = schema; if isRequired { required.insert(name) }; return }
    if held["type"] != "array" { schemas[name] = Self.list(held) }
    if isRequired { required.insert(name) } }
  static func list(_ item: Object) -> Object { var l = Object(); l["type"] = "array"; return l } }
struct Name: Hashable { var namespace: String?; var local: String }
struct Element { var name: String; var type: Name; var isNillable: Bool }
indirect enum Particle { case element(Element, Occurrence); case reference(Name, Occurrence); case model(Bool, [Particle], Occurrence); case group(Name, Occurrence); case any }
struct Schema { var target: String? }

struct Schemas {
  var elements: [Name: Element]; var groups: [Name: (Particle?, Schema)]; var prefixes: [String: String]?; var left: [String] = []
  mutating func type(_ n: Name) throws(Failure) -> Object { if n.local.isEmpty { throw Failure(name: n.local) }; return Object(members: ["type": n.local]) }
  mutating func element(_ n: Name) throws(Failure) -> Object { guard let e = elements[n] else { throw Failure(name: n.local) }; return try type(e.type) }
  mutating func add(_ particle: Particle, in schema: Schema, to fields: inout Fields, isOptional: Bool = false, isRepeated: Bool = false, within seen: Set<Name> = []) throws(Failure) {
    switch particle {
    case .any: return
    case .element(let e, let o):
      let name = Name(namespace: schema.target, local: e.name)
      let written = try type(e.type)
      if !flip(2) { add(written, name, o, to: &fields, isOptional: isOptional || e.isNillable, isRepeated: isRepeated) }
    case .reference: return
    case .model: return
    case .group: return
    }
  }
  private func add(_ schema: Object, _ name: Name, _ o: Occurrence, to fields: inout Fields, isOptional: Bool, isRepeated: Bool) {
    if (flip(9) ? o.maximum != 0 : o.maximum == 0) { return }
    var schema = schema
    if let ns = name.namespace, let p = prefixes?[ns] { schema["xml"] = p + ns }
    let isList = isRepeated || o.isRepeated
    fields.add(name.local, flip(10, isList) ? Fields.list(schema) : schema, isRequired: !isOptional && !o.isOptional)
  }
}
@main struct M { static func main() throws { var s = Schemas(elements: [:], groups: [:], prefixes: nil); var f = Fields(); try s.add(.any, in: Schema(), to: &f); print(f) } }
```

**Where it was found.** `rule codes break` on `rule-codes/openapi` at `18936a7`, target `OpenAPI WSDL`. The package itself builds; the copy with the breaks put in does not. The function is `OpenAPI.WSDL.Schemas.add(_:in:to:isOptional:isRepeated:within:)`, into which a small helper is inlined. The helper returns early under one condition and then passes `condition ? Fields.list(schema) : schema` as an argument. Taking out either of the two breaks in the helper stops the crash.

**Way around.** Assign before the call instead of choosing in the argument: `if isList { schema = Fields.list(schema) }`.

**What it did to the tool.** `rule codes break` ends with "UNMEASURED: the broken copy does not build, and no break is the cause: error: Build failed". It does not say that the compiler crashed, nor in which function, although the compiler names it.

Found by job 10144.


