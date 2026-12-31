import HandwritingEngine
import SwiftUI

/// A text to start from. The words in [brackets] are for the user to fill in.
nonisolated struct ReadyText: Decodable, Identifiable, Hashable, Sendable {
    let id: Int
    let occasion: Occasion
    let title: String
    let text: String

    static let all: [ReadyText] = {
        guard let url = Bundle.main.url(forResource: "ReadyTexts", withExtension: "json"), let data = try? Data(contentsOf: url) else { return [] }
        return (try? JSONDecoder().decode([ReadyText].self, from: data)) ?? []
    }()

    static func all(for occasion: Occasion) -> [ReadyText] { all.filter { $0.occasion == occasion } }

    /// With dots to write on where something is still open, as on a printed form.
    var onPaper: String { Self.dotted(text) }

    // MARK: Blanks

    /// Only these count as blanks. Brackets somebody typed stay as they are.
    private static let blanks = Set(all.flatMap { ready in ready.text.matches(of: /\[[^\[\]\n]+\]/).map { String($0.output) } })

    static func ranges(in text: String) -> [Range<String.Index>] {
        guard text.contains("[") else { return [] }
        return text.matches(of: /\[[^\[\]\n]+\]/).filter { blanks.contains(String($0.output)) }.map(\.range)
    }

    static func dotted(_ text: String) -> String {
        var text = text
        for range in ranges(in: text).reversed() { text.replaceSubrange(range, with: "........") }
        return text
    }
}

/// What to start with: an empty page, or one of the ready texts of an occasion.
struct ReadyTextGrid: View {
    let occasion: Occasion
    let hand: HandChoice
    /// Nil leaves the empty page out.
    var blank: (() -> Void)?
    let choose: (ReadyText) -> Void
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        ScrollView {
            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: Brand.Space.inset, alignment: .top), count: typeSize.isAccessibilitySize ? 1 : 2),
                      spacing: Brand.Space.group) {
                if let blank {
                    tile("Blank page", action: blank) {
                        Image(.Icons.plus).foregroundStyle(occasion.ink.color).frame(maxWidth: .infinity, maxHeight: .infinity)
                    }
                }
                ForEach(ReadyText.all(for: occasion)) { ready in
                    tile(ready.title) { choose(ready) } content: { ReadyPreview(ready: ready, hand: hand) }
                        .accessibilityHint(ready.text)
                }
            }
            .padding(Brand.Space.inset)
        }
        .navigationTitle(occasion.name)
        .navigationBarTitleDisplayMode(.inline)
    }

    private func tile(_ name: String, action: @escaping () -> Void, @ViewBuilder content: () -> some View) -> some View {
        Button(action: action) {
            VStack(alignment: .leading, spacing: Brand.Space.pair) {
                PaperSheet(paper: occasion.paper)
                    .overlay { content() }
                    .aspectRatio(0.86, contentMode: .fit)
                Text(name)
                    .font(.callout.weight(.medium))
                    .foregroundStyle(Brand.Colors.text)
                    .multilineTextAlignment(.leading)
            }
            .contentShape(.rect)
        }
        .buttonStyle(ToolStyle())
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(name)
        .accessibilityAddTraits(.isButton)
        .accessibilityAction(.default, action)
    }
}

/// A ready text as the pen would write it.
private struct ReadyPreview: View {
    let ready: ReadyText
    let hand: HandChoice
    @Environment(HandStore.self) private var hands
    @State private var drawing: PageDrawing?

    var body: some View {
        GeometryReader { area in
            if let drawing {
                PageInk(drawing: drawing, ink: ready.occasion.ink, paper: ready.occasion.paper)
                    .frame(width: area.size.width,
                           height: max(area.size.height, area.size.width * drawing.page.size.height / drawing.page.size.width))
            }
        }
        .clipped()
        .padding(1)
        .fadesOut(above: ready.occasion.paper)
        .accessibilityHidden(true)
        .task(id: "\(hand.rawValue) \(hand == .mine ? hands.revision : 0)") {
            let style = ready.occasion.paper.style(neatness: 0.6)
            let new = await PageDrawing.make([.text(Hand.penText(ready.onPaper))], hand: await hands.hand(hand), style: style, seed: ready.id,
                                             attempts: [:], nib: ready.occasion.pen.nib)
            if !Task.isCancelled { drawing = new }
        }
    }
}

/// Ready texts from the "Add" sheet. It opens on the occasion of the page; the others are one step back.
struct ReadyTextSheet: View {
    let hand: HandChoice
    let choose: (ReadyText) -> Void
    @State private var path: [Occasion]
    @Environment(\.dismiss) private var dismiss

    init(occasion: Occasion, hand: HandChoice, choose: @escaping (ReadyText) -> Void) {
        self.hand = hand
        self.choose = choose
        _path = State(initialValue: [occasion])
    }

    var body: some View {
        NavigationStack(path: $path) {
            List(Occasion.allCases) { occasion in
                NavigationLink(occasion.name, value: occasion)
            }
            .navigationTitle("Ready texts")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { cancel }
            .navigationDestination(for: Occasion.self) { occasion in
                ReadyTextGrid(occasion: occasion, hand: hand) { ready in
                    dismiss()
                    choose(ready)
                }
                .background(Brand.Colors.ground)
                .toolbar { cancel }
            }
        }
    }

    private var cancel: some ToolbarContent {
        ToolbarItem(placement: .topBarTrailing) { Button("Cancel") { dismiss() } }
    }
}
