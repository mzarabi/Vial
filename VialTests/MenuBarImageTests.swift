import AppKit
import Testing
@testable import Vial

@MainActor
struct MenuBarImageTests {
    private func state(_ style: MenuBarStyle, value: String, degrees: String, rate: String) -> MenuBarState {
        MenuBarState(cpuLevel: 0.25, memoryLevel: 0.625, style: style, cpu: value, memory: value,
                     temperature: degrees, download: rate, upload: rate)
    }

    @Test(arguments: MenuBarStyle.allCases) func widthStaysPutAsValuesChange(style: MenuBarStyle) {
        let narrow = MenuBarImage.image(for: state(style, value: "1%", degrees: "9°", rate: "0K"))
        let wide = MenuBarImage.image(for: state(style, value: "99%", degrees: "99°", rate: "999M"))
        #expect(narrow.size == wide.size)
    }

    @Test func tubesAloneAreJustTheTwoTubes() {
        let image = MenuBarImage.image(for: MenuBarState(cpuLevel: 0.25, memoryLevel: 0.625))
        #expect(image.size.width == MenuBarImage.tubeSize.width * 2 + MenuBarImage.tubeGap)
        #expect(image.isTemplate)
    }
}
