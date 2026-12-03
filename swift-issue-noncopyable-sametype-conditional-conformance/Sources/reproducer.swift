protocol P {}
struct X: ~Copyable {}
struct G<A: ~Copyable> {}
extension G: P where A == X {}
struct W<S: P> {}
print(W<G<X>>.self)
