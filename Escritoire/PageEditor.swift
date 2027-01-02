import HandwritingEngine
import SwiftUI

/// How a new page begins.
enum PageStart: Hashable { case text, photo, file }

/// The page while it is being typed: in ink right away, or as text with formulas and tables between it.
struct PageEditor: View {
    @Bindable var letter: Letter
    let prepare: () -> Void
    /// Called after every pause in typing.
    let paused: () -> Void
    /// Told what the page is called after every change.
    let name: (String) -> Void
    /// Given the page when it is in ink already.
    let finish: (PageDrawing?) -> Void
    /// Opens the panel for hand, ink and paper.
    let openLook: (Look) -> Void
    /// Told when a long file made the writing smaller.
    let madeSmaller: () -> Void
    let marks: () -> [Mark]
    /// The page is also seen above that panel.
    let isChoosing: Bool
    let start: PageStart
    /// Where that panel is on an iPad, and whether it is open now.
    let room: Room
    let hasPanel: Bool
    /// Told when somebody starts or stops typing on the page, and opens or closes the panel for titles and lists.
    let changed: (_ isTyping: Bool, _ isStyling: Bool) -> Void

    @Environment(HandStore.self) private var hands
    @State private var live: LiveInk
    @State private var hasStarted = false
    @State private var parts: [PagePart]
    @State private var formula: UUID?
    /// What is chosen in each text, in characters.
    @State private var selections: [UUID: Range<Int>] = [:]
    /// The text somebody typed in last. New things go there.
    @State private var lastText: (id: UUID, offset: Int)?
    @State private var isAdding = false
    @State private var added: UUID?
    @State private var cell: CellPlace?
    /// The formula or table somebody was in when they asked to add something.
    @State private var place: UUID?
    @State private var focus: UUID?
    /// The panel for titles and lists lies where the keyboard was.
    @State private var isStyling = false
    /// What was asked for on the "Add" sheet. It opens when that sheet has gone.
    @State private var next: AddSheet.Choice?
    @State private var isChoosingFile = false
    @State private var isChoosingText = false
    /// The page then scrolls as a whole, so that it can move to a blank.
    @State private var hasReadyText: Bool
    @State private var blank: BlankPlace?

    private struct BlankPlace: Equatable { var id: UUID, share: Double, turn: Int }
    @State private var isAskingAboutBlanks = false
    @State private var isReadingPhoto = false
    @State private var reading: Task<Void, Never>?
    @State private var notice: Notice?
    @State private var dictation: Dictation?
    /// The words around what is being said, and the part they are in.
    @State private var said: (id: UUID, before: String, after: String)?

    private enum Notice: Identifiable {
        case problem(TextImport.Problem), shortened
        var id: String { "\(self)" }
        var title: LocalizedStringKey {
            switch self {
            case .problem(.locked): "This file has a password"
            case .problem(.empty): "No words found"
            case .problem(.unreadable): "This file can’t be read"
            case .shortened: "Only the first part was added"
            }
        }
        var message: LocalizedStringKey {
            switch self {
            case .problem(.locked): "Save a copy without a password, then add that one."
            case .problem(.empty): "There are no words in this file."
            case .problem(.unreadable): "It may be damaged, or from a very old program. Save it as a PDF, then add that one."
            case .shortened: "A page holds about \(TextImport.mostWords) words. Add the rest to a new page."
            }
        }
    }

    init(letter: Letter, drawing: PageDrawing?, start: PageStart, isChoosing: Bool, room: Room = .narrow, hasPanel: Bool = false, changed: @escaping (_ isTyping: Bool, _ isStyling: Bool) -> Void = { _, _ in },
         marks: @escaping () -> [Mark], prepare: @escaping () -> Void, paused: @escaping () -> Void,
         name: @escaping (String) -> Void, openLook: @escaping (Look) -> Void, madeSmaller: @escaping () -> Void,
         finish: @escaping (PageDrawing?) -> Void) {
        self.start = start
        self.isChoosing = isChoosing
        self.room = room
        self.hasPanel = hasPanel
        self.changed = changed
        self.marks = marks
        self.openLook = openLook
        self.madeSmaller = madeSmaller
        _live = State(initialValue: LiveInk(drawing: drawing))
        self.letter = letter
        self.prepare = prepare
        self.paused = paused
        self.name = name
        _hasReadyText = State(initialValue: !ReadyText.ranges(in: letter.text).isEmpty)
        self.finish = finish
        _parts = State(initialValue: letter.parts)
    }

