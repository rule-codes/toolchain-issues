public import Base

extension Buffer where S: ~Copyable {
    @frozen
    public struct Linked<let N: Int>: ~Copyable {
        @usableFromInline package var storage: S
        @usableFromInline package var head: Store.Generational.Handle?
        @usableFromInline package var tail: Store.Generational.Handle?
        @usableFromInline package var _count: Int
        @usableFromInline package var _capacity: Int
    }

    @frozen
    public struct Node<let N: Int>: ~Copyable {
        public var element: S
        public var links: InlineArray<N, Store.Generational.Handle?>

        @inlinable
        public init(element: consuming S, links: InlineArray<N, Store.Generational.Handle?>) {
            self.element = element
            self.links = links
        }
    }
}

extension Buffer.Linked: Copyable where S: Copyable {}
extension Buffer.Linked: Sendable where S: Sendable {}
extension Buffer.Node: Copyable where S: Copyable {}
