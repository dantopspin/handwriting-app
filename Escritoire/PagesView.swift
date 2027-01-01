import SwiftData
import SwiftUI

/// The first screen: the latest page on the desk, what to write for, and what was written before.
struct PagesView: View {
    @Query(sort: \Letter.lastWritten, order: .reverse) private var letters: [Letter]
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.dynamicTypeSize) private var typeSize
    @AppStorage("defaultHand") private var defaultHand = ""
    @State private var path = NavigationPath()
    @State private var isSearching = false
    @State private var isShowingSettings = false
    @State private var deleting: Letter?
    /// The room for four envelopes side by side.
    @State private var gridWidth = 370.0

    private enum Place { case allPages }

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
            .navigationTitle("Pages")
            .navigationDestination(for: Letter.self) { LetterView(letter: $0) }
            .navigationDestination(for: Occasion.self) { occasion in
                ReadyTextGrid(occasion: occasion, hand: hand(for: occasion), blank: { start(occasion) }) { start(occasion, with: $0.text) }
                    .deskBackground()
            }
            .navigationDestination(for: Place.self) { _ in AllPagesView(letters: letters) }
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

    private var desk: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: Brand.Space.inset) {
                header
                latest
                occasions
                if letters.count > 1 { earlier }
            }
            .padding(.top, Brand.Space.pair)
            .padding(.bottom, Brand.Space.group)
        }
        // The desk fades out before the clock on top and the button below.
        .mask {
            VStack(spacing: 0) {
                LinearGradient(colors: [.clear, .black], startPoint: .top, endPoint: .bottom).frame(height: Brand.Space.pair)
                Color.black
                LinearGradient(colors: [.black, .clear], startPoint: .top, endPoint: .bottom).frame(height: Brand.Space.inset)
            }
        }
        .safeAreaInset(edge: .bottom, spacing: 0) {
            Button("New page") { start(.everyday) }
                .buttonStyle(MainButtonStyle())
                .padding(.horizontal, Brand.Space.inset)
                .padding(.vertical, Brand.Space.pair)
        }
    }

    private var header: some View {
        HStack(spacing: Brand.Space.pair) {
            Text("Pages")
                .brandType(.display)
                .foregroundStyle(Brand.Colors.onDesk)
                .lineLimit(1)
                .minimumScaleFactor(0.6)
                .accessibilityAddTraits(.isHeader)
            Spacer(minLength: 0)
            if !letters.isEmpty { DeskButton(name: "Search", symbol: "magnifyingglass") { show(search: true) } }
            DeskButton(name: "Settings", symbol: "gearshape") { isShowingSettings = true }
        }
        .padding(.horizontal, Brand.Space.inset)
        .dynamicTypeSize(...DynamicTypeSize.accessibility2)
    }

    @ViewBuilder private var latest: some View {
        if let letter = letters.first {
            Button { path.append(letter) } label: {
                VStack(spacing: Brand.Space.inset) {
                    LatestPage(paper: letter.paper) { LetterPreview(letter: letter) }
                    SideBySide {
                        Text(letter.title).brandType(.name).foregroundStyle(Brand.Colors.onDesk).lineLimit(1)
                        Text("\(letter.occasion.name), \(letter.lastWritten.shortDay)").brandType(.note).foregroundStyle(Brand.Colors.onDeskQuiet)
                    }
                }
                .padding(.horizontal, Brand.Space.inset)
                .contentShape(.rect)
            }
            .buttonStyle(ToolStyle())
            .contextMenu { DeleteButton { deleting = letter } }
        } else {
            VStack(spacing: Brand.Space.inset) {
                LatestPage(paper: Occasion.thankYou.paper) {
                    HandLine(text: "Dear you,", hand: .easy, ink: .blueBlack, alignment: .leading)
                        .frame(width: 130, height: 44)
                        .padding(Brand.Space.group)
                }
                .accessibilityHidden(true)
                Text("Your pages will be kept here. Choose what the first one is for.")
                    .foregroundStyle(Brand.Colors.onDesk)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
            .padding(.horizontal, Brand.Space.inset)
        }
    }

    private var occasions: some View {
        VStack(alignment: .leading, spacing: Brand.Space.item) {
            DeskHeading("Write for")
            if showsAllOccasions { occasionGrid } else { occasionRow }
        }
    }

    /// Until "Earlier" needs the room, every envelope lies on the desk. Large text needs the wider ones.
    private var showsAllOccasions: Bool { letters.count < 2 && typeSize <= .large }

    private var occasionGrid: some View {
        LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: Brand.Space.item), count: 4), spacing: Brand.Space.inset) {
            ForEach(Occasion.allCases) { occasion in
                Button { path.append(occasion) } label: {
                    VStack(spacing: Brand.Space.pair) {
                        Envelope(occasion: occasion, width: min(100, (gridWidth - 3 * Brand.Space.item) / 4))
                        Text(occasion.name)
                            .font(.system(.subheadline, design: .serif, weight: .semibold))
                            .foregroundStyle(Brand.Colors.onDesk)
                            .lineLimit(1)
                            .minimumScaleFactor(0.8)
                            // A long name may reach into the space beside its envelope.
                            .padding(.horizontal, -Brand.Space.bind)
                    }
                    .frame(maxWidth: .infinity)
                    .contentShape(.rect)
                }
                .buttonStyle(ToolStyle())
            }
        }
        .onGeometryChange(for: Double.self) { $0.size.width } action: { gridWidth = $0 }
        .padding(.horizontal, Brand.Space.inset)
    }

    private var occasionRow: some View {
        ScrollView(.horizontal) {
            LazyHStack(alignment: .top, spacing: typeSize.isAccessibilitySize ? Brand.Space.section : Brand.Space.item) {
                ForEach(Occasion.allCases) { occasion in
                    Button { path.append(occasion) } label: {
                        VStack(spacing: Brand.Space.pair) {
                            Envelope(occasion: occasion, width: typeSize.isAccessibilitySize ? 150 : 100)
                            Text(occasion.name).brandType(.name).foregroundStyle(Brand.Colors.onDesk).lineLimit(1).fixedSize()
                        }
                        .contentShape(.rect)
                    }
                    .buttonStyle(ToolStyle())
                }
            }
            .padding(.horizontal, Brand.Space.inset)
        }
        .scrollIndicators(.hidden)
        .scrollClipDisabled()
        .fixedSize(horizontal: false, vertical: true)
    }

    private var earlier: some View {
        VStack(alignment: .leading, spacing: Brand.Space.pair) {
            HStack {
                DeskHeading("Earlier")
                Spacer(minLength: 0)
                Button { path.append(Place.allPages) } label: {
                    Text("See all")
                        .foregroundStyle(Brand.Colors.onDesk)
                        .padding(.horizontal, Brand.Space.inset)
                        .frame(minHeight: Brand.Size.touch)
                        .contentShape(.rect)
                }
                .buttonStyle(ToolStyle())
                .accessibilityLabel("See all pages")
            }
            // The button may reach a little past its line.
            .padding(.vertical, -Brand.Space.pair)
            .padding(.bottom, Brand.Space.bind)
            ScrollView(.horizontal) {
                LazyHStack(alignment: .top, spacing: typeSize.isAccessibilitySize ? Brand.Space.section : Brand.Space.item) {
                    ForEach(letters.dropFirst().prefix(10)) { letter in
                        Button { path.append(letter) } label: {
                            VStack(spacing: Brand.Space.pair) {
                                PaperSheet(paper: letter.paper, radius: 2)
                                    .overlay { LetterPreview(letter: letter).fadesOut(above: letter.paper) }
                                    .frame(width: typeSize.isAccessibilitySize ? 150 : 100, height: typeSize.isAccessibilitySize ? 99 : 66)
                                Text(letter.title).brandType(.name).foregroundStyle(Brand.Colors.onDesk).lineLimit(1)
                                    .frame(width: typeSize.isAccessibilitySize ? 280 : 100)
                            }
                            .contentShape(.rect)
                        }
                        .buttonStyle(ToolStyle())
                        .contextMenu { DeleteButton { deleting = letter } }
                    }
                }
                .padding(.horizontal, Brand.Space.inset)
            }
            .scrollIndicators(.hidden)
            .scrollClipDisabled()
            .fixedSize(horizontal: false, vertical: true)
        }
    }
}

