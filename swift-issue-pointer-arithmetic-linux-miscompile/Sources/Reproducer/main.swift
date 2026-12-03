#if canImport(Darwin)
    import Darwin
#elseif canImport(Glibc)
    import Glibc
#elseif canImport(Musl)
    import Musl
#elseif canImport(Bionic)
    import Bionic
#elseif canImport(WinSDK)
    import WinSDK
#endif

enum M {
    static func run() {
        var a = [0, 1, 2]
        let x = a.withUnsafeMutableBufferPointer { unsafe ($0.baseAddress! + 2 - 1).pointee }
        exit(x == 1 ? 0 : 1)
    }
}

M.run()
