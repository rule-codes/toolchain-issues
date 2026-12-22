public enum Store {}

extension Store {
    public enum Generational {}
}

extension Store.Generational {
    @frozen
    public struct Handle: Hashable, Sendable {
        public let index: Int
        public let generation: Int
    }

    public typealias `Protocol` = __StoreGenerationalProtocol
}

public protocol __StoreGenerationalProtocol: ~Copyable {
    associatedtype Element: ~Copyable
    mutating func unshare()
    mutating func insert(_ element: consuming Element) -> Store.Generational.Handle
    mutating func remove(_ handle: Store.Generational.Handle) -> Element?
    subscript(_ handle: Store.Generational.Handle) -> Element { get set }
}

public enum Position: Sendable {
    case front
    case back
}

public enum Buffer<S: ~Copyable> {}

extension Buffer where S: ~Copyable {
    public typealias Position = Base::Position
}
