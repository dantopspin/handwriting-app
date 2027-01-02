import HandwritingEngine
import SwiftUI

/// What the app does, shown once without a word to read first: typed words turn to ink, change their look, and go into an envelope.
struct WelcomeView: View {
    let begin: () -> Void
    @Environment(HandStore.self) private var hands
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var stage = Stage.blank
    @State private var caption: Int?
    @State private var drawings: [PageDrawing] = []
    @State private var typed: TypedWords?
    @State private var start: Date?
    /// Counts up when it is played again.
    @State private var round = 0

    private enum Stage: Int, Comparable {
        case blank, typing, writing, second, third, fourth, envelope, inside
        static func < (a: Self, b: Self) -> Bool { a.rawValue < b.rawValue }
    }

    /// When things happen, in seconds from the start.
    private enum Beat {
        static let typing = 0.5...2.5, writing = 3.1...8.6
        static let sheets = [9.2, 10.3, 11.4]
        static let envelope = 12.9, inside = 13.45
    }

    private static let text = "Dear Nina,\n\nThank you for the lovely day by the sea. I can still hear the waves.\n\nLove,\nSam"
    private struct Look {
        let hand: HandChoice, paper: Paper, ink: InkColor, pen: PenKind

        init(_ hand: HandChoice, on paper: String, _ ink: InkColor, _ pen: PenKind = .fountain) {
            (self.hand, self.paper, self.ink, self.pen) = (hand, Paper.named(paper) ?? .blank, ink, pen)
        }
    }

    private static let looks = [Look(.easy, on: "ivory", .blueBlack), Look(.waltz, on: "blush", .claret), Look(.backpack, on: "tide", .blue, .gel), Look(.promise, on: "laurel", .bottle)]

    private static let captions: [(title: LocalizedStringKey, text: LocalizedStringKey)] = [
        ("Type your words", "Or say them, or bring in a file."),
        ("Watch them turn to ink", "Every letter comes out a little different, as it does by hand."),
        ("Pick a hand, paper and ink", "Or teach it your own handwriting."),
        ("Send a letter worth keeping", "As a picture, or as a film\nof the pen writing it.")
    ]

    var body: some View {
        VStack(spacing: Brand.Space.group) {
            GeometryReader { area in
                let unit = min(area.size.width / 402, area.size.height / 470, 1.5)
                scene(unit, across: area.size.width, down: area.size.height)
                    .frame(width: 402 * unit, height: 470 * unit)
                    .position(x: area.size.width / 2, y: area.size.height / 2)
            }
            .contentShape(.rect)
            .onTapGesture { if stage == .inside { round += 1 } }
            .accessibilityHidden(true)
            captions.padding(.bottom, Brand.Space.group)
            Button("Get started", action: begin).buttonStyle(MainButtonStyle())
                .frame(maxWidth: 480)
                .padding(.horizontal, Brand.Space.inset)
                .padding(.bottom, Brand.Space.inset)
        }
        .padding(.top, Brand.Space.group)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .deskBackground()
        .task(id: round) { await play() }
    }

    /// All of them lie on one place, so that nothing moves when they change.
    private var captions: some View {
        ZStack(alignment: .top) {
            ForEach(Self.captions.indices, id: \.self) { index in
                VStack(spacing: Brand.Space.pair) {
                    Text(Self.captions[index].title).brandType(.title).foregroundStyle(Brand.Colors.onDesk).minimumScaleFactor(0.7).lineLimit(2)
                    Text(Self.captions[index].text).foregroundStyle(Brand.Colors.onDeskQuiet).frame(maxWidth: 264)
                }
                .offset(y: caption == index || reduceMotion ? 0 : Brand.Space.pair)
                .opacity(caption == index ? 1 : 0)
            }
        }
        .multilineTextAlignment(.center)
        .fixedSize(horizontal: false, vertical: true)
        .dynamicTypeSize(...DynamicTypeSize.accessibility1)
        .padding(.horizontal, Brand.Space.inset)
        // Read as one text, whatever is on screen at that moment.
        .accessibilityElement()
        .accessibilityLabel(Self.captions.reduce(Text(verbatim: "")) { Text("\($0)\(Text($1.title)). \(Text($1.text)) ") })
    }

    // MARK: The pictures

