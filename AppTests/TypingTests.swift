import CoreGraphics
import HandwritingEngine
import Testing
@testable import Escritoire

@Test func theCursorFollowsALongWord() async throws {
    let text = "see " + String(repeating: "www.example.com/", count: 12) + " now"
    let hand = await HandLibrary().hand(.easy), page = Composer(style: PageStyle(largestXHeight: 26, smallestXHeight: 26)).compose(text, in: hand)
    let map = InkMap(page: page, text: text)
    #expect(map.places.count == text.utf16.count + 1)
    // Never up, and only to the left where a new line begins. A dot may tuck a little under the letter before it.
    for (a, b) in zip(map.places, map.places.dropFirst()) { #expect(b.row > a.row || b.row == a.row && b.x >= a.x - 5) }
    #expect(Set(map.places.map(\.row)).count == page.baselines.count)
    for row in page.baselines.indices {
        let first = try #require(map.places.firstIndex { $0.row == row })
        #expect(map.offset(at: CGPoint(x: map.places[first].x, y: page.baselines[row] - 0.6 * page.xHeight), scale: 1) == first)
    }
}
