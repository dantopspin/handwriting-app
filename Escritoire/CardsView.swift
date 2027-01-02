import HandwritingEngine
import PDFKit
import Photos
import SwiftUI

/// The same page for many people: first their names, then a card for each of them.
struct CardsView: View {
    let letter: Letter
    @Environment(\.dismiss) private var dismiss
    @Environment(HandStore.self) private var hands
    /// Kept for the next page too. Names never leave the device.
    @AppStorage("cardNames") private var typed = ""
    @FocusState private var isTyping: Bool
    @State private var path: [Step] = []
    @State private var cards: [Card] = []
    @State private var writing: Task<Void, Never>?

    enum Step: Hashable { case cards, edit(UUID) }

    struct Card: Identifiable {
        let id = UUID()
        let name: String
        let letter: Letter
        var isReady = false
        /// Letters this handwriting doesn't have.
        var leftOut: [Character] = []
        var hardToRead: [String] = []
    }

    static let most = 60

    private var names: [String] { Greeting.names(in: typed) }
    private var greeted: String? { Greeting.name(in: letter.text) }

    var body: some View {
        NavigationStack(path: $path) {
            list
                .deskBackground()
                .navigationTitle("Who is it for?")
                .navigationBarTitleDisplayMode(.inline)
                .toolbar { CancelItem { dismiss() } }
                .navigationDestination(for: Step.self) { step in
                    switch step {
                    case .cards:
                        CardStack(cards: cards, edit: { path.append(.edit($0)) })
                    case .edit(let id):
                        if let card = cards.first(where: { $0.id == id }) {
                            CardEditor(letter: card.letter, close: { if path.last == .edit(id) { path.removeLast() } }, changed: { rewrite(id) })
                        }
                    }
                }
        }
        .onDisappear { writing?.cancel(); PageExport.removeOldFiles() }
    }

    // MARK: The names

    private var list: some View {
        ZStack(alignment: .topLeading) {
            PaperSheet(paper: .blank, radius: Brand.Radius.swatch)
            TextEditor(text: $typed)
                .focused($isTyping)
                .scrollContentBackground(.hidden)
                .autocorrectionDisabled()
                .textInputAutocapitalization(.words)
                .foregroundStyle(letter.ink.color)
                .accessibilityLabel("Names, one on each line")
                .padding(20)
            if typed.isEmpty {
                Text("One name on each line")
                    .foregroundStyle(letter.ink.color.opacity(0.5))
                    .padding(.horizontal, 25)
                    .padding(.vertical, 28)
                    .allowsHitTesting(false)
                    .accessibilityHidden(true)
            }
        }
        .frame(maxWidth: 640)
        .padding(.horizontal)
        .padding(.vertical, Brand.Space.item)
        .frame(maxWidth: .infinity)
        .safeAreaInset(edge: .bottom) {
            VStack(spacing: Brand.Space.item) {
                advice
                    .font(.subheadline)
                    .foregroundStyle(Brand.Colors.onDeskQuiet)
                    .multilineTextAlignment(.center)
                HStack(spacing: Brand.Space.item) {
                    SideButton(name: "Paste a list", action: paste)
                    Button(action: make) { Text(names.count == 1 ? "Make 1 card" : names.isEmpty ? "Make cards" : "Make \(names.count) cards") }
                        .buttonStyle(MainButtonStyle())
                        .disabled(names.isEmpty || names.count > Self.most || greeted == nil)
                }
            }
            .dynamicTypeSize(...DynamicTypeSize.accessibility1)
            .frame(maxWidth: 640)
            .padding(.horizontal)
            .padding(.vertical, Brand.Space.pair)
        }
        .onAppear { isTyping = path.isEmpty }
    }

    private var advice: Text {
        if let greeted {
            names.count > Self.most ? Text("That is \(names.count) names. Make up to \(Self.most) cards at a time.") : Text("“\(greeted)” on your page becomes each name.")
        } else {
            Text("Start your page with a greeting like “Dear Alex,” first. That name then changes on every card.")
        }
    }

    private func paste() {
        guard let text = UIPasteboard.general.string, !Greeting.names(in: text).isEmpty else { return }
        typed = (names + Greeting.names(in: text)).joined(separator: "\n")
    }

    // MARK: Making the cards

    private func make() {
        guard let greeted else { return }
        isTyping = false
        // Somebody who already has a card keeps it, with the changes made to it.
        var old = cards
        cards = names.enumerated().map { index, name in
            if let known = old.firstIndex(where: { $0.name == name }) { return old.remove(at: known) }
            return Card(name: name, letter: letter.card(for: name, insteadOf: greeted, number: index))
        }
        path = [.cards]
        write()
    }

