func g() async throws {}

func f(_ a: Int?, _ b: Bool) async {
  if var x = a {
    do {
      try await g()
      _ = consume x
    } catch {}
  }
  while b {
    if b {}
  }
}
