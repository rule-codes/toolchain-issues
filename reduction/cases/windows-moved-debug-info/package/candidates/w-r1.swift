func g(_ x: inout Int) async throws {}
func f(_ a: Bool) async {
  if a {
    var x = 0
    do {
      try await g(&x)
      _ = consume x
    } catch {}
  }
  while a {
    if a { print() }
  }
}
