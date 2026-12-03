enum T<E: ~Copyable> {}
extension T where E: ~Copyable {
    enum B { func f() {} }
}
extension T.B {
    func f() {}
}
