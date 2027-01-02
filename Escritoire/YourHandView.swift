import HandwritingEngine
import SwiftData
import SwiftUI
import UniformTypeIdentifiers

/// Learns the user's handwriting from a few words, with one large box for each letter.
struct YourHandView: View {
    /// A letter is open behind this.
    var isInLetter = false
    /// Called when the user wants to write with their own hand.
    var onUse: () -> Void = {}
    @Environment(HandStore.self) private var hands
    @Environment(\.dismiss) private var dismiss
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.dynamicTypeSize) private var typeSize
    @State private var phrases = HandStore.basics
    @State private var current = HandStore.basics[0]
    @State private var ink = Boxes()
    /// The boxes before each change, the latest last.
    @State private var past: [Boxes] = []
    @State private var sheet: Sheet?
    @State private var isChoosingFile = false
    @State private var isAskingToDelete = false
    @State private var problem: Problem?
    @AppStorage("defaultHand") private var defaultHand = ""
    @Environment(\.modelContext) private var context
    @State private var isFinished = false
    /// One phrase is written again. After it, the overview comes back.
    @State private var isChanging = false

    /// What is in the boxes now.
    private struct Boxes {
        var strokes: [BoxStroke] = []
        /// Letters from before, in the boxes nobody has touched.
        var old: [Int: Glyph] = [:]
    }

    private enum Sheet: Identifiable {
        case save
        case use(HandCopy)

        var id: Date? { if case .use(let copy) = self { copy.id } else { nil } }
    }

    private enum Problem { case unreadable, newer, notUsed, notDeleted }

    private var letters: [Character] { current.filter { !$0.isWhitespace } }
    private var doneCount: Int { phrases.count(where: hands.isWritten) }
    private var filled: Set<Int> { Set(ink.strokes.map(\.box)).union(ink.old.keys) }
    /// The box that lights up: the first one without ink.
    private var next: Int? { letters.indices.first { !filled.contains($0) } }

    private static let isPad = UIDevice.current.userInterfaceIdiom == .pad

    var body: some View {
        VStack(spacing: 0) {
            bar
            if isFinished { finished } else { capture }
        }
        .background { PaperSheet(paper: Occasion.thankYou.paper.plain, radius: 0, hasShadow: false).environment(\.colorScheme, .light).ignoresSafeArea() }
        // This is a sheet of paper, and paper stays light.
        .staysLight()
        .onAppear { hands.saveFailed = false; if hands.isReady { isFinished = true } else { moveOn() } }
        .fileImporter(isPresented: $isChoosingFile, allowedContentTypes: [.json]) { result in
            guard case .success(let url) = result else { return }
            Task {
                do { sheet = .use(try await HandCopy.read(url)) } catch { problem = error as? HandCopy.Problem == .newer ? .newer : .unreadable }
            }
        }
        .sheet(item: $sheet) { sheet in
            switch sheet {
            case .save: SaveHandSheet()
            case .use(let copy): UseHandSheet(copy: copy) { use(copy) }
            }
        }
        .alert("Delete your handwriting?", isPresented: $isAskingToDelete) {
            Button("Save a copy first") { sheet = .save }
            Button("Delete", role: .destructive, action: delete)
            Button("Cancel", role: .cancel) {}
        } message: { Text("This can’t be undone. Letters you wrote with it keep it until you delete them.") }
        .alert(problemTitle, isPresented: Binding { problem != nil } set: { if !$0 { problem = nil } }, presenting: problem) { _ in Button("OK") {} } message: { problem in
            switch problem {
            case .unreadable: Text("Choose a copy of a handwriting that was saved with Penery. Nothing was changed.")
            case .newer: Text("Update Penery, then try again. Nothing was changed.")
            case .notUsed: Text("Nothing was changed. Free up some storage, then try again.")
            case .notDeleted: Text("Close the app, open it and try again.")
            }
        }
    }

    private var bar: some View {
        HStack {
            DeskButton(name: isChanging ? "Back" : "Close", symbol: isChanging && !isFinished ? "chevron.backward" : "xmark") {
                if isChanging, !isFinished { empty(); isFinished = true } else { dismiss() }
            }
            Spacer()
            if isFinished { menu } else {
                if !isChanging {
                    ProgressView(value: Double(doneCount), total: Double(phrases.count))
                        .tint(Brand.Colors.action)
                        .scaleEffect(y: 1.5)
                        .frame(width: 120)
                        .animation(reduceMotion ? nil : Brand.Motion.change, value: doneCount)
                        .accessibilityLabel("Phrases written")
                        .accessibilityValue("\(doneCount) of \(phrases.count)")
                }
                Spacer()
                // A tap takes back the last stroke. Holding it offers to clear all boxes.
                Menu {
                    Button("Clear all boxes", systemImage: "trash", role: .destructive) { change { $0 = Boxes() } }
                } label: {
                    Image(systemName: "arrow.uturn.backward")
                        .font(.system(size: 17, weight: .medium))
                        .foregroundStyle(Brand.Colors.text)
                        .frame(width: Brand.Size.touch, height: Brand.Size.touch)
                        .floating(in: .circle)
                        .contentShape(.circle)
                } primaryAction: { if let last = past.popLast() { ink = last } }
                    .disabled(past.isEmpty)
                    .opacity(past.isEmpty ? 0.45 : 1)
                    .accessibilityLabel("Undo")
            }
        }
        .padding(.horizontal, Brand.Space.inset)
        .padding(.top, Brand.Space.pair)
        .environment(\.colorScheme, .light)
    }

    private var menu: some View {
        Menu {
            Button("Save a copy", systemImage: "square.and.arrow.up") { sheet = .save }
            Button("Bring back a copy", systemImage: "square.and.arrow.down") { isChoosingFile = true }
            Divider()
            Button("Delete handwriting", systemImage: "trash", role: .destructive) { isAskingToDelete = true }
        } label: {
            Image(systemName: "ellipsis")
                .font(.system(size: 19, weight: .medium))
                .foregroundStyle(Brand.Colors.text)
                .frame(width: Brand.Size.touch, height: Brand.Size.touch)
                .floating(in: .circle)
                .contentShape(.circle)
        }
        .accessibilityLabel("More")
    }

    private var problemTitle: LocalizedStringKey {
        switch problem {
        case .unreadable, nil: "This file can’t be used"
        case .newer: "This copy is from a newer Penery"
        case .notUsed: "Your handwriting couldn’t be changed"
        case .notDeleted: "Your handwriting couldn’t be deleted"
        }
    }

    private func use(_ copy: HandCopy) {
        sheet = nil
        hands.use(copy)
        if hands.saveFailed { hands.saveFailed = false; problem = .notUsed } else { empty(); isFinished = true }
    }

    private func delete() {
        do { try hands.delete() } catch { return problem = .notDeleted }
        if defaultHand == HandChoice.mine.rawValue { defaultHand = "" }
        // The letter behind this may need it, also for its Undo. Then it goes from the first screen.
        if !isInLetter { Task { await hands.removeDeleted(in: context) } }
        dismiss()
    }

    // MARK: Writing the letters

    private var capture: some View {
        VStack(spacing: Brand.Space.inset) {
            VStack(spacing: Brand.Space.bind) {
                Text(isChanging ? "Change “\(current)”" : "Write “\(current)”").brandType(.title).foregroundStyle(Brand.Colors.text).lineLimit(1).minimumScaleFactor(0.6).accessibilityAddTraits(.isHeader)
                Text(isChanging ? "Tap a letter to write it again." : Self.isPad ? "Use your finger or Apple Pencil, one letter in each box." : "Use your finger, one letter in each box.")
                    .foregroundStyle(Brand.Colors.textQuiet)
            }
            .multilineTextAlignment(.center)
            .dynamicTypeSize(...DynamicTypeSize.accessibility1)
            boxes
            VStack(spacing: Brand.Space.bind) {
                if hands.saveFailed {
                    Label("Your letters couldn’t be saved. They’re still here: free up some storage, then try again.", systemImage: "exclamationmark.triangle")
                        .foregroundStyle(.red)
                } else {
                    if !isChanging, let place = phrases.firstIndex(of: current) { Text("\(place + 1) of \(phrases.count)").font(.headline).foregroundStyle(Brand.Colors.text) }
                    Text(Self.isPad ? "Your handwriting stays on this iPad." : "Your handwriting stays on this iPhone.").font(.subheadline).foregroundStyle(Brand.Colors.textQuiet)
                    if hands.written.isEmpty {
                        Button("I have a saved copy") { isChoosingFile = true }
                            .font(.headline)
                            .foregroundStyle(Brand.Colors.action)
                            .frame(minHeight: Brand.Size.touch)
                    }
                }
            }
            .multilineTextAlignment(.center)
            .dynamicTypeSize(...DynamicTypeSize.accessibility1)
            Button(hands.saveFailed ? "Try again" : isChanging ? "Save" : isLast ? "Finish" : "Next") { keep() }
                .buttonStyle(MainButtonStyle())
                .disabled(next != nil)
                .frame(maxWidth: 560)
        }
        .padding(.horizontal, 20)
        .padding(.top, Brand.Space.item)
        .padding(.bottom, Brand.Space.pair)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .environment(\.colorScheme, .light)
        .sensoryFeedback(.selection, trigger: next)
    }

    private var boxes: some View {
        GeometryReader { area in
            let grid = LetterGrid(current, in: area.size)
            ZStack(alignment: .topLeading) {
                ForEach(Array(grid.cells.enumerated()), id: \.offset) { index, cell in
                    LetterBox(letter: grid.letters[index], line: grid.line(of: index) - cell.minY, unit: grid.unit, isNext: index == next, hasInk: filled.contains(index), old: ink.old[index])
                        .frame(width: cell.width, height: cell.height)
                        .offset(x: cell.minX, y: cell.minY)
                }
                .accessibilityHidden(true)
                InkPad(text: current, strokes: ink.strokes, closed: Set(ink.old.keys)) { stroke in
                    change { $0.strokes.append(stroke) }
                } open: { box in
                    change { $0.old[box] = nil }
                }
                    .accessibilityElement()
                    .accessibilityLabel("Boxes for \(current)")
                    .accessibilityValue(next.map { "Next letter: \(String(letters[$0]))" } ?? "All letters written")
                    .accessibilityAddTraits(.allowsDirectInteraction)
            }
            .animation(reduceMotion ? nil : Brand.Motion.tap, value: next)
        }
        .frame(maxWidth: 820, maxHeight: 560)
        .frame(maxHeight: .infinity)
    }

    private var isLast: Bool { doneCount == phrases.count || (doneCount == phrases.count - 1 && !hands.isWritten(current)) }

    private func keep() {
        // Nothing was written again.
        if isChanging, ink.strokes.isEmpty { empty(); return isFinished = true }
        let glyphs = letters.indices.map { box in ink.old[box] ?? Glyph(strokes: ink.strokes.filter { $0.box == box }.map(\.points)) }
        hands.keep(glyphs, for: current)
        // What couldn't be saved stays in its boxes, to try again.
        if hands.saveFailed { return }
        empty()
        if isChanging || doneCount == phrases.count { isFinished = true } else { moveOn() }
    }

    private func change(_ edit: (inout Boxes) -> Void) {
        past.append(ink)
        edit(&ink)
    }

    private func empty() { (ink, past) = (Boxes(), []) }

    private func moveOn() {
        let start = phrases.firstIndex(of: current) ?? 0
        if let next = (phrases[start...] + phrases[..<start]).first(where: { !hands.isWritten($0) }) { current = next }
    }

    // MARK: Afterwards

    private var finished: some View {
        ScrollView {
            VStack(spacing: Brand.Space.group) {
                VStack(spacing: Brand.Space.pair) {
                    Text("Your handwriting is ready").brandType(.title).foregroundStyle(Brand.Colors.text).accessibilityAddTraits(.isHeader)
                    Text("Tap any words to change them.").foregroundStyle(Brand.Colors.textQuiet)
                }
                .multilineTextAlignment(.center)
                HandLine(text: "Dear Grandma, thank you", hand: .mine, ink: .blueBlack)
                    .id(hands.newest)
                    .frame(height: 64)
                    .padding(.horizontal, Brand.Space.pair)
                LazyVGrid(columns: [GridItem(.adaptive(minimum: 104), spacing: Brand.Space.item)], spacing: Brand.Space.item) {
                    ForEach((HandStore.basics + HandStore.extras).filter(hands.isWritten), id: \.self) { phrase in
                        Button { open([phrase], changing: true) } label: { PhraseTile(phrase: phrase, glyphs: hands.written[phrase] ?? []) }
                            .buttonStyle(ToolStyle())
                            .accessibilityLabel("Change \(phrase)")
                    }
                }
                if !hands.hasExtras {
                    VStack(spacing: Brand.Space.pair) {
                        Text("Capitals and numbers you haven’t written yet are borrowed from a built-in handwriting.")
                            .font(.subheadline)
                            .foregroundStyle(Brand.Colors.textQuiet)
                            .multilineTextAlignment(.center)
                        Button("Add capitals and numbers") { open(HandStore.extras, changing: false) }
                            .font(.headline)
                            .foregroundStyle(Brand.Colors.action)
                            .frame(minHeight: Brand.Size.touch)
                    }
                }
            }
            .frame(maxWidth: 560)
            .padding(20)
            .frame(maxWidth: .infinity)
        }
        .scrollBounceBehavior(.basedOnSize)
        .safeAreaInset(edge: .bottom) {
            Button("Use my handwriting") {
                onUse()
                dismiss()
            }
            .buttonStyle(MainButtonStyle())
            .frame(maxWidth: 560)
            .padding(.horizontal, 20)
            .padding(.vertical, Brand.Space.pair)
        }
        .environment(\.colorScheme, .light)
    }

    private func open(_ list: [String], changing: Bool) {
        empty()
        hands.saveFailed = false
        isChanging = changing
        if changing { ink.old = Dictionary(uniqueKeysWithValues: (hands.written[list[0]] ?? []).enumerated().filter { !$1.isEmpty }.map { ($0, $1) }) }
        phrases = list
        current = list[0]
        if !changing { moveOn() }
        isFinished = false
    }
}

