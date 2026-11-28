import Foundation
import Testing
import XCConfigKit

@testable import BuildSettingsPoliceCore

struct BuildSettingsJSONTests {
    @Test func readsXcprojBlockWithTrailingCommas() throws {
        let block = """
        {
          "PRODUCT_NAME": "App",
          "LD_RUNPATH_SEARCH_PATHS": [
            "$(inherited)",
            "@executable_path/Frameworks",
          ],
          "PROVISIONING_PROFILE": "",
        }
        """

        let settings = try BuildSettingsJSON.parse(Data(block.utf8))

        #expect(settings == [
            "PRODUCT_NAME": .string("App"),
            "LD_RUNPATH_SEARCH_PATHS": .array(["$(inherited)", "@executable_path/Frameworks"]),
            "PROVISIONING_PROFILE": .string(""),
        ])
    }

    @Test func rejectsNonStringValues() {
        #expect(throws: BuildSettingsJSONError.unsupportedValue(key: "COUNT")) {
            try BuildSettingsJSON.parse(Data(#"{"COUNT": 3}"#.utf8))
        }
    }
}

struct SerializeCommandIntegrationTests {
    @Test func writesSectionedXcconfigFromXcprojBlock() throws {
        let directory = try FileManager.default.makeTemporaryDirectory()
        defer { try? FileManager.default.removeItem(at: directory) }
        let input = directory.appendingPathComponent("block.json")
        let output = directory.appendingPathComponent("App.xcconfig")
        try Data("""
        {
          "VALIDATE_PRODUCT[config=Release]": "YES",
          "PRODUCT_NAME": "App",
          "GCC_OPTIMIZATION_LEVEL[config=Debug]": "0",
        }
        """.utf8).write(to: input)

        let process = Process()
        process.executableURL = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
            .appendingPathComponent(".build/debug/build-settings-police")
        process.arguments = [
            "serialize", "--input", input.path, "--configuration", "Debug", "--configuration", "Release",
            "--output", output.path,
        ]
        try process.run()
        process.waitUntilExit()

        #expect(process.terminationStatus == 0)
        #expect(try String(contentsOf: output, encoding: .utf8) == """
        PRODUCT_NAME = App

        // Debug
        GCC_OPTIMIZATION_LEVEL[config=Debug] = 0

        // Release
        VALIDATE_PRODUCT[config=Release] = YES

        """)
    }
}
