import HandwritingEngine
import SwiftUI

/// The bar under a page: equal tools in one rounded row.
struct ToolBar<Content: View>: View {
    @ViewBuilder let content: Content
    @Environment(\.toolsInTopBar) private var isInTopBar

    var body: some View {
        HStack(spacing: Brand.Space.bind) { content }
            .padding(.horizontal, Brand.Space.pair)
            .frame(maxWidth: .infinity, minHeight: isInTopBar ? Brand.Size.touch : Brand.Size.choice)
            // Within reach of each other on an iPad too.
            .frame(maxWidth: 560)
            .floating(in: .capsule)
            // Larger names would not fit; holding a tool shows it large instead.
            .dynamicTypeSize(...DynamicTypeSize.xLarge)
    }
}

struct ToolLabel<Picture: View>: View {
    let name: LocalizedStringKey
    var isOn = false
    @ViewBuilder let picture: Picture
    @Environment(\.toolsInTopBar) private var isInTopBar

    var body: some View {
        (isInTopBar ? AnyLayout(HStackLayout(spacing: Brand.Space.pair)) : AnyLayout(VStackLayout(spacing: Brand.Space.bind))) {
            picture.frame(height: Brand.Size.icon)
            Text(name).font(isInTopBar ? .subheadline.weight(.medium) : .caption2.weight(.medium)).foregroundStyle(Brand.Colors.text).lineLimit(1).minimumScaleFactor(0.8)
        }
        .frame(maxWidth: .infinity, minHeight: isInTopBar ? Brand.Size.touch - Brand.Space.pair : Brand.Size.choice - Brand.Space.pair)
        .background(isOn ? Brand.Colors.well : .clear, in: .capsule)
        .contentShape(.rect)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(name))
        .accessibilityShowsLargeContentViewer { VStack { picture; Text(name) } }
    }
}

extension ToolLabel where Picture == LineIcon {
    init(name: LocalizedStringKey, symbol: String, isOn: Bool = false) {
        self.init(name: name, isOn: isOn) { LineIcon(symbol, color: Brand.Colors.text) }
    }
}

/// Every line icon in the app: one of Apple's symbols, always in the same size and weight.
struct LineIcon: View {
    let symbol: String
    var color: Color

    init(_ symbol: String, color: Color = Brand.Colors.action) { (self.symbol, self.color) = (symbol, color) }

    var body: some View {
        Image(systemName: symbol)
            .font(.system(size: 19, weight: .medium))
            .foregroundStyle(color)
            .frame(width: Brand.Size.icon, height: Brand.Size.icon)
    }
}

/// What can be done with chosen words.
struct MarksBar: View {
    let marks: [Mark]
    let words: ClosedRange<Int>
    let pageInk: InkColor
    let toggle: (Mark.Kind) -> Void
    let rewrite: () -> Void
    /// The row of colors over the bar. Words can have both, and one row is seen at a time.
    @State private var showsInks = false
    @AppStorage("wordInk") private var lastInk = InkColor.red.rawValue
    @AppStorage("highlighter") private var last = Highlighter.sun

    var body: some View {
        let color = marks.highlighter(on: words), ink = marks.ink(on: words).flatMap(InkColor.init)
        let seesInks = ink != nil && (showsInks || color == nil)
        VStack(spacing: Brand.Space.item) {
            if let ink, seesInks {
                inks(ink).transition(.opacity.combined(with: .offset(y: Brand.Space.pair)))
            } else if let color {
                swatches(color).transition(.opacity.combined(with: .offset(y: Brand.Space.pair)))
            }
            ToolBar {
                tool("Highlight", "highlighter", isOn: color != nil) {
                    // The first tap brings its colors back.
                    if color != nil, seesInks { showsInks = false } else { showsInks = false; toggle(.highlight(color ?? last)) }
                }
                Button {
                    if ink != nil, !seesInks { showsInks = true } else { showsInks = true; toggle(.ink((ink ?? firstInk).rawValue)) }
                } label: {
                    ToolLabel(name: "Color", isOn: ink != nil) {
                        Circle().fill((ink ?? pageInk).color).frame(width: 22, height: 22).overlay { Circle().strokeBorder(Brand.Colors.surface, lineWidth: 1) }
                    }
                }
                .buttonStyle(ToolStyle())
                .accessibilityAddTraits(ink != nil ? .isSelected : [])
                tool("Underline", "underline", isOn: marks.cover(words, with: .underline)) { toggle(.underline) }
                tool("Bold", "bold", isOn: marks.cover(words, with: .bold)) { toggle(.bold) }
                tool("Cross out", "strikethrough", isOn: marks.cover(words, with: .crossOut)) { toggle(.crossOut) }
                tool("Rewrite", "arrow.clockwise", isOn: false, action: rewrite)
                    .accessibilityHint("Writes the chosen words again")
            }
        }
    }

