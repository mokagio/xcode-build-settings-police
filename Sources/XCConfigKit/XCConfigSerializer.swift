public struct XCConfigSerializer {
    public init() {}

    /// - Parameter configurationOrder: When given, settings conditioned on `[config=Name]` are
    ///   grouped after the unconditioned ones, one commented section per configuration, in this
    ///   order. Configurations missing from it follow alphabetically.
    public func serialize(_ file: XCConfigFile, configurationOrder: [String]? = nil) -> String {
        var blocks: [String] = []
        if file.includes.isEmpty == false {
            blocks.append(file.includes.map { "#include \"\($0)\"\n" }.joined())
        }
        guard let configurationOrder else {
            if file.settings.isEmpty == false {
                blocks.append(lines(for: Array(file.settings.keys), in: file))
            }
            return blocks.joined(separator: "\n")
        }

        var shared: [String] = []
        var byConfiguration: [String: [String]] = [:]
        for key in file.settings.keys {
            if let configuration = configurationCondition(in: key) {
                byConfiguration[configuration, default: []].append(key)
            } else {
                shared.append(key)
            }
        }

        if shared.isEmpty == false {
            blocks.append(lines(for: shared, in: file))
        }
        let unlisted = byConfiguration.keys.filter { configurationOrder.contains($0) == false }.sorted()
        for configuration in configurationOrder + unlisted {
            guard let keys = byConfiguration[configuration] else { continue }
            blocks.append("// \(configuration)\n" + lines(for: keys, in: file))
        }
        return blocks.joined(separator: "\n")
    }

    private func lines(for keys: [String], in file: XCConfigFile) -> String {
        keys.sorted().map { key in
            let rendered = render(file.settings[key]!)
            return (rendered.isEmpty ? "\(key) =" : "\(key) = \(rendered)") + "\n"
        }.joined()
    }

    private func configurationCondition(in key: String) -> String? {
        guard let start = key.firstRange(of: "[config=") else { return nil }
        let rest = key[start.upperBound...]
        guard let end = rest.firstIndex(of: "]") else { return nil }
        return String(rest[..<end])
    }

    private func render(_ value: XCConfigFile.Value) -> String {
        switch value {
        case .string(let raw):
            return quoted(raw)
        case .array(let elements):
            return elements.map(quoted).joined(separator: " ")
        }
    }

    private func quoted(_ raw: String) -> String {
        needsQuoting(raw) ? "\"\(escape(raw))\"" : raw
    }

    private func needsQuoting(_ raw: String) -> Bool {
        if raw.contains("//") || raw.contains(";") || raw.contains("\"") || raw.contains("\\") {
            return true
        }
        if let first = raw.first, first.isWhitespace {
            return true
        }
        if let last = raw.last, last.isWhitespace {
            return true
        }
        return false
    }

    private func escape(_ raw: String) -> String {
        var result = ""
        result.reserveCapacity(raw.count)
        for char in raw {
            if char == "\\" || char == "\"" {
                result.append("\\")
            }
            result.append(char)
        }
        return result
    }
}