    /// A page of text alone is written while it is typed. Formulas, tables and blanks are filled in first.
    private var liveText: PagePart? {
        guard parts.count == 1, dictation == nil, !hasReadyText, let part = parts.first, part.isText else { return nil }
        return part
    }

    private var request: LiveInk.Request? {
        // Lines only move closer together once the typing is done.
        var style = letter.style
        style.tightFootroom = nil
        return liveText.map {
            LiveInk.Request(styled: $0.styled, hand: letter.hand, handVersion: letter.handVersion, style: style,
                            marks: marks(), seed: letter.seed, attempts: letter.attempts, nib: letter.pen.nib)
        }
    }

    private func writeLive() { if let request { live.show(request, hands: hands) } }

    private func livePage(_ part: PagePart) -> some View {
        PageScroll(paper: letter.paper, size: letter.size, page: live.drawing?.page, below: isChoosing ? Panel.height - 30 : 0, widest: room.typingWidth) { scale in
            if let drawing = live.drawing { PageInk(drawing: drawing, ink: letter.ink, paper: letter.paper).allowsHitTesting(false) }
            if part.text.isEmpty, part.lines == nil {
                // Paper stays light in Dark Mode, and so does this.
                Text(letter.occasion.prompt)
                    .foregroundStyle(Color(hex: 0x63636A))
                    .padding(.leading, (letter.style.margin + letter.style.indent) * scale + Brand.Space.pair)
                    .padding(.top, letter.style.headroom * scale + Brand.Space.pair)
                    .allowsHitTesting(false)
                    .accessibilityHidden(true)
            }
            text(part.id, scrolls: false, isInk: true)
        }
    }