    private func tool(_ name: LocalizedStringKey, _ symbol: String, isOn: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) { ToolLabel(name: name, symbol: symbol, isOn: isOn) }
            .buttonStyle(ToolStyle())
            .accessibilityAddTraits(isOn ? .isSelected : [])
    }

    /// The color used last, or another one when the page is written in it.
    private var firstInk: InkColor { InkColor(rawValue: lastInk).flatMap { $0 == pageInk ? nil : $0 } ?? (pageInk == .red ? .blue : .red) }

    private func inks(_ chosen: InkColor) -> some View {
        // The page's own ink comes first, and takes the color away.
        let others = [InkColor.red, .blue, .black, .claret, .bottle, .violet].filter { $0 != pageInk }.prefix(5)
        return HStack(spacing: 0) {
            ForEach([pageInk] + others) { ink in
                InkDot(ink: ink, isOn: ink == chosen) { choose(ink, insteadOf: chosen) }.frame(maxWidth: .infinity)
            }
            AnyInkDot(ink: chosen) { choose($0, insteadOf: chosen) }.frame(maxWidth: .infinity)
        }
        .padding(.horizontal, Brand.Space.item)
        .frame(height: Brand.Size.button)
        .frame(maxWidth: 560)
        .floating(in: .capsule)
    }

    private func choose(_ ink: InkColor, insteadOf chosen: InkColor) {
        guard ink != chosen else { return }
        showsInks = true
        if ink == pageInk { return toggle(.ink(chosen.rawValue)) }
        lastInk = ink.rawValue
        toggle(.ink(ink.rawValue))
    }

    private func swatches(_ chosen: Highlighter) -> some View {
        HStack {
            ForEach(Highlighter.allCases, id: \.self) { color in
                if color != Highlighter.allCases.first { Spacer(minLength: 0) }
                Button {
                    guard color != chosen else { return }
                    last = color
                    toggle(.highlight(color))
                } label: {
                    HighlighterStroke()
                        .stroke(color.color, style: StrokeStyle(lineWidth: 13, lineCap: .square))
                        .frame(width: 44, height: 20)
                        .frame(width: Brand.Size.choice, height: Brand.Size.touch)
                        .overlay { if color == chosen { Capsule().strokeBorder(Brand.Colors.action, lineWidth: Brand.Size.ring) } }
                        .contentShape(.capsule)
                }
                .buttonStyle(ToolStyle())
                .accessibilityLabel(Text(color.name))
                .accessibilityAddTraits(color == chosen ? .isSelected : [])
            }
        }
        .padding(.horizontal, Brand.Space.item)
        .frame(height: Brand.Size.button)
        .floating(in: .capsule)
    }
}

struct ToolStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .opacity(configuration.isPressed ? 0.55 : 1)
            .animation(Brand.Motion.tap, value: configuration.isPressed)
    }
}

/// One wavy pull of a highlighter, in a box of 44 by 20.
private struct HighlighterStroke: Shape {
    nonisolated func path(in rect: CGRect) -> Path {
        Path { path in
            path.move(to: CGPoint(x: 6, y: 11))
            path.addQuadCurve(to: CGPoint(x: 22, y: 10), control: CGPoint(x: 14, y: 8))
            path.addQuadCurve(to: CGPoint(x: 38, y: 9), control: CGPoint(x: 30, y: 12))
        }
    }
}
