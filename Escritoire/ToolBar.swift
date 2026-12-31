import HandwritingEngine
import SwiftUI

/// The bar under a page: equal tools in one rounded row.
struct ToolBar<Content: View>: View {
    @ViewBuilder let content: Content

    var body: some View {
        HStack(spacing: Brand.Space.bind) { content }
            .padding(.horizontal, Brand.Space.pair)
            .frame(maxWidth: .infinity, minHeight: Brand.Size.choice)
            .background { Capsule().fill(Brand.Colors.surface).brandDepth(.control) }
            // Larger names would not fit; holding a tool shows it large instead.
            .dynamicTypeSize(...DynamicTypeSize.xLarge)
    }
}

struct ToolLabel: View {
    let name: LocalizedStringKey
    let icon: ImageResource
    var isOn = false

    var body: some View {
        VStack(spacing: Brand.Space.bind) {
            Image(icon).foregroundStyle(Brand.Colors.action)
            Text(name).font(.system(.footnote, design: .serif)).foregroundStyle(Brand.Colors.text).lineLimit(1).minimumScaleFactor(0.8)
        }
        .frame(maxWidth: .infinity, minHeight: Brand.Size.choice - Brand.Space.pair)
        .background(isOn ? Brand.Colors.well : .clear, in: .capsule)
        .contentShape(.rect)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(name))
        .accessibilityShowsLargeContentViewer { Label { Text(name) } icon: { Image(icon) } }
    }
}

/// What can be done with chosen words.
struct MarksBar: View {
    let marks: [Mark]
    let words: ClosedRange<Int>
    let toggle: (Mark.Kind) -> Void
    let rewrite: () -> Void
    @AppStorage("highlighter") private var last = Highlighter.sun

    var body: some View {
        let color = marks.highlighter(on: words)
        VStack(spacing: Brand.Space.item) {
            if let color {
                swatches(color).transition(.opacity.combined(with: .offset(y: Brand.Space.pair)))
            }
            ToolBar {
                tool("Highlight", .Icons.highlight, isOn: color != nil) { toggle(.highlight(color ?? last)) }
                tool("Underline", .Icons.underline, isOn: marks.cover(words, with: .underline)) { toggle(.underline) }
                tool("Bold", .Icons.bold, isOn: marks.cover(words, with: .bold)) { toggle(.bold) }
                tool("Rewrite", .Icons.rewrite, isOn: false, action: rewrite)
                    .accessibilityHint("Writes the chosen words again")
            }
        }
    }

    private func tool(_ name: LocalizedStringKey, _ icon: ImageResource, isOn: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) { ToolLabel(name: name, icon: icon, isOn: isOn) }
            .buttonStyle(ToolStyle())
            .accessibilityAddTraits(isOn ? .isSelected : [])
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
        .background { Capsule().fill(Brand.Colors.surface).brandDepth(.control) }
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
