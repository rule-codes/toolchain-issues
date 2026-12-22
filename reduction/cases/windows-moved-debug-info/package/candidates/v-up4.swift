func f(_ a: Bool) async {
  if a {
    let x = ""
    await g()
    if a { _ = consume x }
  }
  while a {
    if a { print() }
  }
}
func g() async {}
