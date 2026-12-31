import HandwritingEngine
import SwiftUI

/// A formula being typed. Tap anywhere in it to move the cursor.
struct MathField: View {
    @Binding var line: MathLine
    @Binding var isActive: Bool
    let color: Color
    /// Delete was pressed in an empty formula.
    let remove: () -> Void
    /// The cursor moved out of the end.
    let leave: () -> Void
    @State private var cursor = MathCursor()
    @ScaledMetric(relativeTo: .title2) private var size = 26.0

    var body: some View {
        ScrollViewReader { reader in
            ScrollView(.horizontal) {
                MathLineView(line: line, path: [], cursor: isActive ? cursor : nil, size: size) { place in
                    cursor = place
                    isActive = true
                }
                .foregroundStyle(color)
                .padding(.vertical, Brand.Space.bind)
                .padding(.horizontal, Brand.Size.ring)
                .fixedSize()
            }
            .scrollIndicators(.hidden)
            .scrollBounceBehavior(.basedOnSize, axes: .horizontal)
            .onChange(of: cursor) { reader.scrollTo(MathCaret.id) }
        }
        .frame(maxWidth: .infinity, minHeight: Brand.Size.touch, alignment: .leading)
        .background {
            // The space beside the formula puts the cursor at its end.
            Color.clear.contentShape(.rect).onTapGesture { cursor = line.end; isActive = true }
        }
        .background { MathInput(isActive: $isActive, press: press).allowsHitTesting(false) }
        .onAppear { cursor = line.end }
        .onChange(of: line) { if !line.has(cursor) { cursor = line.end } }
        .accessibilityElement()
        .accessibilityLabel("Formula")
        .accessibilityValue(line.spoken)
        .accessibilityAddTraits(.isButton)
        .accessibilityAction { cursor = line.end; isActive = true }
    }

    private func press(_ key: MathKey) {
        // Both change together, so that the cursor never points outside the formula.
        var line = line, cursor = cursor
        switch key {
        case .symbol(let text): line.insert(.symbol(text), at: &cursor)
        case .fraction: line.insert(.fraction(MathLine(), MathLine()), at: &cursor)
        case .power: line.insert(.power(MathLine()), at: &cursor)
        case .root: line.insert(.root(MathLine()), at: &cursor)
        case .forward: if !line.moveForward(&cursor) { leave() }
        case .back: line.moveBack(&cursor)
        case .delete:
            if line.items.isEmpty { remove(); return }
            _ = line.delete(at: &cursor)
        }
        self.cursor = cursor
        self.line = line
    }
}

private extension MathLine {
    /// For VoiceOver.
    var spoken: String {
        if items.isEmpty { return String(localized: "empty") }
        return items.map { item in
            switch item {
            case .symbol(let text): text
            case .fraction(let above, let below): String(localized: "fraction, \(above.spoken), over \(below.spoken), end of fraction,")
            case .power(let line): String(localized: "to the power of \(line.spoken),")
            case .root(let line): String(localized: "root of \(line.spoken), end of root,")
            }
        }.joined(separator: " ")
    }
}

// MARK: How it looks

nonisolated private struct MathAxis: AlignmentID {
    static func defaultValue(in context: ViewDimensions) -> CGFloat { context[VerticalAlignment.center] }
}

nonisolated private extension VerticalAlignment {
    /// The height of a fraction bar, and of the middle of "+".
    static let mathAxis = VerticalAlignment(MathAxis.self)
}

private struct MathCaret: View {
    static let id = "caret"
    let size: CGFloat

    var body: some View {
        Rectangle().fill(Brand.Colors.selection).frame(width: 2, height: size * 1.1).padding(.horizontal, -1).id(Self.id)
    }
}

private struct MathLineView: View {
    let line: MathLine
    let path: [MathCursor.Step]
    let cursor: MathCursor?
    let size: CGFloat
    let tap: (MathCursor) -> Void

    private var caret: Int? { cursor?.path == path ? cursor?.offset : nil }

    var body: some View {
        if line.items.isEmpty {
            RoundedRectangle(cornerRadius: size * 0.22)
                .fill(Brand.Colors.paperPlace)
                .strokeBorder(Brand.Colors.selection, lineWidth: caret == nil ? 0 : 1.5)
                .frame(width: size * 0.92, height: size * 1.08)
                .overlay { if caret != nil { MathCaret(size: size * 0.75) } }
                .padding(.horizontal, 1)
                .contentShape(.rect.inset(by: -6))
                .onTapGesture { tap(MathCursor(path: path)) }
        } else {
            HStack(alignment: .mathAxis, spacing: 0) {
                ForEach(line.items.indices, id: \.self) { index in
                    if caret == index { MathCaret(size: size) }
                    MathItemView(line: line, index: index, path: path, cursor: cursor, size: size, tap: tap)
                }
                if caret == line.items.count { MathCaret(size: size) }
            }
        }
    }
}

