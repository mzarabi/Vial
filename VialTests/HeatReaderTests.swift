import Testing
@testable import Vial

struct HeatReaderTests {
    @Test func sortsSensorsIntoParts() {
        #expect(HeatPart.of(key: "Tp0C") == .performanceCores)
        #expect(HeatPart.of(key: "Te05") == .efficiencyCores)
        #expect(HeatPart.of(key: "TH0x") == .storage)
        #expect(HeatPart.of(key: "TB1T") == .battery)
        #expect(HeatPart.of(key: "TW0P") == nil)
    }

    @Test func liveReadFindsParts() async {
        let heat = await HeatReader.shared.read()
        #expect(!heat.parts.isEmpty)
    }
}
