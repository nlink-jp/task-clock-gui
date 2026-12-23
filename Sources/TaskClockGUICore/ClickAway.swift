import CoreGraphics

/// Tells a click elsewhere, which closes the panel, from a press on the
/// status item, whose own action toggles it. macOS can report a press on the
/// item as a click in another app (or as a loss of focus) before the action
/// runs: closing for it would make the action open the panel again.
public struct ClickAway: Sendable {
    /// The report and the action of one press arrive within this many
    /// seconds; nobody means two separate clicks that close together.
    public static let sameClick = 0.4

    private var closedAt: Double?

    public init() {}

    /// Whether a click reported at `now` (monotonic seconds) closes the panel.
    /// `pointer` and `item` are in screen coordinates; `item` is nil when the
    /// status item's place is unknown. A right click on the item runs no
    /// action, so nothing else would close the panel: it closes here.
    public mutating func closes(
        at now: Double, pointer: CGPoint, item: CGRect?, rightClick: Bool = false
    ) -> Bool {
        // One point wider: the item's upper edge is the screen's, which the
        // pointer can reach and `contains` excludes.
        if !rightClick, let item, item.insetBy(dx: -1, dy: -1).contains(pointer) { return false }
        closedAt = now
        return true
    }

    /// Whether the item's action at `now` belongs to the click that has just
    /// closed the panel. Covers the item in another display's menu bar, whose
    /// frame is not the one we know.
    public func isSameClick(at now: Double) -> Bool {
        guard let closedAt else { return false }
        return now - closedAt < Self.sameClick
    }
}
