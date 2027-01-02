import SwiftData
import SwiftUI

/// Where the first screen leads, beside the letters.
enum DeskPlace { case allPages, newLetter, deleted }

/// The first screen: the latest page on the desk, what to write for, and what was written before.
struct PagesView: View {
    @Query(filter: #Predicate<Letter> { $0.deletedOn == nil }, sort: \Letter.lastWritten, order: .reverse) private var letters: [Letter]
    @Query(filter: RecentlyDeletedView.filter) private var deleted: [Letter]
    @Environment(\.modelContext) private var context
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.dynamicTypeSize) private var typeSize
    @Environment(\.horizontalSizeClass) private var sizeClass
    @AppStorage("defaultHand") private var defaultHand = ""
    @AppStorage("hasBegun") private var hasBegun = false
    @AppStorage("offersHand") private var offersHand = false
    /// Nil until the first look at the letters. Somebody who has some never sees the welcome by surprise.
    @State private var isFirst: Bool?
    @State private var wantsWelcome = false
    @State private var opening = Opening.isDone ? Opening.Stage.done : .growing
    @State private var isWritingHand = false
    @State private var path = NavigationPath()
    @State private var isSearching = false
    @State private var isShowingSettings = false
    @State private var deleting: Letter?
    @Environment(HandStore.self) private var hands
    /// It keeps its size when a keyboard comes up. Without it the desk would change under a page that is being typed, and its name field would take the cursor.
    @State private var window = Room.window

    var body: some View {
        @Bindable var hands = hands
        ZStack {
            // Always there, so that the opening has something to lie on.
            Brand.Colors.ground.ignoresSafeArea()
            if isFirst ?? (!hasBegun && letters.isEmpty) {
                // Its film starts when it can be seen.
                if opening == .done { FirstRun(hand: hand, finish: finish).transition(.opacity) }
            } else if opening != .growing {
                everything.transition(.opacity)
            }
        }
        .overlay { if opening != .done { Opening(stage: $opening).transition(.opacity) } }
        .onAppear {
            guard isFirst == nil else { return }
            isFirst = !hasBegun && letters.isEmpty
            if !letters.isEmpty { hasBegun = true }
        }
        .alert("Your handwriting couldn’t be read", isPresented: $hands.wasUnreadable) {} message: {
            Text("The old file is still kept on this device. Until you write your letters again or bring back a copy, a built-in handwriting is used.")
        }
    }

    /// The first run is over. What was chosen in it opens at once.
    private func finish(_ ending: FirstRun.Ending) {
        hasBegun = true
        path = NavigationPath()
        switch ending {
        case .home: break
        case .newLetter: path.append(DeskPlace.newLetter)
        case .ownWords(let person): start(.everyday, with: "Dear \(person),\n\n")
        case .change(let letter): path.append(NewPage(letter: letter, isChanging: true))
        }
        withAnimation(reduceMotion ? Brand.Motion.reduced : Brand.Motion.travel) { isFirst = false }
    }

