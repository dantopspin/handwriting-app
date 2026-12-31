import HandwritingEngine
import SwiftUI

/// The finished letter, written stroke by stroke in your own hand.
struct PageView: View {
    let model: HandModel
    @State private var result: CheckedWriter.Result?
    @State private var drawing: InkDrawing?
    @State private var started = Date.now
    @State private var isWriting = false
    @State private var seed: UInt64 = 1
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    /// The whole letter is written in about this many seconds.
    private let writingTime = 9.0

    var body: some View {
        ScrollView {
            VStack(spacing: 20) {
                paper
                status
            }
            .padding()
        }
        .background(Color(.systemGroupedBackground), ignoresSafeAreaEdges: .all)
        .navigationTitle("Dear Grandma")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Menu("Letters", systemImage: "ellipsis") {
                    Button("Change my letters", systemImage: "pencil") { model.edit(version: 0) }
                    Button(model.hasSecondVersions ? "Change second versions" : "Add second versions",
                           systemImage: "plus.square.on.square") { model.edit(version: 1) }
                }
            }
        }
        .safeAreaInset(edge: .bottom) {
            Button { seed += 1 } label: {
                MainButtonLabel(title: "Write it again")
            }
            .buttonStyle(.borderedProminent)
            .buttonBorderShape(.capsule)
            .controlSize(.large)
            .disabled(result == nil)
            .padding(.horizontal)
            .padding(.vertical, 8)
        }
        .task(id: seed) { await write() }
    }

    private var paper: some View {
        let size = result?.page.size ?? CGSize(width: 1000, height: 900)
        return TimelineView(.animation(paused: !isWriting)) { context in
            Canvas { canvas, area in
                guard let drawing else { return }
                canvas.scaleBy(x: area.width / size.width, y: area.width / size.width)
                let part = isWriting ? context.date.timeIntervalSince(started) / writingTime : 1
                drawing.draw(in: &canvas, part: part)
            }
        }
        .aspectRatio(size, contentMode: .fit)
        .background { PaperSheet() }
        .accessibilityElement()
        .accessibilityLabel("Your letter")
        .accessibilityValue(HandModel.letter)
    }

    @ViewBuilder private var status: some View {
        if let result {
            let words = result.misread.map { result.page.words[$0].trimmingCharacters(in: .punctuationCharacters) }
            Group {
                if !result.wasChecked {
                    Label("The spelling check couldn't run.", systemImage: "questionmark.circle")
                } else if words.isEmpty {
                    Label("Every word reads back correctly.", systemImage: "checkmark.circle")
                } else {
                    Label("Hard to read: \(words.formatted(.list(type: .and))). Writing those letters again may help.",
                          systemImage: "exclamationmark.circle")
                }
            }
            .font(.subheadline)
            .foregroundStyle(.secondary)
            .frame(maxWidth: .infinity, alignment: .leading)
        } else {
            ProgressView("Checking the spelling…")
        }
    }

    private func write() async {
        result = nil
        drawing = nil
        isWriting = false
        let checked = await CheckedWriter().write(HandModel.letter, in: model.hand, seed: seed)
        guard !Task.isCancelled else { return }
        drawing = InkDrawing(page: checked.page)
        result = checked
        guard !reduceMotion else { return }
        started = .now
        isWriting = true
        try? await Task.sleep(for: .seconds(writingTime))
        if !Task.isCancelled { isWriting = false }
    }
}

/// The page's ink, prepared once so that each animation frame only builds the stroke being written.
struct InkDrawing {
    private let page: Page
    private let paths: [Path]

    init(page: Page) {
        self.page = page
        paths = page.strokes.map { Path(Ink.outline($0.points, width: page.penWidth)) }
    }

    func draw(in canvas: inout GraphicsContext, part: Double) {
        let now = part * page.duration
        for (stroke, path) in zip(page.strokes, paths) {
            if part >= 1 || stroke.end <= now {
                canvas.fill(path, with: .color(Paper.ink))
            } else if stroke.start < now {
                canvas.fill(Path(Ink.outline(stroke.points, width: page.penWidth, until: now - stroke.start)), with: .color(Paper.ink))
            } else {
                break
            }
        }
    }
}
