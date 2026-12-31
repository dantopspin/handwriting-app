import HandwritingEngine
import SwiftUI

/// Finds words on the page and shows the chosen ones, with a handle at each end.
struct WordSelection: View {
    let boxes: [Page.WordBox]
    /// Screen points for each unit of the page.
    let scale: Double
    @Binding var words: ClosedRange<Int>?
    @State private var fixedEnd: Int?

    static let space = "page"

    var body: some View {
        if let words, let first = boxes.first(where: { $0.word == words.lowerBound }), let last = boxes.last(where: { $0.word == words.upperBound }) {
            ZStack(alignment: .topLeading) {
                Path { path in
                    for row in rows(words) { path.addRect(row) }
                }
                .fill(Brand.Colors.selection.opacity(0.18))
                .allowsHitTesting(false)
                handle(at: scaled(first.frame), isStart: true, other: words.upperBound)
                handle(at: scaled(last.frame), isStart: false, other: words.lowerBound)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            .accessibilityHidden(true)
        }
    }

    /// The word under a finger. Between two words it is the nearer one; on empty paper there is none.
    static func word(at point: CGPoint, in boxes: [Page.WordBox], scale: Double, reach: Double = 22) -> Int? {
        nearest(to: point, in: boxes, scale: scale).flatMap { $0.distance <= reach ? $0.word : nil }
    }

    private static func nearest(to point: CGPoint, in boxes: [Page.WordBox], scale: Double) -> (word: Int, distance: Double)? {
        let point = CGPoint(x: point.x / scale, y: point.y / scale)
        // The line first, then the word on it.
        guard let line = boxes.min(by: { abs($0.frame.midY - point.y) < abs($1.frame.midY - point.y) }) else { return nil }
        func distance(_ box: Page.WordBox) -> Double {
            hypot(max(box.frame.minX - point.x, point.x - box.frame.maxX, 0), max(box.frame.minY - point.y, point.y - box.frame.maxY, 0))
        }
        return boxes.filter { $0.row == line.row }.map { ($0.word, distance($0) * scale) }.min { $0.1 < $1.1 }
    }

    private func scaled(_ frame: CGRect) -> CGRect {
        CGRect(x: frame.minX * scale, y: frame.minY * scale, width: frame.width * scale, height: frame.height * scale).insetBy(dx: -2, dy: 0)
    }

    private func rows(_ words: ClosedRange<Int>) -> [CGRect] {
        Dictionary(grouping: boxes.filter { words.contains($0.word) }, by: \.row).values
            .map { $0.dropFirst().reduce(scaled($0[0].frame)) { $0.union(scaled($1.frame)) } }
    }

    private func handle(at frame: CGRect, isStart: Bool, other: Int) -> some View {
        let dot = 12.0
        return VStack(spacing: 0) {
            if isStart { Circle().frame(width: dot, height: dot) }
            Rectangle().frame(width: 2, height: frame.height)
            if !isStart { Circle().frame(width: dot, height: dot) }
        }
        .foregroundStyle(Brand.Colors.selection)
        .frame(width: Brand.Size.touch, height: max(Brand.Size.touch, frame.height + dot))
        .contentShape(.rect)
        .position(x: isStart ? frame.minX : frame.maxX, y: frame.midY + (isStart ? -dot / 2 : dot / 2))
        .highPriorityGesture(
            DragGesture(minimumDistance: 1, coordinateSpace: .named(Self.space))
                .onChanged { drag in
                    // The end that is not held stays, also when the finger passes it.
                    let fixed = fixedEnd ?? other
                    fixedEnd = fixed
                    guard let word = Self.nearest(to: drag.location, in: boxes, scale: scale)?.word else { return }
                    let new = min(word, fixed)...max(word, fixed)
                    if new != words { words = new }
                }
                .onEnded { _ in fixedEnd = nil }
        )
    }
}
