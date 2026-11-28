import Foundation
import XCConfigKit

public enum BuildSettingsJSONError: Error, Equatable, CustomStringConvertible {
    case notAnObject
    case unsupportedValue(key: String)

    public var description: String {
        switch self {
        case .notAnObject:
            "Expected a JSON object of build settings."
        case .unsupportedValue(let key):
            "\(key) must be a string or an array of strings."
        }
    }
}

/// Reads a build-settings object such as an Xcode 27 `project.xcproj` `build-settings` block.
public enum BuildSettingsJSON {
    public static func parse(_ data: Data) throws -> [String: XCConfigFile.Value] {
        // JSON5 accepts the trailing commas `project.xcproj` writes.
        guard let object = try JSONSerialization.jsonObject(with: data, options: .json5Allowed) as? [String: Any] else {
            throw BuildSettingsJSONError.notAnObject
        }
        var settings: [String: XCConfigFile.Value] = [:]
        for (key, value) in object {
            switch value {
            case let string as String:
                settings[key] = .string(string)
            case let strings as [String]:
                settings[key] = .array(strings)
            default:
                throw BuildSettingsJSONError.unsupportedValue(key: key)
            }
        }
        return settings
    }
}
