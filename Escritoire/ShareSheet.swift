import Photos
import SwiftUI

/// Everything that can be done with a finished page.
struct ShareSheet: View {
    let title: String
    let drawing: PageDrawing
    let ink: InkColor
    let paper: Paper

    @Environment(\.dismiss) private var dismiss
    @Environment(\.openURL) private var openURL
    @State private var inkOnly = false
    @State private var files: PageExport.Files?
    @State private var preview: UIImage?
    @State private var done: Set<Action> = []
    @State private var isSaving = false
    @State private var problem: Problem?

    private enum Action { case saved, copied }

    private enum Problem: Identifiable {
        case making, saving, notAllowed, printing
        var id: Self { self }

        var title: String {
            switch self {
            case .making: "The page couldn’t be prepared"
            case .saving: "The page wasn’t saved"
            case .notAllowed: "Photos is turned off for this app"
            case .printing: "The page couldn’t be printed"
            }
        }

        var advice: String {
            switch self {
            case .making, .saving: "Check that your iPhone has free storage, then try again."
            case .notAllowed: "Turn on Photos in Settings to save your pages there."
            case .printing: "Check the printer, then try again."
            }
        }
    }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    picture
                    Picker("Style", selection: $inkOnly) {
                        Text("On paper").tag(false)
                        Text("Ink only").tag(true)
                    }
                    .pickerStyle(.segmented)
                    .listRowSeparator(.hidden)
                } footer: {
                    if inkOnly { Text("Images have a clear background. Good for your own paper or a design.") }
                }
                Section {
                    Button { save() } label: {
                        row(done.contains(.saved) ? "Saved to Photos" : "Save to Photos", done.contains(.saved) ? "checkmark" : "square.and.arrow.down")
                    }
                    ShareLink(items: files?.images ?? []) { row("Share as image", "photo") }
                    ShareLink(item: files?.pdf ?? .temporaryDirectory) { row("Share as PDF", "doc") }
                    Button { printPage() } label: { row("Print", "printer") }
                    Button { copy() } label: { row(done.contains(.copied) ? "Copied" : "Copy image", done.contains(.copied) ? "checkmark" : "doc.on.doc") }
                }
                .disabled(files == nil)
            }
            .scrollContentBackground(.hidden)
            .background(Brand.Colors.ground)
            .navigationTitle("Save or share")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { DoneItem { dismiss() } }
            .sensoryFeedback(.success, trigger: done) { old, new in new.count > old.count }
            .alert(problem?.title ?? "", isPresented: Binding { problem != nil } set: { if !$0 { problem = nil } }, presenting: problem) { problem in
                if problem == .notAllowed {
                    Button("Open Settings") {
                        if let url = URL(string: UIApplication.openSettingsURLString) { openURL(url) }
                    }
                    Button("Not now", role: .cancel) {}
                } else {
                    Button("OK") {}
                }
            } message: { Text($0.advice) }
        }
        .task(id: inkOnly) { await makeFiles() }
        .onDisappear { PageExport.removeOldFiles() }
    }

    private func row(_ title: LocalizedStringKey, _ symbol: String) -> some View {
        Label(title, systemImage: symbol)
            .contentTransition(.symbolEffect(.replace))
            .frame(maxWidth: .infinity, alignment: .leading)
            .contentShape(.rect)
    }

    /// The real file, so that what you see is what you send.
    private var picture: some View {
        VStack(spacing: 10) {
            ZStack {
                if let preview {
                    Image(uiImage: preview)
                        .resizable()
                        .scaledToFit()
                        .background(.white)
                        .clipShape(.rect(cornerRadius: 3))
                        .shadow(color: .black.opacity(0.18), radius: 8, y: 5)
                        .accessibilityLabel("The page as it will be shared")
                } else {
                    ProgressView()
                }
            }
            .frame(height: 260)
            .frame(maxWidth: .infinity)
            if let files, files.sheets > 1 {
                Text(files.images.count > 1 ? "\(files.sheets) pages" : "1 image, or \(files.sheets) pages as PDF").font(.callout).foregroundStyle(.secondary)
            }
        }
        .padding(.vertical, 8)
        .listRowSeparator(.hidden)
    }

    private func makeFiles() async {
        files = nil
        done = []
        let export = PageExport(drawing: drawing, ink: ink, paper: paper, inkOnly: inkOnly)
        do {
            let new = try await export.write(named: fileName)
            guard !Task.isCancelled else { return }
            preview = await UIImage(contentsOfFile: new.images[0].path)?.byPreparingThumbnail(ofSize: CGSize(width: 800, height: 800 * thumbnailRatio))
            files = new
        } catch is CancellationError {
        } catch {
            if !Task.isCancelled { problem = .making }
        }
    }

    private var thumbnailRatio: Double {
        let size = drawing.page.size
        return size.height <= size.width * 2 ? size.height / size.width : 1.414
    }

    private var fileName: String {
        let name = title.components(separatedBy: CharacterSet(charactersIn: "/\\:?%*|\"<>").union(.newlines)).joined(separator: " ")
            .trimmingCharacters(in: .whitespaces.union(.punctuationCharacters))
        return name.isEmpty ? "Page" : String(name.prefix(50))
    }

    // MARK: Actions

    private func save() {
        guard let files, !done.contains(.saved), !isSaving else { return }
        isSaving = true
        Task {
            defer { isSaving = false }
            guard await PHPhotoLibrary.requestAuthorization(for: .addOnly) == .authorized else { return problem = .notAllowed }
            do {
                try await PhotoSaver.save(files.images)
                done.insert(.saved)
            } catch {
                problem = .saving
            }
        }
    }

    private func copy() {
        guard let files else { return }
        let type = inkOnly ? "public.png" : "public.jpeg"
        let items = files.images.compactMap { try? Data(contentsOf: $0) }.map { [type: $0] }
        guard items.count == files.images.count else { return problem = .making }
        UIPasteboard.general.items = items
        done.insert(.copied)
    }

    private func printPage() {
        guard let files, let data = try? Data(contentsOf: files.pdf) else { return }
        let printer = UIPrintInteractionController()
        let info = UIPrintInfo.printInfo()
        info.jobName = fileName
        info.outputType = .general
        printer.printInfo = info
        printer.printingItem = data
        printer.present(animated: true) { _, _, error in
            if error != nil { problem = .printing }
        }
    }
}

/// Photos runs its changes on a thread of its own, so this must not belong to the main thread.
nonisolated enum PhotoSaver {
    static func save(_ images: [URL]) async throws {
        try await PHPhotoLibrary.shared().performChanges {
            for url in images {
                PHAssetCreationRequest.forAsset().addResource(with: .photo, fileURL: url, options: nil)
            }
        }
    }
}
