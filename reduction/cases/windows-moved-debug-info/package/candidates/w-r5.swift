func g() async {}
func f(_ a: Bool) async {
  if a {
    var x = 0
    x = 1
    await g()
    if a { _ = consume x }
  }
  while a {
    if a { print() }
  }
}
