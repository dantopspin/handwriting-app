import HandwritingEngine
import SwiftData
import SwiftUI

/// One page: type the words, then watch them being written.
struct LetterView: View {
    @Bindable var letter: Letter
    var start = PageStart.text
    /// Opens with the keyboard, although it is written already.
    var isChanging = false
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
    /// The words and marks before the text was changed, so that the marks can follow their words.
    @State private var before: (words: [String], marks: [Mark]) = ([], [])
    @AppStorage("hasMarked") private var hasMarked = false
    @State private var isChoosing = false
    @State private var look = Look.hand
    /// The whole window, also where the keyboard lies.
    @State private var area = Room.window
    @State private var isKeyboardUp = false
    /// The keyboard is for the page, and not for a name that is asked for.
    @State private var isTyping = false
    @State private var isStyling = false
    @State private var sight = PageSight()
    @State private var isSharing = false
    /// "Send" was tapped while the page was still being drawn with the last change.
    @State private var isWaitingToSend = false
    /// What the drawing on screen was made from.
    @State private var drawn: Letter.Source?
    /// The names are asked for once the share sheet has gone.
    @State private var wantsCards = false
    @State private var isMakingCards = false
    @State private var prepared: Prepared?
    /// How the page was before each change, the latest last, and how it is now.
    @State private var history: [Letter.Version] = []
    @State private var known: Letter.Version?
    /// What a new letter began with, until it is done for the first time.
    @State private var firstBlocks: [Block]?
    /// When the last change was one that goes on: a pull of the slider, or a finger in the color picker.
    @State private var pulled: Date?

    /// A page checked ahead of time, while the user is still typing.
    private struct Prepared {
        struct Key: Equatable {
            var blocks: [Block], hand: HandChoice, handVersion: String, style: PageStyle, seed: Int
        }
        var key: Key
        var result: Task<CheckedWriter.Result, Never>
        var isReady = false
    }

    private enum Note: Equatable {
        case correct, unchecked, anotherHand
        case hardToRead([String])
        case leftOut([Character])
    }

    private var room: Room { Room(area) }
    /// On an iPad the panel is there unless the keys need its place.
    private var hasPanel: Bool { room != .narrow && !(isEditing && (isKeyboardUp && isTyping || isStyling)) }

