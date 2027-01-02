import SwiftUI

/// How the writing sits on the page: how large, how close together, and how it leans.
struct AdjustSheet: View {
    @Bindable var letter: Letter
    /// How many sheets the page has now, once it is written.
    let sheets: Int?
    @Environment(\.isWidePanel) private var isWide

    var body: some View {
        let isRuled = letter.paper.ruling != nil
        ScrollView {
            VStack(spacing: Brand.Space.inset) {
                (isWide ? AnyLayout(HStackLayout(alignment: .top, spacing: Brand.Space.section)) : AnyLayout(VStackLayout(spacing: Brand.Space.inset))) {
                    VStack(spacing: Brand.Space.inset) {
                        AdjustRow(name: "Size", note: sheets.flatMap { $0 > 1 ? "\($0) sheets" : nil }) {
                            choice("Size", $letter.fit.writing) { $0.name }
                        }
                        AdjustRow(name: "Lines") {
                            if isRuled {
                                Text("Follow the lines of this paper").foregroundStyle(Brand.Colors.textQuiet)
                            } else {
                                choice("Lines", $letter.fit.lines) { $0 == .less ? "Close" : $0 == .more ? "Wide" : "Normal" }
                            }
                        }
                        AdjustRow(name: "Margins") {
                            choice("Margins", $letter.fit.margins) { $0 == .less ? "Narrow" : $0 == .more ? "Wide" : "Normal" }
                        }
                    }
                    VStack(spacing: Brand.Space.inset) {
                        AdjustRow(name: "Slant") {
                            AdjustSlider(name: "Slant", value: $letter.fit.slant, bounds: -Fit.mostSlant...Fit.mostSlant, step: 0.05, middle: 0, now: slantName)
                        }
                        AdjustRow(name: "Neatness") {
                            AdjustSlider(name: "Neatness", value: $letter.fit.neatness, bounds: 0...1, step: 0.1, now: neatnessName)
                        }
                        if letter.fit != Fit() {
                            Button("Back to normal") { letter.fit = Fit() }
                                .fontWeight(.semibold)
                                .foregroundStyle(Brand.Colors.action)
                                .frame(minHeight: Brand.Size.touch)
                                .contentShape(.rect)
                                .buttonStyle(ToolStyle())
                        }
                    }
                }
            }
            .padding(.horizontal, Brand.Space.inset)
            .padding(.vertical, Brand.Space.inset)
        }
        .scrollBounceBehavior(.basedOnSize)
        .sensoryFeedback(.selection, trigger: letter.fit)
    }

    private func choice<Value: CaseIterable & Identifiable & Hashable>(_ name: LocalizedStringKey, _ value: Binding<Value>, label: @escaping (Value) -> LocalizedStringKey) -> some View {
        Picker(name, selection: value) {
            ForEach(Array(Value.allCases)) { Text(label($0)).tag($0) }
        }
        .pickerStyle(.segmented)
        .controlSize(.large)
    }

    private var slantName: LocalizedStringKey {
        switch letter.fit.slant {
        case ..<0: "Left"
        case 0: "As written"
        default: "Right"
        }
    }

    private var neatnessName: LocalizedStringKey {
        switch letter.fit.neatness {
        case ..<0.35: "Loose"
        case ..<0.75: "Natural"
        default: "Neat"
        }
    }
}

/// A name with what belongs to it beside it, or under it where the letters are very large.
private struct AdjustRow<Content: View>: View {
    let name: LocalizedStringKey
    var note: LocalizedStringKey?
    @ViewBuilder let content: Content
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        let isLarge = typeSize.isAccessibilitySize
        (isLarge ? AnyLayout(VStackLayout(alignment: .leading, spacing: Brand.Space.pair)) : AnyLayout(HStackLayout(spacing: Brand.Space.pair))) {
            VStack(alignment: .leading, spacing: 0) {
                Text(name).brandType(.name).foregroundStyle(Brand.Colors.text)
                if let note { Text(note).brandType(.note).foregroundStyle(Brand.Colors.textQuiet) }
            }
            .lineLimit(1)
            .minimumScaleFactor(0.7)
            .frame(width: isLarge ? nil : 82, alignment: .leading)
            content.frame(maxWidth: .infinity, alignment: .leading)
        }
        .frame(minHeight: Brand.Size.touch)
    }
}

private struct AdjustSlider: View {
    let name: LocalizedStringKey
    @Binding var value: Double
    let bounds: ClosedRange<Double>
    let step: Double
    /// Where the colored part of the line begins, when that is not its left end.
    var middle: Double?
    let now: LocalizedStringKey

    var body: some View {
        // The slider knows nothing of steps, or it would draw a dot for each.
        let inSteps = Binding { value } set: { new in
            // Steps add up to a hair beside 0, and then nothing would ever be normal again.
            let next = ((new / step).rounded() * step * 100).rounded() / 100
            if next != value { value = next }
        }
        HStack(spacing: Brand.Space.pair) {
            Group {
                if #available(iOS 26, *), let middle {
                    Slider(value: inSteps, in: bounds, neutralValue: middle) { Text(name) }
                } else {
                    Slider(value: inSteps, in: bounds) { Text(name) }
                }
            }
            // It would read out a long number.
            .accessibilityValue(Text(now))
            Text(now)
                .font(.subheadline)
                .foregroundStyle(Brand.Colors.textQuiet)
                .lineLimit(1)
                .minimumScaleFactor(0.7)
                .frame(width: 78, alignment: .trailing)
                .accessibilityHidden(true)
        }
    }
}