    private func rewrite(_ id: UUID) {
        guard let index = cards.firstIndex(where: { $0.id == id }) else { return }
        cards[index].isReady = false
        write()
    }

    /// Writes the cards that are not ready one after another, and checks the spelling of each.
    private func write() {
        writing?.cancel()
        writing = Task {
            for card in cards where !card.isReady {
                let letter = card.letter
                let writer = CheckedWriter(composer: Composer(style: letter.style), rounds: 4)
                let result = await writer.write(letter.blocks, in: await hands.hand(of: letter), seed: UInt64(bitPattern: Int64(letter.seed)))
                guard !Task.isCancelled, let index = cards.firstIndex(where: { $0.id == card.id }) else { return }
                letter.attempts = result.attempts
                cards[index].leftOut = result.page.missing
                cards[index].hardToRead = result.misread.map { result.page.words[$0].trimmingCharacters(in: .punctuationCharacters) }
                cards[index].isReady = true
            }
        }
    }
}

extension Letter {
    /// This page for somebody else. It is not kept among the pages.
    func card(for name: String, insteadOf old: String, number: Int) -> Letter {
        let card = Letter(occasion: occasion, hand: hand, handVersion: handVersion)
        card.version = version
        card.parts = parts.map { part in
            guard part.isText else { return part }
            var part = part
            part.styled = StyledText(Greeting.replace(old, with: name, in: part.text), styles: part.styled.styles)
            return part
        }
        card.marks = marks.moved(from: blocks.words, to: card.blocks.words)
        // Nobody writes two cards exactly alike.
        card.seed = seed &+ number
        card.attempts = [:]
        return card
    }
}

/// One card's text. Only this card changes.
private struct CardEditor: View {
    let letter: Letter
    let close: () -> Void
    let changed: () -> Void
    @Environment(HandStore.self) private var hands
    @State private var before: [Block]?
    @State private var version: Letter.Version?
    @State private var look = Look.hand
    @State private var isChoosing = false

    var body: some View {
        PageEditor(letter: letter, drawing: nil, start: .text, isChoosing: isChoosing, marks: { letter.marks.moved(from: before?.words ?? [], to: letter.blocks.words) },
                   prepare: {}, name: { _ in }, openLook: { look = $0; isChoosing = true }, madeSmaller: {}) { _ in close() }
            .sheet(isPresented: $isChoosing) { LookSheet(letter: letter, look: $look, sheets: nil) { letter.take($0, from: hands) } choosePaper: { letter.paperID = $0.id } }
            .deskBackground()
            .navigationTitle(letter.title)
            .navigationBarTitleDisplayMode(.inline)
            .onAppear { if before == nil { before = letter.blocks; version = letter.version } }
            .onDisappear {
                guard let before, version != letter.version else { return }
                letter.marks = letter.marks.moved(from: before.words, to: letter.blocks.words)
                letter.attempts = [:]
                changed()
            }
    }
}

/// All the cards beside each other, to look at before they are saved.
private struct CardStack: View {
    let cards: [CardsView.Card]
    let edit: (UUID) -> Void
    @Environment(HandStore.self) private var hands
    @Environment(\.openURL) private var openURL
    @Environment(\.dynamicTypeSize) private var typeSize
    @State private var job: Job?
    @State private var work: Task<Void, Never>?
    @State private var done = 0
    @State private var isSaved = false
    @State private var shared: SharedFile?
    @State private var problem: Problem?
    @State private var offer: ProPanel.Reason?
    @Environment(ProStore.self) private var pro

    private enum Job { case save, pdf, print }
    private struct SharedFile: Identifiable { let id = UUID(); let url: URL }

    private enum Problem: Identifiable {
        case making, saving, notAllowed, printing
        var id: Self { self }
        var title: LocalizedStringKey {
            switch self {
            case .making: "The cards couldn’t be prepared"
            case .saving: "The cards weren’t saved"
            case .notAllowed: "Photos is turned off for this app"
            case .printing: "The cards couldn’t be printed"
            }
        }
        var advice: LocalizedStringKey {
            switch self {
            case .making, .saving: "Check that there is free storage, then try again."
            case .notAllowed: "Turn on Photos in Settings to save your cards there."
            case .printing: "Check the printer, then try again."
            }
        }
    }

    private var ready: Int { cards.count(where: \.isReady) }
    private var isReady: Bool { ready == cards.count }

