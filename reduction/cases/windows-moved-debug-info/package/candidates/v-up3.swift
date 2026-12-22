func f(_ a: Bool) async {
  let x = ""
  await g()
  if a { _ = consume x }
  while Bool.random() {
    if Bool.random() { print() }
  }
}
func g() async {}
