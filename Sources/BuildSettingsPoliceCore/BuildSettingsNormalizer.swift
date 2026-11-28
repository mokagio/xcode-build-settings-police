import Foundation

/// Makes captured settings comparable across checkouts and users of the same machine setup.
public struct BuildSettingsNormalizer {
    /// Identity, shell and cache values that differ between users and runs without
    /// reflecting anything the project configures.
    public static let droppedKeys: Set<String> = [
        "CACHE_ROOT", "GID", "GROUP", "HOME", "LOGNAME", "PATH", "SDK_STAT_CACHE_PATH",
        "SHELL", "UID", "USER",
    ]

    public init() {}

    public func normalize(_ settings: [String: String]) -> [String: String] {
        let sourceRoot = settings["SRCROOT"].flatMap { $0.isEmpty ? nil : $0 }
        let home = settings["HOME"].flatMap { $0.isEmpty ? nil : $0 }

        var result: [String: String] = [:]
        for (key, value) in settings where Self.droppedKeys.contains(key) == false {
            var normalized = value
            if let sourceRoot {
                normalized = normalized.replacingOccurrences(of: sourceRoot, with: "$(SRCROOT)")
            }
            if let home {
                normalized = normalized.replacingOccurrences(of: home, with: "$(HOME)")
            }
            result[key] = normalized
        }
        if sourceRoot != nil {
            result["SRCROOT"] = "$(SRCROOT)"
        }
        return result
    }
}
