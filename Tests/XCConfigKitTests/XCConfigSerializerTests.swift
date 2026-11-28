import Testing

@testable import XCConfigKit

struct XCConfigSerializerTests {
    @Test func groupsConfigurationConditionedSettingsAfterSharedOnesInGivenOrder() {
        let file = XCConfigFile(settings: [
            "VALIDATE_PRODUCT[config=Release]": .string("YES"),
            "PRODUCT_NAME": .string("App"),
            "GCC_OPTIMIZATION_LEVEL[config=Debug]": .string("0"),
            "EXCLUDED_ARCHS[sdk=iphonesimulator*]": .string("x86_64"),
            "CODE_SIGN_IDENTITY[config=Debug][sdk=iphoneos*]": .string("iPhone Developer"),
            "OTHER_SWIFT_FLAGS[config=Beta]": .string("-DBETA"),
        ])

        let output = XCConfigSerializer().serialize(file, configurationOrder: ["Debug", "Beta", "Release"])

        #expect(output == """
        EXCLUDED_ARCHS[sdk=iphonesimulator*] = x86_64
        PRODUCT_NAME = App

        // Debug
        CODE_SIGN_IDENTITY[config=Debug][sdk=iphoneos*] = iPhone Developer
        GCC_OPTIMIZATION_LEVEL[config=Debug] = 0

        // Beta
        OTHER_SWIFT_FLAGS[config=Beta] = -DBETA

        // Release
        VALIDATE_PRODUCT[config=Release] = YES

        """)
    }

    @Test func configurationsMissingFromTheOrderFollowAlphabetically() {
        let file = XCConfigFile(settings: [
            "A[config=Zeta]": .string("1"),
            "B[config=Alpha]": .string("2"),
            "C[config=Debug]": .string("3"),
        ])

        let output = XCConfigSerializer().serialize(file, configurationOrder: ["Debug"])

        #expect(output == """
        // Debug
        C[config=Debug] = 3

        // Alpha
        B[config=Alpha] = 2

        // Zeta
        A[config=Zeta] = 1

        """)
    }

    @Test func rendersSingleStringSetting() {
        let file = XCConfigFile(settings: ["SWIFT_VERSION": .string("5.10")])

        let output = XCConfigSerializer().serialize(file)

        #expect(output == "SWIFT_VERSION = 5.10\n")
    }

    @Test func rendersArrayValueAsSpaceSeparatedPreservingOrder() {
        let file = XCConfigFile(settings: [
            "OTHER_LDFLAGS": .array(["$(inherited)", "-ObjC", "-framework", "CoreData"]),
        ])

        let output = XCConfigSerializer().serialize(file)

        #expect(output == "OTHER_LDFLAGS = $(inherited) -ObjC -framework CoreData\n")
    }

    @Test func quotesValueContainingDoubleSlashSoItIsNotReadAsComment() {
        let file = XCConfigFile(settings: [
            "USER_HEADER_SEARCH_PATHS": .string("https://example.com/path"),
        ])

        let output = XCConfigSerializer().serialize(file)

        #expect(output == "USER_HEADER_SEARCH_PATHS = \"https://example.com/path\"\n")
    }

    @Test func quotesValueWithTrailingWhitespaceSoItIsPreserved() {
        let file = XCConfigFile(settings: [
            "KEY": .string("value\u{20}"),
        ])

        let output = XCConfigSerializer().serialize(file)

        #expect(output == "KEY = \"value \"\n")
    }

    @Test func quotesValueWithLeadingWhitespaceSoItIsPreserved() {
        let file = XCConfigFile(settings: [
            "KEY": .string("\u{20}value"),
        ])

        let output = XCConfigSerializer().serialize(file)

        #expect(output == "KEY = \" value\"\n")
    }

    @Test func quotesValueContainingSemicolon() {
        let file = XCConfigFile(settings: [
            "KEY": .string("a;b"),
        ])

        let output = XCConfigSerializer().serialize(file)

        #expect(output == "KEY = \"a;b\"\n")
    }

    @Test func escapesEmbeddedDoubleQuotesWhenQuotingValue() {
        let file = XCConfigFile(settings: [
            "KEY": .string("\"a\""),
        ])

        let output = XCConfigSerializer().serialize(file)

        #expect(output == "KEY = \"\\\"a\\\"\"\n")
    }

    @Test func escapesBackslashOnlyValue() {
        let file = XCConfigFile(settings: [
            "KEY": .string("\\"),
        ])

        let output = XCConfigSerializer().serialize(file)

        #expect(output == "KEY = \"\\\\\"\n")
    }

    @Test func escapesBackslashesInsideQuotedValue() {
        let file = XCConfigFile(settings: [
            "KEY": .string("a\\na"),
        ])

        let output = XCConfigSerializer().serialize(file)

        #expect(output == "KEY = \"a\\\\na\"\n")
    }

    @Test func escapesEmbeddedDoubleQuotesInsideArrayElement() {
        let file = XCConfigFile(settings: [
            "OTHER_SWIFT_FLAGS": .array(["$(inherited)", "\"VALUE\""]),
        ])

        let output = XCConfigSerializer().serialize(file)

        #expect(output == "OTHER_SWIFT_FLAGS = $(inherited) \"\\\"VALUE\\\"\"\n")
    }

    @Test func rendersEmptyStringValueWithoutTrailingSpace() {
        let file = XCConfigFile(settings: [
            "KEY": .string(""),
        ])

        let output = XCConfigSerializer().serialize(file)

        #expect(output == "KEY =\n")
    }

    @Test func doesNotQuoteOrdinaryValueWithInternalWhitespace() {
        let file = XCConfigFile(settings: [
            "OTHER_LDFLAGS": .string("$(inherited) -ObjC"),
        ])

        let output = XCConfigSerializer().serialize(file)

        #expect(output == "OTHER_LDFLAGS = $(inherited) -ObjC\n")
    }

    @Test func rendersIncludesInGivenOrderWhenNoSettings() {
        let file = XCConfigFile(includes: ["Parent.xcconfig", "Grandparent.xcconfig"])

        let output = XCConfigSerializer().serialize(file)

        #expect(output == """
        #include "Parent.xcconfig"
        #include "Grandparent.xcconfig"

        """)
    }

    @Test func separatesIncludesAndSettingsWithBlankLine() {
        let file = XCConfigFile(
            includes: ["Parent.xcconfig"],
            settings: ["KEY": .string("value")]
        )

        let output = XCConfigSerializer().serialize(file)

        #expect(output == """
        #include "Parent.xcconfig"

        KEY = value

        """)
    }

    @Test func rendersEmptyFileAsEmptyString() {
        let file = XCConfigFile()

        let output = XCConfigSerializer().serialize(file)

        #expect(output == "")
    }

    @Test func preservesConditionalKeysAndSortsThemAfterTheirBaseKey() {
        let file = XCConfigFile(settings: [
            "KEY[sdk=iphoneos*]": .string("ios"),
            "KEY": .string("base"),
            "ALPHA": .string("a"),
        ])

        let output = XCConfigSerializer().serialize(file)

        #expect(output == """
        ALPHA = a
        KEY = base
        KEY[sdk=iphoneos*] = ios

        """)
    }

    @Test func sortsSettingsLexicographicallyByKey() {
        let file = XCConfigFile(settings: [
            "ZETA": .string("z"),
            "ALPHA": .string("a"),
            "MIDDLE": .string("m"),
        ])

        let output = XCConfigSerializer().serialize(file)

        #expect(output == """
        ALPHA = a
        MIDDLE = m
        ZETA = z

        """)
    }
}
