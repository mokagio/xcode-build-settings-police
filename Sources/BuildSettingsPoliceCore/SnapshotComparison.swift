public struct SnapshotComparison: Equatable {
    public enum Difference: Equatable {
        case missingEntry(id: String)
        case unexpectedEntry(id: String)
        case removed(id: String, key: String, baseline: String)
        case added(id: String, key: String, current: String)
        case changed(id: String, key: String, baseline: String, current: String)
    }

    public let differences: [Difference]
    public let xcodeVersionChanged: Bool

    public var isIdentical: Bool { differences.isEmpty }

    public init(baseline: BuildSettingsSnapshot, current: BuildSettingsSnapshot) {
        xcodeVersionChanged = baseline.xcodeBuildVersion != current.xcodeBuildVersion

        let currentByID = Dictionary(current.entries.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
        let baselineIDs = Set(baseline.entries.map(\.id))
        var differences: [Difference] = []

        for entry in baseline.entries {
            guard let match = currentByID[entry.id] else {
                differences.append(.missingEntry(id: entry.id))
                continue
            }
            for key in Set(entry.settings.keys).union(match.settings.keys).sorted() {
                switch (entry.settings[key], match.settings[key]) {
                case let (before?, after?) where before != after:
                    differences.append(.changed(id: entry.id, key: key, baseline: before, current: after))
                case let (before?, nil):
                    differences.append(.removed(id: entry.id, key: key, baseline: before))
                case let (nil, after?):
                    differences.append(.added(id: entry.id, key: key, current: after))
                default:
                    break
                }
            }
        }
        for entry in current.entries where baselineIDs.contains(entry.id) == false {
            differences.append(.unexpectedEntry(id: entry.id))
        }

        self.differences = differences
    }
}

public struct SnapshotComparisonFormatter {
    public init() {}

    public func format(_ comparison: SnapshotComparison, baseline: BuildSettingsSnapshot, current: BuildSettingsSnapshot) -> String {
        var lines: [String] = []
        if comparison.xcodeVersionChanged {
            lines.append("warning: baseline was captured with Xcode build \(baseline.xcodeBuildVersion), this run uses \(current.xcodeBuildVersion); differences may come from Xcode, not the project.")
        }
        if comparison.isIdentical {
            lines.append("Build settings match the baseline (\(current.entries.count) target, configuration and SDK combinations).")
            return lines.joined(separator: "\n") + "\n"
        }

        lines.append("Build settings differ from the baseline (\(comparison.differences.count) differences):")
        for difference in comparison.differences {
            switch difference {
            case .missingEntry(let id):
                lines.append("  [\(id)] missing from this run")
            case .unexpectedEntry(let id):
                lines.append("  [\(id)] not in the baseline")
            case let .removed(id, key, baseline):
                lines.append("  [\(id)] \(key) removed (was: \(baseline))")
            case let .added(id, key, current):
                lines.append("  [\(id)] \(key) added: \(current)")
            case let .changed(id, key, baseline, current):
                lines.append("  [\(id)] \(key)")
                lines.append("    baseline: \(baseline)")
                lines.append("    current:  \(current)")
            }
        }
        return lines.joined(separator: "\n") + "\n"
    }
}
