import Foundation

private let popoutEdgeSlack: CGFloat = 1

public func popoutKeepsOpen(mouse: CGPoint, item: CGRect?, popout: CGRect?) -> Bool {
    [item, popout].compactMap { $0 }.contains { $0.insetBy(dx: -popoutEdgeSlack, dy: -popoutEdgeSlack).contains(mouse) }
}
