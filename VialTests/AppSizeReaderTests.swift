import Testing
@testable import Vial

struct AppSizeReaderTests {
    @Test func liveListIsBiggestFirst() async {
        let apps = await AppSizeReader.read(folders: ["/System/Applications", "/Applications"])
        #expect(!apps.isEmpty)
        #expect(apps.map(\.bytes) == apps.map(\.bytes).sorted(by: >))
    }

    @Test func missingFolderGivesNothing() async {
        let apps = await AppSizeReader.read(folders: ["/no/such/folder"])
        #expect(apps.isEmpty)
    }
}
