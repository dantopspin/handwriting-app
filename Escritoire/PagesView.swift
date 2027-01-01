import SwiftData
import SwiftUI

/// The first screen: the latest page on the desk, what to write for, and what was written before.
struct PagesView: View {
    @Query(sort: \Letter.lastWritten, order: .reverse) private var letters: [Letter]
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.dynamicTypeSize) private var typeSize
    @Environment(\.horizontalSizeClass) private var sizeClass
    @AppStorage("defaultHand") private var defaultHand = ""
    @State private var path = NavigationPath()
    @State private var isSearching = false
    @State private var isShowingSettings = false
    @State private var deleting: Letter?

    private enum Place { case allPages, newLetter }

    var body: some View {
        NavigationStack(path: $path) {
            Group {
                if isSearching {
                    SearchView(letters: letters, deleting: $deleting) { show(search: false) }
                } else {
                    desk
                }
            }
            .deskBackground()
            .toolbar(.hidden, for: .navigationBar)
            .navigationTitle("Letters")
            .navigationDestination(for: Letter.self) { LetterView(letter: $0) }
            .navigationDestination(for: NewPage.self) { LetterView(letter: $0.letter, start: $0.start) }
            .navigationDestination(for: Occasion.self) { occasion in
                ReadyLetterView(occasion: occasion, hand: hand(for: occasion)) { start(occasion, with: $0) }
            }
            .navigationDestination(for: Place.self) { place in
                switch place {
                case .allPages: AllPagesView(letters: letters)
                case .newLetter:
                    NewLetterView(hand: hand, begin: { path.append(NewPage(letter: Letter(occasion: .everyday, hand: hand(for: .everyday)), start: $0)) }) { path.append($0) }
                }
            }
            .sheet(isPresented: $isShowingSettings) { SettingsView() }
            .asksBeforeDeleting($deleting)
        }
    }

    private func show(search: Bool) {
        withAnimation(reduceMotion ? Brand.Motion.reduced : Brand.Motion.change) { isSearching = search }
    }

    private func start(_ occasion: Occasion, with text: String = "") {
        path.append(Letter(occasion: occasion, hand: hand(for: occasion), text: text))
    }

    private func hand(for occasion: Occasion) -> HandChoice { HandChoice(rawValue: defaultHand) ?? occasion.hand }

    // MARK: On the desk

    @ViewBuilder private var desk: some View {
        // Very large text needs the one column of the iPhone.
        if sizeClass == .regular && !typeSize.isAccessibilitySize {
            GeometryReader { area in
                if WideDesk<EmptyView, EmptyView>.fits(area.size) { wideDesk(area.size) } else { narrowDesk }
            }
        } else {
            narrowDesk
        }
    }

    private func wideDesk(_ area: CGSize) -> some View {
        WideDesk(letters: letters, area: area, deleting: $deleting) { path.append($0) } choose: { path.append($0) } seeAll: {
            path.append(Place.allPages)
        } startPage: {
            start(.everyday)
        } header: {
            header
        } latest: { scale, side in
            latest(scale: scale, wide: side)
        }
    }

    @ViewBuilder private var narrowDesk: some View {
        if letters.isEmpty {
            FirstLetter { start(.everyday, with: $0) } other: { path.append(Place.newLetter) }
                .overlay(alignment: .topTrailing) {
                    DeskButton(name: "Settings", symbol: "gearshape") { isShowingSettings = true }.padding(.horizontal, Brand.Space.inset)
                }
        } else {
            GeometryReader { area in
                ScrollView {
                    VStack(alignment: .leading, spacing: Brand.Space.inset) {
                        pileHeader.padding(.horizontal, Brand.Space.inset)
                        Pile(letters: letters, deleting: $deleting, height: area.size.height - 76) { path.append($0) } openAll: { path.append(Place.allPages) }
                    }
                    .padding(.top, Brand.Space.pair)
                }
                .scrollIndicators(.hidden)
            }
            .overlay(alignment: .bottom) { pileBar }
        }
    }

    private var pileHeader: some View {
        HStack(spacing: Brand.Space.item) {
            Text("Letters").brandType(.display).foregroundStyle(Brand.Colors.onDesk).lineLimit(1).minimumScaleFactor(0.6).accessibilityAddTraits(.isHeader)
            Spacer(minLength: 0)
            DeskButton(name: "Settings", symbol: "gearshape") { isShowingSettings = true }
        }
        .dynamicTypeSize(...DynamicTypeSize.accessibility2)
    }

    /// Search and a new letter, where the thumb is.
    private var pileBar: some View {
        HStack(spacing: Brand.Space.item) {
            Button { show(search: true) } label: {
                HStack(spacing: Brand.Space.pair) {
                    Image(systemName: "magnifyingglass")
                    Text("Search")
                    Spacer(minLength: 0)
                }
                .foregroundStyle(Brand.Colors.text)
                .padding(.horizontal, Brand.Space.inset)
                .frame(height: 50)
                .floating(in: .capsule)
                .contentShape(.capsule)
            }
            Button { path.append(Place.newLetter) } label: {
                Image(systemName: "square.and.pencil")
                    .font(.system(size: 20, weight: .medium))
                    .foregroundStyle(Brand.Colors.onAction)
                    .offset(y: -1)
                    .frame(width: 50, height: 50)
                    .floating(in: .circle, tint: Brand.Colors.action)
                    .contentShape(.circle)
            }
            .accessibilityLabel("New letter")
            .accessibilityShowsLargeContentViewer { Label("New letter", systemImage: "square.and.pencil") }
        }
        .buttonStyle(ToolStyle())
        .dynamicTypeSize(...DynamicTypeSize.xxLarge)
        .padding(.horizontal, 20)
        .padding(.bottom, Brand.Space.pair)
        .fadesIntoDesk()
    }

    private var header: some View {
        HStack(spacing: Brand.Space.pair) {
            Text("Letters")
                .brandType(.display)
                .foregroundStyle(Brand.Colors.onDesk)
                .lineLimit(1)
                .minimumScaleFactor(0.6)
                .accessibilityAddTraits(.isHeader)
            Spacer(minLength: 0)
            if !letters.isEmpty { DeskButton(name: "Search", symbol: "magnifyingglass") { show(search: true) } }
            DeskButton(name: "Settings", symbol: "gearshape") { isShowingSettings = true }
        }
        .dynamicTypeSize(...DynamicTypeSize.accessibility2)
    }

    @ViewBuilder private func latest(scale: Double = 1, wide side: Alignment? = nil) -> some View {
        if let letter = letters.first {
            Button { path.append(letter) } label: {
                VStack(spacing: Brand.Space.inset) {
                    LatestPage(paper: letter.paper, scale: scale) { LetterPreview(letter: letter) }
                    SideBySide {
                        Text(letter.title).brandType(.name).foregroundStyle(Brand.Colors.onDesk).lineLimit(1)
                        Text("\(letter.occasion.name), \(letter.lastWritten.shortDay)").brandType(.note).foregroundStyle(Brand.Colors.onDeskQuiet)
                    }
                }
                .contentShape(.rect)
            }
            .buttonStyle(ToolStyle())
            .contextMenu { DeleteButton { deleting = letter } }
        } else {
            VStack(spacing: Brand.Space.inset) {
                LatestPage(paper: Occasion.thankYou.paper, scale: scale) {
                    HandLine(text: "Dear you,", hand: .easy, ink: .blueBlack, alignment: .leading)
                        .frame(width: 130 * scale, height: 44 * scale)
                        .padding(Brand.Space.group * scale)
                }
                .accessibilityHidden(true)
                Text("Your letters will be kept here. Choose what the first one is for.")
                    .foregroundStyle(Brand.Colors.onDesk)
                    .multilineTextAlignment(side == .center ? .center : .leading)
                    // Two even lines where there is room for a long one.
                    .frame(maxWidth: side == nil ? nil : 300, alignment: side ?? .leading)
                    .frame(maxWidth: .infinity, alignment: side ?? .leading)
            }
        }
    }
}

