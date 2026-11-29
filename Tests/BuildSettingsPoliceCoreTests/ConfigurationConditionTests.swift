import Testing

@testable import BuildSettingsPoliceCore

struct ConfigurationConditionTests {
    @Test func unconditionedKeyHasNoCondition() {
        #expect(ConfigurationCondition(in: "SWIFT_VERSION") == nil)
    }

    @Test func readsTheConfigurationAndDropsItFromTheKey() {
        #expect(ConfigurationCondition(in: "SWIFT_VERSION[config=Debug]")
            == ConfigurationCondition(configuration: "Debug", unconditionedKey: "SWIFT_VERSION"))
    }

    @Test func keepsOtherConditionsInTheKey() {
        #expect(ConfigurationCondition(in: "CODE_SIGN_IDENTITY[config=Release][sdk=iphoneos*]")
            == ConfigurationCondition(configuration: "Release", unconditionedKey: "CODE_SIGN_IDENTITY[sdk=iphoneos*]"))
        #expect(ConfigurationCondition(in: "CODE_SIGN_IDENTITY[sdk=iphoneos*][config=Release]")
            == ConfigurationCondition(configuration: "Release", unconditionedKey: "CODE_SIGN_IDENTITY[sdk=iphoneos*]"))
    }

    @Test func unterminatedConditionIsNotACondition() {
        #expect(ConfigurationCondition(in: "KEY[config=Debug") == nil)
    }
}