/// A box for one letter: a dashed line for the height of small letters, and the line to write on.
private struct LetterBox: View {
    let letter: Character
    let line: Double
    let unit: Double
    let isNext: Bool
    let hasInk: Bool
    /// A letter from before.
    let old: Glyph?

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: min(24, unit * 0.6))
        shape
            .fill(.white.opacity(isNext || hasInk ? 1 : 0.55))
            .shadow(color: .black.opacity(0.08), radius: 5, y: 2)
            .overlay {
                Canvas { canvas, size in
                    func across(_ y: Double) -> Path { Path { $0.move(to: CGPoint(x: size.width * 0.12, y: y)); $0.addLine(to: CGPoint(x: size.width * 0.88, y: y)) } }
                    let pencil = GraphicsContext.Shading.color(Color(hex: 0xB59F72))
                    canvas.stroke(across(line - unit), with: pencil, style: StrokeStyle(lineWidth: 1, dash: [5, 4]))
                    canvas.stroke(across(line), with: pencil, lineWidth: 1.2)
                    guard let old else { return }
                    let points = old.strokes.joined().map(\.x), middle = ((points.min() ?? 0) + (points.max() ?? 0)) / 2
                    for stroke in old.strokes {
                        let placed = stroke.map { InkPoint(x: size.width / 2 + ($0.x - middle) * unit, y: line + $0.y * unit, t: $0.t) }
                        canvas.fill(Path(Ink.outline(placed, width: unit * 0.13)), with: .color(InkColor.blueBlack.color))
                    }
                }
            }
            .overlay(alignment: .bottom) {
                Text(String(letter))
                    .font(.system(size: min(17, unit * 0.45), weight: .medium))
                    .foregroundStyle(isNext ? Brand.Colors.action : Brand.Colors.textQuiet)
                    .padding(.bottom, unit * 0.16)
            }
            .overlay { if isNext { shape.strokeBorder(Brand.Colors.action, lineWidth: 2.5) } }
    }
}

