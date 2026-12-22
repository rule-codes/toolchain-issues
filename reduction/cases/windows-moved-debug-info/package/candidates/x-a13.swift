


func g(_ x: inout String) async throws {}

func f(_ a: String?) async {
  if var x = a {
    do {
      try await g(&x)
      _ = consume x
    } catch {}
  }
  while Bool.random() {
    while Bool.random() {
      print("")
    }
  }
}
