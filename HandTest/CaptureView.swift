import HandwritingEngine
import SwiftUI

/// Asks for one letter at a time.
struct CaptureView: View {
    @Bindable var model: HandModel
    @State private var strokes: [[InkPoint]] = []
    @State private var padHeight = 0.0
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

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
        .safeAreaInset(edge: .bottom) { nextButton }
        .sensoryFeedback(.selection, trigger: model.current)
    }

    private var header: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text("Write \(model.current.spokenName)")
                .font(.title.bold())
                .lineLimit(2)
                .minimumScaleFactor(0.7)
            Text(model.version == 0 ? "The way you normally would." : "Once more, a little differently.")
                .foregroundStyle(.secondary)
            ProgressView(value: Double(model.doneCount), total: Double(model.characters.count)) {
                Text("\(model.doneCount) of \(model.characters.count) written")
                    .font(.subheadline)
                    .monospacedDigit()
                    .foregroundStyle(.secondary)
            }
            .padding(.top, 6)
            if model.saveFailed {
                Label("Your letters couldn't be saved. Free up some storage and write this one again.", systemImage: "exclamationmark.triangle")
                    .font(.subheadline)
                    .foregroundStyle(.red)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal)
        .dynamicTypeSize(...DynamicTypeSize.accessibility2)
    }

    private var pad: some View {
        ZStack(alignment: .topTrailing) {
            PaperSheet()
            GeometryReader { area in
                Path { path in
                    path.move(to: CGPoint(x: 20, y: area.size.height * PadGuide.xHeightLine))
                    path.addLine(to: CGPoint(x: area.size.width - 20, y: area.size.height * PadGuide.xHeightLine))
                }
                .stroke(Paper.ink.opacity(0.25), style: StrokeStyle(lineWidth: 1.5, dash: [7, 6]))
                Path { path in
                    path.move(to: CGPoint(x: 20, y: area.size.height * PadGuide.baseline))
                    path.addLine(to: CGPoint(x: area.size.width - 20, y: area.size.height * PadGuide.baseline))
                }
                .stroke(Paper.ink.opacity(0.4), lineWidth: 1.5)
            }
            .accessibilityHidden(true)
            InkPad(strokes: $strokes)
                .accessibilityElement()
                .accessibilityLabel("Writing pad for \(model.current.spokenName)")
                .accessibilityAddTraits(.allowsDirectInteraction)
            if !strokes.isEmpty {
                Button("Clear", systemImage: "arrow.uturn.backward") { strokes = [] }
                    .labelStyle(.iconOnly)
                    .buttonStyle(.bordered)
                    .buttonBorderShape(.circle)
                    .controlSize(.large)
                    .tint(Paper.ink)
                    .padding(8)
            }
        }
        .onGeometryChange(for: CGFloat.self, of: \.size.height) { padHeight = $0 }
        .frame(minHeight: 180, maxHeight: 380)
        .padding(.horizontal)
    }

    private var tray: some View {
        ScrollViewReader { scroll in
            ScrollView(.horizontal) {
                HStack(spacing: 8) {
                    ForEach(model.characters, id: \.self) { character in
                        Button {
                            strokes = []
                            model.current = character
                        } label: {
                            LetterTile(character: character, glyph: model.glyph(for: character), isCurrent: character == model.current)
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel(model.isWritten(character) ? "Write \(character.spokenName) again" : "Write \(character.spokenName)")
                        .accessibilityAddTraits(character == model.current ? .isSelected : [])
                    }
                }
                .padding(.horizontal)
                .padding(.vertical, 8)
            }
            .scrollIndicators(.hidden)
            .onChange(of: model.current, initial: true) { _, character in
                withAnimation(reduceMotion ? nil : .smooth) { scroll.scrollTo(character, anchor: .center) }
            }
        }
    }

    private var isLastMissing: Bool {
        model.doneCount == model.characters.count - 1 && !model.isWritten(model.current)
    }

    private var nextButton: some View {
        Button {
            if strokes.isEmpty {
                model.isShowingPage = true
            } else {
                let glyph = PadGuide.glyph(from: strokes, height: padHeight)
                strokes = []
                model.keep(glyph)
            }
        } label: {
            MainButtonLabel(title: model.isDone || isLastMissing ? "Write the page" : "Next letter")
        }
        .buttonStyle(.borderedProminent)
        .buttonBorderShape(.capsule)
        .controlSize(.large)
        .disabled(strokes.isEmpty && !model.isDone)
        .padding(.horizontal)
        .padding(.vertical, 8)
    }
}
