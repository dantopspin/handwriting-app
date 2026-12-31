import HandwritingEngine
import SwiftUI

/// The page while it is being typed: text, with formulas and tables between it.
struct PageEditor: View {
    @Bindable var letter: Letter
    let prepare: () -> Void
    /// Told what the page is called after every change.
    let name: (String) -> Void
    let finish: () -> Void

    @State private var parts: [PagePart]
    @State private var formula: UUID?
    @State private var selections: [UUID: TextSelection] = [:]
    /// The text somebody typed in last. New things go there.
    @State private var lastText: (id: UUID, offset: Int)?
    @State private var isAdding = false
    @State private var added: UUID?
    @State private var cell: CellPlace?
    /// The formula or table somebody was in when they asked to add something.
    @State private var place: UUID?
    @FocusState private var focus: UUID?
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
            case .problem(.unreadable): "Add a PDF, or a Word file that ends in .docx."
            case .shortened: "A page holds about \(TextImport.mostWords) words. Add the rest to a new page."
            }
        }
    }

    init(letter: Letter, prepare: @escaping () -> Void, name: @escaping (String) -> Void, finish: @escaping () -> Void) {
        self.letter = letter
        self.prepare = prepare
        self.name = name
        _hasReadyText = State(initialValue: !ReadyText.ranges(in: letter.text).isEmpty)
        self.finish = finish
        _parts = State(initialValue: letter.parts)
    }

    var body: some View {
        ZStack(alignment: .topLeading) {
            // Typed words do not follow the print, so they get the bare sheet.
            PaperSheet(paper: letter.paper.plain)
            if parts.count == 1, dictation == nil, !hasReadyText, let part = parts.first, part.isText {
                text(part.id).padding(20)
            } else {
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
                .clipShape(.rect(cornerRadius: Brand.Radius.paper))
            }
            if parts.count == 1, parts[0].isText, parts[0].text.isEmpty {
                Text(letter.occasion.prompt)
                    // Paper stays light in Dark Mode, so this is the quiet text colour for light surfaces.
                    .foregroundStyle(Color(hex: 0x5A5B63))
                    .padding(.horizontal, 25)
                    .padding(.vertical, 28)
                    .allowsHitTesting(false)
                    .accessibilityHidden(true)
            }
        }
        .allowsHitTesting(dictation == nil && reading == nil)
        .padding(.horizontal)
        .padding(.vertical, 12)
        .onAppear { if blanks > 0 { fillNext() } else if let last = parts.last(where: \.isText) { focus = last.id } }
        .onChange(of: parts) {
            letter.parts = parts
            name(letter.title)
        }
        .onChange(of: focus) { if focus != nil { formula = nil; cell = nil } }
        .onChange(of: cell) { if cell != nil { formula = nil } }
        .task(id: parts) {
            await CheckedWriter.warmUp()
            // Waits for a pause in typing, then checks the page before it is asked for.
            guard letter.hasText, blanks == 0, (try? await Task.sleep(for: .seconds(0.6))) != nil else { return }
            prepare()
        }
        .safeAreaInset(edge: .bottom) {
            if let dictation {
                DictationPanel(dictation: dictation, finish: { stopDictating() }, cancel: { stopDictating(keep: false) })
            } else {
                buttons
            }
        }
        .onChange(of: dictation?.text) { _, text in
            if let text, let said, let index = parts.firstIndex(where: { $0.id == said.id }) {
                parts[index].text = Dictation.joined(said.before, text, said.after)
            }
        }
        .toolbar {
            if focus != nil || formula != nil || cell != nil { DoneItem(action: closeKeyboard) }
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
        .sheet(isPresented: $isAdding, onDismiss: open) {
            AddSheet {
                next = $0
                isAdding = false
            }
        }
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
            mainButtons
        }
        .dynamicTypeSize(...DynamicTypeSize.accessibility1)
        .padding(.horizontal)
        .padding(.vertical, 8)
    }

    private var mainButtons: some View {
        HStack(spacing: Brand.Space.item) {
            Button {
                place = cell?.table ?? formula
                isAdding = true
            } label: {
                HStack(spacing: Brand.Space.pair) { Image(.Icons.plus); Text("Add") }
                    .foregroundStyle(Brand.Colors.text)
                    .padding(.horizontal, Brand.Space.group)
                    .frame(minHeight: Brand.Size.button)
                    .background { Capsule().fill(Brand.Colors.surface).brandDepth(.control) }
            }
            .buttonStyle(ToolStyle())
            .accessibilityHint("Speech, a photo, a file, a formula, a table or a ready text")
            .disabled(reading != nil)
            Button {
                if blanks > 0 { isAskingAboutBlanks = true } else { write() }
            } label: {
                if reading == nil { Text("Write it") } else {
                    HStack(spacing: Brand.Space.pair) { ProgressView(); Text("Reading…") }
                }
            }
            .buttonStyle(MainButtonStyle())
            .disabled(!letter.hasText || reading != nil)
        }
    }

    private func closeKeyboard() {
        focus = nil
        formula = nil
        cell = nil
    }

    private func write() {
        closeKeyboard()
        letter.parts = parts
        finish()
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
            selections[next.id] = TextSelection(range: next.range)
            lastText = (next.id, end)
            blank = BlankPlace(id: next.id, share: Self.share(of: next.range.lowerBound, in: parts[next.index].text), turn: (blank?.turn ?? 0) + 1)
        }
    }

    @ViewBuilder private func view(for part: PagePart) -> some View {
        switch part.content {
        case .text:
            text(part.id)
                .scrollDisabled(true)
                .fixedSize(horizontal: false, vertical: true)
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

    private func text(_ id: UUID) -> some View {
        TextEditor(text: binding(id, \.text), selection: Binding { selections[id] } set: { new in
            selections[id] = new
            let text = parts.first { $0.id == id }?.text ?? ""
            if case .selection(let range)? = new?.indices, range.upperBound <= text.endIndex {
                lastText = (id, text.distance(from: text.startIndex, to: range.upperBound))
            }
        })
        .focused($focus, equals: id)
        .scrollContentBackground(.hidden)
        .foregroundStyle(letter.ink.color)
        .tint(letter.ink.color)
        .accessibilityLabel("Text of your page")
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

    private func open() {
        defer { next = nil }
        switch next {
        case .content(let content): add(content)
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
                add(result.contents)
                if result.isShortened { notice = .shortened }
            } catch let problem as TextImport.Problem {
                notice = .problem(problem)
            } catch {}
        }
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
            selections[end.id] = TextSelection(insertionPoint: text.index(text.startIndex, offsetBy: min(end.offset, text.count)))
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
        let index = part.text.index(part.text.startIndex, offsetBy: min(place.offset, part.text.count))
        Task {
            focus = place.id
            selections[place.id] = TextSelection(insertionPoint: index)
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
            selections[next.id] = TextSelection(insertionPoint: next.text.startIndex)
        }
    }
}

/// What can be put on the page beside typed text.
private struct AddSheet: View {
    enum Choice { case content(PagePart.Content), dictation, photo, file, readyText }

    let add: (Choice) -> Void
    @Environment(\.dismiss) private var dismiss
    @State private var height = 330.0

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 0) {
                    row("Dictate", .Icons.mic) { add(.dictation) }
                    line
                    row("Photo of a page", .Icons.camera) { add(.photo) }
                    line
                    row("PDF or Word file", .Icons.document) { add(.file) }
                    line
                    row("Formula", .Icons.formula) { add(.content(.formula(MathLine()))) }
                    line
                    row("Table", .Icons.table) { add(.content(.table(TableField.new))) }
                    line
                    row("Ready text", .Icons.envelope) { add(.readyText) }
                }
                .background(Brand.Colors.surface, in: .rect(cornerRadius: Brand.Radius.card))
                .padding(.horizontal, Brand.Space.inset)
                .padding(.vertical, Brand.Space.pair)
                .onGeometryChange(for: Double.self) { $0.size.height } action: { height = $0 }
            }
            .scrollBounceBehavior(.basedOnSize)
            .background(Brand.Colors.ground)
            .navigationTitle("Add to the page")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { CancelItem { dismiss() } }
        }
        // The rows and the bar above them.
        .presentationDetents([.height(height + 76)])
        .presentationDragIndicator(.visible)
        .presentationBackground(Brand.Colors.ground)
    }

    private var line: some View { Divider().padding(.leading, Brand.Space.inset + Brand.Size.icon + Brand.Space.item) }

    private func row(_ name: LocalizedStringKey, _ icon: ImageResource, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: Brand.Space.item) {
                Image(icon).foregroundStyle(Brand.Colors.action)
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
