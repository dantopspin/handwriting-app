import SwiftUI

/// A cell of a table on the page.
struct CellPlace: Hashable {
    let table: UUID
    var row: Int, column: Int
}

/// The fields on screen, so that one can hand the keyboard straight to the next.
final class CellFields {
    private let fields = NSMapTable<NSString, CellInput>.strongToWeakObjects()

    subscript(_ row: Int, _ column: Int) -> CellInput? {
        get { fields.object(forKey: "\(row),\(column)" as NSString) }
        set { fields.setObject(newValue, forKey: "\(row),\(column)" as NSString) }
    }
}

final class CellInput: UITextField {
    /// The whole cell can be tapped, not only the words in it.
    override func textRect(forBounds bounds: CGRect) -> CGRect { bounds.insetBy(dx: Brand.Space.item, dy: 0) }
    override func editingRect(forBounds bounds: CGRect) -> CGRect { textRect(forBounds: bounds) }
}

/// The text of one cell. SwiftUI's own field lets go of the keyboard on Return before the next one
/// takes it, and loses what is typed in between. Here the next cell takes it at once.
struct CellField: UIViewRepresentable {
    let place: CellPlace
    @Binding var text: String
    @Binding var active: CellPlace?
    let fields: CellFields
    let isHeader: Bool
    let color: Color
    /// Where Return goes. Makes a new row when there is none.
    let next: () -> CellPlace?

    func makeCoordinator() -> Coordinator { Coordinator(self) }

    func makeUIView(context: Context) -> CellInput {
        let field = CellInput()
        field.delegate = context.coordinator
        field.returnKeyType = .next
        // Tables hold short words: "Wed" is not "We'd".
        field.autocorrectionType = .no
        field.addTarget(context.coordinator, action: #selector(Coordinator.changed), for: .editingChanged)
        field.setContentHuggingPriority(.defaultLow, for: .horizontal)
        field.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        return field
    }

    func updateUIView(_ field: CellInput, context: Context) {
        context.coordinator.cell = self
        fields[place.row, place.column] = field
        // Setting the same text again would disturb a word that is being typed.
        if field.text != text { field.text = text }
        let size = UIFont.preferredFont(forTextStyle: .body, compatibleWith: UITraitCollection(preferredContentSizeCategory: UIContentSizeCategory(context.environment.dynamicTypeSize))).pointSize
        field.font = .systemFont(ofSize: size, weight: isHeader ? .semibold : .regular)
        field.textColor = UIColor(color)
        field.tintColor = UIColor(Brand.Colors.selection)
        field.accessibilityLabel = String(localized: "Row \(place.row + 1), column \(place.column + 1)")
        // Only when the page moved the cursor. When somebody types their way on, the fields have done it already.
        let isNew = context.coordinator.seen != active
        context.coordinator.seen = active
        if isNew, (active == place) != field.isFirstResponder {
            Task { context.coordinator.settle(field) }
        }
    }

    func sizeThatFits(_ proposal: ProposedViewSize, uiView: CellInput, context: Context) -> CGSize? {
        CGSize(width: proposal.replacingUnspecifiedDimensions().width, height: max(Brand.Size.touch, uiView.intrinsicContentSize.height + Brand.Space.inset))
    }

    final class Coordinator: NSObject, UITextFieldDelegate {
        var cell: CellField
        var seen: CellPlace?
        init(_ cell: CellField) { self.cell = cell }

        /// Takes or leaves the keyboard, when the page says so.
        func settle(_ field: CellInput) {
            if cell.active == cell.place {
                if !field.isFirstResponder { field.becomeFirstResponder() }
            } else if cell.active == nil, field.isFirstResponder {
                field.resignFirstResponder()
            }
        }

        private func input(at place: CellPlace) -> CellInput? {
            guard let input = cell.fields[place.row, place.column], input.window != nil else { return nil }
            return input
        }

        @objc func changed(_ field: UITextField) { cell.text = field.text ?? "" }

        func textFieldDidBeginEditing(_ field: UITextField) {
            if cell.active != cell.place { cell.active = cell.place }
        }

        func textFieldDidEndEditing(_ field: UITextField) {
            if cell.text != field.text ?? "" { cell.text = field.text ?? "" }
            if cell.active == cell.place { cell.active = nil }
        }

        func textFieldShouldReturn(_ field: UITextField) -> Bool {
            guard let next = cell.next() else { return false }
            if input(at: next) == nil {
                // A new row has to be on screen before the next letter is typed.
                var view: UIView = field
                while let above = view.superview, !(above is UIWindow) { view = above }
                view.setNeedsLayout()
                view.layoutIfNeeded()
            }
            if let input = input(at: next) { input.becomeFirstResponder() } else { cell.active = next }
            return false
        }
    }
}
