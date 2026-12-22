


func g(_ x: inout String) async throws {}

func f() async {
  do { var x = ""
    do {
      try await g(&x)
      _ = consume x
    } catch {}
  }
  while Bool.random() {
    if Bool.random() {
      print("")
    }
  }
}
