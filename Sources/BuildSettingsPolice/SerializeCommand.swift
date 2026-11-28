import ArgumentParser
import BuildSettingsPoliceCore
import Foundation
import XCConfigKit

struct SerializeCommand: ParsableCommand {
    static let configuration = CommandConfiguration(
        commandName: "serialize",
        abstract: "Write a JSON object of build settings as a shared xcconfig plus one file per configuration that includes it."
    )

    @Option(help: "JSON file of build settings, such as a `build-settings` block copied from project.xcproj. `-` reads standard input.")
    var input: String

    @Option(help: "Name the files derive from, usually the target's: <name>.xcconfig and <name>-<configuration>.xcconfig.")
    var name: String

    @Option(name: .customLong("configuration"), help: "Every configuration of the project, such as Debug and Release. Repeatable.")
    var configurations: [String]

    @Option(help: "Directory to write the files into.")
    var outputDirectory: String

    func validate() throws {
        if configurations.isEmpty {
            throw ValidationError("Pass every configuration with --configuration.")
        }
    }

    func run() throws {
        let data = input == "-"
            ? FileHandle.standardInput.readDataToEndOfFile()
            : try Data(contentsOf: URL(fileURLWithPath: input))
        let output = try ConfigurationSplitter().split(
            try BuildSettingsJSON.parse(data),
            name: name,
            configurations: configurations
        )

        let directory = URL(fileURLWithPath: outputDirectory, isDirectory: true)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        let serializer = XCConfigSerializer()
        let files = [(output.sharedFilename, output.shared)] + output.configurations.map { ($0.filename, $0.file) }
        for (filename, file) in files {
            try serializer.serialize(file).write(
                to: directory.appendingPathComponent(filename),
                atomically: true,
                encoding: .utf8
            )
            print(filename)
        }
    }
}