    var body: some View {
        Group {
            if let part = liveText { livePage(part) } else { sheet }
        }
        .allowsHitTesting(dictation == nil && reading == nil)
        .onChange(of: request, initial: true) { writeLive() }
        .onAppear {
            guard !hasStarted else { return }
            hasStarted = true
            switch start {
            case .photo: isReadingPhoto = true
            case .file: isChoosingFile = true
            case .text: if blanks > 0 { fillNext() } else if let last = parts.last(where: \.isText) { focus = last.id }
            }
        }
        .onChange(of: isTyping, initial: true) { changed(isTyping, isStyling) }
        .onChange(of: isStyling) { changed(isTyping, isStyling) }
        .onChange(of: isAdding) { if !isAdding, room != .narrow { openAfterList() } }
        .onChange(of: isChoosing) { if isChoosing { closeKeyboard() } }
        .onChange(of: parts) {
            letter.parts = parts
            name(letter.title)
        }
        .onChange(of: focus) { if focus != nil { formula = nil; cell = nil } else { isStyling = false } }
        .onChange(of: cell) { if cell != nil { formula = nil } }
        .task(id: parts) { if (try? await Task.sleep(for: .seconds(1))) != nil { paused() } }
        .task(id: parts) {
            await CheckedWriter.warmUp()
            // Waits for a pause in typing, then checks the page before it is asked for. A long one is only checked when it is done.
            guard letter.hasText, blanks == 0, letter.blocks.words.count <= TextImport.mostWords, (try? await Task.sleep(for: .seconds(0.6))) != nil else { return }
            prepare()
        }
        .safeAreaInset(edge: .bottom) {
            if let dictation {
                DictationPanel(dictation: dictation, finish: { stopDictating() }, cancel: { stopDictating(keep: false) })
            } else {
                VStack(spacing: Brand.Space.bind) {
                    buttons
                    if isStyling, let (part, range) = styledPlace {
                        let line = part.styled.lines(in: range).lowerBound
                        StylePanel(kind: part.styled.kind(of: line), alignment: part.styled.style(of: line).alignment, size: part.styled.style(of: line).size,
                                   choose: { choose($0) }, resize: { resize($0) }, align: { align($0) }, close: { isStyling = false })
                            .transition(.move(edge: .bottom))
                    }
                }
            }
        }
        .onChange(of: dictation?.text) { _, text in
            if let text, let said, let index = parts.firstIndex(where: { $0.id == said.id }) {
                parts[index].text = Dictation.joined(said.before, text, said.after)
            }
        }
        .toolbar {
            if room == .side {
                ToolbarItem(placement: .principal) {
                    tools.frame(width: hasPanel ? 210 : 540).environment(\.toolsInTopBar, true)
                }
            }
            if liveText != nil {
                ToolbarItem(placement: .topBarTrailing) { Button("Done", action: write).fontWeight(.semibold).disabled(!letter.hasText || reading != nil) }
            } else if !isStyling, focus != nil || formula != nil || cell != nil { DoneItem(action: closeKeyboard) }
        }
        .onDisappear { reading?.cancel(); dictation?.stop() }
        .fileImporter(isPresented: $isChoosingFile, allowedContentTypes: TextImport.types) { result in
            if case .success(let url) = result { read(url) }
        }
        .sheet(isPresented: $isChoosingText) {
            ReadyTextSheet(occasion: letter.occasion, hand: letter.hand) { ready in
                hasReadyText = true
                add([.text(ready.text)])
                fillNext(from: nil)
            }
        }
        .alert(blanks == 1 ? "1 blank is still open" : "\(blanks) blanks are still open", isPresented: $isAskingAboutBlanks) {
            Button("Fill in") { fillNext(from: nil) }
            Button("Leave dots") {
                for index in parts.indices where parts[index].isText { parts[index].text = ReadyText.dotted(parts[index].text) }
                write()
            }
        } message: { Text("The pen can leave dots there, for you to fill in by hand.") }
        .fullScreenCover(isPresented: $isReadingPhoto) { PhotoReader { add($0) } }
        .alert(notice?.title ?? "", isPresented: Binding { notice != nil } set: { if !$0 { notice = nil } }, presenting: notice) { _ in
            Button("OK") {}
        } message: { Text($0.message) }
        .sheet(isPresented: Binding { isAdding && room == .narrow } set: { isAdding = $0 }, onDismiss: { if room == .narrow { open() } }) {
            AddSheet { added($0) }
        }
    }

    /// Typed words with formulas, tables or blanks between them.
    private var sheet: some View {
        ZStack(alignment: .topLeading) {
            // Typed words do not follow the print, so they get the bare sheet.
            PaperSheet(paper: letter.paper.plain, radius: Brand.Radius.swatch)
            Group {
                ScrollViewReader { reader in
                    ScrollView {
                        VStack(alignment: .leading, spacing: Brand.Space.item) {
                            ForEach(parts) { part in view(for: part).id(part.id) }
                        }
                        .padding(20)
                    }
                    .scrollBounceBehavior(.basedOnSize)
                    .onChange(of: cell) { show(cell, in: reader) }
                    // A blank halfway down its text comes to stand halfway down the page.
                    .onChange(of: blank) { _, blank in
                        guard let blank else { return }
                        Task {
                            try? await Task.sleep(for: .seconds(0.1))
                            withAnimation(Brand.Motion.change) { reader.scrollTo(blank.id, anchor: UnitPoint(x: 0, y: blank.share)) }
                        }
                    }
                    .onChange(of: dictation?.text) { if let said { reader.scrollTo(said.id, anchor: .bottom) } }
                    .onChange(of: parts.map(\.table.rows.count)) { show(cell, in: reader) }
                    // The keyboard has to be in place before it is known what still fits above it.
                    .onChange(of: added) { _, id in
                        Task {
                            try? await Task.sleep(for: .seconds(0.45))
                            if let id { withAnimation(Brand.Motion.change) { reader.scrollTo(id, anchor: .top) } }
                        }
                    }
                }
                .clipShape(.rect(cornerRadius: Brand.Radius.swatch))
            }
        }
        .padding(.horizontal)
        .padding(.vertical, 12)
    }

