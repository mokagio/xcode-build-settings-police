import Testing

@testable import BuildSettingsPoliceCore

struct RelativePathTests {
    @Test func descendantIsReachedWithoutGoingUp() {
        #expect(relativePath(from: ["/", "work", "ios"], to: ["/", "work", "ios", "Config", "App.xcconfig"])
            == "Config/App.xcconfig")
    }

    @Test func siblingIsReachedByGoingUpToTheCommonAncestor() {
        #expect(relativePath(from: ["/", "work", "ios"], to: ["/", "work", "shared", "App.xcconfig"])
            == "../shared/App.xcconfig")
    }

    @Test func pathsWithNoCommonPrefixBeyondRootGoAllTheWayUp() {
        #expect(relativePath(from: ["/", "a", "b"], to: ["/", "c", "d.xcconfig"]) == "../../c/d.xcconfig")
    }

    @Test func samePathIsEmpty() {
        #expect(relativePath(from: ["/", "work"], to: ["/", "work"]) == "")
    }
}
