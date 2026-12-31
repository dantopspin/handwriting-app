import HandwritingEngine
import SwiftData
import SwiftUI

/// One page: type the words, then watch them being written.
struct LetterView: View {
    @Bindable var letter: Letter
    @Environment(HandStore.self) private var hands
    @Environment(\.modelContext) private var context
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    @State private var isEditing = false
    @State private var typedTitle: String?
    @State private var drawing: PageDrawing?
    @State private var started: Date?
    @State private var isChecking = false
    /// The new page is already on screen while it is being checked.
    @State private var isCheckingBehind = false
    @State private var note: Note?
    @State private var job: Task<Void, Never>?
    @State private var selection: ClosedRange<Int>?
    @State private var markingSince: Date?
    /// The words before the text was changed, so that marks can follow them.
    @State private var wordsBefore: [String] = []
    @AppStorage("hasMarked") private var hasMarked = false
    @State private var isChoosingPen = false
    @State private var isChoosingHand = false
    @State private var isChoosingPaper = false
    @State private var isSharing = false
    @State private var prepared: Prepared?

    /// A page checked ahead of time, while the user is still typing.
    private struct Prepared {
        struct Key: Equatable {
            var blocks: [Block], hand: HandChoice, style: PageStyle, seed: Int, revision: Int
        }
        var key: Key
        var result: Task<CheckedWriter.Result, Never>
        var isReady = false
    }

    private enum Note: Equatable {
        case correct, unchecked
        case hardToRead([String])
        case leftOut([Character])
    }

