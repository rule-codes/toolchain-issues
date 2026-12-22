func g() async {}
func f(_ a: Bool) async {
  var x = 0
  if a {
    x = 1
    _ = consume x
  }
  await g()
  while a {
    if a { print() }
  }
}
