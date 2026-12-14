import Foundation
import Testing
@testable import Amainar

struct WindowOrderTests {
    let t0 = Date(timeIntervalSince1970: 1_000_000)

    struct Item {
        let name: String
        var focus: WindowFocus? = nil
    }

    /// Focus from `first` to `last` seconds after t0, `total` seconds of it.
    func item(_ name: String, first: TimeInterval, last: TimeInterval, total: TimeInterval) -> Item {
        Item(name: name, focus: WindowFocus(total: total, lastFocus: t0 + last, firstFocus: t0 + first))
    }

    func sorted(_ items: [Item], by order: WindowOrder, pinned: Set<String> = []) -> [String] {
        order.sorted(items, focus: \.focus, pinned: { pinned.contains($0.name) }, tieBreaker: { $0.name < $1.name })
            .map(\.name)
    }

    var items: [Item] {
        [
            Item(name: "never-b"),
            item("opened-first", first: 0, last: 900, total: 60),
            item("most-focus", first: 100, last: 200, total: 600),
            Item(name: "never-a"),
            item("opened-last", first: 500, last: 510, total: 10),
        ]
    }

    @Test func recentlyOpenedIsNewestFirstAndNeverRecordedLast() {
        #expect(sorted(items, by: .recentlyOpened) == ["opened-last", "most-focus", "opened-first", "never-a", "never-b"])
    }

    @Test func firstOpenedIsOldestFirstAndNeverRecordedLast() {
        #expect(sorted(items, by: .firstOpened) == ["opened-first", "most-focus", "opened-last", "never-a", "never-b"])
    }

    @Test func mostFocusFirstThenTheMoreRecent() {
        let tied = item("tied-recent", first: 50, last: 950, total: 60)
        #expect(sorted(items + [tied], by: .mostFocus)
            == ["most-focus", "tied-recent", "opened-first", "opened-last", "never-a", "never-b"])
    }

    @Test func recentFocusDoesntMakeAWindowRecentlyOpened() {
        // You were just in "old", but it was opened long ago.
        let old = item("old", first: 0, last: 1000, total: 30)
        let new = item("new", first: 800, last: 805, total: 5)
        #expect(sorted([old, new], by: .recentlyOpened) == ["new", "old"])
    }

    @Test func pinnedItemsGoFirstInTheirOwnOrder() {
        let pinned: Set = ["opened-first", "never-a", "opened-last"]
        #expect(sorted(items, by: .recentlyOpened, pinned: pinned)
            == ["opened-last", "opened-first", "never-a", "most-focus", "never-b"])
        #expect(sorted(items, by: .mostFocus, pinned: pinned)
            == ["opened-first", "opened-last", "never-a", "most-focus", "never-b"])
    }

    @Test func labelsCompleteTheSubtitle() {
        #expect(WindowOrder.allCases.map(\.label) == ["recently opened", "with the most focus", "first opened"])
        #expect(WindowOrder.default == .recentlyOpened)
    }
}
