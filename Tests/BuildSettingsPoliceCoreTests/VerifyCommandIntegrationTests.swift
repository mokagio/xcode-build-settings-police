import Foundation
import PathKit
import Testing
import XcodeProj

struct VerifyCommandIntegrationTests {
    @Test func unchangedProjectMatchesItsSnapshot() throws {
        let fixture = try FixtureProject.make(targetDebugBaseConfigPath: nil)
        defer { fixture.cleanup() }
        let baseline = fixture.directoryURL.appendingPathComponent("baseline.json").path

        let snapshot = try runCLI(["snapshot", fixture.projectPath, "--output", baseline])
        let verify = try runCLI(["verify", fixture.projectPath, "--baseline", baseline])

        #expect(snapshot.exitCode == 0, "\(snapshot.stderr)")
        #expect(verify.exitCode == 0, "\(verify.stdout)\(verify.stderr)")
        #expect(verify.stdout.contains("match the baseline"))
    }

    @Test func changedSettingFailsVerification() throws {
        let fixture = try FixtureProject.make(targetDebugBaseConfigPath: nil)
        defer { fixture.cleanup() }
        let baseline = fixture.directoryURL.appendingPathComponent("baseline.json").path
        _ = try runCLI(["snapshot", fixture.projectPath, "--output", baseline])

        let project = try XcodeProj(pathString: fixture.projectPath)
        let debug = try #require(
            project.pbxproj.rootObject?.targets.first?.buildConfigurationList?
                .buildConfigurations.first(where: { $0.name == "Debug" })
        )
        debug.buildSettings["TARGET_KEY"] = "changed-value"
        try project.writePBXProj(path: Path(fixture.projectPath), outputSettings: PBXOutputSettings())

        let verify = try runCLI(["verify", fixture.projectPath, "--baseline", baseline])

        #expect(verify.exitCode != 0)
        #expect(verify.stdout.contains("[App | Debug | default] TARGET_KEY"))
        #expect(verify.stdout.contains("changed-value"))
    }
}

private struct CLIResult {
    let exitCode: Int32
    let stdout: String
    let stderr: String
}

private func runCLI(_ arguments: [String]) throws -> CLIResult {
    let packageRoot = URL(fileURLWithPath: #filePath)
        .deletingLastPathComponent()
        .deletingLastPathComponent()
        .deletingLastPathComponent()
    let process = Process()
    process.executableURL = packageRoot.appendingPathComponent(".build/debug/build-settings-police")
    process.arguments = arguments

    let output = Pipe()
    let errors = Pipe()
    process.standardOutput = output
    process.standardError = errors
    try process.run()
    let stdout = output.fileHandleForReading.readDataToEndOfFile()
    let stderr = errors.fileHandleForReading.readDataToEndOfFile()
    process.waitUntilExit()

    return CLIResult(
        exitCode: process.terminationStatus,
        stdout: String(decoding: stdout, as: UTF8.self),
        stderr: String(decoding: stderr, as: UTF8.self)
    )
}
