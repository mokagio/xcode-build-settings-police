import Foundation
import Testing

@testable import BuildSettingsPoliceCore

struct BuildSettingsNormalizerTests {
    @Test func replacesSourceRootAndHomeInEveryValue() {
        let normalized = BuildSettingsNormalizer().normalize([
            "SRCROOT": "/work/checkout-a/ios",
            "HOME": "/Users/someone",
            "BUILD_DIR": "/work/checkout-a/ios/build",
            "USER_LIBRARY_DIR": "/Users/someone/Library",
        ])

        #expect(normalized["SRCROOT"] == "$(SRCROOT)")
        #expect(normalized["BUILD_DIR"] == "$(SRCROOT)/build")
        #expect(normalized["USER_LIBRARY_DIR"] == "$(HOME)/Library")
    }

    @Test func dropsIdentityAndCacheKeys() {
        let normalized = BuildSettingsNormalizer().normalize([
            "USER": "someone", "UID": "501", "HOME": "/Users/someone", "CACHE_ROOT": "/var/folders/x",
            "PRODUCT_NAME": "App",
        ])

        #expect(normalized == ["PRODUCT_NAME": "App"])
    }

    @Test func sameProjectInTwoCheckoutsNormalizesEqual() {
        let normalizer = BuildSettingsNormalizer()
        let first = normalizer.normalize(["SRCROOT": "/a/ios", "INFOPLIST_FILE": "/a/ios/Info.plist"])
        let second = normalizer.normalize(["SRCROOT": "/b/ios", "INFOPLIST_FILE": "/b/ios/Info.plist"])

        #expect(first == second)
    }
}

struct SnapshotComparisonTests {
    private func snapshot(_ entries: [BuildSettingsSnapshot.Entry], xcode: String = "27B52") -> BuildSettingsSnapshot {
        BuildSettingsSnapshot(xcodeBuildVersion: xcode, configurations: ["Debug"], sdks: [], entries: entries)
    }

    private func entry(_ settings: [String: String], target: String = "App") -> BuildSettingsSnapshot.Entry {
        .init(target: target, configuration: "Debug", sdk: nil, settings: settings)
    }

    @Test func identicalSnapshotsHaveNoDifferences() {
        let baseline = snapshot([entry(["A": "1"])])

        #expect(SnapshotComparison(baseline: baseline, current: baseline).isIdentical)
    }

    @Test func reportsChangedAddedAndRemovedSettings() {
        let comparison = SnapshotComparison(
            baseline: snapshot([entry(["CHANGED": "1", "REMOVED": "x"])]),
            current: snapshot([entry(["CHANGED": "2", "ADDED": "y"])])
        )

        #expect(comparison.differences == [
            .added(id: "App | Debug | default", key: "ADDED", current: "y"),
            .changed(id: "App | Debug | default", key: "CHANGED", baseline: "1", current: "2"),
            .removed(id: "App | Debug | default", key: "REMOVED", baseline: "x"),
        ])
    }

    @Test func reportsMissingAndUnexpectedTargets() {
        let comparison = SnapshotComparison(
            baseline: snapshot([entry([:], target: "Old")]),
            current: snapshot([entry([:], target: "New")])
        )

        #expect(comparison.differences == [
            .missingEntry(id: "Old | Debug | default"),
            .unexpectedEntry(id: "New | Debug | default"),
        ])
    }

    @Test func flagsXcodeVersionChangeWithoutCountingItAsADifference() {
        let comparison = SnapshotComparison(
            baseline: snapshot([entry(["A": "1"])], xcode: "27A1"),
            current: snapshot([entry(["A": "1"])], xcode: "27B52")
        )

        #expect(comparison.isIdentical)
        #expect(comparison.xcodeVersionChanged)
    }
}

struct SnapshotComparisonFormatterTests {
    private func snapshot(_ settings: [String: String], target: String = "App", xcode: String = "27B52") -> BuildSettingsSnapshot {
        BuildSettingsSnapshot(
            xcodeBuildVersion: xcode,
            configurations: ["Debug"],
            sdks: [],
            entries: [.init(target: target, configuration: "Debug", sdk: nil, settings: settings)]
        )
    }

    private func format(baseline: BuildSettingsSnapshot, current: BuildSettingsSnapshot) -> String {
        SnapshotComparisonFormatter().format(
            SnapshotComparison(baseline: baseline, current: current),
            baseline: baseline,
            current: current
        )
    }

