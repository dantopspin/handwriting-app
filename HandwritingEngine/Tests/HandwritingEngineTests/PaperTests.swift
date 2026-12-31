import Foundation
import Testing
@testable import HandwritingEngine

/// Writing keeps clear of what is printed on the paper.
@Test func writingStaysInsideAPrintedEdge() throws {
    let folder = URL(filePath: #filePath).appending(path: "../../../../Hands").standardized
    let hand = try Hand(file: Data(contentsOf: folder.appending(path: "easy.json")))
    let blocks: [Block] = [.text(Array(repeating: "Thank you for the lovely sweater. I wear it every weekend.", count: 14).joined(separator: "\n\n"))]
    let plain = PageStyle(margin: 96, largestXHeight: 34, smallestXHeight: 20, minimumHeight: 1180)
    let framed = PageStyle(margin: 160, largestXHeight: 28.5, smallestXHeight: 20, minimumHeight: 1180, headroom: 215)
    let ruled = PageStyle(margin: 96, largestXHeight: 34, smallestXHeight: 20, minimumHeight: 1180, emptyLine: 1, indent: 134)
    for (style, left, top) in [(plain, 80.0, 90.0), (framed, 140, 200), (ruled, 212, 90)] {
        let page = Composer(style: style).compose(blocks, in: hand, seed: 1)
        let points = page.strokes.flatMap(\.points)
        #expect(points.map(\.x).min()! > left)
        #expect(points.map(\.x).max()! < 1000 - style.margin + 16)
        #expect(points.map(\.y).min()! > top)
        #expect(points.map(\.y).max()! < page.size.height - style.headroom * 0.8)
    }
}
