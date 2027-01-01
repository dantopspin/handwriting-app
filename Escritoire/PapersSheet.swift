import PhotosUI
import SwiftUI
import VisionKit

/// Every paper in groups. The page above changes with each tap.
struct PapersSheet: View {
    let letter: Letter
    let choose: (Paper) -> Void
    @Environment(\.dynamicTypeSize) private var typeSize

    @Environment(\.isWidePanel) private var isWide
    @State private var own = OwnPapers.all
    @State private var isAsking = false
    @State private var isScanning = false
    @State private var isPicking = false
    @State private var picked: PhotosPickerItem?
    @State private var isAdding = false
    @State private var couldNotAdd = false
    @State private var renamed: Paper?
    @State private var newName = ""
    @State private var deleted: Paper?

    /// Somebody's own papers, those that suit the page, or a group.
    private enum Shelf: Hashable {
        case yours
        case suggested
        case group(Paper.Group)

        static let all: [Shelf] = [.yours, .suggested] + Paper.Group.allCases.map(Shelf.group)
    }

    var body: some View {
        let paper = letter.paper, occasion = letter.occasion
        // In a low panel the sizes stand beside the papers.
        (isWide ? AnyLayout(HStackLayout(alignment: .top, spacing: 0)) : AnyLayout(VStackLayout(spacing: 0))) {
            PageSizes(chosen: letter.size) { letter.size = $0 }.frame(maxWidth: isWide ? 330 : .infinity)
            ShelfList(shelves: Shelf.all, name: { shelf in
                switch shelf {
                case .yours: String(localized: "Yours")
                case .suggested: occasion.papersName
                case .group(let group): group.rawValue
                }
            }, items: { shelf in
                switch shelf {
                case .yours: [Self.newPhoto] + own
                case .suggested: occasion.papers
                case .group(let group): group.papers
                }
            }, columns: (typeSize.isAccessibilitySize ? 2 : 3) + (isWide ? 1 : 0),
                      start: (paper.photo != nil ? .yours : occasion.papers.contains(paper) ? .suggested : .group(paper.group), paper)) { shelf in
                if shelf == .yours {
                    Text(isAdding ? "Adding your paper…" : UIDevice.current.userInterfaceIdiom == .pad ? "Your photos stay on this iPad." : "Your photos stay on this iPhone.")
                        .font(.subheadline)
                        .foregroundStyle(Brand.Colors.textQuiet)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(.bottom, Brand.Space.item)
                }
            } tile: { paper in
                if paper.id == Self.newPhoto.id { photoTile } else if paper.photo != nil { ownTile(paper) } else { tile(paper) }
            }
        }
        .sensoryFeedback(.selection, trigger: letter.paper)
        .confirmationDialog("A photo of your paper", isPresented: $isAsking) {
            if VNDocumentCameraViewController.isSupported { Button("Take a photo") { isScanning = true } }
            Button("Choose from Photos") { isPicking = true }
        }
        .photosPicker(isPresented: $isPicking, selection: $picked, matching: .images)
        .onChange(of: picked) {
            guard let item = picked else { return }
            picked = nil
            add(isCut: false) { try await item.loadTransferable(type: Data.self) }
        }
        .fullScreenCover(isPresented: $isScanning) {
            PageCamera { images in
                isScanning = false
                if let image = images.first { add(isCut: true) { image.jpegData(compressionQuality: 0.95) } }
            }
            .ignoresSafeArea()
        }
        .alert("This photo can’t be used", isPresented: $couldNotAdd) { Button("OK") {} } message: { Text("Choose a photo of one whole sheet of paper.") }
        .alert("Name of this paper", isPresented: Binding { renamed != nil } set: { if !$0 { renamed = nil } }, presenting: renamed) { paper in
            TextField("Name", text: $newName)
            Button("Save") { OwnPapers.rename(paper.id, to: newName); own = OwnPapers.all }
            Button("Cancel", role: .cancel) {}
        }
        .confirmationDialog("Delete this paper?", isPresented: Binding { deleted != nil } set: { if !$0 { deleted = nil } }, titleVisibility: .visible, presenting: deleted) { paper in
            Button("Delete", role: .destructive) { delete(paper) }
        } message: { _ in Text("Pages written on it go back to the usual paper.") }
    }

