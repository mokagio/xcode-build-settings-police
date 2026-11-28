import ArgumentParser
import BuildSettingsPoliceCore
import Foundation

struct SnapshotCommand: ParsableCommand {
    static let configuration = CommandConfiguration(
        commandName: "snapshot",
        abstract: "Record the effective build settings of every target, configuration and SDK, as a baseline for `verify`."
    )

    @Argument(help: "Path to the .xcodeproj to inspect.")
    var projectPath: String

    @Option(help: "Where to write the snapshot JSON.")
    var output: String

    @Option(name: .customLong("sdk"), help: "SDK to resolve settings for, such as iphonesimulator. Repeatable. Defaults to each target's default SDK.")
    var sdks: [String] = []

    @Option(
        name: .customLong("xcodebuild-argument"),
        parsing: .unconditionalSingleValue,
        help: "Extra argument for every xcodebuild call, such as -clonedSourcePackagesDirPath. Repeatable."
    )
    var xcodebuildArguments: [String] = []

    func run() throws {
        let snapshot = try BuildSettingsCapturer().capture(
            projectPath: projectPath,
            sdks: sdks,
            extraArguments: xcodebuildArguments
        )
        try SnapshotFile.write(snapshot, to: output)
        print("Wrote \(snapshot.entries.count) target, configuration and SDK combinations to \(output).")
    }
}

struct VerifyCommand: ParsableCommand {
    static let configuration = CommandConfiguration(
        commandName: "verify",
        abstract: "Compare the effective build settings against a `snapshot` baseline. Exits non-zero on any difference."
    )

    @Argument(help: "Path to the .xcodeproj to inspect.")
    var projectPath: String

    @Option(help: "Snapshot JSON written by `snapshot`. Its configurations and SDKs are the ones checked.")
    var baseline: String

    @Option(
        name: .customLong("xcodebuild-argument"),
        parsing: .unconditionalSingleValue,
        help: "Extra argument for every xcodebuild call, such as -clonedSourcePackagesDirPath. Repeatable."
    )
    var xcodebuildArguments: [String] = []

    func run() throws {
        let baselineSnapshot = try SnapshotFile.read(from: baseline)
        let current = try BuildSettingsCapturer().capture(
            projectPath: projectPath,
            configurations: baselineSnapshot.configurations,
            sdks: baselineSnapshot.sdks,
            extraArguments: xcodebuildArguments
        )
        let comparison = SnapshotComparison(baseline: baselineSnapshot, current: current)
        print(SnapshotComparisonFormatter().format(comparison, baseline: baselineSnapshot, current: current), terminator: "")
        if comparison.isIdentical == false {
            throw ExitCode.failure
        }
    }
}

enum SnapshotFile {
    static func write(_ snapshot: BuildSettingsSnapshot, to path: String) throws {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes]
        let url = URL(fileURLWithPath: path)
        try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        try encoder.encode(snapshot).write(to: url)
    }

    static func read(from path: String) throws -> BuildSettingsSnapshot {
        try JSONDecoder().decode(BuildSettingsSnapshot.self, from: Data(contentsOf: URL(fileURLWithPath: path)))
    }
}
