import Foundation

/// The command of a reproduction: a build and, for a bug that shows only when
/// the compiled program runs, that program after `&&`.
///
/// It runs without a shell, so `&&` is the only operator it knows. The program
/// runs only when the build succeeds, as in a shell.
public struct Command {
    public var build: [String]
    /// The program and its arguments; nil when the bug shows in the build.
    public var program: [String]?

    public init(_ words: [String]) {
        if let separator = words.firstIndex(of: "&&") {
            build = Array(words[..<separator])
            program = Array(words[(separator + 1)...])
        } else {
            build = words
            program = nil
        }
    }

    public var words: [String] { build + (program.map { ["&&"] + $0 } ?? []) }
}

extension Command {
    /// What keeps the command from running as written; nil when nothing does.
    public var problem: String? {
        for word in words where ["|", "||", ";", "&", ">", ">>", "<", "2>&1"].contains(word) {
            return "the command uses `\(word)`: it runs without a shell, and only `&&` before the built program is known"
        }
        guard let program else { return nil }
        guard let path = program.first, !program.contains("&&") else {
            return "after `&&` comes one program, the one the build made"
        }
        guard let output = build.firstIndex(of: "-o"), output + 1 < build.count, path == "./" + build[output + 1] else {
            return "after `&&` comes the program the build made: `-o <name> && ./<name>`"
        }
        return nil
    }

    /// Runs the build, and then the program if the build succeeded, with their
    /// output joined. A program that a signal ends leaves a last line that says
    /// so, since a bad memory access prints nothing by itself.
    public func run(in directory: URL, environment: [String: String]? = nil, timeout: TimeInterval) throws -> Invocation.Result {
        let built = try Invocation(arguments: build, directory: directory, environment: environment, timeout: timeout).run()
        guard let program, built.status == 0, built.signal == nil, !built.timedOut else { return built }
        // Swift's own backtrace names the temporary directory, which differs in every run.
        var quiet = environment ?? ProcessInfo.processInfo.environment
        quiet["SWIFT_BACKTRACE"] = "enable=no"
        var result = try Invocation(arguments: program, directory: directory, environment: quiet, timeout: timeout).run()
        result.output = built.output + result.output
        if let signal = result.signal, !result.timedOut {
            if !result.output.isEmpty, !result.output.hasSuffix("\n") { result.output += "\n" }
            result.output += "\(Signature.programEnd)\(signal)\n"
        }
        return result
    }
}
