import Testing

#if os(Windows)
    import Foundation
#endif

// On Windows, `FileManager.isExecutableFile(atPath:)` was seen returning true for a
// file that doesn't exist (`C:/Program Files/Git/ucrt64/bin/gh.COM`). The record is
// the issue named in ../ISSUE. Two tests ask separately: one about that path on the
// runner, one about a made-up `.COM` file in a fresh temporary directory. If only the
// first fires, the defect is in the runner's Git install; if the second fires, it is in
// Foundation. Other platforms have nothing to check.

@Suite
struct Reproducer {
    #if os(Windows)
        /// `true` when a path that doesn't exist is reported executable.
        static func bugFires(_ path: String) -> Bool {
            !FileManager.default.fileExists(atPath: path) && FileManager.default.isExecutableFile(atPath: path)
        }

        static func madeUpFires() -> Bool {
            let directory = FileManager.default.temporaryDirectory
                .appendingPathComponent("issue-61-\(ProcessInfo.processInfo.processIdentifier)")
            // REASON: best-effort cleanup of a scratch directory.
            // swiftlint:disable:next no_try_optional
            try? FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
            // REASON: best-effort cleanup of a scratch directory.
            // swiftlint:disable:next no_try_optional
            defer { try? FileManager.default.removeItem(at: directory) }
            return bugFires(directory.appendingPathComponent("missing.COM").path)
        }
    #endif

    @Test
    func reproducer() {
        #if os(Windows)
            let fired = Self.bugFires("C:/Program Files/Git/ucrt64/bin/gh.COM")
            withKnownIssue(
                "rule-codes/toolchain-issues#61 (the runner's path)",
                { #expect(fired == false) },
                when: { true }
            )
        #endif
    }

    @Test
    func madeUpFile() {
        #if os(Windows)
            let fired = Self.madeUpFires()
            withKnownIssue(
                "rule-codes/toolchain-issues#61 (a made-up path)",
                { #expect(fired == false) },
                when: { true }
            )
        #endif
    }
}
