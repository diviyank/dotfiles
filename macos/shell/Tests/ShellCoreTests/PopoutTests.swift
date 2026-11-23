import Foundation
import ShellCore
import Testing

@Test func popoutStaysOpenOnlyUnderTheMouse() {
    let item = CGRect(x: 0, y: 500, width: 40, height: 24)
    let popout = CGRect(x: 40, y: 420, width: 240, height: 180)
    #expect(popoutKeepsOpen(mouse: CGPoint(x: 20, y: 510), item: item, popout: popout))
    #expect(popoutKeepsOpen(mouse: CGPoint(x: 200, y: 430), item: item, popout: popout))
    #expect(popoutKeepsOpen(mouse: CGPoint(x: 40, y: 512), item: item, popout: popout))
    #expect(!popoutKeepsOpen(mouse: CGPoint(x: 20, y: 300), item: item, popout: popout))
    #expect(!popoutKeepsOpen(mouse: CGPoint(x: 600, y: 510), item: item, popout: popout))
    #expect(!popoutKeepsOpen(mouse: CGPoint(x: 20, y: 510), item: nil, popout: nil))
}
