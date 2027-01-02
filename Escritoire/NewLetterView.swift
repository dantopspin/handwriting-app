import HandwritingEngine
import SwiftUI

/// A page that is opened for the first time, and how it begins.
struct NewPage: Hashable {
    let letter: Letter
    var start = PageStart.text
    /// A letter that is written already, opened to change its words.
    var isChanging = false
}

/// What a new letter is for. Every occasion shows its own paper, ink and handwriting.
struct NewLetterView: View {
    let hand: (Occasion) -> HandChoice
    let begin: (PageStart) -> Void
    let choose: (Occasion) -> Void
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        ScrollView {
            VStack(spacing: Brand.Space.group) {
                let layout = typeSize.isAccessibilitySize ? AnyLayout(VStackLayout(spacing: Brand.Space.pair)) : AnyLayout(HStackLayout(spacing: Brand.Space.pair))
                layout {
                    beginning("Blank", "plus", .text)
                    beginning("Photo", "camera", .photo).accessibilityHint("Reads the words on a page")
                    beginning("File", "doc", .file).accessibilityHint("PDF, Word or PowerPoint")
                }
                OccasionGrid(hand: hand, choose: choose)
            }
            .frame(maxWidth: 640)
            .padding(.horizontal, Brand.Space.inset)
            .padding(.vertical, Brand.Space.pair)
            .frame(maxWidth: .infinity)
        }
        .buttonStyle(ToolStyle())
        .scrollBounceBehavior(.basedOnSize)
        .deskBackground()
        .navigationTitle("New letter")
        .navigationBarTitleDisplayMode(.large)
    }

    private func beginning(_ name: LocalizedStringKey, _ symbol: String, _ start: PageStart) -> some View {
        Button { begin(start) } label: {
            Label(name, systemImage: symbol)
                .font(.headline)
                .foregroundStyle(Brand.Colors.action)
                .frame(maxWidth: .infinity, minHeight: 48)
                .background(Brand.Colors.surface, in: .capsule)
                .contentShape(.capsule)
        }
    }

}

/// Every occasion on its own paper, in its own handwriting.
struct OccasionGrid: View {
    let hand: (Occasion) -> HandChoice
    let choose: (Occasion) -> Void
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: Brand.Space.item), count: typeSize.isAccessibilitySize ? 1 : 2), spacing: Brand.Space.inset) {
            ForEach(Occasion.allCases) { tile($0) }
        }
        .buttonStyle(ToolStyle())
    }

    private func tile(_ occasion: Occasion) -> some View {
        Button { choose(occasion) } label: {
            VStack(alignment: .leading, spacing: Brand.Space.pair) {
                PaperSheet(paper: occasion.paper.plain, radius: Brand.Radius.swatch)
                    .overlay {
                        HandLine(text: occasion.sample, hand: hand(occasion), pen: occasion.pen, ink: occasion.ink)
                            .frame(height: 40)
                            .padding(.horizontal, Brand.Space.inset)
                    }
                    .frame(height: 104)
                Text(occasion.name).font(.subheadline.weight(.semibold)).foregroundStyle(Brand.Colors.onDesk).padding(.leading, Brand.Space.bind)
            }
            .contentShape(.rect)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(occasion.name)
        .accessibilityAddTraits(.isButton)
        .accessibilityAction { choose(occasion) }
    }
}

/// The ready letters of an occasion. The blanks are filled in below the page, and the pen writes along.
struct ReadyLetterView: View {
    let occasion: Occasion
    let hand: HandChoice
    /// Given nothing for a blank page.
    let use: (String) -> Void
    @State private var ready: ReadyText
    @State private var words: [String: String] = [:]
    @AppStorage("yourName") private var yourName = ""
    @FocusState private var typing: String?

    private static let yours = "[your name]"

    init(occasion: Occasion, hand: HandChoice, use: @escaping (String) -> Void) {
        (self.occasion, self.hand, self.use) = (occasion, hand, use)
        _ready = State(initialValue: ReadyText.all(for: occasion).first ?? ReadyText(id: 0, occasion: occasion, title: "", text: ""))
    }