    private var buttons: some View {
        VStack(spacing: Brand.Space.pair) {
            if blanks > 0 {
                Button { fillNext() } label: {
                    HStack(spacing: Brand.Space.pair) {
                        Text("Next blank").foregroundStyle(Brand.Colors.action)
                        Text("\(blanks) left").foregroundStyle(Brand.Colors.textQuiet)
                    }
                    .padding(.horizontal, Brand.Space.group)
                    .frame(minHeight: Brand.Size.touch)
                    .background { Capsule().fill(Brand.Colors.surface).brandDepth(.control) }
                    .contentShape(.capsule)
                }
                .buttonStyle(ToolStyle())
            }
            if !isChoosing, room != .side { tools }
            if liveText == nil { writeButton }
        }
        .dynamicTypeSize(...DynamicTypeSize.accessibility1)
        .padding(.horizontal)
        .padding(.vertical, 8)
    }

    private var tools: some View {
        ToolBar {
            if !hasPanel {
                LookTools(letter: letter) { look in
                    openLook(look)
                    if room != .narrow { closeKeyboard() }
                }
            }
            Button { toggleStyling() } label: { ToolLabel(name: "Style", symbol: "textformat", isOn: isStyling) }
                .accessibilityHint("Titles, lists and letter sizes")
                .accessibilityAddTraits(isStyling ? .isSelected : [])
            Button {
                place = cell?.table ?? formula
                isAdding = true
            } label: { ToolLabel(name: "Add", symbol: "plus") }
                .accessibilityHint("Speech, a photo, a file, a formula, a table, a ready text or a new page")
                // At its button, where the finger is already.
                .popover(isPresented: Binding { isAdding && room != .narrow } set: { isAdding = $0 }) {
                    AddList(isLow: room == .side) { added($0) }.frame(width: room == .side ? 616 : 308).padding(.vertical, Brand.Space.pair).environment(\.toolsInTopBar, false)
                }
        }
        .buttonStyle(ToolStyle())
        .disabled(reading != nil)
        .overlay(alignment: .top) {
            if reading != nil, liveText != nil {
                HStack(spacing: Brand.Space.pair) { ProgressView(); Text("Reading…") }
                    .padding(.horizontal, Brand.Space.inset)
                    .frame(minHeight: Brand.Size.touch)
                    .floating(in: .capsule)
                    .offset(y: -Brand.Size.button)
            }
        }
    }

    private var writeButton: some View {
        Button {
            if blanks > 0 { isAskingAboutBlanks = true } else { write() }
        } label: {
            if reading == nil { Text("Write it") } else { HStack(spacing: Brand.Space.pair) { ProgressView(); Text("Reading…") } }
        }
        .buttonStyle(MainButtonStyle())
        .disabled(!letter.hasText || reading != nil)
    }

    private var isTyping: Bool { focus != nil || formula != nil || cell != nil }

    private func closeKeyboard() {
        focus = nil
        formula = nil
        cell = nil
    }

    // MARK: Titles and lists

    /// The text with the cursor, and what is chosen in it.
    private var styledPlace: (PagePart, Range<Int>)? {
        guard let focus, let part = parts.first(where: { $0.id == focus }), part.isText else { return nil }
        let end = part.text.count
        return (part, (selections[focus] ?? end..<end).clamped(to: 0..<end))
    }

    private func toggleStyling() {
        if !isStyling, focus == nil {
            // Without a cursor it is the line that was typed last.
            guard let id = lastText.flatMap({ last in parts.first { $0.id == last.id }?.id }) ?? parts.last(where: \.isText)?.id else { return }
            focus = id
        }
        withAnimation(Brand.Motion.change) { isStyling.toggle() }
    }

    private func choose(_ kind: LineKind) {
        guard let (part, range) = styledPlace, let index = parts.firstIndex(where: { $0.id == part.id }) else { return }
        var styled = part.styled
        let now = styled.set(kind, on: range)
        parts[index].styled = styled
        selections[part.id] = now
        lastText = (part.id, now.upperBound)
    }