    // MARK: Your own papers

    /// Stands for the place where a new photo is added.
    private static let newPhoto = Paper(photo: "new-photo", name: "", top: "FFFFFF", bottom: "FFFFFF")

    private func add(isCut: Bool, _ load: @escaping () async throws -> Data?) {
        isAdding = true
        Task {
            defer { isAdding = false }
            do {
                guard let data = try await load() else { throw OwnPapers.Problem.unreadable }
                let new = try await OwnPapers.add(data, isCut: isCut)
                own = OwnPapers.all
                choose(new)
            } catch { couldNotAdd = true }
        }
    }

    private func delete(_ paper: Paper) {
        if letter.paper == paper { choose(letter.occasion.paper) }
        OwnPapers.delete(paper.id)
        own = OwnPapers.all
    }

    private var photoTile: some View {
        Button { isAsking = true } label: {
            VStack(alignment: .leading, spacing: Brand.Space.pair) {
                // An empty place among the papers.
                RoundedRectangle(cornerRadius: Brand.Radius.swatch)
                    .strokeBorder(Brand.Colors.action.opacity(0.45), style: StrokeStyle(lineWidth: 1.5, dash: [5, 4]))
                    .background(Brand.Colors.action.opacity(0.07), in: .rect(cornerRadius: Brand.Radius.swatch))
                    .aspectRatio(0.86, contentMode: .fit)
                    .overlay { if isAdding { ProgressView() } else { Image(systemName: "camera").font(.system(size: 26, weight: .medium)).foregroundStyle(Brand.Colors.action) } }
                Text("New photo").font(.system(.footnote)).foregroundStyle(Brand.Colors.text).lineLimit(1).minimumScaleFactor(0.8)
            }
            .contentShape(.rect)
        }
        .disabled(isAdding)
    }

    private func ownTile(_ paper: Paper) -> some View {
        tile(paper)
            .contextMenu {
                Button("Rename", systemImage: "pencil") { newName = paper.name; renamed = paper }
                Button("Delete", systemImage: "trash", role: .destructive) { deleted = paper }
            }
            .accessibilityAction(named: "Rename") { newName = paper.name; renamed = paper }
            .accessibilityAction(named: "Delete") { deleted = paper }
    }

    private func tile(_ paper: Paper) -> some View {
        let isOn = paper == letter.paper
        return Button { choose(paper) } label: {
            VStack(alignment: .leading, spacing: Brand.Space.pair) {
                PaperSheet(paper: paper, isSample: true, radius: Brand.Radius.swatch)
                    .aspectRatio(0.86, contentMode: .fit)
                    .overlay {
                        if isOn {
                            RoundedRectangle(cornerRadius: Brand.Radius.swatch + 2 * Brand.Size.ring)
                                .strokeBorder(Brand.Colors.action, lineWidth: Brand.Size.ring)
                                .padding(-2 * Brand.Size.ring)
                        }
                    }
                Text(paper.name)
                    .font(.system(.footnote, weight: isOn ? .semibold : .regular))
                    .foregroundStyle(isOn ? Brand.Colors.action : Brand.Colors.text)
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
            }
            .contentShape(.rect)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(paper.name)
        .accessibilityAddTraits(isOn ? [.isButton, .isSelected] : .isButton)
        .accessibilityAction { choose(paper) }
    }
}

private extension Occasion {
    var papersName: String {
        switch self {
        case .thankYou: "For a thank you"
        case .birthday: "For a birthday"
        case .love: "For love"
        case .everyday: "For every day"
        case .wedding: "For a wedding"
        case .holidays: "For the holidays"
        case .condolence: "For a condolence"
        case .study: "For studying"
        }
    }
}