/// The newest page, a little askew, with the pen beside it.
private struct LatestPage<Writing: View>: View {
    let paper: Paper
    @ViewBuilder let writing: Writing

    var body: some View {
        ZStack {
            PaperSheet(paper: Paper.named("blush")?.plain ?? .blank)
                .frame(width: 172, height: 206)
                .rotationEffect(.degrees(8))
                .offset(x: 34, y: -2)
            PaperSheet(paper: paper)
                .overlay(alignment: .topLeading) { writing.padding(1).fadesOut(above: paper) }
                .frame(width: 196, height: 234)
                .compositingGroup()
                .brandDepth(.lifted)
                .rotationEffect(.degrees(-4))
                .offset(x: -10)
            DeskPen(width: 20)
                .rotationEffect(.degrees(13))
                .offset(x: 112, y: 8)
        }
        .frame(maxWidth: .infinity)
        .frame(height: 242)
    }
}

private struct DeskHeading: View {
    let name: LocalizedStringKey
    init(_ name: LocalizedStringKey) { self.name = name }

    var body: some View {
        Text(name)
            .brandType(.label)
            .foregroundStyle(Brand.Colors.onDesk)
            .padding(.horizontal, Brand.Space.inset)
            .accessibilityAddTraits(.isHeader)
    }
}