    private var everything: some View {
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
            .navigationDestination(for: NewPage.self) { LetterView(letter: $0.letter, start: $0.start, isChanging: $0.isChanging) }
            .navigationDestination(for: Occasion.self) { occasion in
                ReadyLetterView(occasion: occasion, hand: hand(for: occasion)) { start(occasion, with: $0) }
            }
            .navigationDestination(for: DeskPlace.self) { place in
                switch place {
                case .allPages: AllPagesView(letters: letters)
                case .deleted: RecentlyDeletedView()
                case .newLetter:
                    NewLetterView(hand: hand, begin: { path.append(NewPage(letter: letter(for: .everyday), start: $0)) }) { path.append($0) }
                }
            }
            .sheet(isPresented: $isShowingSettings, onDismiss: {
                guard wantsWelcome else { return }
                wantsWelcome = false
                withAnimation(reduceMotion ? Brand.Motion.reduced : Brand.Motion.travel) { isFirst = true }
            }) { SettingsView { wantsWelcome = true } }
            .fullScreenCover(isPresented: $isWritingHand) { YourHandView { defaultHand = HandChoice.mine.rawValue } }
            // Above the buttons at the foot, and away from the keyboard of the first letter.
            .deletes($deleting, undoAt: letters.isEmpty && !isWide ? .top : .bottom, inset: isSearching ? Brand.Space.inset : isWide ? Brand.Space.group + Brand.Size.button + Brand.Space.item : letters.isEmpty ? 0 : 74)
            .task {
                Letter.removeOld(in: context)
                Letter.keepSizes(in: context)
                OwnPapers.shared.removeUnused(in: context)
                await hands.removeDeleted(in: context)
            }
        }
    }

    private func show(search: Bool) {
        withAnimation(reduceMotion ? Brand.Motion.reduced : Brand.Motion.change) { isSearching = search }
    }

    private func start(_ occasion: Occasion, with text: String = "") {
        path.append(letter(for: occasion, text: text))
    }

    private func letter(for occasion: Occasion, text: String = "") -> Letter {
        let hand = hand(for: occasion)
        return Letter(occasion: occasion, hand: hand, handVersion: hands.version(for: hand), text: text)
    }

    private func hand(for occasion: Occasion) -> HandChoice {
        let chosen = HandChoice(rawValue: defaultHand)
        return chosen == .mine && !hands.isReady ? occasion.hand : chosen ?? occasion.hand
    }

    // MARK: On the desk

    private var isWide: Bool { sizeClass == .regular && !typeSize.isAccessibilitySize && WideDesk<EmptyView, EmptyView>.fits(window) }

    /// Otherwise found under all letters. With so few that they all lie on the desk, nothing leads there.
    @ViewBuilder private func deletedButton(upTo few: Int) -> some View {
        if letters.count <= few, !deleted.isEmpty { DeskButton(name: "Recently deleted", symbol: "trash") { path.append(DeskPlace.deleted) } }
    }

    @ViewBuilder private var desk: some View {
        // Very large text needs the one column of the iPhone.
        if sizeClass == .regular && !typeSize.isAccessibilitySize {
            GeometryReader { area in
                if area.size.width == 0 {
                    // Not measured yet.
                    Color.clear
                } else if WideDesk<EmptyView, EmptyView>.fits(CGSize(width: area.size.width, height: max(area.size.height, window.height))) {
                    wideDesk(area.size)
                } else {
                    narrowDesk
                }
            }
            .background { WindowReader { window = $0 } }
        } else {
            narrowDesk
        }
    }

    private func wideDesk(_ area: CGSize) -> some View {
        WideDesk(letters: letters, area: area, deleting: $deleting) { path.append($0) } choose: { path.append($0) } seeAll: {
            path.append(DeskPlace.allPages)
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
            FirstLetter { start(.everyday, with: "Dear \($0),\n\n") } other: { path.append(DeskPlace.newLetter) }
                .overlay(alignment: .topLeading) { deletedButton(upTo: 0).padding(.horizontal, Brand.Space.inset) }
                .overlay(alignment: .topTrailing) {
                    DeskButton(name: "Settings", symbol: "gearshape") { isShowingSettings = true }.padding(.horizontal, Brand.Space.inset)
                }
        } else {
            GeometryReader { area in
                ScrollView {
                    VStack(alignment: .leading, spacing: Brand.Space.inset) {
                        pileHeader.padding(.horizontal, Brand.Space.inset)
                        Pile(letters: letters, deleting: $deleting, height: area.size.height - 76) { path.append($0) } openAll: { path.append(DeskPlace.allPages) }
                    }
                    .padding(.top, Brand.Space.pair)
                }
                .scrollIndicators(.hidden)
                .scrollBounceBehavior(.basedOnSize)
            }
            .overlay(alignment: .bottom) {
                VStack(spacing: Brand.Space.item) {
                    // Above what fades behind the buttons.
                    handOffer.padding(.horizontal, Brand.Space.inset).zIndex(1)
                    pileBar
                }
            }
        }
    }

    /// Once, after the first letter.
    @ViewBuilder private var handOffer: some View {
        if offersHand, !hands.isReady, !letters.isEmpty {
            HandOffer(isSlim: isWide) {
                offersHand = false
                isWritingHand = true
            } close: {
                withAnimation(reduceMotion ? Brand.Motion.reduced : Brand.Motion.change) { offersHand = false }
            }
            .frame(maxWidth: 480)
            .transition(.opacity)
        }
    }

    private var pileHeader: some View {
        HStack(spacing: Brand.Space.item) {
            Text("Letters").brandType(.display).foregroundStyle(Brand.Colors.onDesk).lineLimit(1).minimumScaleFactor(0.6).accessibilityAddTraits(.isHeader)
            Spacer(minLength: 0)
            deletedButton(upTo: Pile.behind + 1)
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
            Button { path.append(DeskPlace.newLetter) } label: {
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
            handOffer
            deletedButton(upTo: 1)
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
            // Only the sheet itself: the pen and the corners reach past the button and would be cut off.
            .contextMenu { DeleteButton { deleting = letter } } preview: {
                PaperSheet(paper: letter.paper, radius: 0)
                    .overlay(alignment: .topLeading) { LetterPreview(letter: letter).padding(1).fadesOut(above: letter.paper) }
                    .frame(width: 196 * scale, height: 234 * scale)
                    // What is lifted does not get it from the app.
                    .environment(hands)
            }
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
