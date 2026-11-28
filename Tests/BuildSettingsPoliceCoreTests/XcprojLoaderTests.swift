import Foundation
import Testing

@testable import BuildSettingsPoliceCore

/// Shaped like what `xcodebuild -convert-project "Xcode Project"` writes, trailing commas included.
private let xcprojWithInlineSettings = """
{
  "default-configuration": "Release",
  "configurations": [
    { "name": "Debug", "file": { "anchor": "App", "relative-path": "Config/Project.xcconfig" } },
    { "name": "Release", "file": "Project-Release.xcconfig" },
  ],
  "files": [
    { "path": "Config/Project-Release.xcconfig" },
  ],
  "targets": [
    {
      "name": "App",
      "id": "93E9E330FC2CE7458D9C925F",
      "specialized-configurations": [
        { "name": "Debug", "file": "App-Debug.xcconfig" },
      ],
      "build-settings": {
        "PRODUCT_NAME": "App",
        "GCC_OPTIMIZATION_LEVEL[config=Debug]": "0",
        "LD_RUNPATH_SEARCH_PATHS[config=Release]": [
          "$(inherited)",
          "@executable_path/Frameworks",
        ],
      },
    }, {
      "name": "Clean",
      "id": "0F1E2D3C4B5A69788796A5B4",
    },
  ],
  "build-settings": {
    "ONLY_ACTIVE_ARCH[config=Debug]": "YES",
  },
}
"""

private let xcprojWithoutInlineSettings = """
{
  "configurations": [
    "Debug",
    "Release",
  ],
  "targets": [
    {
      "name": "App",
      "specialized-configurations": [
        { "name": "Debug", "file": "App-Debug.xcconfig" },
        { "name": "Release", "file": "App-Release.xcconfig" },
      ],
    },
  ],
}
"""

private struct XcprojFixture {
    let directory: URL
    let projectPath: String

    init(_ contents: String) throws {
        directory = try FileManager.default.makeTemporaryDirectory()
        let project = directory.appendingPathComponent("App.xcodeproj")
        try FileManager.default.createDirectory(at: project, withIntermediateDirectories: true)
        try Data(contents.utf8).write(to: project.appendingPathComponent("project.xcproj"))
        projectPath = project.path
    }

    func cleanup() {
        try? FileManager.default.removeItem(at: directory)
    }
}

struct XcprojLoaderTests {
    @Test func eachConfigurationGetsSharedKeysAndItsOwnConditionedKeys() throws {
        let fixture = try XcprojFixture(xcprojWithInlineSettings)
        defer { fixture.cleanup() }

        let project = try XcodeProjectLoader().load(projectPath: fixture.projectPath)
        let app = try #require(project.targets.first { $0.name == "App" })

        #expect(project.name == "App")
        #expect(app.configurations.map(\.name) == ["Debug", "Release"])
        #expect(app.configurations[0].inlineSettings.keys.sorted() == ["GCC_OPTIMIZATION_LEVEL[config=Debug]", "PRODUCT_NAME"])
        #expect(app.configurations[1].inlineSettings.keys.sorted() == ["LD_RUNPATH_SEARCH_PATHS[config=Release]", "PRODUCT_NAME"])
        #expect(project.projectConfigurations[0].inlineSettings.keys.sorted() == ["ONLY_ACTIVE_ARCH[config=Debug]"])
        #expect(project.projectConfigurations[1].inlineSettings.isEmpty)
    }

    @Test func readsAttachedXcconfigsInBothFileForms() throws {
        let fixture = try XcprojFixture(xcprojWithInlineSettings)
        defer { fixture.cleanup() }

        let project = try XcodeProjectLoader().load(projectPath: fixture.projectPath)

        #expect(project.projectConfigurations.map(\.baseConfigurationPath) == ["Config/Project.xcconfig", "Project-Release.xcconfig"])
        #expect(project.targets[0].configurations.map(\.baseConfigurationPath) == ["App-Debug.xcconfig", nil])
    }

    @Test func checkReportsEveryInlineBlock() throws {
        let fixture = try XcprojFixture(xcprojWithInlineSettings)
        defer { fixture.cleanup() }

        let report = InlineSettingsChecker().check(try XcodeProjectLoader().load(projectPath: fixture.projectPath))

        #expect(report.violations.map(\.scope) == [.project, .target(name: "App"), .target(name: "App")])
        #expect(report.violations.map(\.configurationName) == ["Debug", "Debug", "Release"])
    }

    @Test func projectWithoutInlineSettingsPassesCheck() throws {
        let fixture = try XcprojFixture(xcprojWithoutInlineSettings)
        defer { fixture.cleanup() }

        let report = InlineSettingsChecker().check(try XcodeProjectLoader().load(projectPath: fixture.projectPath))

        #expect(report.hasViolations == false)
    }

    @Test func checkCommandExitsNonZeroOnXcprojInlineSettings() throws {
        let clean = try XcprojFixture(xcprojWithoutInlineSettings)
        let dirty = try XcprojFixture(xcprojWithInlineSettings)
        defer {
            clean.cleanup()
            dirty.cleanup()
        }

        #expect(try runCheck(clean.projectPath) == 0)
        #expect(try runCheck(dirty.projectPath) != 0)
    }
}

private func runCheck(_ projectPath: String) throws -> Int32 {
    let process = Process()
    process.executableURL = URL(fileURLWithPath: #filePath)
        .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
        .appendingPathComponent(".build/debug/build-settings-police")
    process.arguments = ["check", projectPath]
    process.standardOutput = Pipe()
    try process.run()
    process.waitUntilExit()
    return process.terminationStatus
}
