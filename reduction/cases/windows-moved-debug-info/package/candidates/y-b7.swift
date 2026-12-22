func g() async throws {}

func f(_ a: Int?, _ b: Bool) async throws {
  if var x = a {
    try await g()
    _ = consume x
  }
  while b {
    if b {}
  }
}
