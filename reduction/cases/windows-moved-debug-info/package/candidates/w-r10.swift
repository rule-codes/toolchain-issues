struct S {
  var w: Int { _read { yield 0 } }
}
func g(_ x: inout Int) throws {}
func f(_ a: Bool, _ s: S) {
  if a {
    var x = 0
    do {
      try g(&x)
      _ = consume x
    } catch {}
  }
  while a {
    if a { print(s.w) }
  }
}