/// An envelope and its name, small enough for a whole row of them.
struct OccasionButton: View {
    let occasion: Occasion
    let width: Double
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            VStack(spacing: Brand.Space.pair) {
                Envelope(occasion: occasion, width: width)
                Text(occasion.name)
                    .font(width < 120 ? .system(.subheadline, weight: .semibold) : Brand.Text.name.font)
                    .foregroundStyle(Brand.Colors.onDesk)
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
                    // A long name may reach into the space beside its envelope.
                    .padding(.horizontal, -Brand.Space.bind)
            }
            .frame(width: width)
            .contentShape(.rect)
        }
        .buttonStyle(ToolStyle())
    }
}

/// A page written before the newest one, and who it is for.
struct EarlierPage: View {
    let letter: Letter
    let size: CGSize
    /// Nil for as wide as the page.
    var nameWidth: Double?
    @Binding var deleting: Letter?
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            VStack(spacing: Brand.Space.pair) {
                PaperSheet(paper: letter.paper, radius: Brand.Radius.swatch)
                    .overlay { LetterPreview(letter: letter).fadesOut(above: letter.paper).clipShape(.rect(cornerRadius: Brand.Radius.swatch)) }
                    .frame(width: size.width, height: size.height)
                Text(letter.title).brandType(.name).foregroundStyle(Brand.Colors.onDesk).lineLimit(1)
                    .frame(width: nameWidth ?? size.width)
            }
            .contentShape(.rect)
        }
        .buttonStyle(ToolStyle())
        .contextMenu { DeleteButton { deleting = letter } }
    }
}