    var body: some View {
        ScrollView {
            VStack(spacing: Brand.Space.inset) {
                chips
                VStack(spacing: Brand.Space.inset) {
                    PaperSheet(paper: occasion.paper, radius: Brand.Radius.swatch)
                        .overlay { TextPreview(text: ReadyText.dotted(filled), id: ready.id, occasion: occasion, hand: hand).clipShape(.rect(cornerRadius: Brand.Radius.swatch)) }
                        .aspectRatio(0.84, contentMode: .fit)
                        .accessibilityElement()
                        .accessibilityLabel(filled)
                    if !blanks.isEmpty { fields }
                }
                .frame(maxWidth: 560)
                .padding(.horizontal, Brand.Space.inset)
            }
            .padding(.vertical, Brand.Space.pair)
            .frame(maxWidth: .infinity)
        }
        .scrollDismissesKeyboard(.interactively)
        .deskBackground()
        .safeAreaInset(edge: .bottom, spacing: 0) {
            if typing == nil {
                Button("Use this letter") { use(filled) }
                    .buttonStyle(MainButtonStyle())
                    .frame(maxWidth: 560)
                    .padding(.horizontal, Brand.Space.inset)
                    .padding(.vertical, Brand.Space.pair)
                    .fadesIntoDesk()
            }
        }
        .navigationTitle(occasion.name)
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            if typing == nil {
                ToolbarItem(placement: .topBarTrailing) { Button("Blank") { use("") }.accessibilityHint("Starts an empty page for this occasion") }
            } else { DoneItem { typing = nil } }
        }
        .sensoryFeedback(.selection, trigger: ready.id)
    }

    private var chips: some View {
        ScrollView(.horizontal) {
            HStack(spacing: Brand.Space.pair) {
                ForEach(ReadyText.all(for: occasion)) { text in
                    let isOn = text.id == ready.id
                    Button { ready = text } label: {
                        Text(text.title)
                            .font(.subheadline.weight(.medium))
                            .foregroundStyle(isOn ? Brand.Colors.ground : Brand.Colors.text)
                            .padding(.horizontal, Brand.Space.inset)
                            .frame(minHeight: Brand.Size.touch)
                            .background(isOn ? Brand.Colors.text : Brand.Colors.surface, in: .capsule)
                            .contentShape(.capsule)
                    }
                    .buttonStyle(ToolStyle())
                    .accessibilityAddTraits(isOn ? .isSelected : [])
                }
            }
            .padding(.horizontal, Brand.Space.inset)
        }
        .scrollIndicators(.hidden)
    }

    // MARK: Blanks

    /// Each blank once, in the order of the letter.
    private var blanks: [String] {
        ReadyText.ranges(in: ready.text).map { String(ready.text[$0]) }.reduce(into: []) { if !$0.contains($1) { $0.append($1) } }
    }

    private func word(for blank: String) -> Binding<String> {
        blank == Self.yours ? $yourName : Binding { words[blank] ?? "" } set: { words[blank] = $0 }
    }

    /// What is still open stays in its brackets, so that it can be filled in on the page too.
    private var filled: String {
        blanks.reduce(ready.text) { text, blank in
            let word = word(for: blank).wrappedValue.trimmingCharacters(in: .whitespaces)
            return word.isEmpty ? text : text.replacing(blank, with: word)
        }
    }

    private var fields: some View {
        VStack(spacing: 0) {
            ForEach(Array(blanks.enumerated()), id: \.element) { index, blank in
                let name = String(blank.dropFirst().dropLast())
                if index > 0 { Divider().padding(.horizontal, Brand.Space.inset) }
                SideBySide {
                    Text(name.prefix(1).uppercased() + name.dropFirst()).foregroundStyle(Brand.Colors.textQuiet)
                    TextField(name, text: word(for: blank), prompt: Text("Add").foregroundStyle(Brand.Colors.textQuiet))
                        .multilineTextAlignment(.trailing)
                        .foregroundStyle(Brand.Colors.text)
                        .focused($typing, equals: blank)
                        .submitLabel(index + 1 == blanks.count ? .done : .next)
                        .onSubmit { typing = index + 1 < blanks.count ? blanks[index + 1] : nil }
                }
                .padding(.horizontal, Brand.Space.inset)
                .frame(minHeight: Brand.Size.button)
                .contentShape(.rect)
                .onTapGesture { typing = blank }
            }
        }
        .background(Brand.Colors.surface, in: .rect(cornerRadius: Brand.Radius.card))
    }
}
