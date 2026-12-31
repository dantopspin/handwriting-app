import HandwritingEngine
import SwiftUI

/// Asks for a few words at a time, one letter in each box.
struct CaptureView: View {
    @Bindable var model: HandModel
    @State private var strokes: [[InkPoint]] = []
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private var row: WritingRow { WritingRow(model.current) }

    var body: some View {
        VStack(spacing: 20) {
            header
            pad
            tray
        }
        .padding(.top, 8)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .background(Color(.systemGroupedBackground), ignoresSafeAreaEdges: .all)
        .navigationTitle("Your hand")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            if model.canWritePage {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("See the page") { model.isShowingPage = true }
                }
            }
        }
        .safeAreaInset(edge: .bottom) { nextButton }
        .sensoryFeedback(.selection, trigger: model.current)
    }

    private var header: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text("Write “\(model.current)”")
                .font(.title.bold())
                .lineLimit(2)
                .minimumScaleFactor(0.7)
            Text("One letter in each box, not joined up.")
                .foregroundStyle(.secondary)
            ProgressView(value: Double(model.doneCount), total: Double(HandModel.phrases.count)) {
                Text("\(model.doneCount) of \(HandModel.phrases.count) written")
                    .font(.subheadline)
                    .monospacedDigit()
                    .foregroundStyle(.secondary)
            }
            .padding(.top, 6)
            if model.saveFailed {
                Label("Your words couldn't be saved. Free up some storage and write these again.", systemImage: "exclamationmark.triangle")
                    .font(.subheadline)
                    .foregroundStyle(.red)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal)
        .dynamicTypeSize(...DynamicTypeSize.accessibility2)
    }

    private var pad: some View {
        VStack(spacing: 8) {
            ZStack {
                PaperSheet()
                BoxGuides(row: row)
                    .accessibilityHidden(true)
                InkPad(row: row, strokes: $strokes)
                    .accessibilityElement()
                    .accessibilityLabel("Writing pad for \(model.current)")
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
            .disabled(strokes.isEmpty)
            .dynamicTypeSize(...DynamicTypeSize.accessibility1)
        }
        .padding(.horizontal, 8)
    }

    private var tray: some View {
        ScrollViewReader { scroll in
            ScrollView(.horizontal) {
                HStack(spacing: 8) {
                    ForEach(HandModel.phrases, id: \.self) { phrase in
                        Button {
                            strokes = []
                            model.current = phrase
                        } label: {
                            PhraseTile(phrase: phrase, strokes: model.written[phrase], isCurrent: phrase == model.current)
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel(model.isWritten(phrase) ? "Write \(phrase) again" : "Write \(phrase)")
                        .accessibilityAddTraits(phrase == model.current ? .isSelected : [])
                    }
                }
                .padding(.horizontal)
                .padding(.vertical, 8)
            }
            .scrollIndicators(.hidden)
            .onChange(of: model.current, initial: true) { _, phrase in
                withAnimation(reduceMotion ? nil : .smooth) { scroll.scrollTo(phrase, anchor: .center) }
            }
        }
    }

    private var isLastMissing: Bool {
        model.doneCount == HandModel.phrases.count - 1 && !model.isWritten(model.current)
    }

    private var nextButton: some View {
        Button {
            let words = strokes
            strokes = []
            model.keep(words)
        } label: {
            MainButtonLabel(title: model.isDone || isLastMissing ? "Write the page" : "Next")
        }
        .buttonStyle(.borderedProminent)
        .buttonBorderShape(.capsule)
        .controlSize(.large)
        .disabled(!row.isComplete(strokes))
        .padding(.horizontal)
        .padding(.vertical, 8)
    }
}

/// The light boxes, the writing line and the small-letter line.
private struct BoxGuides: View {
    let row: WritingRow

    var body: some View {
        Canvas { canvas, size in
            let placement = RowPlacement(row, in: size)
            let unit = placement.unit
            for box in row.boxes {
                let rect = placement.rect(of: box)
                canvas.fill(Path(roundedRect: rect, cornerRadius: 6), with: .color(Paper.ink.opacity(0.055)))
                canvas.draw(Text(String(box.character)).font(.system(size: 13)).foregroundStyle(Paper.ink.opacity(0.65)),
                            at: CGPoint(x: rect.midX, y: rect.maxY + 11))
            }
            func line(_ y: Double) -> Path {
                Path { path in
                    path.move(to: CGPoint(x: placement.origin.x, y: y))
                    path.addLine(to: CGPoint(x: placement.origin.x + row.width * unit, y: y))
                }
            }
            canvas.stroke(line(placement.origin.y - unit), with: .color(Paper.ink.opacity(0.28)),
                          style: StrokeStyle(lineWidth: 1, dash: [5, 5]))
            canvas.stroke(line(placement.origin.y), with: .color(Paper.ink.opacity(0.45)), lineWidth: 1.2)
        }
    }
}
