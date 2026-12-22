public import Base

    extension Buffer.Linked where S: Store.Generational.`Protocol`, S: ~Copyable {

        @inlinable
        public mutating func insert<E: ~Copyable>(_ element: consuming E, at position: Buffer.Position) throws(Self.Error)
        where S.Element == Buffer<E>.Node<N> {
            switch position {
            case .front: try _insertFront(element)
            case .back: try _insertBack(element)
            }
        }

        @inlinable
        public mutating func remove<E: ~Copyable>(from position: Buffer.Position) -> E?
        where S.Element == Buffer<E>.Node<N> {
            switch position {
            case .front: _removeFront()
            case .back: _removeBack()
            }
        }

        @inlinable
        mutating func _insertFront<E: ~Copyable>(_ element: consuming E) throws(Self.Error)
        where S.Element == Buffer<E>.Node<N> {
            guard _count < _capacity else { throw .capacityExceeded }
            _linkFront(element)
        }

        @inlinable
        mutating func _linkFront<E: ~Copyable>(_ element: consuming E)
        where S.Element == Buffer<E>.Node<N> {
            storage.unshare()
            var links = InlineArray<N, Store.Generational.Handle?>(repeating: nil)
            links[0] = head
            let handle = storage.insert(Buffer<E>.Node<N>(element: element, links: links))
            if N >= 2, let old = head {
                storage[old].links[1] = handle
            }
            head = handle
            if tail == nil { tail = handle }
            _count &+= 1
        }

        @inlinable
        mutating func _insertBack<E: ~Copyable>(_ element: consuming E) throws(Self.Error)
        where S.Element == Buffer<E>.Node<N> {
            guard _count < _capacity else { throw .capacityExceeded }
            _linkBack(element)
        }

        @inlinable
        mutating func _linkBack<E: ~Copyable>(_ element: consuming E)
        where S.Element == Buffer<E>.Node<N> {
            storage.unshare()
            var links = InlineArray<N, Store.Generational.Handle?>(repeating: nil)
            if N >= 2 { links[1] = tail }
            let handle = storage.insert(Buffer<E>.Node<N>(element: element, links: links))
            if let old = tail {
                storage[old].links[0] = handle
            }
            tail = handle
            if head == nil { head = handle }
            _count &+= 1
        }

        @inlinable
        mutating func _removeFront<E: ~Copyable>() -> E?
        where S.Element == Buffer<E>.Node<N> {
            guard let handle = head else { return nil }
            storage.unshare()
            let next = storage[handle].links[0]
            guard let node = storage.remove(handle) else { return nil }
            head = next
            if N >= 2, let n = next {
                storage[n].links[1] = nil
            }
            if head == nil { tail = nil }
            _count &-= 1
            return node.element
        }

        @inlinable
        mutating func _removeBack<E: ~Copyable>() -> E?
        where S.Element == Buffer<E>.Node<N> {
            guard let handle = tail else { return nil }
            storage.unshare()
            let previous: Store.Generational.Handle?
            if N >= 2 {
                previous = storage[handle].links[1]
            } else {

                var walk = head
                var found: Store.Generational.Handle? = nil
                while let cursor = walk, cursor != handle {
                    if storage[cursor].links[0] == handle { found = cursor }
                    walk = storage[cursor].links[0]
                }
                previous = found
            }
            guard let node = storage.remove(handle) else { return nil }
            tail = previous
            if let p = previous {
                storage[p].links[0] = nil
            }
            if tail == nil { head = nil }
            _count &-= 1
            return node.element
        }
    }

    extension Buffer.Linked where S: Store.Generational.`Protocol`, S: ~Copyable {

        @inlinable
        public mutating func removeAll<E: ~Copyable>()
        where S.Element == Buffer<E>.Node<N> {
            while _removeFront() as E? != nil {}
        }
    }

    extension Buffer.Linked where S: Store.Generational.`Protocol`, S: ~Copyable {

        @inlinable
        public func forEach<E: ~Copyable, Failure: Swift::Error>(
            _ body: (borrowing E) throws(Failure) -> Void
        ) throws(Failure)
        where S.Element == Buffer<E>.Node<N> {
            var cursor = head
            while let handle = cursor {
                try body(storage[handle].element)
                cursor = storage[handle].links[0]
            }
        }

        @inlinable
        public func forEach<E: ~Copyable, Failure: Swift::Error>(
            from position: Buffer.Position,
            _ body: (borrowing E) throws(Failure) -> Void
        ) throws(Failure)
        where S.Element == Buffer<E>.Node<N> {
            guard position == .back else { return try forEach(body) }
            precondition(N >= 2, "forEach(from: .back) requires N >= 2 (doubly-linked)")
            var cursor = tail
            while let handle = cursor {
                try body(storage[handle].element)
                cursor = storage[handle].links[1]
            }
        }

    }

    extension Buffer.Linked where S: Store.Generational.`Protocol`, S: ~Copyable {

        @inlinable
        public func peek<E: ~Copyable, R, Failure: Swift::Error>(
            at position: Buffer.Position,
            _ body: (borrowing E) throws(Failure) -> R
        ) throws(Failure) -> R?
        where S.Element == Buffer<E>.Node<N> {
            guard let handle = position == .front ? head : tail else { return nil }
            return try body(storage[handle].element)
        }

    }