struct SeeAllButton: View {
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Text("See all")
                .foregroundStyle(Brand.Colors.action)
                .padding(.horizontal, Brand.Space.inset)
                .frame(minHeight: Brand.Size.touch)
                .contentShape(.rect)
        }
        .buttonStyle(ToolStyle())
        .accessibilityLabel("See all pages")
    }
}

/// The room the newest page, the sheet under it and the pen take at their smallest.
enum LatestSize {
    static let width = 256.0, height = 242.0
}

/// The newest page, a little askew, with the pen beside it.
private struct LatestPage<Writing: View>: View {
    let paper: Paper
    var scale = 1.0
    @ViewBuilder let writing: Writing

    var body: some View {
        ZStack {
            PaperSheet(paper: Paper.named("blush")?.plain ?? .blank, radius: Brand.Radius.swatch)
                .frame(width: 172 * scale, height: 206 * scale)
                .rotationEffect(.degrees(8))
                .offset(x: 34 * scale, y: -2 * scale)
            PaperSheet(paper: paper, radius: Brand.Radius.swatch)
                .overlay(alignment: .topLeading) { writing.padding(1).fadesOut(above: paper).clipShape(.rect(cornerRadius: Brand.Radius.swatch)) }
                .frame(width: 196 * scale, height: 234 * scale)
                .compositingGroup()
                .brandDepth(.lifted)
                .rotationEffect(.degrees(-4))
                .offset(x: -10 * scale)
            DeskPen(width: 20 * scale)
                .rotationEffect(.degrees(13))
                .offset(x: 112 * scale, y: 8 * scale)
        }
        .frame(maxWidth: .infinity)
        .frame(height: LatestSize.height * scale)
    }
}

struct DeskHeading: View {
    let name: LocalizedStringKey
    let inset: CGFloat

    init(_ name: LocalizedStringKey, inset: CGFloat = Brand.Space.inset) {
        self.name = name
        self.inset = inset
    }

    var body: some View {
        Text(name)
            .brandType(.label)
            .foregroundStyle(Brand.Colors.onDesk)
            .padding(.horizontal, inset)
            .accessibilityAddTraits(.isHeader)
    }
}