    var body: some View {
        Group {
            if isEditing { PageEditor(letter: letter, prepare: { prepare() }, name: { typedTitle = $0 }, finish: finishTyping) } else { page }
        }
        .screenBackground()
        .navigationTitle(!letter.hasText ? "New page" : isEditing ? typedTitle ?? letter.title : letter.title)
        .navigationBarTitleDisplayMode(.inline)
        .safeAreaInset(edge: .bottom) { if !isEditing && !isChoosingPen && !isChoosingHand && !isChoosingPaper { bar } }
        .sensoryFeedback(.selection, trigger: selection) { _, new in new != nil }
        .toolbar {
            if !isEditing {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Save or share", systemImage: "square.and.arrow.up") {
                        selection = nil
                        isChoosingPen = false
                        isChoosingHand = false
                        isChoosingPaper = false
                        isSharing = true
                    }
                    .disabled(drawing == nil || isChecking && !isCheckingBehind)
                }
            }
        }
        .sheet(isPresented: $isSharing) {
            if let drawing { ShareSheet(title: letter.title, drawing: drawing, ink: letter.ink, paper: letter.paper) }
        }
        .sheet(isPresented: $isChoosingPen) {
            PenSheet(letter: letter)
                .presentationDetents([.height(450), .large])
                .presentationBackgroundInteraction(.enabled(upThrough: .height(450)))
                .presentationDragIndicator(.visible)
        }
        .sheet(isPresented: $isChoosingHand) {
            HandSheet(letter: letter, choose: choose)
                .presentationDetents([.height(HandSheet.height), .large])
                .presentationBackgroundInteraction(.enabled(upThrough: .height(HandSheet.height)))
                .presentationDragIndicator(.visible)
        }
        .sheet(isPresented: $isChoosingPaper) {
            PapersSheet(letter: letter, choose: choose)
                .presentationDetents([.height(PapersSheet.height), .large])
                .presentationBackgroundInteraction(.enabled(upThrough: .height(PapersSheet.height)))
                .presentationDragIndicator(.visible)
        }
        .onAppear {
            guard drawing == nil, !isEditing else { return }
            // A ready text is not written yet.
            if letter.hasText, letter.modelContext != nil { redraw() } else { isEditing = true }
        }
        .onDisappear { job?.cancel(); prepared?.result.cancel(); save() }
        .onChange(of: letter.ink) { save() }
        .onChange(of: letter.pen) { save(); redraw() }
        .onChange(of: letter.neatness) { save(); redraw(thenCheck: true) }
        .onChange(of: scenePhase) { if scenePhase != .active { save() } }
        .onChange(of: hands.revision) { if letter.hand == .mine, !isEditing { redraw(thenCheck: true) } }
    }

    // MARK: Typing

    private func finishTyping() {
        isEditing = false
        drawing = nil
        moveMarks()
        letter.lastWritten = .now
        if letter.modelContext == nil { context.insert(letter) }
        save()
        write()
    }

    /// SwiftData also saves by itself, but only now and then, and a page closed before that would lose changes.
    private func save() {
        if isEditing { moveMarks() }
        if letter.modelContext != nil { try? context.save() }
    }

    // MARK: The written page

    private var page: some View {
        ScrollView {
            VStack(spacing: 18) {
                let size = drawing?.page.size ?? CGSize(width: 1000, height: 1180)
                TimelineView(.animation(paused: started == nil && markingSince == nil)) { timeline in
                    ZStack {
                        if let drawing {
                            PageInk(drawing: drawing, ink: letter.ink, paper: letter.paper,
                                    time: started.map { timeline.date.timeIntervalSince($0) * pace(drawing.page) },
                                    marking: markingSince.map { timeline.date.timeIntervalSince($0) * Self.markPace(drawing) })
                        }
                    }
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                }
                .aspectRatio(size, contentMode: .fit)
                .background { PaperSheet(paper: letter.paper) }
                .overlay {
                    GeometryReader { area in
                        let scale = area.size.width / size.width
                        ZStack {
                            Color.clear
                            if let drawing, started == nil, !isChecking {
                                WordSelection(boxes: drawing.boxes, scale: scale, words: $selection)
                            }
                        }
                        .contentShape(.rect)
                        // On the whole page, so that a word beside a handle can be tapped too.
                        .onTapGesture { tapped($0, scale: scale) }
                    }
                }
                .coordinateSpace(.named(WordSelection.space))
                .accessibilityElement()
                .accessibilityLabel("Your page")
                .accessibilityValue(spokenPage)
                .accessibilityHint("Swipe up or down to choose a word")
                .accessibilityAdjustableAction { chooseNext($0 == .increment ? 1 : -1) }
                .accessibilityAction(.escape) { selection = nil }
                status
                if !hasMarked, drawing != nil, started == nil, !isChecking {
                    Text("Tap a word to highlight, underline or make it bold.")
                        .font(.callout)
                        .foregroundStyle(.secondary)
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
            }
            .padding(.horizontal)
            .padding(.vertical, 12)
            // Leaves the page readable above a sheet.
            .padding(.bottom, isChoosingPen ? 420 : isChoosingHand ? HandSheet.height - 30 : isChoosingPaper ? PapersSheet.height - 30 : 0)
        }
    }

    /// Short notes are written at a natural speed; long pages never take more than 16 seconds.
    private func pace(_ page: Page) -> Double { max(2.2, page.duration / 16) }

    @ViewBuilder private var status: some View {
        Group {
            if isChecking {
                HStack(spacing: 10) {
                    ProgressView()
                    Text("Checking the spelling…")
                }
            } else {
                switch note {
                case .correct:
                    Label(letter.blocks.contains { if case .formula = $0 { true } else { false } }
                          ? "Every word reads back correctly. Check formulas yourself." : "Every word reads back correctly.",
                          systemImage: "checkmark.circle")
                case .unchecked:
                    Label("The spelling check couldn’t run.", systemImage: "questionmark.circle")
                case .hardToRead(let words):
                    Label("Hard to read: \(words.prefix(6).formatted(.list(type: .and))). Try a neater setting, or write it again.",
                          systemImage: "exclamationmark.circle")
                case .leftOut(let characters):
                    Label("Left out, because the pen can’t write them: \(characters.prefix(8).map(String.init).joined(separator: " "))",
                          systemImage: "exclamationmark.circle")
                case nil:
                    EmptyView()
                }
            }
        }
        .font(.callout)
        .foregroundStyle(.secondary)
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    @ViewBuilder private var bar: some View {
        Group {
            if let selection {
                MarksBar(marks: letter.marks, words: selection, toggle: toggle, rewrite: rewriteSelection)
            } else {
                tools
            }
        }
        .padding(.horizontal, Brand.Space.inset)
        .padding(.vertical, Brand.Space.pair)
        .animation(reduceMotion ? Brand.Motion.reduced : Brand.Motion.change, value: selection == nil)
        .animation(reduceMotion ? Brand.Motion.reduced : Brand.Motion.change, value: letter.markData)
    }

    private var tools: some View {
        ToolBar {
            Button {
                job?.cancel()
                started = nil
                wordsBefore = words
                isEditing = true
            } label: { ToolLabel(name: "Text", icon: .Icons.text) }
                .accessibilityHint("Changes the text")
            Button { isChoosingHand = true } label: { ToolLabel(name: "Hand", icon: .Icons.hand) }
                .accessibilityHint("Chooses a handwriting")
            Button { isChoosingPaper = true } label: { ToolLabel(name: "Paper", icon: .Icons.paper) }
                .accessibilityHint("Chooses a paper")
            Button { isChoosingPen = true } label: { ToolLabel(name: "Pen", icon: .Icons.pen) }
                .accessibilityHint("Chooses pen and ink")
            Button {
                letter.seed += 1
                write()
            } label: { ToolLabel(name: "Rewrite", icon: .Icons.rewrite) }
                .accessibilityHint("Writes the page again")
        }
        .buttonStyle(ToolStyle())
    }

    // MARK: Marks

    /// Keeps the marks on their words after typing.
    private func moveMarks() {
        letter.marks = letter.marks.moved(from: wordsBefore, to: words)
        wordsBefore = words
    }

    private var words: [String] { letter.blocks.words }

    private func tapped(_ point: CGPoint, scale: Double) {
        // A tap while the page is being written only shows the finished page.
        guard started == nil else { started = nil; return }
        guard let drawing, !isChecking else { return }
        isChoosingPen = false
        isChoosingHand = false
        isChoosingPaper = false
        let word = WordSelection.word(at: point, in: drawing.boxes, scale: scale)
        selection = word.map { $0...$0 }
    }

    /// VoiceOver goes through the words one by one.
    private func chooseNext(_ step: Int) {
        guard let boxes = drawing?.boxes, !boxes.isEmpty, !isChecking else { return }
        started = nil
        let now = selection.flatMap { chosen in boxes.firstIndex { $0.word == chosen.lowerBound } }
        let next = now.map { min(max($0 + step, 0), boxes.count - 1) } ?? 0
        selection = boxes[next].word...boxes[next].word
    }

    private var spokenPage: String {
        guard let selection, let page = drawing?.page, page.words.indices.contains(selection.upperBound) else { return letter.text }
        var parts = [page.words[selection].joined(separator: " ")]
        if let color = letter.marks.highlighter(on: selection) { parts.append(String(localized: "highlighted, \(color.rawValue)")) }
        if letter.marks.cover(selection, with: .underline) { parts.append(String(localized: "underlined")) }
        if letter.marks.cover(selection, with: .bold) { parts.append(String(localized: "bold")) }
        return parts.joined(separator: ", ")
    }

    private func toggle(_ kind: Mark.Kind) {
        guard let selection else { return }
        letter.marks.toggle(kind, on: selection)
        hasMarked = true
        redrawMarks()
    }

    private func rewriteSelection() {
        guard let selection else { return }
        for word in selection { letter.attempts[word, default: 0] += 1 }
        // The new writing has not been read back.
        note = nil
        redrawMarks()
    }

    /// Only what changed is drawn again, so this feels like marking the page by hand.
    private func redrawMarks() {
        save()
        job?.cancel()
        job = Task {
            let old = drawing?.page
            let new = await makeDrawing(after: old)
            guard !Task.isCancelled else { return }
            drawing = new
            guard !reduceMotion, new.markTime > 0 else { markingSince = nil; return }
            markingSince = .now
            try? await Task.sleep(for: .seconds(new.markTime / Self.markPace(new)))
            if !Task.isCancelled { markingSince = nil }
        }
    }

    /// However much is marked, it takes at most 0.6 seconds.
    private static func markPace(_ drawing: PageDrawing) -> Double { max(1, drawing.markTime / 0.6) }

    private func makeDrawing(after old: Page? = nil) async -> PageDrawing {
        await PageDrawing.make(letter.blocks, hand: await hands.hand(letter.hand), style: letter.style, marks: letter.marks,
                               seed: letter.seed, attempts: letter.attempts, nib: letter.pen.nib, after: old)
    }

    // MARK: Writing

    private func choose(_ hand: HandChoice) {
        guard hand != letter.hand else { return }
        letter.hand = hand
        write()
    }

    private func choose(_ paper: Paper) {
        guard paper != letter.paper else { return }
        let old = letter.style
        letter.paperID = paper.id
        // Most papers only change what lies under the ink. Borders and lines also move the writing.
        if letter.style == old { save() } else { save(); redraw(thenCheck: true) }
    }

    /// The checked page for what is typed and chosen now. Asking again costs nothing.
    @discardableResult
    private func prepare() -> Task<CheckedWriter.Result, Never> {
        let key = Prepared.Key(blocks: letter.blocks, hand: letter.hand, style: letter.style, seed: letter.seed, revision: hands.revision)
        if let prepared, prepared.key == key, !prepared.result.isCancelled { return prepared.result }
        prepared?.result.cancel()
        let writer = CheckedWriter(composer: Composer(style: letter.style), rounds: 4)
        let result = Task {
            let checked = await writer.write(key.blocks, in: await hands.hand(key.hand), seed: UInt64(bitPattern: Int64(key.seed)))
            if prepared?.key == key { prepared?.isReady = true }
            return checked
        }
        prepared = Prepared(key: key, result: result)
        return result
    }

    /// Writes the page from the start, checks it, and plays it stroke by stroke.
    private func write() {
        job?.cancel()
        started = nil
        markingSince = nil
        selection = nil
        note = nil
        isChecking = true
        isCheckingBehind = false
        job = Task {
            prepare()
            for _ in 0..<12 where prepared?.isReady != true { try? await Task.sleep(for: .seconds(0.05)) }
            guard !Task.isCancelled else { return }
            if prepared?.isReady == true {
                await check()
                guard !Task.isCancelled else { return }
                isChecking = false
                await play()
            } else {
                // Checking a long page takes a while. The pen does not wait for it, and unclear words are written again at the end.
                letter.attempts = [:]
                let new = await makeDrawing()
                guard !Task.isCancelled else { return }
                drawing = new
                isCheckingBehind = true
                await play()
                guard !Task.isCancelled else { return }
                await check()
                if !Task.isCancelled { isChecking = false }
            }
        }
    }

    private func play() async {
        guard !reduceMotion, let page = drawing?.page else { return }
        started = .now
        let end = Date.now + page.duration / pace(page)
        // A tap shows the finished page at once.
        while started != nil, .now < end, !Task.isCancelled { try? await Task.sleep(for: .seconds(min(0.1, max(0.01, end.timeIntervalSinceNow)))) }
        if !Task.isCancelled { started = nil }
    }

    /// Draws the page as it was saved. After a change of neatness it is checked again quietly.
    private func redraw(thenCheck: Bool = false) {
        guard !isEditing, letter.hasText else { return }
        job?.cancel()
        started = nil
        isChecking = false
        job = Task {
            let new = await makeDrawing()
            guard !Task.isCancelled else { return }
            drawing = new
            guard thenCheck else { return }
            note = nil
            try? await Task.sleep(for: .seconds(0.5))
            if !Task.isCancelled { await check() }
        }
    }

    private func check() async {
        let result = await prepare().value
        guard !Task.isCancelled else { return }
        letter.attempts = result.attempts
        // The marks go on afterwards: they never move the writing.
        let new = await makeDrawing()
        guard !Task.isCancelled else { return }
        save()
        drawing = new
        if !result.page.missing.isEmpty {
            note = .leftOut(result.page.missing)
        } else if !result.wasChecked {
            note = .unchecked
        } else if result.misread.isEmpty {
            note = .correct
        } else {
            note = .hardToRead(result.misread.map { result.page.words[$0].trimmingCharacters(in: .punctuationCharacters) })
        }
    }
}