    @Test func identicalSnapshotsReportAMatchWithTheEntryCount() {
        let baseline = snapshot(["A": "1"])

        #expect(format(baseline: baseline, current: baseline) == """
        Build settings match the baseline (1 target, configuration and SDK combinations).

        """)
    }

    @Test func listsEveryKindOfSettingDifference() {
        let output = format(
            baseline: snapshot(["CHANGED": "1", "REMOVED": "x"]),
            current: snapshot(["CHANGED": "2", "ADDED": "y"])
        )

        #expect(output == """
        Build settings differ from the baseline (3 differences):
          [App | Debug | default] ADDED added: y
          [App | Debug | default] CHANGED
            baseline: 1
            current:  2
          [App | Debug | default] REMOVED removed (was: x)

        """)
    }

    @Test func listsMissingAndUnexpectedEntries() {
        let output = format(baseline: snapshot([:], target: "Old"), current: snapshot([:], target: "New"))

        #expect(output == """
        Build settings differ from the baseline (2 differences):
          [Old | Debug | default] missing from this run
          [New | Debug | default] not in the baseline

        """)
    }

    @Test func warnsFirstWhenXcodeChanged() {
        let output = format(baseline: snapshot(["A": "1"], xcode: "27A1"), current: snapshot(["A": "1"], xcode: "27B52"))

        #expect(output.hasPrefix(
            "warning: baseline was captured with Xcode build 27A1, this run uses 27B52; differences may come from Xcode, not the project.\nBuild settings match"
        ))
    }
}

struct BuildSettingsCapturerTests {
    private final class FakeRunner: XcodebuildRunning, @unchecked Sendable {
        var calls: [[String]] = []
        let responses: ([String]) -> String

        init(_ responses: @escaping ([String]) -> String) {
            self.responses = responses
        }

        func run(_ arguments: [String]) throws -> Data {
            calls.append(arguments)
            return Data(responses(arguments).utf8)
        }
    }

    @Test func capturesEveryConfigurationAndSDKAndKeepsTheFirstOfDuplicateTargets() throws {
        let runner = FakeRunner { arguments in
            if arguments.contains("-list") {
                return #"{"project": {"configurations": ["Debug", "Release"], "name": "App", "targets": ["App"]}}"#
            }
            let configuration = arguments[arguments.firstIndex(of: "-configuration")! + 1]
            return """
            [
              {"action": "build", "target": "App", "buildSettings": {"CONFIG": "\(configuration)", "XCODE_PRODUCT_BUILD_VERSION": "27B52"}},
              {"action": "build", "target": "App", "buildSettings": {"CONFIG": "duplicate"}}
            ]
            """
        }

        let snapshot = try BuildSettingsCapturer(runner: runner).capture(
            projectPath: "App.xcodeproj",
            sdks: ["iphoneos", "iphonesimulator"],
            extraArguments: ["-clonedSourcePackagesDirPath", "/packages"]
        )

        #expect(snapshot.configurations == ["Debug", "Release"])
        #expect(snapshot.xcodeBuildVersion == "27B52")
        #expect(snapshot.entries.map(\.id) == [
            "App | Debug | iphoneos", "App | Debug | iphonesimulator",
            "App | Release | iphoneos", "App | Release | iphonesimulator",
        ])
        #expect(snapshot.entries.allSatisfy { $0.settings["CONFIG"] == $0.configuration })
        #expect(runner.calls.allSatisfy { $0.suffix(2) == ["-clonedSourcePackagesDirPath", "/packages"] })
    }

    @Test func targetXcodebuildCannotResolveFailsTheCapture() {
        let runner = FakeRunner { _ in
            #"[{"target": "App", "buildSettings": {}, "error": "unable to load transferred PIF"}]"#
        }

        #expect(throws: BuildSettingsCaptureError.self) {
            try BuildSettingsCapturer(runner: runner).capture(projectPath: "App.xcodeproj", configurations: ["Debug"])
        }
    }

    @Test func usesGivenConfigurationsWithoutListingTheProject() throws {
        let runner = FakeRunner { _ in #"[{"target": "App", "buildSettings": {}}]"# }

        _ = try BuildSettingsCapturer(runner: runner).capture(projectPath: "App.xcodeproj", configurations: ["Debug"])

        #expect(runner.calls.count == 1)
        #expect(runner.calls[0].contains("-list") == false)
    }
}
