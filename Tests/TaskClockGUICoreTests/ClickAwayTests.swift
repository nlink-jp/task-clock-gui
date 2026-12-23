import CoreGraphics
import XCTest
@testable import TaskClockGUICore

final class ClickAwayTests: XCTestCase {
    let item = CGRect(x: 100, y: 1000, width: 40, height: 24)

    func testAPressOnTheItemIsLeftToItsAction() {
        var c = ClickAway()
        for p in [CGPoint(x: 120, y: 1010), CGPoint(x: 120, y: 1024), CGPoint(x: 100, y: 1000)] {
            let closes = c.closes(at: 1, pointer: p, item: item)
            XCTAssertFalse(closes)
        }
        XCTAssertFalse(c.isSameClick(at: 1), "the action closes; it must not be held back")
    }

    func testARightClickOnTheItemCloses() {
        // The item's action does not run for it: nobody else would close.
        var c = ClickAway()
        let closes = c.closes(at: 1, pointer: CGPoint(x: 120, y: 1010), item: item, rightClick: true)
        XCTAssertTrue(closes)
    }

    func testAClickElsewhereCloses() {
        var c = ClickAway()
        let below = c.closes(at: 10, pointer: CGPoint(x: 120, y: 900), item: item)
        XCTAssertTrue(below)
        let beside = c.closes(at: 11, pointer: CGPoint(x: 160, y: 1010), item: item)
        XCTAssertTrue(beside, "a neighbouring menu bar item")
        let unknown = c.closes(at: 12, pointer: CGPoint(x: 120, y: 1010), item: nil)
        XCTAssertTrue(unknown)
    }

    func testTheActionOfTheClickThatClosedDoesNotReopen() {
        var c = ClickAway()
        XCTAssertFalse(c.isSameClick(at: 0), "nothing has closed yet")
        _ = c.closes(at: 10, pointer: CGPoint(x: 3000, y: 1010), item: item)
        XCTAssertTrue(c.isSameClick(at: 10.2))
        XCTAssertFalse(c.isSameClick(at: 10.5), "a later click opens")
    }
}
