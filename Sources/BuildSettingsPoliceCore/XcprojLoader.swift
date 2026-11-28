import Foundation
import XcodeProj

public enum XcprojLoaderError: Error, Equatable, CustomStringConvertible {
    case notAnObject
    case unsupportedValue(scope: String, key: String)

    public var description: String {
        switch self {
        case .notAnObject:
            "project.xcproj is not a JSON object."
        case let .unsupportedValue(scope, key):
            "\(scope): \(key) must be a string or an array of strings."
        }
    }
}

/// Loads Xcode 27's JSON project format, `project.xcproj`.
///
/// It keeps one `build-settings` object per target and one for the project, with per-configuration
/// values as `[config=Name]` conditions. Each configuration's snapshot gets the unconditioned keys
/// plus the ones conditioned on it, so `check` reports what would apply to that configuration.
public struct XcprojLoader: Sendable {
    public init() {}

    public static func xcprojURL(forProjectAt projectPath: String) -> URL {
        URL(fileURLWithPath: projectPath).appendingPathComponent("project.xcproj")
    }

    public func load(projectPath: String) throws -> LoadedProject {
        let data = try Data(contentsOf: Self.xcprojURL(forProjectAt: projectPath))
        guard let root = try JSONSerialization.jsonObject(with: data, options: .json5Allowed) as? [String: Any] else {
            throw XcprojLoaderError.notAnObject
        }

        let projectAttachments = attachments(in: root["configurations"])
        let configurationNames = projectAttachments.map(\.name)
        let projectSettings = try settings(in: root["build-settings"], scope: "project")

        let targets = try (root["targets"] as? [[String: Any]] ?? []).map { target in
            let name = target["name"] as? String ?? "?"
            let targetAttachments = Dictionary(
                attachments(in: target["specialized-configurations"]).map { ($0.name, $0.file) },
                uniquingKeysWith: { first, _ in first }
            )
            let targetSettings = try settings(in: target["build-settings"], scope: "target \(name)")
            return LoadedTarget(
                name: name,
                configurations: configurationNames.map { configuration in
                    snapshot(configuration, settings: targetSettings, base: targetAttachments[configuration] ?? nil)
                }
            )
        }

        return LoadedProject(
            name: URL(fileURLWithPath: projectPath).deletingPathExtension().lastPathComponent,
            projectConfigurations: projectAttachments.map { attachment in
                snapshot(attachment.name, settings: projectSettings, base: attachment.file)
            },
            targets: targets
        )
    }

    private func snapshot(_ configuration: String, settings: BuildSettings, base: String?) -> BuildConfigurationSnapshot {
        BuildConfigurationSnapshot(
            name: configuration,
            inlineSettings: settings.filter { key, _ in
                guard let condition = configurationCondition(in: key) else { return true }
                return condition == configuration
            },
            baseConfigurationPath: base
        )
    }

    /// `configurations` entries are either a bare name or `{ "name": …, "file": … }`, where `file` is
    /// a name listed in `files` or `{ "anchor": …, "relative-path": … }` inside a synchronized folder.
    private func attachments(in value: Any?) -> [(name: String, file: String?)] {
        (value as? [Any] ?? []).compactMap { entry in
            if let name = entry as? String {
                return (name, nil)
            }
            guard let object = entry as? [String: Any], let name = object["name"] as? String else { return nil }
            switch object["file"] {
            case let file as String:
                return (name, file)
            case let anchored as [String: Any]:
                return (name, anchored["relative-path"] as? String)
            default:
                return (name, nil)
            }
        }
    }

    private func settings(in value: Any?, scope: String) throws -> BuildSettings {
        var result: BuildSettings = [:]
        for (key, setting) in value as? [String: Any] ?? [:] {
            switch setting {
            case let string as String:
                result[key] = .string(string)
            case let strings as [String]:
                result[key] = .array(strings)
            default:
                throw XcprojLoaderError.unsupportedValue(scope: scope, key: key)
            }
        }
        return result
    }

    private func configurationCondition(in key: String) -> String? {
        guard let start = key.firstRange(of: "[config=") else { return nil }
        guard let end = key[start.upperBound...].firstIndex(of: "]") else { return nil }
        return String(key[start.upperBound..<end])
    }
}
