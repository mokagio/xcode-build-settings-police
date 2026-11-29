import Foundation
import Testing

@testable import BuildSettingsPolice
@testable import BuildSettingsPoliceCore

struct SnapshotFileTests {
    private let snapshot = BuildSettingsSnapshot(
        xcodeBuildVersion: "27B52",
        configurations: ["Debug"],
        sdks: [],
        entries: [.init(target: "App", configuration: "Debug", sdk: nil, settings: ["B": "2", "A": "$(SRCROOT)/a"])]
    )

    @Test func writesSortedKeysWithUnescapedSlashes() throws {
        let directory = try FileManager.default.makeTemporaryDirectory()
        defer { try? FileManager.default.removeItem(at: directory) }
        let path = directory.appendingPathComponent("nested/snapshot.json").path

        try SnapshotFile.write(snapshot, to: path)

        #expect(try String(contentsOfFile: path, encoding: .utf8) == """
        {
          "configurations" : [
            "Debug"
          ],
          "entries" : [
            {
              "configuration" : "Debug",
              "settings" : {
                "A" : "$(SRCROOT)/a",
                "B" : "2"
              },
              "target" : "App"
            }
          ],
          "sdks" : [

          ],
          "xcodeBuildVersion" : "27B52"
        }
        """)
    }

    @Test func readsBackWhatItWrote() throws {
        let directory = try FileManager.default.makeTemporaryDirectory()
        defer { try? FileManager.default.removeItem(at: directory) }
        let path = directory.appendingPathComponent("snapshot.json").path

        try SnapshotFile.write(snapshot, to: path)

        #expect(try SnapshotFile.read(from: path) == snapshot)
    }
}
