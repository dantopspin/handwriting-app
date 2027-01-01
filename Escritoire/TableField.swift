import HandwritingEngine
import SwiftUI

/// A table being typed.
struct TableField: View {
    let id: UUID
    @Binding var table: HandwritingEngine.Table
    /// The cell somebody types in.
    @Binding var active: CellPlace?
    let color: Color
    let remove: () -> Void
    @State private var fields = CellFields()

    static let mostColumns = 6, mostRows = 40
    static let new = HandwritingEngine.Table(rows: Array(repeating: Array(repeating: "", count: 3), count: 3))

    private var columns: Int { table.rows.first?.count ?? 0 }

    /// The cell somebody types in, or the last one.
    private var chosen: (row: Int, column: Int) {
        if let active, active.table == id, active.row < table.rows.count, active.column < columns { return (active.row, active.column) }
        return (table.rows.count - 1, columns - 1)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: Brand.Space.item) {
            if columns > 3 {
                ScrollView(.horizontal) { grid(width: 104) }.scrollIndicators(.hidden)
            } else {
                grid(width: nil)
            }
            buttons
        }
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Table, \(table.rows.count) rows, \(columns) columns")
    }

    private func grid(width: CGFloat?) -> some View {
        VStack(spacing: 0) {
            ForEach(table.rows.indices, id: \.self) { row in
                if row > 0 { Brand.Colors.paperLine.frame(height: 1) }
                HStack(spacing: 0) {
                    ForEach(0..<columns, id: \.self) { column in
                        if column > 0 { Brand.Colors.paperLine.frame(width: 1) }
                        cell(row, column).frame(width: width)
                    }
                }
                .fixedSize(horizontal: false, vertical: true)
            }
        }
        .overlay { RoundedRectangle(cornerRadius: Brand.Space.pair).strokeBorder(Brand.Colors.paperLine) }
    }

    private func cell(_ row: Int, _ column: Int) -> some View {
        let place = CellPlace(table: id, row: row, column: column), isHeader = table.hasHeader && row == 0
        return CellField(place: place, text: Binding {
            // SwiftUI may still ask for a cell that was just removed.
            table.rows.indices.contains(row) && table.rows[row].indices.contains(column) ? table.rows[row][column] : ""
        } set: {
            if table.rows.indices.contains(row), table.rows[row].indices.contains(column) { table.rows[row][column] = $0 }
        }, active: $active, fields: fields, isHeader: isHeader, color: color) { next(after: row, column) }
        .frame(maxWidth: .infinity, minHeight: Brand.Size.touch)
        .overlay {
            if active == place {
                RoundedRectangle(cornerRadius: Brand.Radius.paper).strokeBorder(Brand.Colors.selection, lineWidth: Brand.Size.ring)
            }
        }
    }

    /// Return goes through the cells, and starts a new row after the last one.
    private func next(after row: Int, _ column: Int) -> CellPlace? {
        if column + 1 < columns { return CellPlace(table: id, row: row, column: column + 1) }
        if row + 1 == table.rows.count {
            guard table.rows.count < Self.mostRows, table.rows[row].contains(where: { !$0.isEmpty }) else { return nil }
            table.rows.append(Array(repeating: "", count: columns))
        }
        return CellPlace(table: id, row: row + 1, column: 0)
    }

    private func go(_ row: Int, _ column: Int) { active = CellPlace(table: id, row: row, column: column) }

    private var buttons: some View {
        HStack(spacing: Brand.Space.pair) {
            button("Row", hint: "Adds a row below", isEnabled: table.rows.count < Self.mostRows) {
                let row = chosen.row + 1
                table.rows.insert(Array(repeating: "", count: columns), at: row)
                go(row, 0)
            }
            button("Column", hint: "Adds a column to the right", isEnabled: columns < Self.mostColumns) {
                let (row, column) = chosen
                for index in table.rows.indices { table.rows[index].insert("", at: column + 1) }
                go(row, column + 1)
            }
            Spacer(minLength: 0)
            Menu {
                Toggle("Bold first row", isOn: $table.hasHeader)
                Section {
                    let (row, column) = chosen
                    Button("Delete row \(row + 1)", role: .destructive) { table.rows.remove(at: row); go(max(0, row - 1), column) }
                        .disabled(table.rows.count < 2)
                    Button("Delete column \(column + 1)", role: .destructive) {
                        for index in table.rows.indices { table.rows[index].remove(at: column) }
                        go(row, max(0, column - 1))
                    }
                    .disabled(columns < 2)
                    Button("Delete table", role: .destructive, action: remove)
                }
            } label: {
                LineIcon("ellipsis", color: Brand.Colors.selection)
                    .frame(width: Brand.Size.touch, height: Brand.Size.touch)
                    .background(Brand.Colors.paperTint, in: .circle)
            }
            .accessibilityLabel("Change table")
        }
        .dynamicTypeSize(...DynamicTypeSize.xLarge)
    }

    private func button(_ name: LocalizedStringKey, hint: LocalizedStringKey, isEnabled: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: Brand.Space.pair) { LineIcon("plus", color: Brand.Colors.selection); Text(name) }
                .foregroundStyle(Brand.Colors.selection)
                .padding(.leading, Brand.Space.item)
                .padding(.trailing, Brand.Space.inset)
                .frame(minHeight: Brand.Size.touch)
                .background(Brand.Colors.paperTint, in: .capsule)
        }
        .buttonStyle(ToolStyle())
        .disabled(!isEnabled)
        .opacity(isEnabled ? 1 : 0.4)
        .accessibilityHint(Text(hint))
    }
}
