import HandwritingEngine
import SwiftUI

/// Learns the user's handwriting from a few words, one letter in each box.
struct YourHandView: View {
    /// Called when the user wants to write with their own hand.
    var onUse: () -> Void = {}
    @Environment(HandStore.self) private var hands
    @Environment(\.dismiss) private var dismiss
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var phrases = HandStore.basics
    @State private var current = HandStore.basics[0]
    @State private var strokes: [[InkPoint]] = []
    @State private var isFinished = false

    private var row: WritingRow { WritingRow(current) }
    private var doneCount: Int { phrases.count(where: hands.isWritten) }

    var body: some View {
        NavigationStack {
            Group {
                if isFinished { finished } else { capture }
            }
            .screenBackground()
            .navigationTitle("Your hand")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button("Close", systemImage: "xmark") { dismiss() }
                }
            }
        }
        .onAppear {
            if hands.isReady { isFinished = true } else { moveOn() }
        }
    }

    // MARK: Writing the words

    private var capture: some View {
        VStack(spacing: 18) {
            header
            pad
            tray
        }
        .padding(.top, 8)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .safeAreaInset(edge: .bottom) {
            Button(isLast ? "Finish" : "Next") { next() }
                .buttonStyle(MainButtonStyle())
                .disabled(!row.isComplete(strokes))
                .padding(.horizontal)
                .padding(.vertical, 8)
        }
        .sensoryFeedback(.selection, trigger: current)
    }

    private var header: some View {
        VStack(alignment: .leading, spacing: 5) {
            Text("Write “\(current)”").font(.title.bold()).lineLimit(2).minimumScaleFactor(0.7)
            Text("One letter in each box, not joined up.").foregroundStyle(.secondary)
            ProgressView(value: Double(doneCount), total: Double(phrases.count)) {
                Text("\(doneCount) of \(phrases.count) written").font(.callout).monospacedDigit().foregroundStyle(.secondary)
            }
            .padding(.top, 10)
            if hands.saveFailed {
                Label("Your words couldn't be saved. Free up some storage and write these again.", systemImage: "exclamationmark.triangle")
                    .font(.callout)
                    .foregroundStyle(.red)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal)
        .dynamicTypeSize(...DynamicTypeSize.accessibility2)
    }

    private var pad: some View {
        VStack(spacing: 14) {
            ZStack {
                PaperStack(paper: Occasion.thankYou.paper.plain)
                PaperSheet()
                BoxGuides(row: row).accessibilityHidden(true)
                InkPad(row: row, strokes: $strokes)
                    .accessibilityElement()
                    .accessibilityLabel("Writing pad for \(current)")
                    .accessibilityAddTraits(.allowsDirectInteraction)
            }
            .frame(minHeight: 150, maxHeight: 270)
            HStack {
                Button("Undo", systemImage: "arrow.uturn.backward") { strokes.removeLast() }
                Spacer()
                Button("Start over") { strokes = [] }
            }
            .buttonStyle(.bordered)
            .buttonBorderShape(.capsule)
            .controlSize(.large)
            .font(.callout.weight(.medium))
            .disabled(strokes.isEmpty)
            .dynamicTypeSize(...DynamicTypeSize.accessibility1)
        }
        .padding(.horizontal, 10)
    }

    private var tray: some View {
        ScrollViewReader { scroll in
            ScrollView(.horizontal) {
                HStack(spacing: 10) {
                    ForEach(phrases, id: \.self) { phrase in
                        Button {
                            strokes = []
                            current = phrase
                        } label: {
                            PhraseTile(phrase: phrase, strokes: hands.written[phrase], isCurrent: phrase == current)
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel(hands.isWritten(phrase) ? "Write \(phrase) again" : "Write \(phrase)")
                        .accessibilityAddTraits(phrase == current ? .isSelected : [])
                    }
                }
                .padding(.horizontal)
                .padding(.vertical, 6)
            }
            .scrollIndicators(.hidden)
            .scrollClipDisabled()
            .onChange(of: current, initial: true) { _, phrase in
                withAnimation(reduceMotion ? nil : .smooth) { scroll.scrollTo(phrase, anchor: .center) }
            }
        }
    }

    private var isLast: Bool {
        doneCount == phrases.count || (doneCount == phrases.count - 1 && !hands.isWritten(current))
    }

    private func next() {
        let words = strokes
        strokes = []
        hands.keep(words, for: current)
        if doneCount == phrases.count { isFinished = true } else { moveOn() }
    }

    private func moveOn() {
        let start = phrases.firstIndex(of: current) ?? 0
        if let next = (phrases[start...] + phrases[..<start]).first(where: { !hands.isWritten($0) }) { current = next }
    }

    // MARK: Afterwards

    private var finished: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 24) {
                PaperStack()
                    .overlay {
                        HandLine(text: "Dear Grandma, thank you", hand: .mine, ink: .blueBlack)
                            .padding(.horizontal, 30)
                            .id(hands.revision)
                    }
                    .frame(height: 180)
                    .padding(.horizontal, 10)
                VStack(alignment: .leading, spacing: 6) {
                    Text("Your handwriting is ready").font(.title2.bold())
                    Text(hands.hasExtras ? "Tap below to change any of your words."
                         : "Capitals and numbers you haven’t written yet are borrowed from a built-in handwriting.")
                        .foregroundStyle(.secondary)
                }
                VStack(alignment: .leading, spacing: 10) {
                    if !hands.hasExtras { Button("Add capitals and numbers") { open(HandStore.extras) } }
                    Button("Change my words") { open(hands.hasExtras ? HandStore.basics + HandStore.extras : HandStore.basics) }
                }
                .buttonStyle(.bordered)
                .buttonBorderShape(.capsule)
                .controlSize(.large)
            }
            .padding()
        }
        .safeAreaInset(edge: .bottom) {
            Button("Use my handwriting") {
                onUse()
                dismiss()
            }
            .buttonStyle(MainButtonStyle())
            .padding(.horizontal)
            .padding(.vertical, 8)
        }
    }

    private func open(_ list: [String]) {
        phrases = list
        current = list[0]
        moveOn()
        isFinished = false
    }
}

