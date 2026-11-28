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

struct ConfigurationSplitterTests {
    @Test func movesConfigurationConditionedSettingsIntoTheirOwnFileWithoutTheCondition() throws {
        let output = try ConfigurationSplitter().split(
            [
                "PRODUCT_NAME": .string("App"),
                "EXCLUDED_ARCHS[sdk=iphonesimulator*]": .string("x86_64"),
                "GCC_OPTIMIZATION_LEVEL[config=Debug]": .string("0"),
                "CODE_SIGN_IDENTITY[config=Debug][sdk=iphoneos*]": .string("iPhone Developer"),
                "VALIDATE_PRODUCT[config=Release]": .string("YES"),
            ],
            name: "App",
            configurations: ["Debug", "Release"]
        )

        #expect(output.sharedFilename == "App.xcconfig")
        #expect(output.shared.settings == [
            "PRODUCT_NAME": .string("App"),
            "EXCLUDED_ARCHS[sdk=iphonesimulator*]": .string("x86_64"),
        ])
        #expect(output.configurations == [
            .init(name: "Debug", filename: "App-Debug.xcconfig", file: XCConfigFile(
                includes: ["App.xcconfig"],
                settings: [
                    "GCC_OPTIMIZATION_LEVEL": .string("0"),
                    "CODE_SIGN_IDENTITY[sdk=iphoneos*]": .string("iPhone Developer"),
                ]
            )),
            .init(name: "Release", filename: "App-Release.xcconfig", file: XCConfigFile(
                includes: ["App.xcconfig"],
                settings: ["VALIDATE_PRODUCT": .string("YES")]
            )),
        ])
    }

    @Test func everyConfigurationGetsAFileEvenWithoutSettingsOfItsOwn() throws {
        let output = try ConfigurationSplitter().split(
            ["PRODUCT_NAME": .string("App")],
            name: "App",
            configurations: ["Debug", "Beta", "Release"]
        )

        #expect(output.configurations.map(\.filename) == ["App-Debug.xcconfig", "App-Beta.xcconfig", "App-Release.xcconfig"])
        #expect(output.configurations.allSatisfy { $0.file == XCConfigFile(includes: ["App.xcconfig"]) })
    }

    @Test func conditionOnAnUnlistedConfigurationIsAnError() {
        #expect(throws: ConfigurationSplitError.unknownConfiguration(key: "A[config=Beta]", configuration: "Beta")) {
            try ConfigurationSplitter().split(["A[config=Beta]": .string("1")], name: "App", configurations: ["Debug"])
        }
    }

    @Test func fileNamesAreNormalized() throws {
        let output = try ConfigurationSplitter().split([:], name: "My App", configurations: ["Release Beta"])

        #expect(output.sharedFilename == "My_App.xcconfig")
        #expect(output.configurations.map(\.filename) == ["My_App-Release_Beta.xcconfig"])
    }
}

struct SerializeCommandIntegrationTests {
    @Test func writesSharedAndPerConfigurationFilesFromXcprojBlock() throws {
        let directory = try FileManager.default.makeTemporaryDirectory()
        defer { try? FileManager.default.removeItem(at: directory) }
        let input = directory.appendingPathComponent("block.json")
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
            "serialize", "--input", input.path, "--name", "App",
            "--configuration", "Debug", "--configuration", "Release",
            "--output-directory", directory.appendingPathComponent("Config").path,
        ]
        try process.run()
        process.waitUntilExit()

        let config = directory.appendingPathComponent("Config")
        #expect(process.terminationStatus == 0)
        #expect(try String(contentsOf: config.appendingPathComponent("App.xcconfig"), encoding: .utf8) == "PRODUCT_NAME = App\n")
        #expect(try String(contentsOf: config.appendingPathComponent("App-Debug.xcconfig"), encoding: .utf8) == """
        #include "App.xcconfig"

        GCC_OPTIMIZATION_LEVEL = 0

        """)
        #expect(try String(contentsOf: config.appendingPathComponent("App-Release.xcconfig"), encoding: .utf8) == """
        #include "App.xcconfig"

        VALIDATE_PRODUCT = YES

        """)
    }
}
