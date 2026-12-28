import Testing
import Toolchain_Report

@Suite struct `Matrix Tests` {
    @Test func `a toolchain that does not run gives no verdict`() throws {
        let matrix = Matrix(source: "", fileName: "repro.swift", command: ["swiftc", "{}"], toolchains: ["0.0.1"])
        #expect(try matrix.run().map(\.result) == ["not run"])
    }
}
