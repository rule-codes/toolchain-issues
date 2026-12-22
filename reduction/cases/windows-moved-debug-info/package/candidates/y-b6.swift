func g() async throws {}

func f(_ a: Int?, _ b: Bool) async {
  guard var x = a else { return }
  do {
    do {
      try await g()
      _ = consume x
    } catch {}
  }
  while b {
    if b {}
  }
}