    private func resize(_ size: LineStyle.Size) {
        guard let (part, range) = styledPlace, let index = parts.firstIndex(where: { $0.id == part.id }) else { return }
        parts[index].styled.set(size, on: range)
    }

    private func align(_ alignment: LineStyle.Alignment) {
        guard let (part, range) = styledPlace, let index = parts.firstIndex(where: { $0.id == part.id }) else { return }
        parts[index].styled.set(alignment, on: range)
    }

    private func write() {
        let isLive = liveText != nil
        closeKeyboard()
        letter.parts = parts
        finish(isLive ? live.drawing : nil)
    }

    // MARK: Blanks of a ready text

    private var blanks: Int { parts.filter(\.isText).reduce(0) { $0 + ReadyText.ranges(in: $1.text).count } }

    private func fillNext() { fillNext(from: lastText) }

    /// About how far down a place is in its text, from 0 to 1.
    private static func share(of place: String.Index, in text: String) -> Double {
        func lines(_ text: Substring) -> Double { text.split(separator: "\n", omittingEmptySubsequences: false).reduce(0) { $0 + Double(1 + $1.count / 36) } }
        return min(1, max(0, (lines(text[..<place]) - 1) / max(1, lines(text[...]) - 1)))
    }

    /// Selects the next blank, so that typing takes its place. After the last one it starts again at the top.
    private func fillNext(from place: (id: UUID, offset: Int)?) {
        let all = parts.enumerated().flatMap { index, part in
            part.isText ? ReadyText.ranges(in: part.text).map { (index: index, id: part.id, range: $0, start: part.text.distance(from: part.text.startIndex, to: $0.lowerBound)) } : []
        }
        let current = place.flatMap { place in parts.firstIndex { $0.id == place.id }.map { ($0, place.offset) } }
        guard let next = all.first(where: { blank in current.map { (blank.index, blank.start) >= $0 } ?? true }) ?? all.first else { return }
        let end = next.start + parts[next.index].text[next.range].count
        formula = nil
        cell = nil
        Task {
            focus = next.id
            selections[next.id] = next.start..<end
            lastText = (next.id, end)
            blank = BlankPlace(id: next.id, share: Self.share(of: next.range.lowerBound, in: parts[next.index].text), turn: (blank?.turn ?? 0) + 1)
        }
    }

    @ViewBuilder private func view(for part: PagePart) -> some View {
        switch part.content {
        case .text:
            text(part.id, scrolls: false)
                .frame(minHeight: Brand.Size.touch, alignment: .top)
        case .formula:
            MathField(line: binding(part.id, \.math), isActive: Binding { formula == part.id } set: { isActive in
                if isActive { focus = nil; cell = nil; formula = part.id } else if formula == part.id { formula = nil }
            }, color: letter.ink.color, remove: { remove(part.id) }, leave: { goOn(after: part.id) })
            .padding(.leading, 5)
        case .table:
            TableField(id: part.id, table: binding(part.id, \.table), active: $cell, color: letter.ink.color) { remove(part.id) }
        }
    }

    private func text(_ id: UUID, scrolls: Bool, isInk: Bool = false) -> some View {
        PageText(styled: typed(id), selection: Binding { selections[id] } set: { new in
            selections[id] = new
            if let new { lastText = (id, new.upperBound) }
        }, isFocused: focus == id, focusChanged: { isFocused in
            if isFocused { focus = id } else if focus == id { focus = nil }
        }, color: letter.ink.color, hidesKeyboard: isStyling, scrolls: scrolls, ink: isInk ? live.map : nil, isInk: isInk)
    }

    /// SwiftUI leaves out a change that comes in the same moment as another, and the ink would stop before the last letters.
    private func typed(_ id: UUID) -> Binding<StyledText> {
        let text = binding(id, \.styled)
        return Binding { text.wrappedValue } set: { new in
            text.wrappedValue = new
            Task { writeLive() }
        }
    }

