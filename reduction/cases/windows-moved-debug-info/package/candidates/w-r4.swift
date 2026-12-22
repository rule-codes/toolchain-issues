func g(_ x: inout Int) async throws {}
func f(_ a: Bool) async throws {
  if a {
    var x = 0
    try await g(&x)
    _ = consume x
  }
  while a {
    if a { print() }
  }
}
