import XCConfigKit

public enum ConfigurationSplitError: Error, Equatable, CustomStringConvertible {
    case unknownConfiguration(key: String, configuration: String)

    public var description: String {
        switch self {
        case let .unknownConfiguration(key, configuration):
            "\(key) is conditioned on configuration \(configuration), which was not passed with --configuration."
        }
    }
}

/// Splits one settings block, where per-configuration values carry `[config=Name]` conditions,
/// into a shared xcconfig and one file per configuration that includes it.
///
/// Each configuration's file mentions only its own settings, so `xcodebuild -showBuildSettings`
/// lists exactly the keys it listed for the inline block.
public struct ConfigurationSplitter {
    public struct Output: Equatable {
        public var sharedFilename: String
        public var shared: XCConfigFile
        /// In the order the configurations were given.
        public var configurations: [ConfigurationFile]
    }

    public struct ConfigurationFile: Equatable {
        public var name: String
        public var filename: String
        public var file: XCConfigFile
    }

    public init() {}

    public func split(
        _ settings: [String: XCConfigFile.Value],
        name: String,
        configurations: [String]
    ) throws -> Output {
        let normalizer = TargetFilenameNormalizer()
        let stem = normalizer.normalizedFilenameStem(for: name)
        let sharedFilename = "\(stem).xcconfig"

        var shared: [String: XCConfigFile.Value] = [:]
        var perConfiguration: [String: [String: XCConfigFile.Value]] = [:]
        for (key, value) in settings {
            guard let condition = configurationCondition(in: key) else {
                shared[key] = value
                continue
            }
            guard configurations.contains(condition.configuration) else {
                throw ConfigurationSplitError.unknownConfiguration(key: key, configuration: condition.configuration)
            }
            perConfiguration[condition.configuration, default: [:]][condition.unconditionedKey] = value
        }

        return Output(
            sharedFilename: sharedFilename,
            shared: XCConfigFile(settings: shared),
            configurations: configurations.map { configuration in
                ConfigurationFile(
                    name: configuration,
                    filename: "\(stem)-\(normalizer.normalizedFilenameStem(for: configuration)).xcconfig",
                    file: XCConfigFile(includes: [sharedFilename], settings: perConfiguration[configuration] ?? [:])
                )
            }
        )
    }

    /// `KEY[config=Debug][sdk=iphoneos*]` → (`Debug`, `KEY[sdk=iphoneos*]`).
    private func configurationCondition(in key: String) -> (configuration: String, unconditionedKey: String)? {
        guard let start = key.firstRange(of: "[config=") else { return nil }
        guard let end = key[start.upperBound...].firstIndex(of: "]") else { return nil }
        let configuration = String(key[start.upperBound..<end])
        var unconditioned = key
        unconditioned.removeSubrange(start.lowerBound...end)
        return (configuration, unconditioned)
    }
}
