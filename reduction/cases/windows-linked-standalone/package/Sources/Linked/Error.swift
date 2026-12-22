public import Base

    extension Buffer.Linked where S: ~Copyable {

        // UNFROZEN: error cases may grow
        public enum Error: Swift::Error, Sendable, Equatable {

            case capacityExceeded
        }
    }
