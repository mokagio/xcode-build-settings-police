/// Effective build settings, as `xcodebuild -showBuildSettings` resolves them,
/// for every (target, configuration, SDK) of a project.
public struct BuildSettingsSnapshot: Codable, Equatable {
    public let xcodeBuildVersion: String
    public let configurations: [String]
    /// Empty means each target's default SDK.
    public let sdks: [String]
    public let entries: [Entry]

    public init(xcodeBuildVersion: String, configurations: [String], sdks: [String], entries: [Entry]) {
        self.xcodeBuildVersion = xcodeBuildVersion
        self.configurations = configurations
        self.sdks = sdks
        self.entries = entries.sorted { $0.id < $1.id }
    }

    public struct Entry: Codable, Equatable {
        public let target: String
        public let configuration: String
        public let sdk: String?
        public let settings: [String: String]

        public init(target: String, configuration: String, sdk: String?, settings: [String: String]) {
            self.target = target
            self.configuration = configuration
            self.sdk = sdk
            self.settings = settings
        }

        public var id: String {
            [target, configuration, sdk ?? "default"].joined(separator: " | ")
        }
    }
}