    private func binding<Value>(_ id: UUID, _ path: WritableKeyPath<PagePart, Value>) -> Binding<Value> {
        let start = parts.first { $0.id == id } ?? PagePart(content: .text(""))
        return Binding {
            parts.first { $0.id == id }?[keyPath: path] ?? start[keyPath: path]
        } set: { new in
            if let index = parts.firstIndex(where: { $0.id == id }) { parts[index][keyPath: path] = new }
        }
    }

    /// In the last row of a table, its buttons stay in view too.
    private func show(_ cell: CellPlace?, in reader: ScrollViewProxy) {
        guard let cell, let part = parts.first(where: { $0.id == cell.table }), cell.row > 0, cell.row + 1 == part.table.rows.count else { return }
        Task { withAnimation(Brand.Motion.change) { reader.scrollTo(cell.table, anchor: .bottom) } }
    }

    // MARK: Adding and removing

    private func added(_ choice: AddSheet.Choice) {
        next = choice
        isAdding = false
    }

    /// A camera or a list of files can only come up once the small list has gone.
    private func openAfterList() {
        Task {
            try? await Task.sleep(for: .seconds(0.4))
            open()
        }
    }

    private func open() {
        defer { next = nil }
        switch next {
        case .content(let content): add(content)
        case .newPage:
            let end = parts.startPage(in: place ?? lastText?.id, at: place == nil ? lastText?.offset : nil)
            place = nil
            goOn(at: end)
        case .dictation: dictate()
        case .photo: isReadingPhoto = true
        case .file: isChoosingFile = true
        case .readyText: isChoosingText = true
        case nil: break
        }
    }

    private func read(_ url: URL) {
        reading = Task {
            defer { reading = nil }
            do {
                let result = try await TextImport.read(url)
                guard !Task.isCancelled else { return }
                if await isLong(with: result.contents) { letter.writing = .small; madeSmaller() }
                guard !Task.isCancelled else { return }
                add(result.contents)
                if result.isShortened { notice = .shortened }
            } catch let problem as TextImport.Problem {
                notice = .problem(problem)
            } catch {}
        }
    }

    /// The usual writing is made for letters. A file that fills more than two sheets with it is written smaller, unless somebody chose a size.
    private func isLong(with contents: [PagePart.Content]) async -> Bool {
        guard letter.writingName.isEmpty else { return false }
        let all = parts.compactMap(\.block) + contents.map { PagePart(content: $0) }.compactMap(\.block)
        return await PageDrawing.sheets(for: all, hand: await hands.hand(of: letter), style: letter.style) > 2
    }

    private func add(_ contents: [PagePart.Content]) {
        let end = parts.insert(contents, in: place ?? lastText?.id, at: place == nil ? lastText?.offset : nil)
        place = nil
        goOn(at: end)
    }

    private func dictate() {
        // An empty text adds nothing, but finds or makes the place where the words go.
        guard let end = parts.insert([.text("")], in: place ?? lastText?.id, at: place == nil ? lastText?.offset : nil),
              let text = parts.first(where: { $0.id == end.id })?.text else { return }
        place = nil
        focus = nil; cell = nil; formula = nil
        said = (end.id, String(text.prefix(end.offset)), String(text.dropFirst(end.offset)))
        let new = Dictation()
        dictation = new
        new.start()
    }

    private func stopDictating(keep: Bool = true) {
        guard let dictation, let said else { return }
        Task {
            if keep { await dictation.finish() } else { dictation.stop() }
            guard let index = parts.firstIndex(where: { $0.id == said.id }) else { return }
            let text = keep ? dictation.text : ""
            parts[index].text = text.isEmpty ? said.before + said.after : Dictation.joined(said.before, text, said.after)
            let offset = parts[index].text.count - said.after.count
            self.dictation = nil
            self.said = nil
            goOn(at: (said.id, offset))
        }
    }

    private func goOn(at end: (id: UUID, offset: Int)?) {
        lastText = nil
        selections = [:]
        guard let end, let text = parts.first(where: { $0.id == end.id })?.text else { return }
        Task {
            focus = end.id
            let place = min(end.offset, text.count)
            selections[end.id] = place..<place
            lastText = end
        }
    }

