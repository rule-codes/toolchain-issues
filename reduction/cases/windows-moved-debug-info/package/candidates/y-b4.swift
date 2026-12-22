func g() async {}

func f(_ a: Int?, _ b: Bool) async {
  if var x = a {
    await g()
    if b { _ = consume x }
  }
  while b {
    if b {}
  }
}