    private func scene(_ unit: Double, across: Double, down: Double) -> some View {
        // Far enough to be out of sight.
        let away = across / 2 + 260 * unit
        let isUp = stage >= .envelope
        return ZStack(alignment: .topLeading) {
            ForEach(0..<3) { sheet($0, unit, away: away) }
            envelope(.back, unit, isUp: isUp, down: down)
            sheet(3, unit, away: away)
            envelope(.front, unit, isUp: isUp, down: down)
            pen(unit, across: across)
        }
        .frame(width: 402 * unit, height: 470 * unit, alignment: .topLeading)
    }

    private func envelope(_ side: EnvelopeSide, _ unit: Double, isUp: Bool, down: Double) -> some View {
        OpenEnvelope(occasion: .thankYou, width: 340 * unit, side: side) { Color.clear }
            .offset(x: 31 * unit, y: isUp || reduceMotion ? 58 * unit : down + 400)
            .opacity(isUp || !reduceMotion ? 1 : 0)
    }

    private static let width = 326.0, height = 412.0

    private func sheet(_ index: Int, _ unit: Double, away: Double) -> some View {
        let look = Self.looks[index], width = Self.width * unit, height = Self.height * unit
        let isLast = index == 3
        let isThere = index == 0 || stage.rawValue >= Stage.writing.rawValue + index && !(reduceMotion && isLast && stage < .envelope)
        let isGone = !isLast && stage >= .envelope, isReady = isLast && stage >= .envelope, isIn = isLast && stage == .inside
        let turn = isReady ? 0 : !isThere && !reduceMotion ? 16 : [0, -3.2, 2.6, -1.2][index] - (isGone && !reduceMotion ? 10 : 0)
        let x = reduceMotion ? 0 : isGone ? -away : isThere ? 0 : away
        let y = isIn ? 36.0 : isReady ? -18 : isThere || reduceMotion ? 12 : 62
        return PaperSheet(paper: look.paper, radius: 8 * unit)
            .overlay(alignment: .top) {
                Color.clear
                    .overlay(alignment: .top) {
                        if drawings.indices.contains(index) {
                            Group {
                                if index == 0 { firstInk(drawings[0]) } else { PageInk(drawing: drawings[index], ink: look.ink, paper: look.paper) }
                            }
                            .frame(width: width, height: width * drawings[index].page.size.height / 1000)
                        }
                    }
                    .clipped()
            }
            .frame(width: width, height: height)
            .scaleEffect(isReady ? 0.88 : 1)
            .rotationEffect(.degrees(turn))
            .offset(x: 38 * unit + x, y: y * unit)
            .opacity(reduceMotion && (!isThere || isGone) ? 0 : 1)
    }

    private var isMoving: Bool { start != nil && !reduceMotion && stage < .third }

    /// What is typed, and the ink that takes its place.
    private func firstInk(_ drawing: PageDrawing) -> some View {
        TimelineView(.animation(paused: !isMoving || stage > .writing)) { timeline in
            let now = start.map { timeline.date.timeIntervalSince($0) } ?? 0
            let isPlain = reduceMotion || stage > .writing
            ZStack {
                if let typed, stage == .typing || stage == .writing && !isPlain {
                    Canvas { canvas, area in
                        canvas.scaleBy(x: area.width / 1000, y: area.width / 1000)
                        typed.draw(in: &canvas, at: isPlain ? Beat.typing.upperBound : now, typing: Beat.typing, writing: Beat.writing)
                    }
                }
                if stage >= .writing {
                    PageInk(drawing: drawing, ink: Self.looks[0].ink, paper: Self.looks[0].paper,
                            time: isPlain ? nil : (now - Beat.writing.lowerBound) * drawing.page.duration / (Beat.writing.upperBound - Beat.writing.lowerBound))
                }
            }
        }
    }

    @ViewBuilder private func pen(_ unit: Double, across: Double) -> some View {
        if let page = drawings.first?.page, !reduceMotion, stage > .blank, stage < .third {
            TimelineView(.animation(paused: !isMoving)) { timeline in
                let now = start.map { timeline.date.timeIntervalSince($0) } ?? 0, scale = Self.width * unit / 1000
                let side = across / 2 + 260 * unit
                WritingPen(page: page, width: 20.5 * unit, scale: scale, time: now - Beat.writing.lowerBound, length: Beat.writing.upperBound - Beat.writing.lowerBound,
                           away: CGPoint(x: side, y: 480 * unit))
                    .offset(x: 38 * unit, y: 12 * unit)
            }
        }
    }

    // MARK: Playing

