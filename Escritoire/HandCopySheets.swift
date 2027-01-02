import SwiftUI
import UniformTypeIdentifiers

/// The file that is written where somebody chooses.
nonisolated private struct HandFile: FileDocument {
    static let readableContentTypes = [UTType.json]
    let data: Data

    init(data: Data) { self.data = data }
    init(configuration: ReadConfiguration) throws { data = configuration.file.regularFileContents ?? Data() }
    func fileWrapper(configuration: WriteConfiguration) throws -> FileWrapper { FileWrapper(regularFileWithContents: data) }
}

/// Says what a copy is for, and then asks where it goes.
struct SaveHandSheet: View {
    @Environment(HandStore.self) private var hands
    @Environment(\.dismiss) private var dismiss
    @State private var file: HandFile?
    @State private var didFail = false

    var body: some View {
        HandCopySheet(title: "Save a copy", copy: HandCopy(written: hands.written), isSaved: false) {
            Text("Keep it in Files or iCloud Drive, to bring it back on a new iPhone or iPad.")
            Text("Keep it safe: whoever has this file can write in your handwriting.")
        } buttons: {
            Button("Choose a place") { start(hands, file: $file, didFail: $didFail) }.buttonStyle(MainButtonStyle())
        }
        .savesHand($file, didFail: $didFail) { dismiss() }
    }
}

/// Shows a handwriting from a file before it takes the place of the one in use.
struct UseHandSheet: View {
    let copy: HandCopy
    let use: () -> Void
    @Environment(HandStore.self) private var hands
    @State private var file: HandFile?
    @State private var didFail = false
    @State private var isMineSaved = false

    var body: some View {
        HandCopySheet(title: "Use this handwriting?", copy: copy, isSaved: true) {
            if !hands.written.isEmpty { Text("It replaces the handwriting you have now. Letters you already wrote stay as they are.") }
        } buttons: {
            Button("Use this one", action: use).buttonStyle(MainButtonStyle())
            if !hands.written.isEmpty {
                Button(isMineSaved ? "Your copy is saved" : "Save a copy of mine first") { start(hands, file: $file, didFail: $didFail) }
                    .font(.headline)
                    .foregroundStyle(isMineSaved ? Brand.Colors.textQuiet : Brand.Colors.action)
                    .frame(minHeight: Brand.Size.touch)
                    .disabled(isMineSaved)
            }
        }
        .savesHand($file, didFail: $didFail) { isMineSaved = true }
    }
}

private func start(_ hands: HandStore, file: Binding<HandFile?>, didFail: Binding<Bool>) {
    do { file.wrappedValue = HandFile(data: try HandCopy(written: hands.written).data) } catch { didFail.wrappedValue = true }
}

private extension View {
    func savesHand(_ file: Binding<HandFile?>, didFail: Binding<Bool>, done: @escaping () -> Void) -> some View {
        fileExporter(isPresented: Binding { file.wrappedValue != nil } set: { if !$0 { file.wrappedValue = nil } }, document: file.wrappedValue,
                     contentType: .json, defaultFilename: HandCopy.fileName) { result in
            switch result {
            case .success: done()
            case .failure: didFail.wrappedValue = true
            }
        }
        .onDisappear { HandCopy.removeOldFiles() }
        .alert("The copy couldn’t be saved", isPresented: didFail) { Button("OK") {} } message: { Text("Check that there is free storage, or choose another place.") }
    }
}

private struct HandCopySheet<Words: View, Buttons: View>: View {
    let title: LocalizedStringKey
    let copy: HandCopy
    /// It comes from a file, which has a date.
    let isSaved: Bool
    @ViewBuilder let words: Words
    @ViewBuilder let buttons: Buttons
    @Environment(\.dismiss) private var dismiss
    @State private var height = 420.0
    @State private var foot = 0.0

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: Brand.Space.inset) {
                HStack {
                    Text(title).font(.title3.bold()).foregroundStyle(Brand.Colors.text).accessibilityAddTraits(.isHeader)
                    Spacer(minLength: Brand.Space.pair)
                    DeskButton(name: "Close", symbol: "xmark") { dismiss() }
                }
                VStack(spacing: Brand.Space.pair) {
                    HandLine(text: "Dear Grandma, thank you", hand: .mine, copy: copy, ink: .blueBlack).frame(height: 56)
                    VStack(spacing: 0) {
                        Text(HandStore.extras.allSatisfy { copy.written[$0] != nil } ? "\(HandStore.basics.count) phrases, capitals and numbers" : "\(copy.written.count) phrases")
                        if isSaved { Text("Saved on \(copy.saved.formatted(date: .long, time: .omitted))") }
                    }
                    .font(.subheadline)
                    .foregroundStyle(Brand.Colors.textQuiet)
                    .multilineTextAlignment(.center)
                }
                .frame(maxWidth: .infinity)
                .padding(Brand.Space.inset)
                .background(Brand.Colors.surface, in: .rect(cornerRadius: Brand.Radius.card))
                VStack(alignment: .leading, spacing: Brand.Space.pair) { words }.font(.callout).foregroundStyle(Brand.Colors.text).fixedSize(horizontal: false, vertical: true)
                VStack(spacing: Brand.Space.pair) { buttons }.frame(maxWidth: .infinity)
            }
            .padding(20)
            .onGeometryChange(for: Double.self) { $0.size.height } action: { height = $0 }
        }
        .scrollBounceBehavior(.basedOnSize)
        .ignoresSafeArea(.container, edges: .bottom)
        .onGeometryChange(for: Double.self) { $0.safeAreaInsets.bottom } action: { foot = $0 }
        .presentationDetents([.height(height - foot)])
        .presentationSizing(.form.fitted(horizontal: false, vertical: true))
        .presentationBackground(Brand.Colors.ground)
        // Like the sheet of paper behind it.
        .staysLight()
    }
}
