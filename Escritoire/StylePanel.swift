import HandwritingEngine
import SwiftUI

/// What the line with the cursor is: a title, text or a list, and where it stands. Lies where the keyboard was.
struct StylePanel: View {
    let kind: LineKind
    let alignment: LineStyle.Alignment
    let size: LineStyle.Size
    let choose: (LineKind) -> Void
    let resize: (LineStyle.Size) -> Void
    let align: (LineStyle.Alignment) -> Void
    let close: () -> Void

    var body: some View {
        VStack(spacing: Brand.Space.inset) {
            HStack(spacing: Brand.Space.pair) {
                tile(.title, "Title") { Text(verbatim: "Aa").font(.system(.title, weight: .semibold)) }
                tile(.text, "Text") { Text(verbatim: "Aa").font(.title3) }
                tile(.bullets, "Bullets") { Image(systemName: "list.bullet").font(.title2) }
                tile(.numbers, "Numbers") { Image(systemName: "list.number").font(.title2) }
            }
            HStack(spacing: Brand.Space.bind) {
                letters(.small, "Small", 15)
                letters(.normal, "Normal", 20)
                letters(.large, "Large", 27)
            }
            .padding(Brand.Space.bind)
            .background(Brand.Colors.surface, in: .capsule)
            HStack(spacing: Brand.Space.bind) {
                side(.left, "Left", "text.alignleft")
                side(.middle, "Middle", "text.aligncenter")
                side(.right, "Right", "text.alignright")
            }
            .padding(Brand.Space.bind)
            .background(Brand.Colors.surface, in: .capsule)
            Button("Done", action: close).buttonStyle(MainButtonStyle())
        }
        .frame(maxWidth: 560)
        .padding(.horizontal, Brand.Space.inset)
        .padding(.top, Brand.Space.group)
        .padding(.bottom, Brand.Space.inset)
        .frame(maxWidth: .infinity)
        .background {
            UnevenRoundedRectangle(topLeadingRadius: Brand.Radius.sheet, topTrailingRadius: Brand.Radius.sheet)
                .fill(Brand.Colors.ground)
                .ignoresSafeArea(edges: .bottom)
        }
        .dynamicTypeSize(...DynamicTypeSize.xxLarge)
        .sensoryFeedback(.selection, trigger: kind)
        .sensoryFeedback(.selection, trigger: alignment)
        .sensoryFeedback(.selection, trigger: size)
    }

    private func tile(_ kind: LineKind, _ name: LocalizedStringKey, @ViewBuilder picture: () -> some View) -> some View {
        let isOn = kind == self.kind
        return Button { choose(kind) } label: {
            VStack(spacing: Brand.Space.bind) {
                picture().foregroundStyle(Brand.Colors.text).frame(height: 44)
                Text(name)
                    .font(.system(.subheadline, weight: isOn ? .semibold : .regular))
                    .foregroundStyle(isOn ? Brand.Colors.action : Brand.Colors.text)
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
            }
            .padding(.vertical, Brand.Space.item)
            .frame(maxWidth: .infinity)
            .background(Brand.Colors.surface, in: .rect(cornerRadius: Brand.Radius.tile))
            .overlay { if isOn { RoundedRectangle(cornerRadius: Brand.Radius.tile).strokeBorder(Brand.Colors.action, lineWidth: Brand.Size.ring) } }
            .contentShape(.rect)
        }
        .buttonStyle(ToolStyle())
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(name))
        .accessibilityAddTraits(isOn ? [.isButton, .isSelected] : .isButton)
        .accessibilityAction { choose(kind) }
    }

    private func letters(_ size: LineStyle.Size, _ name: LocalizedStringKey, _ points: Double) -> some View {
        let isOn = size == self.size
        return Button { resize(size) } label: {
            HStack(spacing: Brand.Space.pair) {
                Text(verbatim: "A").font(.system(size: points, weight: .medium))
                Text(name).font(.system(.subheadline, weight: isOn ? .semibold : .regular)).lineLimit(1).minimumScaleFactor(0.7)
            }
            .foregroundStyle(isOn ? Brand.Colors.action : Brand.Colors.text)
            .frame(maxWidth: .infinity, minHeight: Brand.Size.touch)
            .background(isOn ? Brand.Colors.well : .clear, in: .capsule)
            .contentShape(.capsule)
        }
        .buttonStyle(ToolStyle())
        .accessibilityLabel(Text(name))
        .accessibilityAddTraits(isOn ? .isSelected : [])
    }

    private func side(_ side: LineStyle.Alignment, _ name: LocalizedStringKey, _ symbol: String) -> some View {
        Button { align(side) } label: {
            LineIcon(symbol, color: side == alignment ? Brand.Colors.action : Brand.Colors.text)
                .frame(maxWidth: .infinity, minHeight: Brand.Size.touch)
                .background(side == alignment ? Brand.Colors.well : .clear, in: .capsule)
                .contentShape(.capsule)
        }
        .buttonStyle(ToolStyle())
        .accessibilityLabel(Text(name))
        .accessibilityAddTraits(side == alignment ? .isSelected : [])
    }
}
