import HandwritingEngine
import SwiftData
import SwiftUI

/// One page: type the words, then watch them being written.
struct LetterView: View {
    @Bindable var letter: Letter
    var start = PageStart.text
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
    /// A long file was added, and this page is written smaller because of it.
    @State private var wasMadeSmaller = false
    /// How many sheets it would have with the usual writing. Said once.
    @State private var sheetsBefore: Int?
    @State private var job: Task<Void, Never>?
    @State private var selection: ClosedRange<Int>?
    @State private var markingSince: Date?
    /// The words before the text was changed, so that marks can follow them.
    @State private var wordsBefore: [String] = []
    @AppStorage("hasMarked") private var hasMarked = false
    @State private var isChoosing = false
    @State private var look = Look.hand
    @State private var isSharing = false
    /// The names are asked for once the share sheet has gone.
    @State private var wantsCards = false
    @State private var isMakingCards = false
    @State private var prepared: Prepared?
    /// How the page was before each change, the latest last, and how it is now.
    @State private var history: [Letter.Version] = []
    @State private var known: Letter.Version?
    /// When the last change was one that goes on: a pull of the slider, or a finger in the color picker.
    @State private var pulled: Date?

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
            if isEditing {
                PageEditor(letter: letter, drawing: drawing, start: start, isChoosing: isChoosing, marks: { letter.marks.moved(from: wordsBefore, to: words) },
                           prepare: { prepare() }, name: { typedTitle = $0 }, openLook: open, madeSmaller: { wasMadeSmaller = true },
                           finish: finishTyping)
            } else { page }
        }
        .deskBackground()
        .navigationTitle(!letter.hasText ? "New letter" : isEditing ? typedTitle ?? letter.title : letter.title)
        // The page begins with the name already.
        .toolbar { ToolbarItem(placement: .principal) { Text(verbatim: "").accessibilityHidden(true) } }
        .toolbarBackground(.hidden, for: .navigationBar)
        .navigationBarTitleDisplayMode(.inline)
        .safeAreaInset(edge: .bottom) { if !isEditing && !isChoosing { bar } }
        .sensoryFeedback(.selection, trigger: selection) { _, new in new != nil }
        .toolbar {
            if !isEditing {
                if !history.isEmpty {
                    ToolbarItem(placement: .topBarTrailing) {
                        Button("Undo", systemImage: "arrow.uturn.backward", action: undo)
                    }
                    if #available(iOS 26, *) { ToolbarSpacer(.fixed, placement: .topBarTrailing) }
                }
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Send") {
                        selection = nil
                        closePanels()
                        isSharing = true
                    }
                    .fontWeight(.semibold)
                    .buttonStyle(.borderedProminent)
                    .buttonBorderShape(.capsule)
                    .accessibilityHint("As a film, a picture or on paper")
                    .disabled(drawing == nil || isChecking && !isCheckingBehind)
                }
            }
        }
        .fullScreenCover(isPresented: $isSharing, onDismiss: {
            if wantsCards { wantsCards = false; isMakingCards = true }
        }) {
            if let drawing {
                SendView(letter: letter, drawing: drawing) {
                    wantsCards = true
                    isSharing = false
                }
            }
        }
        .fullScreenCover(isPresented: $isMakingCards) { CardsView(letter: letter) }
        .sheet(isPresented: $isChoosing) { LookSheet(letter: letter, look: $look, sheets: isEditing ? nil : drawing?.page.written.count, chooseHand: choose, choosePaper: choose) }
        .onAppear {
            if known == nil { known = letter.version }
            guard drawing == nil, !isEditing else { return }
            // A ready text is not written yet.
            if letter.hasText, letter.modelContext != nil { redraw() } else { isEditing = true }
        }
        .onDisappear { job?.cancel(); prepared?.result.cancel(); save() }
        .onChange(of: letter.ink) { remember(); save() }
        .onChange(of: letter.pen) { remember(); save(); redraw() }
        .onChange(of: letter.size) { if remember() { save(); redraw(thenCheck: true) } }
        .onChange(of: letter.writing) { sheetsBefore = nil; if remember() { save(); redraw(thenCheck: true) } }
        .onChange(of: letter.neatness) { if remember() { save(); redraw(thenCheck: true) } }
        .onChange(of: scenePhase) { if scenePhase != .active { save() } }
        .onChange(of: hands.revision) { if letter.hand == .mine, !isEditing { redraw(thenCheck: true) } }
    }

    // MARK: Typing

    private func finishTyping(written: PageDrawing?) {
        isEditing = false
        drawing = written
        moveMarks()
        letter.lastWritten = .now
        if letter.modelContext == nil { context.insert(letter); known = letter.version } else { remember() }
        save()
        if wasMadeSmaller { wasMadeSmaller = false; countSheets() }
        // What was written while typing only has to be read back.
        if written != nil { redraw(thenCheck: true) } else { write() }
    }

    private func countSheets() {
        guard letter.writing == .small else { return }
        Task {
            let before = await PageDrawing.sheets(for: letter.blocks, hand: await hands.hand(letter.hand), style: letter.style(writing: .large))
            if !isEditing, letter.writing == .small { sheetsBefore = before }
        }
    }

    /// SwiftData also saves by itself, but only now and then, and a page closed before that would lose changes.
    private func save() {
        if isEditing { moveMarks() }
        if letter.modelContext != nil { try? context.save() }
    }

    // MARK: The written page

    private var page: some View {
        PageScroll(paper: letter.paper, size: letter.size, page: drawing?.page, below: isChoosing ? Panel.height - 30 : 0) { scale in
            TimelineView(.animation(paused: started == nil && markingSince == nil)) { timeline in
                ZStack {
                    if let drawing {
                        PageInk(drawing: drawing, ink: letter.ink, paper: letter.paper,
                                time: started.map { timeline.date.timeIntervalSince($0) * drawing.page.pace },
                                marking: markingSince.map { timeline.date.timeIntervalSince($0) * Self.markPace(drawing) })
                    }
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
            ZStack {
                Color.clear
                if let drawing, started == nil, !isChecking {
                    WordSelection(boxes: drawing.boxes, scale: scale, words: $selection)
                }
            }
            .contentShape(.rect)
            // On the whole page, so that a word beside a handle can be tapped too.
            .onTapGesture { tapped($0, scale: scale) }
            .coordinateSpace(.named(WordSelection.space))
            .accessibilityElement()
            .accessibilityLabel("Your page")
            .accessibilityValue(spokenPage)
            .accessibilityHint("Swipe up or down to choose a word")
            .accessibilityAdjustableAction { chooseNext($0 == .increment ? 1 : -1) }
            .accessibilityAction(.escape) { selection = nil }
        }
    }

    @ViewBuilder private var status: some View {
        Group {
            if isChecking {
                HStack(spacing: 10) {
                    ProgressView()
                    Text("Checking the spelling…")
                }
            } else {
                switch note {
                case .unchecked:
                    Label("The spelling check couldn’t run.", systemImage: "questionmark.circle")
                case .hardToRead(let words):
                    Label("Hard to read: \(words.prefix(6).formatted(.list(type: .and))). Try a neater setting, or write it again.",
                          systemImage: "exclamationmark.circle")
                case .leftOut(let characters):
                    Label("Left out, because the pen can’t write them: \(characters.prefix(8).map(String.init).joined(separator: " "))",
                          systemImage: "exclamationmark.circle")
                case .correct, nil:
                    EmptyView()
                }
            }
        }
        .font(.footnote)
        .foregroundStyle(Brand.Colors.text)
        .padding(.horizontal, Brand.Space.inset)
        .padding(.vertical, Brand.Space.pair)
        .floating(in: .rect(cornerRadius: Brand.Radius.tile))
    }

    @ViewBuilder private var bar: some View {
        VStack(spacing: Brand.Space.pair) {
            // Words that are all fine need no message.
            if isChecking && !isCheckingBehind || (note != nil && note != .correct) {
                status
            } else if let sheetsBefore, let now = drawing?.page.written.count, now < sheetsBefore, selection == nil {
                smaller(now, instead: sheetsBefore)
            } else if !hasMarked, selection == nil, drawing != nil, started == nil, !isChecking {
                Text("Tap a word to highlight it, color it or underline it.")
                    .font(.footnote)
                    .foregroundStyle(Brand.Colors.text)
                    .padding(.horizontal, Brand.Space.inset)
                    .padding(.vertical, Brand.Space.pair)
                    .floating(in: .rect(cornerRadius: Brand.Radius.tile))
            }
            if let selection {
                MarksBar(marks: letter.marks, words: selection, pageInk: letter.ink, toggle: toggle, rewrite: rewriteSelection)
            } else {
                tools
            }
        }
        .padding(.horizontal, Brand.Space.inset)
        .padding(.vertical, Brand.Space.pair)
        .animation(reduceMotion ? Brand.Motion.reduced : Brand.Motion.change, value: selection == nil)
        .animation(reduceMotion ? Brand.Motion.reduced : Brand.Motion.change, value: letter.markData)
    }

    private func smaller(_ now: Int, instead before: Int) -> some View {
        HStack(spacing: Brand.Space.item) {
            Text("Written smaller:\n^[\(now) sheet](inflect: true) instead of \(before)")
                .font(.footnote)
                .foregroundStyle(Brand.Colors.text)
                .frame(maxWidth: .infinity, alignment: .leading)
            Button("Make larger") { letter.writing = .large }
                .fontWeight(.semibold)
                .buttonStyle(.borderedProminent)
                .buttonBorderShape(.capsule)
        }
        .padding(.leading, Brand.Space.inset)
        .padding(.trailing, Brand.Space.pair)
        .padding(.vertical, Brand.Space.pair)
        .floating(in: .rect(cornerRadius: Brand.Radius.card))
    }

    private func closePanels() { isChoosing = false }

    private func open(_ look: Look) {
        self.look = look
        isChoosing = true
    }

    private var tools: some View {
        ToolBar {
            Button {
                job?.cancel()
                started = nil
                wordsBefore = words
                sheetsBefore = nil
                isEditing = true
            } label: { ToolLabel(name: "Text", symbol: "character.cursor.ibeam") }
                .accessibilityHint("Changes the text")
            LookTools(letter: letter, open: open)
            Button {
                letter.seed += 1
                remember()
                write()
            } label: { ToolLabel(name: "Rewrite", symbol: "arrow.clockwise") }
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
        closePanels()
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
        if let ink = letter.marks.ink(on: selection).flatMap(InkColor.init) { parts.append(ink.name) }
        if letter.marks.cover(selection, with: .underline) { parts.append(String(localized: "underlined")) }
        if letter.marks.cover(selection, with: .bold) { parts.append(String(localized: "bold")) }
        if letter.marks.cover(selection, with: .crossOut) { parts.append(String(localized: "crossed out")) }
        return parts.joined(separator: ", ")
    }

    private func toggle(_ kind: Mark.Kind) {
        guard let selection else { return }
        letter.marks.toggle(kind, on: selection)
        remember()
        hasMarked = true
        redrawMarks()
    }

    private func rewriteSelection() {
        guard let selection else { return }
        for word in selection { letter.attempts[word, default: 0] += 1 }
        remember()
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

    // MARK: Undo

    /// Keeps the page as it was before the change that was just made. Returns false when nothing is new, as after undoing.
    @discardableResult
    private func remember() -> Bool {
        // What is being typed becomes one change when it is done.
        guard !isEditing else { return false }
        let now = letter.version
        guard let before = known, before != now else { return false }
        known = now
        // One pull of the slider is one change.
        let isPull = now.differsOnlyInNeatness(from: before) || now.differsOnlyInOwnInk(from: before)
        let isSamePull = isPull && pulled.map { Date.now.timeIntervalSince($0) < 1.5 } == true
        pulled = isPull ? .now : nil
        if !isSamePull { history = history.suffix(49) + [before] }
        return true
    }

    private func undo() {
        guard let before = history.popLast() else { return }
        let onlyMarks = before.hasSameWriting(as: letter.version)
        known = before
        pulled = nil
        letter.version = before
        wordsBefore = words
        // What was said about the page may not be true of this one.
        note = nil
        if onlyMarks, !isChecking {
            redrawMarks()
        } else {
            selection = nil
            save()
            redraw()
        }
    }

    /// The spelling check chooses these, so they are not a change to undo.
    private func setAttempts(_ attempts: [Int: Int]) {
        letter.attempts = attempts
        known?.attempts = attempts
    }

    // MARK: Writing

    private func choose(_ hand: HandChoice) {
        guard hand != letter.hand else { return }
        letter.hand = hand
        remember()
        if !isEditing { write() }
    }

    private func choose(_ paper: Paper) {
        guard paper != letter.paper else { return }
        let old = letter.style
        letter.paperID = paper.id
        remember()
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
                setAttempts([:])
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
        let end = Date.now + page.duration / page.pace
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
        setAttempts(result.attempts)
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
