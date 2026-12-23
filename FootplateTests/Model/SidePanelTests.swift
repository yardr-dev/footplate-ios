@testable import Footplate
import SwiftUI
import XCTest

// The one header's two drawn pieces held to their numbers (the one-header
// design, 3.2 and 3.3): the burger's strokes, the side panel's width, which
// drag closes it, and when a press in it does nothing. What stands on screen is
// the screenshot suites' to show (TabsScreenshotTests, DemoScreenshotTests),
// and the burger, the scrim, Escape and the swipe are YardDrawerTests', by hand
// in a simulator.
@MainActor
final class SidePanelTests: XCTestCase {
    /// The box of each subpath of `path`, as `addRect` draws them.
    private func boxes(of path: Path) -> [CGRect] {
        var found: [CGRect] = []
        var points: [CGPoint] = []
        func flush() {
            guard let first = points.first else { return }
            let xs = points.map(\.x)
            let ys = points.map(\.y)
            found.append(CGRect(x: xs.min() ?? first.x, y: ys.min() ?? first.y, width: (xs.max() ?? 0) - (xs.min() ?? 0), height: (ys.max() ?? 0) - (ys.min() ?? 0)))
            points = []
        }
        path.forEach { element in
            switch element {
            case .move(to: let point):
                flush()
                points = [point]
            case .line(to: let point):
                points.append(point)
            case .closeSubpath:
                flush()
            default:
                XCTFail("a burger has straight strokes: \(element)")
            }
        }
        flush()
        return found
    }

    func testTheBurgerIsTwoStrokesTheSecondShorterLeftAlignedAndSquare() {
        // At its own size: 18 and 12 long, 2 thick, left-aligned, their
        // middles 6 apart, so 4 between them.
        let own = CGRect(origin: .zero, size: BurgerShape.size)
        XCTAssertEqual(BurgerShape.size, CGSize(width: 18, height: 8))
        XCTAssertEqual(boxes(of: BurgerShape().path(in: own)), [
            CGRect(x: 0, y: 0, width: 18, height: 2),
            CGRect(x: 0, y: 6, width: 12, height: 2),
        ])
        // In its 48 point target it keeps its left edge and stands in the
        // middle up and down, on whole points, so it draws crisp.
        let target = CGRect(x: 10, y: 4, width: 48, height: 48)
        XCTAssertEqual(boxes(of: BurgerShape().path(in: target)), [
            CGRect(x: 10, y: 24, width: 18, height: 2),
            CGRect(x: 10, y: 30, width: 12, height: 2),
        ])
    }

    func testThePanelTakesEightyFiveWhereItFitsAndNoMoreThanThreeHundredSixty() {
        typealias Panel = SidePanel<EmptyView>
        XCTAssertEqual(Panel.width(in: 320), 272, accuracy: 0.001)
        XCTAssertEqual(Panel.width(in: 402), 341.7, accuracy: 0.001)
        XCTAssertEqual(Panel.width(in: 423), 359.55, accuracy: 0.001)
        // 360 is the most, on a phone turned and on a pad.
        XCTAssertEqual(Panel.width(in: 430), 360)
        XCTAssertEqual(Panel.width(in: 874), 360)
        XCTAssertEqual(Panel.width(in: 1366), 360)
    }

    func testOnlyADragTowardItsEdgeThatGoesFarOrFastClosesAPanel() {
        typealias Panel = SidePanel<EmptyView>
        func closes(_ x: CGFloat, y: CGFloat = 0, predicted: CGFloat? = nil, _ edge: HorizontalEdge) -> Bool {
            Panel.closes(
                translation: CGSize(width: x, height: y),
                predicted: CGSize(width: predicted ?? x, height: y),
                edge: edge
            )
        }
        // The drawer comes from the left, and a swipe to the left closes it.
        XCTAssertTrue(closes(-80, .leading))
        XCTAssertTrue(closes(-80, y: 30, .leading), "across more than down")
        // Not far enough; or far enough but the wrong way; or a flick that
        // would have gone far.
        XCTAssertFalse(closes(-30, .leading))
        XCTAssertFalse(closes(80, .leading), "toward the screen's middle is not a close")
        XCTAssertTrue(closes(-30, predicted: -200, .leading))
        XCTAssertFalse(closes(80, predicted: 300, .leading))
        // A scroll's drag goes up or down; the panel's list takes it.
        XCTAssertFalse(closes(-40, y: 200, predicted: -90, .leading))
        XCTAssertFalse(closes(-70, y: -90, .leading))
        // The crew sheet will come from the right, and close the other way.
        XCTAssertTrue(closes(80, .trailing))
        XCTAssertFalse(closes(-80, .trailing))
        XCTAssertTrue(closes(30, predicted: 200, .trailing))
    }

    func testAPressInAPanelWaitsForTheTouchAndDoesNothingOnceItIsShut() async {
        var shown = true
        var ran = 0
        // Fulfilled when the press asks whether its panel is shown, which it
        // does after the touch: nothing here waits on the clock.
        var looked = expectation(description: "a press on a shown panel looks")
        let press = PanelPress {
            looked.fulfill()
            return shown
        }

        press { ran += 1 }
        XCTAssertEqual(ran, 0, "not before the touch is over")
        await fulfillment(of: [looked], timeout: 5)
        XCTAssertEqual(ran, 1, "a plain tap acts")

        // The swipe that shuts the panel is over before the press looks.
        looked = expectation(description: "a press whose panel has shut looks")
        press { ran += 1 }
        shown = false
        await fulfillment(of: [looked], timeout: 5)
        XCTAssertEqual(ran, 1, "a shut panel's press does nothing")
    }
}
