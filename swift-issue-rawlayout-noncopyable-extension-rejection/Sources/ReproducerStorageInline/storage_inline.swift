struct S<T: ~Copyable> {
    struct R {
        func f() { _ = T.self }
    }
}
