public protocol P {}

@attached(member, names: named(Inner))
public macro Nest() = #externalMacro(module: "SmallPlugin", type: "Nest")

@attached(extension, conformances: P)
public macro Conform() = #externalMacro(module: "SmallPlugin", type: "Conform")
