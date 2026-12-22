


func g(_ x: inout String) async {}

func f(_ a: String?) async {
  if var x = a {
    do {
      await g(&x)
      _ = consume x
    } catch {}
  }
  while Bool.random() {
    if Bool.random() {
      print("")
    }
  }
}