    private func add(_ content: PagePart.Content) {
        let new = parts.insert(content, in: place ?? lastText?.id, at: place == nil ? lastText?.offset : nil)
        lastText = nil
        selections = [:]
        added = new.id
        place = nil
        Task {
            if case .table = content { focus = nil; cell = CellPlace(table: new.id, row: 0, column: 0) } else { focus = nil; cell = nil; formula = new.id }
        }
    }

    private func remove(_ id: UUID) {
        let place = parts.remove(id)
        formula = nil
        cell = nil
        guard let place, let part = parts.first(where: { $0.id == place.id }) else { return }
        let end = min(place.offset, part.text.count)
        Task {
            focus = place.id
            selections[place.id] = end..<end
        }
    }

    /// From the end of a formula to the text below it.
    private func goOn(after id: UUID) {
        guard let index = parts.firstIndex(where: { $0.id == id }) else { return }
        if index + 1 == parts.count || !parts[index + 1].isText { parts.insert(PagePart(content: .text("")), at: index + 1) }
        let next = parts[index + 1]
        formula = nil
        Task {
            focus = next.id
            selections[next.id] = 0..<0
        }
    }
}

/// What can be put on the page beside typed text.
struct AddSheet: View {
    enum Choice { case content(PagePart.Content), newPage, dictation, photo, file, readyText }

    let add: (Choice) -> Void
    @Environment(\.dismiss) private var dismiss
    @State private var height = 382.0
    /// The room iOS keeps for the home bar. It comes on top of a sheet's height.
    @State private var foot = 0.0

    var body: some View {
        NavigationStack {
            ScrollView {
                AddList(add: add)
                .background(Brand.Colors.surface, in: .rect(cornerRadius: Brand.Radius.card))
                .padding(.horizontal, Brand.Space.inset)
                .padding(.vertical, Brand.Space.pair)
                .onGeometryChange(for: Double.self) { $0.size.height } action: { height = $0 }
            }
            .scrollBounceBehavior(.basedOnSize)
            .ignoresSafeArea(.container, edges: .bottom)
            .background(Brand.Colors.ground)
            .navigationTitle("Add to the page")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { CancelItem { dismiss() } }
        }
        // The rows and the bar above them.
        .onGeometryChange(for: Double.self) { $0.safeAreaInsets.bottom } action: { foot = $0 }
        .presentationDetents([.height(height + 76 - foot)])
        .presentationDragIndicator(.visible)
        .presentationBackground(Brand.Colors.ground)
    }
}

/// The things themselves: in a sheet on iPhone, and in a small list at the button on iPad.
struct AddList: View {
    /// In two columns, where the keys leave little height.
    var isLow = false
    let add: (AddSheet.Choice) -> Void

    var body: some View {
        if isLow {
            HStack(alignment: .top, spacing: 0) {
                VStack(spacing: 0) { first }
                VStack(spacing: 0) { second }
            }
        } else {
            VStack(spacing: 0) {
                first
                line
                second
            }
        }
    }

    @ViewBuilder private var first: some View {
        row("Dictate", "mic") { add(.dictation) }
        line
        row("Photo of a page", "camera") { add(.photo) }
        line
        row("PDF, Word, Pages and more", "doc.text") { add(.file) }
        line
        row("Formula", "x.squareroot") { add(.content(.formula(MathLine()))) }
    }

    @ViewBuilder private var second: some View {
        row("Table", "tablecells") { add(.content(.table(TableField.new))) }
        line
        row("Ready text", "envelope") { add(.readyText) }
        line
        row("New page", "doc.badge.plus") { add(.newPage) }
    }

    private var line: some View { Divider().padding(.leading, Brand.Space.inset + Brand.Size.icon + Brand.Space.item).padding(.trailing, Brand.Space.inset) }

    private func row(_ name: LocalizedStringKey, _ symbol: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: Brand.Space.item) {
                LineIcon(symbol)
                Text(name).foregroundStyle(Brand.Colors.text)
                Spacer()
            }
            .padding(.horizontal, Brand.Space.inset)
            .frame(minHeight: Brand.Size.button)
            .contentShape(.rect)
        }
        .buttonStyle(ToolStyle())
    }
}
