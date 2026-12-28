import Foundation
import Testing
@testable import Toolchain_Report

@Suite struct `Trial Tests` {
    static func trial(_ outcome: Trial.Outcome, revision: String = "76453fdde1c598a", log: String = "") -> Trial {
        Trial(record: 30, line: .release, version: "Swift version 6.5-dev (Swift \(revision))", outcome: outcome, log: log)
    }

    static func state() -> Trial.State {
        Trial.State(marker: "<!-- trial 6.5=fires@76453fdde1c598a main=differs@e1de4d705f1c0d5 -->")
    }

    @Test func `a passing test fires only with its known issue`() {
        #expect(Trial.Outcome(status: 0, log: "Test run with 1 test passed after 1 seconds with 1 known issue.") == .fires)
        #expect(Trial.Outcome(status: 0, log: "Test run with 1 test passed after 1 seconds.") == .differs)
        #expect(Trial.Outcome(status: 1, log: "error: fatalError") == .unrun)
        #expect(Trial.Outcome(status: 0, log: "Test run with 0 tests passed") == .unrun)
    }

    @Test func `a failing test is read from the issues it recorded`() {
        func outcome(_ issues: String...) -> Trial.Outcome {
            let lines = issues.map { "Test reproducer() recorded an issue at Reproducer Tests.swift:1:1: \($0)" }
            return Trial.Outcome(status: 1, log: (lines + ["Test run with 1 test failed after 1 seconds."]).joined(separator: "\n"))
        }
        #expect(outcome("Known issue was not recorded") == .differs)
        #expect(outcome("Expectation failed: fired == false") == .fires)
        #expect(outcome("Issue recorded") == .other)
        #expect(outcome("Issue recorded", "Known issue was not recorded") == .other)
    }

    @Test func `a clean pass of a test that fired nowhere says nothing about a new record`() {
        let quiet = Self.trial(.differs)
        #expect(Trial.State().comment(on: [quiet], run: nil) == nil)
        var fired = Self.trial(.fires)
        fired.line = .stable
        #expect(Trial.State().changed(by: [quiet, fired]) == [quiet])
        #expect(Trial.State(marker: "<!-- trial 6.5=unrun@76453fdde1c598a -->").comment(on: [quiet], run: nil) == nil)
    }

    @Test func `another message stands until a newer version fires`() {
        let state = Trial.State(marker: "<!-- trial 6.5=other@76453fdde1c598a -->")
        #expect(state.comment(on: [Self.trial(.fires)], run: nil) == nil)
        #expect(state.comment(on: [Self.trial(.fires, revision: "aaaaaaaaaaaaaaa")], run: nil) != nil)
    }

    @Test func `a marker is read back as it was written`() {
        var state = Self.state()
        state.reading = [.release, .main]
        #expect(Trial.State(marker: state.marker) == state)
    }

    @Test func `the same result writes nothing, also on a newer version`() {
        #expect(Self.state().comment(on: [Self.trial(.fires)], run: nil) == nil)
        #expect(Self.state().comment(on: [Self.trial(.fires, revision: "aaaaaaaaaaaaaaa")], run: nil) == nil)
    }

    @Test func `a changed result is written and keeps the other version`() throws {
        let comment = try #require(Self.state().comment(on: [Self.trial(.differs, log: "why it failed")], run: nil))
        #expect(comment.hasPrefix("<!-- trial 6.5=differs@76453fdde1c598a main=differs@e1de4d705f1c0d5 -->"))
        #expect(comment.contains("why it failed"))
    }

    @Test func `a record to read is written once with its log on a newer version`() throws {
        var state = Self.state()
        state.reading = [.release]
        #expect(state.comment(on: [Self.trial(.fires)], run: nil) == nil)
        let comment = try #require(state.comment(on: [Self.trial(.fires, revision: "aaaaaaaaaaaaaaa", log: "the log")], run: nil))
        #expect(comment.contains("by reading"))
        #expect(Trial.State(marker: String(comment.prefix { $0 != "\n" })).reading.isEmpty)
    }

    @Test func `the legs' folders are read`() throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent("trials-\(UUID().uuidString)")
        let leg = root.appendingPathComponent("trial-6.5-x")
        try FileManager.default.createDirectory(at: leg, withIntermediateDirectories: true)
        let files = [
            "record": "30\n", "line": "6.5\n", "status": "0\n", "log": "Test run with 1 test passed after 1 seconds with 1 known issue.",
            "version": "Swift version 6.5-dev (Swift 76453fdde1c598a)\nTarget: x86_64\n",
        ]
        for (name, contents) in files {
            try contents.write(to: leg.appendingPathComponent(name), atomically: true, encoding: .utf8)
        }
        let trials = Trial.all(in: root)
        try FileManager.default.removeItem(at: root)
        #expect(trials.map(\.record) == [30])
        #expect(trials.map(\.outcome) == [.fires])
        #expect(trials.map(\.revision) == ["76453fdde1c598a"])
    }
}
