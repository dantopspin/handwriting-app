import SwiftUI

/// Every handwriting, each writing the first words of this page.
struct HandSheet: View {
    let letter: Letter
    let choose: (HandChoice) -> Void
    @Environment(HandStore.self) private var hands
    @State private var isWritingHand = false

    static let height = 480.0

    var body: some View {
        ScrollViewReader { scroll in
            ScrollView {
                HandGrid(chosen: letter.hand, text: letter.firstWords, ink: letter.ink, choose: choose)
                .padding(.horizontal, Brand.Space.inset)
                .padding(.bottom, Brand.Space.inset)
            }
            // Always in sight, however long the list is.
            .safeAreaInset(edge: .top, spacing: 0) {
                own
                    .padding(.horizontal, Brand.Space.inset)
                    .padding(.top, Brand.Space.section)
                    .padding(.bottom, Brand.Space.item)
                    .background(Brand.Colors.ground)
            }
            .onAppear { scroll.scrollTo(letter.hand, anchor: .center) }
        }
        .scrollBounceBehavior(.basedOnSize)
        .presentationBackground(Brand.Colors.ground)
        .sensoryFeedback(.selection, trigger: letter.hand)
        .fullScreenCover(isPresented: $isWritingHand) {
            YourHandView { choose(.mine) }
        }
    }

    private var own: some View {
        Button { isWritingHand = true } label: {
            HStack(spacing: Brand.Space.item) {
                Image(.Icons.hand).foregroundStyle(Brand.Colors.action)
                Text(hands.isReady ? "Change your letters" : "Write in your own hand").foregroundStyle(Brand.Colors.text)
                Spacer(minLength: 0)
                Image(systemName: "chevron.right").font(.footnote.weight(.semibold)).foregroundStyle(Brand.Colors.textQuiet)
            }
            .padding(.horizontal, Brand.Space.inset)
            .frame(minHeight: Brand.Size.button)
            .background(Brand.Colors.surface, in: .rect(cornerRadius: Brand.Radius.tile))
            .contentShape(.rect)
        }
        .buttonStyle(ToolStyle())
    }
}

/// Every handwriting in groups, each showing how it writes.
struct HandGrid: View {
    let chosen: HandChoice?
    let text: String
    let ink: InkColor
    let choose: (HandChoice) -> Void
    @Environment(HandStore.self) private var hands
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: Brand.Space.item), count: typeSize.isAccessibilitySize ? 1 : 2),
                  spacing: Brand.Space.item) {
            if hands.isReady { tile(.mine) }
            ForEach(HandChoice.Group.allCases) { group in
                Section {
                    ForEach(group.hands) { tile($0) }
                } header: {
                    Text(group.rawValue)
                        .brandType(.name)
                        .foregroundStyle(Brand.Colors.text)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(.top, Brand.Space.item)
                        .accessibilityAddTraits(.isHeader)
                }
            }
        }
    }

    private func tile(_ hand: HandChoice) -> some View {
        let isOn = chosen == hand
        return Button { choose(hand) } label: {
            VStack(alignment: .leading, spacing: Brand.Space.bind) {
                HandLine(text: text, hand: hand, ink: ink, color: Brand.Colors.text, alignment: .leading)
                    .frame(height: 34)
                Text(hand.name)
                    .font(.system(.footnote, design: .serif, weight: isOn ? .semibold : .regular))
                    .foregroundStyle(isOn ? Brand.Colors.action : Brand.Colors.textQuiet)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, Brand.Space.inset)
            .padding(.vertical, Brand.Space.item)
            .background(Brand.Colors.surface, in: .rect(cornerRadius: Brand.Radius.tile))
            .overlay { if isOn { RoundedRectangle(cornerRadius: Brand.Radius.tile).strokeBorder(Brand.Colors.action, lineWidth: Brand.Size.ring) } }
            .contentShape(.rect)
        }
        .buttonStyle(ToolStyle())
        .id(hand)
        .accessibilityLabel(hand.name)
        .accessibilityAddTraits(isOn ? .isSelected : [])
    }
}

extension Letter {
    /// A few words from the start of the page, to try a handwriting with.
    var firstWords: String {
        let line = parts.filter(\.isText).flatMap { $0.text.split(whereSeparator: \.isNewline) }.first { $0.contains(where: \.isLetter) }
        var sample = ""
        for word in line?.split(separator: " ") ?? [] {
            if !sample.isEmpty, sample.count + word.count > 13 { break }
            sample += (sample.isEmpty ? "" : " ") + word
        }
        // Too long for a tile, or in letters these hands do not have.
        let fits = (2...18).contains(sample.count) && sample.unicodeScalars.allSatisfy { $0.value < 0x250 || (0x2010...0x2026).contains($0.value) }
        return fits ? sample : "Dear Margaret,"
    }
}