    var body: some View {
        ScrollView {
            LazyVGrid(columns: [GridItem(.adaptive(minimum: typeSize.isAccessibilitySize ? 280 : 150), spacing: Brand.Space.item, alignment: .top)], spacing: Brand.Space.inset) {
                ForEach(shown) { tile($0) }
            }
            .padding(.horizontal, Brand.Space.inset)
            .padding(.vertical, Brand.Space.pair)
        }
        .safeAreaInset(edge: .bottom) { actions }
        .deskBackground()
        .navigationTitle(cards.count == 1 ? "1 card" : "\(cards.count) cards")
        .navigationBarTitleDisplayMode(.large)
        .sensoryFeedback(.success, trigger: isSaved) { _, new in new }
        .onChange(of: isReady) { isSaved = false }
        // They can be saved again, now without the mark.
        .onChange(of: pro.isPro) { isSaved = false }
        .sheet(item: $offer) { ProPanel(reason: $0) {}.environment(pro) }
        .onDisappear { work?.cancel(); job = nil }
        .sheet(item: $shared) { ShareFiles(urls: [$0.url]).presentationDetents([.medium, .large]) }
        .alert(problem?.title ?? "", isPresented: Binding { problem != nil } set: { if !$0 { problem = nil } }, presenting: problem) { problem in
            if problem == .notAllowed {
                Button("Open Settings") { if let url = URL(string: UIApplication.openSettingsURLString) { openURL(url) } }
                Button("Not now", role: .cancel) {}
            } else {
                Button("OK") {}
            }
        } message: { Text($0.advice) }
    }

    /// A name that lost a letter must not go out unseen, so those come first.
    private var shown: [CardsView.Card] {
        isReady ? cards.filter { !$0.leftOut.isEmpty } + cards.filter(\.leftOut.isEmpty) : cards
    }

    private func tile(_ card: CardsView.Card) -> some View {
        Button { edit(card.id) } label: {
            VStack(alignment: .leading, spacing: Brand.Space.bind) {
                PaperSheet(paper: card.letter.paper, radius: Brand.Radius.swatch)
                    .overlay {
                        if card.isReady { LetterPreview(letter: card.letter).fadesOut(above: card.letter.paper).clipShape(.rect(cornerRadius: Brand.Radius.swatch)) } else { ProgressView() }
                    }
                    .aspectRatio(1, contentMode: .fit)
                    .padding(.bottom, Brand.Space.bind)
                Text(card.name).font(.subheadline.weight(.semibold)).foregroundStyle(Brand.Colors.onDesk).lineLimit(1)
                if let warning = warning(card) {
                    Label(warning, systemImage: "exclamationmark.circle").font(.footnote).foregroundStyle(Brand.Colors.onDesk).multilineTextAlignment(.leading)
                }
            }
            .contentShape(.rect)
        }
        .buttonStyle(ToolStyle())
        .disabled(job != nil)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Card for \(card.name)")
        .accessibilityValue(warning(card) ?? "")
        .accessibilityHint("Opens the card to change only this one")
        .accessibilityAddTraits(.isButton)
        .accessibilityAction { edit(card.id) }
    }

    private func warning(_ card: CardsView.Card) -> String? {
        if !card.leftOut.isEmpty { return String(localized: "This handwriting has no \(card.leftOut.map { "“\($0)”" }.formatted(.list(type: .or))).") }
        return card.hardToRead.isEmpty ? nil : String(localized: "Hard to read: \(card.hardToRead.prefix(3).joined(separator: ", "))")
    }

    // MARK: Saving, sending and printing

    private var actions: some View {
        VStack(spacing: Brand.Space.item) {
            if !pro.isPro { MarkNote { offer = .mark }.foregroundStyle(Brand.Colors.onDesk).disabled(job != nil) }
            Button { start(.save) } label: {
                if !isReady { Text("Writing \(ready + 1) of \(cards.count)…") }
                else if job != nil { Text("Preparing \(min(done + 1, cards.count)) of \(cards.count)…") }
                else { Text(isSaved ? "Saved to Photos" : "Save all to Photos") }
            }
            .buttonStyle(MainButtonStyle())
            .disabled(!isReady || job != nil || isSaved)
            HStack(spacing: Brand.Space.item) {
                SideButton(name: "One PDF", symbol: "doc", fills: true) { if pro.isPro { start(.pdf) } else { offer = .pdfCards } }
                SideButton(name: "Print all", symbol: "printer", fills: true) { if pro.isPro { start(.print) } else { offer = .printCards } }
            }
            .disabled(!isReady || job != nil)
        }
        .dynamicTypeSize(...DynamicTypeSize.accessibility1)
        .frame(maxWidth: 560)
        .padding(.horizontal)
        .padding(.vertical, Brand.Space.pair)
    }

