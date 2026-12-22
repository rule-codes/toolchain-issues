func f(_ a: Bool) async {
  if a {
    let x = ""
    do {
      try await g()
      _ = consume x
    } catch {}
  }
  while Bool.random() {
    if Bool.random() {
      print()
    }
  }
}

func g() async throws {}