private struct MathItemView: View {
    let line: MathLine
    let index: Int
    let path: [MathCursor.Step]
    let cursor: MathCursor?
    let size: CGFloat
    let tap: (MathCursor) -> Void

    var body: some View {
        switch line.items[index] {
        case .symbol(let text): symbol(text)
        case .fraction: fraction
        case .power: power
        case .root: root
        }
    }

    private func slot(_ slot: Int, size: CGFloat) -> MathLineView {
        MathLineView(line: line.items[index].slots[slot], path: path + [.init(item: index, slot: slot)], cursor: cursor, size: size, tap: tap)
    }

    private func symbol(_ text: String) -> some View {
        let gap = needsSpace(text) ? size * 0.2 : 0
        return Text(text)
            .font(.system(size: size, design: .serif))
            .fixedSize()
            .padding(.horizontal, gap)
            .alignmentGuide(.mathAxis) { $0[.firstTextBaseline] - size * 0.3 }
            .contentShape(.rect)
            .overlay {
                GeometryReader { area in
                    Color.clear.contentShape(.rect).onTapGesture { point in
                        tap(MathCursor(path: path, offset: index + (point.x > area.size.width / 2 ? 1 : 0)))
                    }
                }
            }
    }

    /// "3 − 5" has space around its sign, "−5" has none.
    private func needsSpace(_ text: String) -> Bool {
        guard "=+−±×÷·<>≤≥≠≈".contains(text) else { return false }
        guard "+−±".contains(text) else { return true }
        guard index > 0 else { return false }
        if case .symbol(let before) = line.items[index - 1] { return !"(=+−±×÷·<>≤≥≠≈".contains(before) }
        return true
    }

    private var fraction: some View {
        FractionLayout(gap: size * 0.12) {
            slot(0, size: size * 0.9)
            Rectangle().frame(height: 1.5)
            slot(1, size: size * 0.9)
        }
        .padding(.horizontal, size * 0.14)
    }

    private var power: some View {
        slot(0, size: size * 0.66)
            .alignmentGuide(.mathAxis) { $0[.bottom] - size * 0.02 }
            .padding(.leading, 1)
    }

    private var root: some View {
        slot(0, size: size)
            .padding(.top, size * 0.16)
            .padding(.trailing, size * 0.14)
            .padding(.leading, size * 0.62)
            .background {
                GeometryReader { area in
                    Path { path in
                        let height = area.size.height, foot = size * 0.32
                        path.move(to: CGPoint(x: size * 0.04, y: height * 0.62))
                        path.addLine(to: CGPoint(x: size * 0.14, y: height * 0.55))
                        path.addLine(to: CGPoint(x: foot, y: height - 1))
                        path.addLine(to: CGPoint(x: size * 0.54, y: 1))
                        path.addLine(to: CGPoint(x: area.size.width - size * 0.04, y: 1))
                    }
                    .stroke(style: StrokeStyle(lineWidth: 1.5, lineJoin: .round))
                }
            }
    }
}

/// Two lines with a bar between them. What stands beside it lines up with the bar, whatever is above and below.
private struct FractionLayout: Layout {
    let gap: CGFloat

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let above = subviews[0].sizeThatFits(.unspecified), below = subviews[2].sizeThatFits(.unspecified)
        return CGSize(width: max(above.width, below.width), height: above.height + below.height + 2 * gap + 1.5)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        let above = subviews[0].sizeThatFits(.unspecified).height + gap
        subviews[0].place(at: CGPoint(x: bounds.midX, y: bounds.minY), anchor: .top, proposal: .unspecified)
        subviews[1].place(at: CGPoint(x: bounds.minX, y: bounds.minY + above), proposal: ProposedViewSize(width: bounds.width, height: 1.5))
        subviews[2].place(at: CGPoint(x: bounds.midX, y: bounds.maxY), anchor: .bottom, proposal: .unspecified)
    }

    func explicitAlignment(of guide: VerticalAlignment, in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGFloat? {
        guide == .mathAxis ? bounds.minY + subviews[0].sizeThatFits(.unspecified).height + gap + 0.75 : nil
    }
}
