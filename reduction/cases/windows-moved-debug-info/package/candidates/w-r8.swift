func g() async {}
struct N: ~Copyable {}
func f(_ a: Bool) async {
  if a {
    var x = N()
    if a { x = N() } else { _ = consume x }
    await g()
  }
  while a {
    if a { print() }
  }
}
