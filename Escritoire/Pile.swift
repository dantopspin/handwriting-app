import HandwritingEngine
import SwiftUI

/// The letters on an iPhone: a pile with the newest in front. Each older one shows its greeting above it.
struct Pile: View {
    let letters: [Letter]
    @Binding var deleting: Letter?
    let height: Double
    let open: (Letter) -> Void
    let openAll: () -> Void
    @Environment(\.dynamicTypeSize) private var typeSize

    /// How many are seen behind the newest.
    static let behind = 4
    private var strip: Double { typeSize.isAccessibilitySize ? 104 : 72 }

    /// The letters that don't show in the pile.
    private var hidden: Int { max(0, letters.count - 1 - Self.behind) }
    private var edge: Double { typeSize.isAccessibilitySize ? 52 : 34 }

    var body: some View {
        let older = Array(letters.dropFirst().prefix(Self.behind).reversed())
        VStack(spacing: 0) {
            if hidden > 0 { rest.zIndex(-1) }
            ForEach(Array(older.enumerated()), id: \.element.id) { index, letter in
                button(letter) { PileStrip(letter: letter).frame(height: strip) }
                    // A little narrower the further back it lies.
                    .padding(.horizontal, Brand.Space.item + Double(older.count - index) * 7)
                    .zIndex(Double(index))
            }
            if let newest = letters.first {
                button(newest) { front(newest) }
                    .padding(.horizontal, Brand.Space.item)
                    .zIndex(Double(older.count))
            }
        }
    }

    /// The edge of the sheets at the very back. It opens them all.
    private var rest: some View {
        Button(action: openAll) {
            Color.clear
                .overlay(alignment: .top) { PaperSheet(radius: Brand.Radius.swatch).frame(height: 120) }
                .overlay {
                    HStack(spacing: Brand.Space.bind) {
                        Text("\(hidden) more")
                        Image(systemName: "chevron.forward").imageScale(.small)
                    }
                    .font(.subheadline.weight(.semibold))
                    // Paper stays light in Dark Mode.
                    .foregroundStyle(Color(hex: 0x1B55C4))
                }
                .frame(height: edge)
                // The edge is thin, so the finger may also land a little above it.
                .padding(.top, 12)
                .contentShape(.rect)
                .padding(.top, -12)
        }
        .buttonStyle(ToolStyle())
        .padding(.horizontal, Brand.Space.item + Double(Self.behind + 1) * 7)
        .accessibilityLabel("\(hidden) more")
        .accessibilityHint("Shows all letters")
    }

    private func button(_ letter: Letter, @ViewBuilder label: () -> some View) -> some View {
        Button { open(letter) } label: { label().contentShape(.rect) }
            .buttonStyle(ToolStyle())
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("\(letter.title), \(letter.occasion.name), \(letter.lastWritten.shortDay)")
            .accessibilityAddTraits(.isButton)
            .accessibilityAction { open(letter) }
            .accessibilityAction(named: "Delete") { deleting = letter }
            .contextMenu { DeleteButton { deleting = letter } }
    }

    private func front(_ letter: Letter) -> some View {
        PaperSheet(paper: letter.paper, radius: Brand.Radius.swatch)
            .overlay { LetterPreview(letter: letter).fadesOut(above: letter.paper).clipShape(.rect(cornerRadius: Brand.Radius.swatch)) }
            .frame(height: max(320, height - Double(min(Self.behind, letters.count - 1)) * strip - (hidden > 0 ? edge : 0)))
    }
}

/// The top of a sheet that lies under another one.
private struct PileStrip: View {
    let letter: Letter

    var body: some View {
        Color.clear
            .overlay(alignment: .top) {
                // Longer than what is seen, so that its lower edge never shows.
                PaperSheet(paper: letter.paper.plain, radius: Brand.Radius.swatch).frame(height: 160)
            }
            .overlay(alignment: .leading) {
                HandLine(text: letter.firstLine, hand: letter.hand, version: letter.handVersion, pen: letter.pen, slant: letter.fit.slant, ink: letter.ink, alignment: .leading)
                    .frame(height: 34)
                    .padding(.leading, 20)
                    .padding(.trailing, 84)
            }
            .overlay(alignment: .topTrailing) { PileDay(letter: letter) }
    }
}

