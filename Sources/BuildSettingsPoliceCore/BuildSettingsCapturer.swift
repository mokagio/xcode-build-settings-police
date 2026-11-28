import Foundation

public protocol XcodebuildRunning {
    func run(_ arguments: [String]) throws -> Data
}

public struct XcodebuildRunner: XcodebuildRunning {
    public init() {}

    public func run(_ arguments: [String]) throws -> Data {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/usr/bin/xcrun")
        process.arguments = ["xcodebuild"] + arguments

        let output = Pipe()
        let errors = Pipe()
        process.standardOutput = output
        process.standardError = errors

        try process.run()
        // Read before waiting: a full pipe would otherwise block xcodebuild forever.
        let stdout = output.fileHandleForReading.readDataToEndOfFile()
        let stderr = errors.fileHandleForReading.readDataToEndOfFile()
        process.waitUntilExit()

        guard process.terminationStatus == 0 else {
            throw XcodebuildFailure(
                arguments: arguments,
                status: process.terminationStatus,
                stderr: String(decoding: stderr, as: UTF8.self)
            )
        }
        return stdout
    }
}

public struct XcodebuildFailure: Error, CustomStringConvertible {
    public let arguments: [String]
    public let status: Int32
    public let stderr: String

    public var description: String {
        "xcodebuild \(arguments.joined(separator: " ")) exited \(status):\n\(stderr)"
    }
}

public struct BuildSettingsCapturer {
    private let runner: XcodebuildRunning
    private let normalizer = BuildSettingsNormalizer()

    public init(runner: XcodebuildRunning = XcodebuildRunner()) {
        self.runner = runner
    }

    /// - Parameters:
    ///   - configurations: `nil` captures every configuration the project declares.
    ///   - sdks: Empty captures each target's default SDK.
    ///   - extraArguments: Passed to every `xcodebuild` call, such as `-clonedSourcePackagesDirPath`.
    public func capture(
        projectPath: String,
        configurations: [String]? = nil,
        sdks: [String] = [],
        extraArguments: [String] = []
    ) throws -> BuildSettingsSnapshot {
        let configurations = try configurations ?? listConfigurations(
            projectPath: projectPath,
            extraArguments: extraArguments
        )

        var entries: [BuildSettingsSnapshot.Entry] = []
        var xcodeBuildVersion = ""
        let sdkPasses: [String?] = sdks.isEmpty ? [nil] : sdks
        for configuration in configurations {
            for sdk in sdkPasses {
                var arguments = ["-project", projectPath, "-alltargets", "-configuration", configuration]
                if let sdk {
                    arguments += ["-sdk", sdk]
                }
                arguments += ["-showBuildSettings", "-json"] + extraArguments

                let data = try runner.run(arguments)
                let targets = try JSONDecoder().decode([ShowBuildSettingsEntry].self, from: data)
                var seen: Set<String> = []
                for target in targets where seen.insert(target.target).inserted {
                    // xcodebuild exits 0 even when it can't resolve a target, leaving its settings empty.
                    if let error = target.error {
                        throw BuildSettingsCaptureError(target: target.target, configuration: configuration, sdk: sdk, message: error)
                    }
                    xcodeBuildVersion = target.buildSettings["XCODE_PRODUCT_BUILD_VERSION"] ?? xcodeBuildVersion
                    entries.append(BuildSettingsSnapshot.Entry(
                        target: target.target,
                        configuration: configuration,
                        sdk: sdk,
                        settings: normalizer.normalize(target.buildSettings)
                    ))
                }
            }
        }

        return BuildSettingsSnapshot(
            xcodeBuildVersion: xcodeBuildVersion,
            configurations: configurations,
            sdks: sdks,
            entries: entries
        )
    }

    private func listConfigurations(projectPath: String, extraArguments: [String]) throws -> [String] {
        let data = try runner.run(["-list", "-json", "-project", projectPath] + extraArguments)
        return try JSONDecoder().decode(ListOutput.self, from: data).project.configurations
    }
}

public struct BuildSettingsCaptureError: Error, CustomStringConvertible {
    public let target: String
    public let configuration: String
    public let sdk: String?
    public let message: String

    public var description: String {
        "xcodebuild could not resolve settings for \(target) [\(configuration), \(sdk ?? "default SDK")]: \(message)"
    }
}

private struct ShowBuildSettingsEntry: Decodable {
    let target: String
    let buildSettings: [String: String]
    let error: String?
}

private struct ListOutput: Decodable {
    struct Project: Decodable {
        let configurations: [String]
    }

    let project: Project
}