    private func start(_ new: Job) {
        guard job == nil else { return }
        job = new
        done = 0
        let isMarked = !pro.isPro
        work = Task {
            defer { if !Task.isCancelled { job = nil } }
            if new == .save, await PHPhotoLibrary.requestAuthorization(for: .addOnly) != .authorized { return problem = .notAllowed }
            do {
                var images: [URL] = [], pdfs: [URL] = []
                for card in cards {
                    let letter = card.letter
                    let drawing = await PageDrawing.make(letter.blocks, hand: await hands.hand(of: letter), style: letter.style, marks: letter.marks,
                                                         seed: letter.seed, attempts: letter.attempts, nib: letter.pen.nib)
                    try Task.checkCancellation()
                    let files = try await PageExport(drawing: drawing, ink: letter.ink, paper: letter.paper, inkOnly: false, isMarked: isMarked).write(named: PageExport.fileName(card.name))
                    images += files.images
                    pdfs.append(files.pdf)
                    done += 1
                }
                try Task.checkCancellation()
                switch new {
                case .save:
                    do { try await PhotoSaver.save(images) } catch { return problem = .saving }
                    isSaved = true
                case .pdf: shared = SharedFile(url: try await PageExport.join(pdfs, named: String(localized: "\(cards.count) cards")))
                case .print: printAll(try await PageExport.join(pdfs, named: String(localized: "\(cards.count) cards")))
                }
            } catch {
                if !Task.isCancelled { problem = .making }
            }
        }
    }

    private func printAll(_ pdf: URL) {
        let printer = UIPrintInteractionController(), info = UIPrintInfo.printInfo()
        info.jobName = pdf.deletingPathExtension().lastPathComponent
        info.outputType = .general
        printer.printInfo = info
        printer.printingItem = pdf
        printer.present(animated: true) { _, _, error in if error != nil { problem = .printing } }
    }
}

/// A white button beside or below the main one.
private struct SideButton: View {
    let name: LocalizedStringKey
    var symbol: String?
    var fills = false
    let action: () -> Void
    @Environment(\.isEnabled) private var isEnabled

    var body: some View {
        Button(action: action) {
            HStack(spacing: Brand.Space.pair) { if let symbol { LineIcon(symbol, color: isEnabled ? Brand.Colors.text : Brand.Colors.textQuiet) }; Text(name) }
                .foregroundStyle(isEnabled ? Brand.Colors.text : Brand.Colors.textQuiet)
                .padding(.horizontal, 20)
                .frame(maxWidth: fills ? .infinity : nil, minHeight: Brand.Size.button)
                .background { Capsule().fill(Brand.Colors.surface).brandDepth(.control) }
                .contentShape(.capsule)
        }
        .buttonStyle(ToolStyle())
    }
}

/// Apple's own sheet for sending a file that is only made when it is asked for.
struct ShareFiles: UIViewControllerRepresentable {
    let urls: [URL]
    /// Called when something was really done with them.
    var done: () -> Void = {}

    func makeUIViewController(context: Context) -> UIActivityViewController {
        let sheet = UIActivityViewController(activityItems: urls, applicationActivities: nil)
        sheet.completionWithItemsHandler = { _, isDone, _, _ in if isDone { done() } }
        return sheet
    }

    func updateUIViewController(_ controller: UIActivityViewController, context: Context) {}
}

nonisolated extension PageExport {
    /// A title without the characters that files can't have.
    static func fileName(_ title: String) -> String {
        let name = title.components(separatedBy: CharacterSet(charactersIn: "/\\:?%*|\"<>").union(.newlines)).joined(separator: " ")
            .trimmingCharacters(in: .whitespaces.union(.punctuationCharacters))
        return name.isEmpty ? "Page" : String(name.prefix(50))
    }

    /// Puts several PDFs into one, in order.
    @concurrent static func join(_ files: [URL], named name: String) async throws -> URL {
        let all = PDFDocument()
        for file in files {
            guard let part = PDFDocument(url: file) else { throw CocoaError(.fileReadCorruptFile) }
            for index in 0..<part.pageCount { if let page = part.page(at: index) { all.insert(page, at: all.pageCount) } }
        }
        let folder = URL.temporaryDirectory.appending(path: "Share/\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let url = folder.appending(path: "\(name).pdf")
        guard all.write(to: url) else { throw CocoaError(.fileWriteUnknown) }
        return url
    }
}