private struct PileDay: View {
    let letter: Letter
    var body: some View {
        Text(letter.lastWritten.shortTime)
            .font(.footnote.weight(.medium))
            // Paper stays light in Dark Mode.
            .foregroundStyle(Color(hex: 0x5F5F65))
            .dynamicTypeSize(...DynamicTypeSize.xxLarge)
            .padding(.top, Brand.Space.item)
            .padding(.trailing, Brand.Space.inset)
    }
}

extension Letter {
    /// The greeting, or what else the page begins with, short enough for one line.
    var firstLine: String {
        let line = (text.split(whereSeparator: \.isNewline).map { $0.trimmingCharacters(in: .whitespaces) }.first { !$0.isOnlyDots } ?? title)
        guard line.count > 24 else { return Hand.penText(line) }
        let cut = line.prefix(24)
        return Hand.penText(String(cut[..<(cut.lastIndex(of: " ") ?? cut.endIndex)]))
    }
}

/// Before there is any letter: one question, and the name turns to ink.
struct FirstLetter: View {
    let action: LocalizedStringKey
    /// Given the name.
    let begin: (String) -> Void
    let other: () -> Void
    @State private var name: String
    @Environment(\.dynamicTypeSize) private var typeSize
    @FocusState private var isTyping: Bool

    init(action: LocalizedStringKey = "Start the letter", name: String = "", begin: @escaping (String) -> Void, other: @escaping () -> Void) {
        (self.action, self.begin, self.other) = (action, begin, other)
        _name = State(initialValue: name)
    }

    private var person: String { name.trimmingCharacters(in: .whitespaces) }

    var body: some View {
        VStack(spacing: Brand.Space.group) {
            Spacer(minLength: 0)
            Text("Who would you like to write to?").brandType(.title).foregroundStyle(Brand.Colors.onDesk).multilineTextAlignment(.center).fixedSize(horizontal: false, vertical: true)
            ZStack {
                // The real field lies under the ink and takes what is typed.
                TextField("Name", text: $name)
                    .focused($isTyping)
                    .textContentType(.givenName)
                    .autocorrectionDisabled()
                    .submitLabel(.continue)
                    .onSubmit(start)
                    .opacity(0.02)
                PaperSheet(radius: Brand.Radius.swatch)
                    .overlay {
                        HandLine(text: person.isEmpty ? "Dear" : "Dear \(Hand.penText(person)),", hand: .easy, ink: .blueBlack)
                            .padding(.horizontal, Brand.Space.group)
                            .frame(height: 64)
                    }
                    .frame(minHeight: 88, maxHeight: 128)
                    .onTapGesture { isTyping = true }
            }
            // Very large text needs its room for the buttons.
            if !typeSize.isAccessibilitySize { Text("Type a name and watch it turn to ink.").foregroundStyle(Brand.Colors.onDeskQuiet).multilineTextAlignment(.center) }
            Spacer(minLength: 0)
            VStack(spacing: Brand.Space.bind) {
                Button(action, action: start).buttonStyle(MainButtonStyle()).disabled(person.isEmpty)
                Button("Write something else", action: other)
                    .foregroundStyle(Brand.Colors.action)
                    .frame(minHeight: Brand.Size.touch)
            }
        }
        .frame(maxWidth: 480)
        .padding(.horizontal, Brand.Space.inset)
        // With the keyboard up, the question stays below the button in the corner.
        .padding(.top, Brand.Size.touch)
        .padding(.bottom, Brand.Space.pair)
        .frame(maxWidth: .infinity)
        .onAppear { isTyping = true }
    }

    private func start() {
        guard !person.isEmpty else { return }
        begin(person)
    }
}