    private func play() async {
        (stage, caption, start) = (.blank, nil, nil)
        if drawings.isEmpty {
            var new: [PageDrawing] = []
            for look in Self.looks {
                let style = look.paper.style(neatness: 0.6, size: .a4, writing: .large)
                new.append(await PageDrawing.make([.text(Self.text)], hand: await hands.hand(look.hand), style: style, seed: 3, attempts: [:], nib: look.pen.nib))
            }
            guard !Task.isCancelled else { return }
            typed = TypedWords(new[0].page)
            drawings = new
        }
        if reduceMotion { await playStills() } else { await playFilm() }
    }

    private func playFilm() async {
        let start = Date.now
        self.start = start
        stage = .typing
        /// Returns false when somebody went on.
        func wait(until beat: Double) async -> Bool {
            try? await Task.sleep(for: .seconds(max(0, start.addingTimeInterval(beat).timeIntervalSinceNow)))
            return !Task.isCancelled
        }
        show(0)
        guard await wait(until: Beat.writing.lowerBound) else { return }
        stage = .writing
        show(1)
        for (index, beat) in Beat.sheets.enumerated() {
            guard await wait(until: beat) else { return }
            withAnimation(Brand.Motion.unfold) { stage = [.second, .third, .fourth][index] }
            if index == 0 { show(2) }
        }
        guard await wait(until: Beat.envelope - 0.3) else { return }
        withAnimation(Brand.Motion.change) { caption = nil }
        guard await wait(until: Beat.envelope) else { return }
        withAnimation(.smooth(duration: 0.75)) { stage = .envelope }
        // The envelope has passed the place of the words by now.
        guard await wait(until: Beat.inside) else { return }
        show(3)
        withAnimation(.smooth(duration: 1).delay(0.15)) { stage = .inside }
    }

    /// The same story in four pictures that fade into each other.
    private func playStills() async {
        for (index, next) in [Stage.typing, .writing, .third, .inside].enumerated() {
            withAnimation(Brand.Motion.reduced) { (stage, caption) = (next, index) }
            try? await Task.sleep(for: .seconds(3.5))
            guard !Task.isCancelled else { return }
        }
    }

    private func show(_ index: Int) { withAnimation(Brand.Motion.travel) { caption = index } }
}

/// The letter as it is typed, standing on the lines that the pen writes on later.
private struct TypedWords {
    private struct Word {
        var text: String, x: Double, baseline: Double
        /// Letters typed before it.
        var before: Int
        /// When the ink gets here, in the seconds of the page.
        var leaves: Double
        var width: Double
    }

    private var words: [Word] = []
    private var count = 0
    private let duration: Double
    private let font: UIFont

    init(_ page: Page) {
        duration = page.duration
        let rows = Dictionary(grouping: page.wordBoxes, by: \.row).sorted { $0.key < $1.key }.map(\.value)
        func width(_ text: String, _ font: UIFont) -> Double { (text as NSString).size(withAttributes: [.font: font]).width }
        // About as wide as the writing.
        let trial = UIFont.systemFont(ofSize: 50)
        let typed = rows.map { width($0.map { page.words[$0.word] }.joined(separator: " "), trial) }.reduce(0, +)
        let written = rows.map { $0[$0.count - 1].frame.maxX - $0[0].frame.minX }.reduce(0, +)
        font = .systemFont(ofSize: min(58, typed > 0 ? 50 * written / typed : 50))
        for row in rows {
            let indices = Set(row.map(\.word)), strokes = page.strokes.filter { indices.contains($0.word) }
            var x = row[0].frame.minX
            for box in row {
                let text = page.words[box.word], wide = width(text, font)
                // A typed word leaves before the ink reaches it.
                let reach = strokes.first { $0.word == box.word || ($0.points.map(\.x).max() ?? 0) > x - 45 }
                words.append(Word(text: text, x: x, baseline: page.baselines[box.row], before: count, leaves: reach?.start ?? 0, width: wide))
                count += text.count + 1
                x += wide + width(" ", font)
            }
        }
    }

