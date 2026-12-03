struct S<T> { typealias M = Int }
typealias Alias<T> = S<T>
let x: Alias.M = 0
