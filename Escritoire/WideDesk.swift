import SwiftUI

/// The first screen on an iPad: the latest page is large, and every envelope is in sight.
struct WideDesk<Header: View, Latest: View>: View {
    let letters: [Letter]
    /// Without the bars of the system.
    let area: CGSize
    @Binding var deleting: Letter?
    let open: (Letter) -> Void
    let choose: (Occasion) -> Void
    let seeAll: () -> Void
    let startPage: () -> Void
    @ViewBuilder let header: Header
    /// Drawn this many times larger than on an iPhone, with the words under it on this side.
    @ViewBuilder let latest: (Double, Alignment) -> Latest

    private let margin = Brand.Space.group
    /// The height of a small page in "Earlier", for its width.
    private let cardRatio = 0.8
    private var width: Double { area.width - 2 * margin }
    private var isSideways: Bool { area.width > area.height }
    private var hasEarlier: Bool { letters.count > 1 }

    /// The narrowest window for this layout. A smaller one gets the iPhone's.
    static func fits(_ area: CGSize) -> Bool { area.width >= 700 && area.height >= 600 }

    var body: some View {
        ScrollView {
            VStack(spacing: Brand.Space.inset) {
                header
                if isSideways { sideways } else { upright }
            }
            .padding(.horizontal, margin)
            .padding(.top, Brand.Space.pair)
            .padding(.bottom, margin)
            .frame(minHeight: area.height)
        }
        // Only larger text makes it longer than the screen.
        .scrollBounceBehavior(.basedOnSize)
    }

    // MARK: Sideways

    private var sideways: some View {
        let gap = Brand.Space.scene + Brand.Space.section
        let left = (width - gap) * 0.425, right = width - gap - left
        // What is left for paper when the words, the button and the space around them are taken off.
        let height = area.height - 100
        let scale = min((left + Brand.Space.scene) / LatestSize.width, (height - 150) / LatestSize.height)
        let byHeight = hasEarlier ? (height - 208) / (2 * Envelope.ratio + cardRatio) : (height - 140) / (2 * Envelope.ratio)
        let envelope = min((right - 3 * Brand.Space.inset) / 4, byHeight)
        return HStack(alignment: .top, spacing: gap) {
            VStack(alignment: .leading, spacing: 0) {
                Spacer(minLength: 0)
                latest(max(1, scale), .leading)
                Spacer(minLength: margin)
                Button("New letter", action: startPage).buttonStyle(MainButtonStyle())
            }
            .frame(width: left)
            VStack(alignment: .leading, spacing: margin) {
                if !hasEarlier { Spacer(minLength: 0) }
                occasions(perRow: 4, width: envelope, across: right)
                if hasEarlier { earlier(count: 4, width: envelope, across: right) }
                Spacer(minLength: 0)
            }
            .frame(width: right)
        }
    }

    // MARK: Upright

    private var upright: some View {
        let perRow = hasEarlier ? 8 : 4
        let envelope = hasEarlier ? (width - 7 * Brand.Space.item) / 8 : min((width - 3 * Brand.Space.section) / 4, area.height * 0.125)
        let card = (width - 4 * Brand.Space.inset) / 5
        // The words, the button and the space around them.
        let words = hasEarlier ? 456.0 : 430.0
        let paper = hasEarlier ? envelope * Envelope.ratio + card * cardRatio : 2 * envelope * Envelope.ratio
        let scale = min(2.4, (area.height - words - paper) / LatestSize.height)
        let middle = min(width, 452)
        return VStack(spacing: Brand.Space.section) {
            latest(max(1, scale), .center).frame(width: middle)
            occasions(perRow: perRow, width: envelope, across: width)
            if hasEarlier { earlier(count: 5, width: card, across: width) }
            Spacer(minLength: 0)
            Button("New letter", action: startPage).buttonStyle(MainButtonStyle()).frame(width: middle)
        }
    }

    // MARK: Parts

    private func occasions(perRow: Int, width: Double, across row: Double) -> some View {
        let all = Occasion.allCases
        return VStack(alignment: .leading, spacing: Brand.Space.item) {
            DeskHeading("Write for", inset: 0)
            VStack(spacing: hasEarlier ? Brand.Space.inset : margin) {
                ForEach(Array(stride(from: 0, to: all.count, by: perRow)), id: \.self) { start in
                    spread(all[start..<min(start + perRow, all.count)], spacing: (row - Double(perRow) * width) / Double(perRow - 1)) { occasion in
                        OccasionButton(occasion: occasion, width: width) { choose(occasion) }
                    }
                }
            }
        }
    }

    private func earlier(count: Int, width: Double, across row: Double) -> some View {
        VStack(alignment: .leading, spacing: Brand.Space.item) {
            HStack {
                DeskHeading("Earlier", inset: 0)
                Spacer(minLength: 0)
                SeeAllButton(action: seeAll).padding(.trailing, -Brand.Space.inset)
            }
            // The button may reach a little past its line.
            .padding(.vertical, -Brand.Space.pair)
            spread(letters.dropFirst().prefix(count), spacing: (row - Double(count) * width) / Double(count - 1)) { letter in
                EarlierPage(letter: letter, size: CGSize(width: width, height: width * cardRatio), deleting: $deleting) { open(letter) }
            }
        }
    }

    /// A full row touches both margins. A shorter one leaves its places open.
    private func spread<Items: RandomAccessCollection>(_ items: Items, spacing: Double, @ViewBuilder item: @escaping (Items.Element) -> some View) -> some View
        where Items.Element: Identifiable {
        HStack(alignment: .top, spacing: spacing) {
            ForEach(items) { item($0) }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}
