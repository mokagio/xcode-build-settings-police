/// The `[config=Name]` condition on a build setting key.
struct ConfigurationCondition: Equatable {
    let configuration: String
    /// The key without its `[config=…]` part, keeping any other conditions.
    let unconditionedKey: String

    init(configuration: String, unconditionedKey: String) {
        self.configuration = configuration
        self.unconditionedKey = unconditionedKey
    }

    /// `KEY[config=Debug][sdk=iphoneos*]` → (`Debug`, `KEY[sdk=iphoneos*]`); `nil` when the key has no configuration condition.
    init?(in key: String) {
        guard let start = key.firstRange(of: "[config=") else { return nil }
        guard let end = key[start.upperBound...].firstIndex(of: "]") else { return nil }
        var unconditioned = key
        unconditioned.removeSubrange(start.lowerBound...end)
        self.init(configuration: String(key[start.upperBound..<end]), unconditionedKey: unconditioned)
    }
}