    var body: some View {
        Group {
            if isEditing {
                PageEditor(letter: letter, drawing: drawing, start: start, isChoosing: isChoosing, room: room, hasPanel: hasPanel, changed: { typing, styling in
                               guard Room.isPossible else { return }
                               withAnimation(Brand.Motion.change) { (isTyping, isStyling) = (typing, styling) }
                           },
                           marks: { movedMarks },
                           prepare: { prepare() }, paused: save, name: { typedTitle = $0 }, openLook: open, madeSmaller: { wasMadeSmaller = true },
                           finish: finishTyping)
            } else { page }
        }
        .safeAreaInset(edge: .trailing, spacing: 0) { if hasPanel, room == .side { panel.transition(.move(edge: .trailing)) } }
        .safeAreaInset(edge: .bottom, spacing: 0) { if hasPanel, room == .below { panel.transition(.move(edge: .bottom)) } }
        .deskBackground()
        .background { WindowReader { area = $0 } }
        .modifier(KeyboardWatch(isUp: $isKeyboardUp))
        .onChange(of: room) { if room != .narrow { closePanels() } }
        .navigationTitle(!letter.hasText ? "New letter" : isEditing ? typedTitle ?? letter.title : letter.title)
        // The page begins with the name already.
        .toolbar { if !isEditing || room != .side { ToolbarItem(placement: .principal) { Text(verbatim: "").accessibilityHidden(true) } } }
        .toolbarBackground(.hidden, for: .navigationBar)
        .navigationBarTitleDisplayMode(.inline)
        .safeAreaInset(edge: .bottom) { if !isEditing && !isChoosing && room == .narrow { bar } }
        .sensoryFeedback(.selection, trigger: selection) { _, new in new != nil }
        .toolbar {
            if !isEditing {
                if !history.isEmpty {
                    ToolbarItem(placement: .topBarTrailing) {
                        Button("Undo", systemImage: "arrow.uturn.backward", action: undo)
                    }
                    if #available(iOS 26, *) { ToolbarSpacer(.fixed, placement: .topBarTrailing) }
                }
                if room != .narrow {
                    ToolbarItem(placement: .topBarTrailing) {
                        // A bar shows a label as its picture alone.
                        HStack(spacing: Brand.Space.inset) {
                            Button(action: editText) { HStack(spacing: Brand.Space.bind) { Image(systemName: "character.cursor.ibeam").accessibilityHidden(true); Text("Text") } }
                                .accessibilityHint("Changes the text")
                            Button(action: writeAgain) { HStack(spacing: Brand.Space.bind) { Image(systemName: "arrow.clockwise").accessibilityHidden(true); Text("Rewrite") } }
                                .accessibilityHint("Writes the page again")
                        }
                        .padding(.horizontal, Brand.Space.pair)
                    }
                    if #available(iOS 26, *) { ToolbarSpacer(.fixed, placement: .topBarTrailing) }
                }
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Send") {
                        selection = nil
                        closePanels()
                        isWaitingToSend = true
                    }
                    .fontWeight(.semibold)
                    .buttonStyle(.borderedProminent)
                    .buttonBorderShape(.capsule)
                    .accessibilityHint("As a film, a picture or on paper")
                    .disabled(drawing == nil || isWaitingToSend || isChecking && !isCheckingBehind)
                }
            }
        }
        // Only what is on screen is sent.
        .onChange(of: isWaitingToSend && drawn == letter.source) { _, isReady in
            if isReady { (isWaitingToSend, isSharing) = (false, true) }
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
            if known == nil {
                known = letter.version
                if letter.modelContext == nil { firstBlocks = letter.blocks }
            }
            guard drawing == nil, !isEditing else { return }
            // A ready text is not written yet.
            if isChanging { editText() } else if letter.hasText, letter.modelContext != nil { redraw() } else { isEditing = true }
        }
        .penSound(drawing, since: started)
        .onDisappear { job?.cancel(); prepared?.result.cancel(); leave() }
        .onChange(of: letter.ink) { remember(); save() }
        .onChange(of: letter.pen) { remember(); save(); redraw() }
        .onChange(of: letter.size) { if remember() { save(); redraw(thenCheck: true) } }
        .onChange(of: letter.fit) { sheetsBefore = nil; if remember() { save(); redraw(thenCheck: true) } }
        .onChange(of: scenePhase) { if scenePhase != .active { save() } }
    }

    // MARK: Typing

    private func finishTyping(written: PageDrawing?) {
        isEditing = false
        drawing = written
        drawn = nil
        letter.marks = movedMarks
        letter.lastWritten = .now
        if letter.modelContext == nil { context.insert(letter) }
        if firstBlocks != nil { firstBlocks = nil; known = letter.version } else { remember() }
        save()
        if wasMadeSmaller { wasMadeSmaller = false; countSheets() }
        // What was written while typing only has to be read back.
        if written != nil { redraw(thenCheck: true) } else { write() }
    }

    private func countSheets() {
        guard letter.writing == .small else { return }
        var fit = letter.fit
        fit.writing = .large
        let large = letter.paper.style(fit, size: letter.size)
        Task {
            let before = await PageDrawing.sheets(for: letter.blocks, hand: await hands.hand(of: letter), style: large)
            if !isEditing, letter.writing == .small { sheetsBefore = before }
        }
    }

    private func save() {
        if isEditing { letter.marks = movedMarks }
        // A new letter is kept while it is still being typed, but not a ready text nobody changed.
        if isEditing, letter.modelContext == nil, letter.hasText, letter.blocks != firstBlocks {
            letter.lastWritten = .now
            context.insert(letter)
        }
        if letter.modelContext != nil { context.keep() }
    }

    private func leave() {
        // It was kept during a pause, and then everything was taken out again.
        if isEditing, let firstBlocks, letter.modelContext != nil, !letter.hasText || letter.blocks == firstBlocks {
            context.delete(letter)
            context.keep()
        } else { save() }
    }

    // MARK: The written page

    private var page: some View {
        PageScroll(paper: letter.paper, size: letter.size, page: drawing?.page, below: isChoosing ? Panel.height - 30 : 0, showsWhole: room != .narrow, sight: sight) { scale in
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
            if room != .narrow, started == nil, !isChecking, let selection, let drawing { marksAtWord(selection, in: drawing, scale: scale) }
        }
    }

    @ViewBuilder private var status: some View {
        Group {
            if isChecking && !isCheckingBehind {
                HStack(spacing: 10) {
                    ProgressView()
                    Text("Checking the spelling…")
                }
            } else {
                switch note {
                case .unchecked:
                    Label(words.count > CheckedWriter.mostWords ? "Too long for the spelling check." : "The spelling check couldn’t run.", systemImage: "questionmark.circle")
                case .hardToRead(let words):
                    Label("Hard to read: \(words.prefix(6).formatted(.list(type: .and))). Try a neater setting, or write it again.",
                          systemImage: "exclamationmark.circle")
                case .leftOut(let characters):
                    Label("Left out, because the pen can’t write them: \(characters.prefix(8).map(String.init).joined(separator: " "))",
                          systemImage: "exclamationmark.circle")
                case .anotherHand:
                    Label("The handwriting of this letter can’t be found, so another one stands in. Rewrite keeps it that way.", systemImage: "exclamationmark.circle")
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

    /// On an iPad the tools for words open right under them, or above where there is no room below.
    private func marksAtWord(_ words: ClosedRange<Int>, in drawing: PageDrawing, scale: Double) -> some View {
        let frames = drawing.boxes.filter { words.contains($0.word) }.map(\.frame)
        let chosen = frames.dropFirst().reduce(frames.first ?? .zero) { $0.union($1) }
        // Clear of the handles, and with a row of colors open.
        let gap = Double(Brand.Space.group), height = 152.0, width = min(396, 1000 * scale)
        let top = chosen.minY * scale - gap, bottom = chosen.maxY * scale + gap
        let end = min((drawing.page.papers.last.map { $0.top + $0.height } ?? 0) * scale, sight.seen.upperBound)
        let isAbove = bottom + height > end && top - height > sight.seen.lowerBound
        let left = min(max(0, chosen.midX * scale - width / 2), 1000 * scale - width)
        return MarksBar(marks: letter.marks, words: words, pageInk: letter.ink, toggle: toggle, rewrite: rewriteSelection)
            .padding(Brand.Space.pair)
            .background { RoundedRectangle(cornerRadius: Brand.Radius.sheet + Brand.Space.pair).fill(Brand.Colors.surface).brandDepth(.control) }
            .frame(width: width)
            .frame(height: height, alignment: isAbove ? .bottom : .top)
            .offset(x: left, y: isAbove ? top - height : bottom)
            .transition(.opacity)
            .animation(reduceMotion ? Brand.Motion.reduced : Brand.Motion.change, value: letter.markData)
    }

    private var panel: some View {
        LookPanel(room: room, letter: letter, look: $look, sheets: isEditing ? nil : drawing?.page.written.count, chooseHand: choose, choosePaper: choose) {
            if !isEditing { message }
        }
    }

    /// What there is to say about the page.
    @ViewBuilder private var message: some View {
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
    }

    private var bar: some View {
        VStack(spacing: Brand.Space.pair) {
            message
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
        if room == .narrow { isChoosing = true }
    }

    private func editText() {
        job?.cancel()
        started = nil
        before = (words, letter.marks)
        isWaitingToSend = false
        sheetsBefore = nil
        isEditing = true
    }

    private func writeAgain() {
        letter.seed += 1
        // A handwriting that was deleted stays with the letters written in it.
        if letter.hand != .mine || hands.isReady || drawing?.isInAnotherHand == true { letter.take(letter.hand, from: hands) }
        remember()
        write()
    }

    private var tools: some View {
        ToolBar {
            Button(action: editText) { ToolLabel(name: "Text", symbol: "character.cursor.ibeam") }
                .accessibilityHint("Changes the text")
            LookTools(letter: letter, open: open)
            Button(action: writeAgain) { ToolLabel(name: "Rewrite", symbol: "arrow.clockwise") }
                .accessibilityHint("Writes the page again")
        }
        .buttonStyle(ToolStyle())
    }

    // MARK: Marks

    /// Keeps the marks on their words after typing.
    private var movedMarks: [Mark] { before.marks.moved(from: before.words, to: words) }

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
        // A long word may have two boxes.
        guard let boxes = drawing?.boxes, !boxes.isEmpty, !isChecking else { return }
        let words = boxes.map(\.word).reduce(into: [Int]()) { if $0.last != $1 { $0.append($1) } }
        started = nil
        let now = selection.flatMap { chosen in words.firstIndex(of: chosen.lowerBound) }
        let next = now.map { min(max($0 + step, 0), words.count - 1) } ?? 0
        selection = words[next]...words[next]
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
            guard let new = await draw(after: drawing?.page) else { return }
            guard !reduceMotion, new.markTime > 0 else { markingSince = nil; return }
            markingSince = .now
            try? await Task.sleep(for: .seconds(new.markTime / Self.markPace(new)))
            if !Task.isCancelled { markingSince = nil }
        }
    }

    /// However much is marked, it takes at most 0.6 seconds.
    private static func markPace(_ drawing: PageDrawing) -> Double { max(1, drawing.markTime / 0.6) }

    /// Puts the page on screen as the letter is now. Returns nil if it was told to stop.
    @discardableResult
    private func draw(after old: Page? = nil) async -> PageDrawing? {
        let source = letter.source, new = await letter.drawing(with: hands, after: old)
        guard !Task.isCancelled else { return nil }
        (drawing, drawn) = (new, source)
        // Said whenever the page is shown, and not only when it was just written.
        if new.isInAnotherHand { note = .anotherHand } else if !new.page.missing.isEmpty { note = .leftOut(new.page.missing) } else if note == .anotherHand { note = nil } else if case .leftOut = note { note = nil }
        return new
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
        let isPull = now.differsOnlyOnSlider(from: before) || now.differsOnlyInOwnInk(from: before)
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
        guard hands.isNew(hand, for: letter) else { return }
        letter.take(hand, from: hands)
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
        let key = Prepared.Key(blocks: letter.blocks, hand: letter.hand, handVersion: letter.handVersion, style: letter.style, seed: letter.seed)
        if let prepared, prepared.key == key, !prepared.result.isCancelled { return prepared.result }
        prepared?.result.cancel()
        let writer = CheckedWriter(composer: Composer(style: letter.style), rounds: 4)
        let result = Task {
            let checked = await writer.write(key.blocks, in: await hands.hand(key.hand, version: key.handVersion), seed: UInt64(bitPattern: Int64(key.seed)))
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
                guard await draw() != nil else { return }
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

    /// Draws the page as it was saved. After a change of how it is written, it is checked again quietly.
    private func redraw(thenCheck: Bool = false) {
        guard !isEditing, letter.hasText else { return }
        job?.cancel()
        started = nil
        isChecking = false
        job = Task {
            if thenCheck { note = nil }
            guard await draw() != nil, thenCheck else { return }
            try? await Task.sleep(for: .seconds(0.5))
            if !Task.isCancelled { await check() }
        }
    }

    private func check() async {
        let result = await prepare().value
        guard !Task.isCancelled else { return }
        setAttempts(result.attempts)
        // The marks go on afterwards: they never move the writing.
        guard await draw() != nil else { return }
        save()
        guard result.page.missing.isEmpty, drawing?.isInAnotherHand != true else { return }
        if !result.wasChecked {
            note = .unchecked
        } else if result.misread.isEmpty {
            note = .correct
        } else {
            note = .hardToRead(result.misread.map { result.page.words[$0].trimmingCharacters(in: .punctuationCharacters) })
        }
    }
}
