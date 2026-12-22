struct N: ~Copyable {}
func g() async {}
func c(_ n: consuming N) {}
func t() async throws {}
func f(_ a: Bool) async {
  if a {
    let n = N()
    do {
      try await t()
      c(n)
    } catch {}
  }
  while Bool.random() {
    if Bool.random() {
      print()
    }
  }
}
