import PhotosUI
import SwiftUI
import VisionKit

/// Shows which lines were found in photos of a page, and lets some of them be left out.
struct PhotoReader: View {
    let add: ([PagePart.Content]) -> Void
    @Environment(\.dismiss) private var dismiss
    @State private var photos: [Photo] = []
    @State private var chosen: [PhotosPickerItem] = []
    @State private var isScanning = false
    @State private var isReading = false
    @State private var couldNotOpen = false

    private struct Photo: Identifiable {
        let id = UUID()
        var image: UIImage
        var lines: [TextImport.PhotoLine]
        var leftOut: Set<Int> = []
    }

    private var found: Int { photos.map { $0.lines.count - $0.leftOut.count }.reduce(0, +) }

    var body: some View {
        NavigationStack {
            Group {
                if photos.isEmpty { start } else { result }
            }
            .screenBackground()
            .navigationTitle("Photo of a page")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) { Button("Close", systemImage: "xmark") { dismiss() } }
            }
        }
        .fullScreenCover(isPresented: $isScanning) {
            PageCamera { images in
                isScanning = false
                if !images.isEmpty { read(images) }
            }
            .ignoresSafeArea()
        }
        .onChange(of: chosen) { if !chosen.isEmpty { open(chosen) } }
    }

    private var start: some View {
        VStack(spacing: Brand.Space.item) {
            Spacer()
            if isReading {
                ProgressView()
                Text("Looking for words…").foregroundStyle(Brand.Colors.textQuiet)
            } else {
                Text(couldNotOpen ? "This photo can’t be opened" : "Add words from paper").brandType(.heading).foregroundStyle(Brand.Colors.text)
                Text(couldNotOpen ? "Choose another one." : "Printed pages work best. Clear handwriting often works too.")
                    .foregroundStyle(Brand.Colors.textQuiet)
                    .multilineTextAlignment(.center)
            }
            Spacer()
            if VNDocumentCameraViewController.isSupported {
                Button("Take a photo") { isScanning = true }.buttonStyle(MainButtonStyle())
                picker.foregroundStyle(Brand.Colors.text).frame(minHeight: Brand.Size.touch)
            } else {
                picker.buttonStyle(MainButtonStyle())
            }
        }
        .disabled(isReading)
        .padding(.horizontal)
        .padding(.bottom, Brand.Space.pair)
        .frame(maxWidth: .infinity)
    }

    private var picker: some View {
        PhotosPicker(selection: $chosen, maxSelectionCount: 10, selectionBehavior: .ordered, matching: .images) {
            Text("Choose a photo")
        }
    }

    private var result: some View {
        ScrollView {
            VStack(spacing: Brand.Space.inset) {
                ForEach($photos) { $photo in page($photo) }
            }
            .padding(.horizontal)
            .padding(.vertical, Brand.Space.item)
        }
        .safeAreaInset(edge: .bottom) {
            VStack(alignment: .leading, spacing: Brand.Space.bind) {
                Text(photos.allSatisfy(\.lines.isEmpty) ? "No words found" : found == 1 ? "1 line found" : "\(found) lines found")
                    .brandType(.heading).foregroundStyle(Brand.Colors.text)
                    .contentTransition(.numericText())
                Text(photos.allSatisfy(\.lines.isEmpty) ? "Try again in more light, closer to the page." : "Tap a line to leave it out.")
                    .foregroundStyle(Brand.Colors.textQuiet)
                Button("Use this text", action: use)
                    .buttonStyle(MainButtonStyle())
                    .disabled(found == 0)
                    .padding(.top, Brand.Space.item)
                Button("Take another photo") { photos = []; chosen = [] }
                    .foregroundStyle(Brand.Colors.text)
                    .frame(maxWidth: .infinity, minHeight: Brand.Size.touch)
            }
            .padding(.horizontal)
            .padding(.vertical, Brand.Space.pair)
            .background(.bar)
        }
    }

    private func page(_ photo: Binding<Photo>) -> some View {
        Image(uiImage: photo.wrappedValue.image)
            .resizable()
            .scaledToFit()
            .accessibilityHidden(true)
            .overlay {
                GeometryReader { area in
                    ForEach(photo.wrappedValue.lines.indices, id: \.self) { index in
                        line(index, of: photo)
                    }
                    // Small print is hard to hit, so a tap goes to the nearest line.
                    Color.clear.contentShape(.rect).accessibilityHidden(true).onTapGesture { point in
                        let distances = photo.wrappedValue.lines.map { Self.distance(from: point, to: $0, in: area.size) }
                        if let nearest = distances.indices.min(by: { distances[$0] < distances[$1] }), distances[nearest] < Brand.Size.touch / 2 {
                            toggle(nearest, of: photo)
                        }
                    }
                }
            }
            .clipShape(.rect(cornerRadius: Brand.Radius.card))
            .brandDepth(.control)
    }

    private func line(_ index: Int, of photo: Binding<Photo>) -> some View {
        let line = photo.wrappedValue.lines[index], isOn = !photo.wrappedValue.leftOut.contains(index)
        let shape = LineShape(corners: line.corners)
        return shape
            .fill(isOn ? Brand.Colors.selection.opacity(0.18) : .clear)
            .overlay { shape.stroke(isOn ? Brand.Colors.selection : Color.gray.opacity(0.7), style: StrokeStyle(lineWidth: isOn ? 1 : 0.75, lineJoin: .round, dash: isOn ? [] : [4, 3])) }
            .sensoryFeedback(.selection, trigger: isOn)
            .accessibilityElement()
            .accessibilityLabel(line.line.text)
            .accessibilityAddTraits(isOn ? [.isButton, .isSelected] : .isButton)
            .accessibilityAction { toggle(index, of: photo) }
    }

    private func toggle(_ index: Int, of photo: Binding<Photo>) {
        withAnimation(Brand.Motion.tap) { photo.wrappedValue.leftOut.formSymmetricDifference([index]) }
    }

    /// From a point to the middle of a line of text.
    private static func distance(from point: CGPoint, to line: TextImport.PhotoLine, in size: CGSize) -> Double {
        func middle(_ a: Int, _ b: Int) -> CGPoint {
            CGPoint(x: (line.corners[a].x + line.corners[b].x) / 2 * size.width, y: (line.corners[a].y + line.corners[b].y) / 2 * size.height)
        }
        let start = middle(0, 3), end = middle(1, 2), dx = end.x - start.x, dy = end.y - start.y
        let along = min(1, max(0, ((point.x - start.x) * dx + (point.y - start.y) * dy) / max(1, dx * dx + dy * dy)))
        return hypot(point.x - start.x - along * dx, point.y - start.y - along * dy)
    }

    private struct LineShape: Shape {
        let corners: [CGPoint]
        nonisolated func path(in rect: CGRect) -> Path {
            Path { path in
                path.addLines(corners.map { CGPoint(x: rect.minX + $0.x * rect.width, y: rect.minY + $0.y * rect.height) })
                path.closeSubpath()
            }
        }
    }

    private func open(_ items: [PhotosPickerItem]) {
        isReading = true
        Task {
            var images: [UIImage] = []
            for item in items {
                if let data = try? await item.loadTransferable(type: Data.self), let image = UIImage(data: data) { images.append(image) }
            }
            couldNotOpen = images.isEmpty
            if images.isEmpty { isReading = false; chosen = [] } else { read(images) }
        }
    }

    private func read(_ images: [UIImage]) {
        isReading = true
        Task {
            var new: [Photo] = []
            for image in images {
                let (upright, lines) = await Self.lines(in: image)
                new.append(Photo(image: upright, lines: lines))
            }
            photos = new
            isReading = false
        }
    }

    @concurrent
    private nonisolated static func lines(in image: UIImage) async -> (UIImage, [TextImport.PhotoLine]) {
        // Large enough to read small print, and turned the right way up.
        let scale = min(1, 3000 / max(image.size.width * image.scale, image.size.height * image.scale))
        let size = CGSize(width: image.size.width * image.scale * scale, height: image.size.height * image.scale * scale)
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        format.opaque = true
        let upright = UIGraphicsImageRenderer(size: size, format: format).image { _ in image.draw(in: CGRect(origin: .zero, size: size)) }
        return (upright, upright.cgImage.map(TextImport.lines(in:)) ?? [])
    }

    private func use() {
        let texts = photos.map { photo in
            TextImport.paragraphs(TextImport.inColumns(photo.lines.indices.filter { !photo.leftOut.contains($0) }.map { photo.lines[$0].line }))
        }
        let text = TextImport.clean(texts.filter { !$0.isEmpty }.joined(separator: "\n\n"))
        dismiss()
        if !text.isEmpty { add([.text(text)]) }
    }
}

/// Apple's camera for paper. It finds the page by itself and makes it straight.
private struct PageCamera: UIViewControllerRepresentable {
    let finish: ([UIImage]) -> Void

    func makeUIViewController(context: Context) -> VNDocumentCameraViewController {
        let camera = VNDocumentCameraViewController()
        camera.delegate = context.coordinator
        return camera
    }

    func updateUIViewController(_ camera: VNDocumentCameraViewController, context: Context) {}
    func makeCoordinator() -> Coordinator { Coordinator(finish: finish) }

    final class Coordinator: NSObject, VNDocumentCameraViewControllerDelegate {
        let finish: ([UIImage]) -> Void
        init(finish: @escaping ([UIImage]) -> Void) { self.finish = finish }

        func documentCameraViewController(_ controller: VNDocumentCameraViewController, didFinishWith scan: VNDocumentCameraScan) {
            finish((0..<scan.pageCount).map(scan.imageOfPage(at:)))
        }
        func documentCameraViewControllerDidCancel(_ controller: VNDocumentCameraViewController) { finish([]) }
        func documentCameraViewController(_ controller: VNDocumentCameraViewController, didFailWithError error: Error) { finish([]) }
    }
}
