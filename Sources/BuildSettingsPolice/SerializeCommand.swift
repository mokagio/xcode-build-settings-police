import ArgumentParser
import BuildSettingsPoliceCore
import Foundation
import XCConfigKit

struct SerializeCommand: ParsableCommand {
    static let configuration = CommandConfiguration(
        commandName: "serialize",
        abstract: "Render a JSON object of build settings as an xcconfig, shared settings first, then one section per configuration."
    )

    @Option(help: "JSON file of build settings, such as a `build-settings` block copied from project.xcproj. `-` reads standard input.")
    var input: String

    @Option(name: .customLong("configuration"), help: "Configuration section order, such as Debug then Release. Repeatable.")
    var configurations: [String] = []

    @Option(help: "Where to write the xcconfig. Defaults to standard output.")
    var output: String?

    func run() throws {
        let data = input == "-"
            ? FileHandle.standardInput.readDataToEndOfFile()
            : try Data(contentsOf: URL(fileURLWithPath: input))
        let file = XCConfigFile(settings: try BuildSettingsJSON.parse(data))
        let contents = XCConfigSerializer().serialize(file, configurationOrder: configurations)

        guard let output else {
            print(contents, terminator: "")
            return
        }
        try contents.write(toFile: output, atomically: true, encoding: .utf8)
    }
}
