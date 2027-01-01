import SwiftUI

/// Things to choose from in groups, with a row of names that jumps between them.
struct ShelfList<Shelf: Hashable, Item: Identifiable & Hashable, Lead: View, Tile: View>: View {
    let shelves: [Shelf]
    let name: (Shelf) -> String
    let items: (Shelf) -> [Item]
    let columns: Int
    /// Where the chosen thing is. The list opens there.
    let start: (shelf: Shelf, item: Item?)
    /// Something that comes before the things of a group.
    @ViewBuilder let lead: (Shelf) -> Lead
    @ViewBuilder let tile: (Item) -> Tile

    /// The first group in sight.
    @State private var shelf: Shelf?
    /// The group that was tapped or opened, until the list is moved by hand. The last groups may not reach the top.
    @State private var target: Shelf?
    @State private var movement = Movement()
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.isWidePanel) private var isWide

    /// A heading, what comes first in a group, or things beside each other.
    private struct Row: Identifiable {
        struct ID: Hashable { var shelf: Shelf, number: Int }
        let id: ID
        var items: [Item] = []
    }

    private var rows: [Row] {
        shelves.flatMap { shelf -> [Row] in
            let items = items(shelf)
            return [Row(id: Row.ID(shelf: shelf, number: 0)), Row(id: Row.ID(shelf: shelf, number: 1))]
                + stride(from: 0, to: items.count, by: columns).map { start in
                    Row(id: Row.ID(shelf: shelf, number: start / columns + 2), items: Array(items[start..<min(start + columns, items.count)]))
                }
        }
    }

    var body: some View {
        ScrollViewReader { list in
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 0) {
                    ForEach(rows) { row in
                        switch row.id.number {
                        case 0: heading(row.id.shelf)
                        case 1: lead(row.id.shelf).frame(maxWidth: .infinity, minHeight: 1)
                        default: line(row.items)
                        }
                    }
                }
                .scrollTargetLayout()
                .buttonStyle(StillListStyle(movement: movement))
            }
            .contentMargins(.horizontal, Brand.Space.inset, for: .scrollContent)
            .contentMargins(.bottom, Brand.Space.inset, for: .scrollContent)
            .onScrollTargetVisibilityChange(idType: Row.ID.self, threshold: 0.3) { visible in
                let seen = Set(visible.map(\.shelf))
                if let first = shelves.first(where: seen.contains) { shelf = first }
            }
            .onScrollPhaseChange { _, phase in
                movement.changed(isMoving: phase != .idle)
                if phase == .interacting { target = nil }
            }
            .safeAreaInset(edge: .top, spacing: 0) {
                names { shelf in
                    target = shelf
                    withAnimation(reduceMotion ? nil : Brand.Motion.travel) { list.scrollTo(Row.ID(shelf: shelf, number: 1), anchor: .top) }
                }
            }
            .task {
                guard let place else { return }
                target = place.shelf
                // Rows above are only measured once they were near, so the first jump can miss.
                for _ in 0..<3 {
                    list.scrollTo(place, anchor: .top)
                    try? await Task.sleep(for: .seconds(0.05))
                }
            }
        }
    }

    /// The row to open at. Nil when it is in sight from the start.
    private var place: Row.ID? {
        let first = start.item.flatMap { items(start.shelf).firstIndex(of: $0) } ?? 0
        let before = shelves.prefix { $0 != start.shelf }.reduce(0) { $0 + (items($1).count + columns - 1) / columns }
        // A low panel has no room for what comes before.
        if isWide ? start.shelf == shelves.first : before + first / columns < 2 { return nil }
        return Row.ID(shelf: start.shelf, number: first < columns ? 1 : first / columns + 2)
    }

    // MARK: The names of the groups

    private func names(choose: @escaping (Shelf) -> Void) -> some View {
        let current = target ?? shelf ?? start.shelf
        return ScrollViewReader { reader in
            ScrollView(.horizontal) {
                HStack(spacing: Brand.Space.pair) {
                    ForEach(shelves, id: \.self) { shelf in
                        let isOn = shelf == current
                        Button { choose(shelf) } label: {
                            Text(name(shelf))
                                .font(.system(.body))
                                .foregroundStyle(isOn ? Brand.Colors.ground : Brand.Colors.text)
                                .padding(.horizontal, Brand.Space.inset)
                                .frame(minHeight: Brand.Size.touch)
                                .background(isOn ? Brand.Colors.text : Brand.Colors.surface, in: .capsule)
                                .contentShape(.capsule)
                        }
                        .buttonStyle(ToolStyle())
                        .accessibilityAddTraits(isOn ? .isSelected : [])
                    }
                }
                .padding(.horizontal, Brand.Space.inset)
            }
            .scrollIndicators(.hidden)
            .dynamicTypeSize(...DynamicTypeSize.accessibility1)
            .onChange(of: current) {
                withAnimation(reduceMotion ? nil : Brand.Motion.change) { reader.scrollTo(current, anchor: .center) }
            }
            // The names have to be in place before the row can move to one of them.
            .task {
                try? await Task.sleep(for: .seconds(0.05))
                reader.scrollTo(target ?? shelf ?? start.shelf, anchor: .center)
            }
        }
        .padding(.top, Brand.Space.pair)
        .padding(.bottom, Brand.Space.item)
        .background(Brand.Colors.ground)
    }

    // MARK: The things

    @ViewBuilder private func heading(_ shelf: Shelf) -> some View {
        // The first group has its name right above it already.
        if shelf == shelves.first {
            Color.clear.frame(height: 1)
        } else {
            Text(name(shelf))
                .brandType(.name)
                .foregroundStyle(Brand.Colors.text)
                .padding(.top, Brand.Space.pair)
                .padding(.bottom, Brand.Space.item)
                .accessibilityAddTraits(.isHeader)
        }
    }

    private func line(_ items: [Item]) -> some View {
        HStack(alignment: .top, spacing: Brand.Space.item) {
            ForEach(items) { tile($0) }
            ForEach(items.count..<columns, id: \.self) { _ in Color.clear.frame(height: 0) }
        }
        .padding(.top, 2 * Brand.Size.ring)
        .padding(.bottom, Brand.Space.pair)
    }
}

/// Whether a list is being moved. Not observed: only the next tap has to know.
private final class Movement {
    private var isMoving = false
    private var stopped = Date.distantPast
    func changed(isMoving: Bool) {
        if self.isMoving, !isMoving { stopped = .now }
        self.isMoving = isMoving
    }

    /// Lifting the finger stops the list and ends the press at nearly the same moment.
    var isStill: Bool { !isMoving && Date.now.timeIntervalSince(stopped) > 0.1 }
}

/// In a sheet, a button still acts when a short drag that moved the list ends on it. This one does not.
private struct StillListStyle: PrimitiveButtonStyle {
    let movement: Movement

    func makeBody(configuration: Configuration) -> some View {
        Button { if movement.isStill { configuration.trigger() } } label: { configuration.label }
            .buttonStyle(ToolStyle())
    }
}