    func draw(in canvas: inout GraphicsContext, at now: Double, typing: ClosedRange<Double>, writing: ClosedRange<Double>) {
        func part(_ from: Double, _ to: Double) -> Double { min(1, max(0, (now - from) / (to - from))) }
        let done = Int(part(typing.lowerBound, typing.upperBound) * Double(count))
        var cursor = words.first.map { CGPoint(x: $0.x, y: $0.baseline) } ?? .zero
        for word in words where done >= word.before {
            let shown = String(word.text.prefix(done - word.before))
            let leaves = writing.lowerBound + word.leaves / duration * (writing.upperBound - writing.lowerBound)
            var layer = canvas
            layer.opacity = 1 - part(leaves - 0.25, leaves - 0.03)
            // Paper stays light in Dark Mode.
            let text = layer.resolve(Text(verbatim: shown).font(Font(font)).foregroundStyle(Color(hex: 0x3A3A3C)))
            layer.draw(text, at: CGPoint(x: word.x, y: word.baseline - font.descender), anchor: .bottomLeading)
            cursor = CGPoint(x: word.x + (shown.count == word.text.count ? word.width : text.measure(in: CGSize(width: 1000, height: 200)).width), y: word.baseline)
        }
        let isBlinking = now > typing.upperBound
        guard now < writing.lowerBound - 0.25, !isBlinking || (now - typing.upperBound).truncatingRemainder(dividingBy: 0.6) < 0.35 else { return }
        canvas.fill(Path(CGRect(x: cursor.x + 6, y: cursor.y - font.pointSize * 0.82, width: 7, height: font.pointSize * 1.08)), with: .color(Color(hex: 0x1B55C4)))
    }
}

/// The pen from the desk, writing a page. It comes from the side before the first stroke, and leaves after the last.
struct WritingPen: View {
    let page: Page
    let width: Double
    /// Points for one unit of the page.
    let scale: Double
    /// Seconds since the first stroke. Less than zero while the pen is coming.
    let time: Double
    /// How long all of the writing takes, in the same seconds.
    let length: Double
    /// Where it comes from and goes to.
    let away: CGPoint

    static let coming = 0.6, leaving = 0.75

    var body: some View {
        if time > -Self.coming, time < length + Self.leaving {
            let tip = place
            DeskPen(width: width)
                // It turns around its tip.
                .rotationEffect(.degrees(-38), anchor: UnitPoint(x: 0.5, y: 0.125 / 9.2))
                .offset(x: tip.x - width / 2, y: tip.y - width * 0.125)
                .allowsHitTesting(false)
        }
    }

    private var place: CGPoint {
        func mix(_ a: CGPoint, _ b: CGPoint, _ part: Double) -> CGPoint { CGPoint(x: a.x + (b.x - a.x) * part, y: a.y + (b.y - a.y) * part) }
        func smooth(_ part: Double) -> Double { let part = min(1, max(0, part)); return part * part * (3 - 2 * part) }
        let pace = page.duration / length
        // Between the strokes a hand doesn't stop at every corner.
        let steps = -3...3
        let sum = steps.map { page.tip(at: max(0, time + Double($0) * 0.014) * pace) }.reduce(CGPoint.zero) { CGPoint(x: $0.x + $1.x, y: $0.y + $1.y) }
        let tip = CGPoint(x: sum.x / Double(steps.count) * scale, y: sum.y / Double(steps.count) * scale)
        if time < 0 { return mix(away, tip, smooth(1 + time / Self.coming)) }
        return mix(tip, away, smooth((time - length) / Self.leaving))
    }
}

nonisolated extension Page {
    /// Where the pen is after so many seconds of writing, also on its way from one stroke to the next.
    func tip(at time: Double) -> CGPoint {
        // The first stroke that is not finished.
        var low = 0, high = strokes.count
        while low < high { let middle = (low + high) / 2; if strokes[middle].end < time { low = middle + 1 } else { high = middle } }
        func spot(_ point: InkPoint) -> CGPoint { CGPoint(x: point.x, y: point.y) }
        guard low < strokes.count else { return strokes.last?.points.last.map(spot) ?? .zero }
        let stroke = strokes[low]
        guard let first = stroke.points.first else { return .zero }
        func between(_ a: CGPoint, _ b: CGPoint, _ part: Double) -> CGPoint { CGPoint(x: a.x + (b.x - a.x) * part, y: a.y + (b.y - a.y) * part) }
        if time < stroke.start {
            guard low > 0, let last = strokes[low - 1].points.last else { return spot(first) }
            let part = (time - strokes[low - 1].end) / max(0.001, stroke.start - strokes[low - 1].end)
            return between(spot(last), spot(first), part * part * (3 - 2 * part))
        }
        let inside = time - stroke.start + first.t
        guard let next = stroke.points.firstIndex(where: { $0.t >= inside }), next > 0 else { return spot(inside <= first.t ? first : stroke.points[stroke.points.count - 1]) }
        let a = stroke.points[next - 1], b = stroke.points[next]
        return between(spot(a), spot(b), (inside - a.t) / max(0.0001, b.t - a.t))
    }
}
