struct S {
  var v = 0
  var w: Int { _read { yield v } _modify { yield &v } }
}
func f(_ a: Bool, _ s: inout S) {
  if a {
    var x = 0
    x = 1
    if a { _ = consume x }
    s.w += 1
  }
  while a {
    if a { print() }
  }
}