/// A small tile showing words you wrote, or an empty place for them.
private struct PhraseTile: View {
    let phrase: String
    let strokes: [[InkPoint]]?
    let isCurrent: Bool

    var body: some View {
        ZStack {
            if let strokes {
                PaperSheet(radius: 12)
                RowShape(row: WritingRow(phrase), strokes: strokes).fill(InkColor.blueBlack.color)
            } else {
                Color.clear.well(radius: 12)
                Text(phrase).font(.system(size: 17)).foregroundStyle(isCurrent ? .primary : .secondary)
            }
        }
        .overlay { if isCurrent { RoundedRectangle(cornerRadius: 14).strokeBorder(.tint, lineWidth: 2.5).padding(-3) } }
        .frame(width: 104, height: 58)
        .contentShape(.rect)
    }
}

nonisolated private struct RowShape: Shape {
    let row: WritingRow
    let strokes: [[InkPoint]]

    func path(in rect: CGRect) -> Path {
        let placement = RowPlacement(row, in: rect.size)
        var path = Path()
        for stroke in strokes { path.addPath(Path(Ink.outline(stroke.map(placement.toPad), width: 1.5))) }
        return path
    }
}

/// The light boxes, the writing line and the small-letter line.
private struct BoxGuides: View {
    let row: WritingRow

    var body: some View {
        Canvas { canvas, size in
            let placement = RowPlacement(row, in: size)
            let ink = InkColor.blueBlack.color
            for box in row.boxes {
                let rect = placement.rect(of: box)
                canvas.fill(Path(roundedRect: rect, cornerRadius: 6), with: .color(ink.opacity(0.055)))
                canvas.draw(Text(String(box.character)).font(.system(size: 15)).foregroundStyle(ink.opacity(0.75)),
                            at: CGPoint(x: rect.midX, y: rect.maxY + 12))
            }
            func line(_ y: Double) -> Path {
                Path { path in
                    path.move(to: CGPoint(x: placement.origin.x, y: y))
                    path.addLine(to: CGPoint(x: placement.origin.x + row.width * placement.unit, y: y))
                }
            }
            canvas.stroke(line(placement.origin.y - placement.unit), with: .color(ink.opacity(0.32)),
                          style: StrokeStyle(lineWidth: 1, dash: [5, 5]))
            canvas.stroke(line(placement.origin.y), with: .color(ink.opacity(0.5)), lineWidth: 1.3)
        }
    }
}
