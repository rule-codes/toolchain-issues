import A
extension E.S: @retroactive P {}
struct Wrap<T> {}
extension Wrap: P where T: P {}
struct Box<T: P> {}
typealias Alias = E
func f() {
    let b = Box<Wrap<Alias.S>>()
    _ = b
}