/// A small tile showing words you wrote.
private struct PhraseTile: View {
    let phrase: String
    let glyphs: [Glyph]

    var body: some View {
        RoundedRectangle(cornerRadius: Brand.Radius.tile)
            .fill(.white)
            .shadow(color: .black.opacity(0.08), radius: 5, y: 2)
            .overlay { PhraseShape(row: WritingRow(phrase), glyphs: glyphs).fill(InkColor.blueBlack.color).padding(Brand.Space.pair) }
            .frame(height: 64)
            .contentShape(.rect)
    }
}

/// The letters of the boxes, side by side on one line.
nonisolated private struct PhraseShape: Shape {
    let row: WritingRow
    let glyphs: [Glyph]

    func path(in rect: CGRect) -> Path {
        var path = Path()
        let unit = min(rect.width / max(row.width, 1), rect.height / 3.1)
        let left = rect.midX - row.width * unit / 2, line = rect.midY + 0.6 * unit
        for (box, glyph) in zip(row.boxes, glyphs) {
            let across = glyph.strokes.joined().map(\.x)
            let middle = ((across.min() ?? 0) + (across.max() ?? 0)) / 2
            for stroke in glyph.strokes {
                let points = stroke.map { InkPoint(x: left + (box.x + box.width / 2 + $0.x - middle) * unit, y: line + $0.y * unit, t: $0.t) }
                path.addPath(Path(Ink.outline(points, width: max(1.2, unit * 0.11))))
            }
        }
        return path
    }
}
