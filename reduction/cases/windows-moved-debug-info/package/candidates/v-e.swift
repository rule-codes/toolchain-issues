struct N: ~Copyable {}
func g() async {}
func c(_ n: consuming N) {}
func t() async throws {}
func f(_ n: consuming N, _ a: Bool) async {
  await g()
  if a { n = N() }
  while Bool.random() {
    if Bool.random() {
      print()
    }
  }
}
