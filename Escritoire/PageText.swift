import HandwritingEngine
import SwiftUI
import UIKit

/// Typed text that shows its titles, lists and alignment, which SwiftUI's own field can't do yet on iOS 18.
struct PageText: UIViewRepresentable {
    @Binding var styled: StyledText
    /// What is chosen, in characters. Setting it moves the cursor.
    @Binding var selection: Range<Int>?
    let isFocused: Bool
    let focusChanged: (Bool) -> Void
    let color: Color
    /// The cursor stays while the style panel lies where the keyboard was.
    let hidesKeyboard: Bool
    let scrolls: Bool
    /// The typed words are not seen then: the pen has written them, and the cursor stands in the ink.
    var ink: InkMap?
    var isInk = false
    @Environment(\.dynamicTypeSize) private var typeSize

    func makeCoordinator() -> Coordinator { Coordinator(self) }

    func makeUIView(context: Context) -> PageTextView {
        let view = PageTextView()
        view.backgroundColor = .clear
        view.delegate = context.coordinator
        view.accessibilityLabel = String(localized: "Text of your page")
        view.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        view.appeared = { [weak view, coordinator = context.coordinator] in if let view { coordinator.settleFocus(of: view) } }
        return view
    }

    func updateUIView(_ view: PageTextView, context: Context) {
        let coordinator = context.coordinator
        coordinator.parent = self
        view.isScrollEnabled = scrolls
        view.tintColor = isInk ? UIColor(Brand.Colors.selection) : UIColor(color)
        if view.isInk != isInk { view.isInk = isInk }
        if view.ink != ink { view.ink = ink }
        // Letters may have been typed since this was drawn. What was there before must not take their place.
        let styled = coordinator.typed.isNews(styled) ? styled : coordinator.look?.styled ?? styled
        let isNewPlace = coordinator.chosen.isNews(selection)
        if view.markedTextRange == nil {
            let look = Look(styled: styled, color: shown, typeSize: typeSize)
            if look != coordinator.look || view.text != styled.text { coordinator.show(look, in: view) }
        }
        if let selection, isNewPlace, selection != coordinator.selection, view.markedTextRange == nil { coordinator.select(selection, in: view) }
        if view.hidesKeyboard != hidesKeyboard { view.hidesKeyboard = hidesKeyboard }
        coordinator.settleFocus(of: view)
    }

    func sizeThatFits(_ proposal: ProposedViewSize, uiView: PageTextView, context: Context) -> CGSize? {
        guard !scrolls, let width = proposal.width, width.isFinite, width > 0 else { return nil }
        // As large as the page, so that a tap anywhere in the ink reaches it.
        if isInk, let height = proposal.height, height.isFinite { return CGSize(width: width, height: height) }
        return CGSize(width: width, height: uiView.sizeThatFits(CGSize(width: width, height: .greatestFiniteMagnitude)).height)
    }

    private var shown: UIColor { isInk ? .clear : UIColor(color) }

    struct Look: Equatable { var styled: StyledText, color: UIColor, typeSize: DynamicTypeSize }

    final class Coordinator: NSObject, UITextViewDelegate {
        var parent: PageText
        var look: Look?
        /// What the page was last told, so that only changes from outside move the cursor.
        var selection: Range<Int>?
        /// What was typed and chosen here, until the page has drawn it.
        var typed = Echo<StyledText>()
        var chosen = Echo<Range<Int>?>()
        /// Changes made here are not typed by anyone.
        private var isChanging = false

        init(_ parent: PageText) { self.parent = parent }

        // MARK: From the page to the field

        func show(_ look: Look, in view: PageTextView) {
            isChanging = true
            defer { isChanging = false }
            if view.text != look.styled.text {
                let isNew = self.look == nil, place = view.selectedRange
                view.text = look.styled.text
                let end = (view.text as NSString).length
                view.selectedRange = NSRange(location: isNew ? end : min(place.location, end), length: 0)
            }
            self.look = look
            paint(view)
        }

        func select(_ range: Range<Int>, in view: PageTextView) {
            isChanging = true
            defer { isChanging = false }
            selection = range
            view.selectedRange = Self.place(range, in: view.text)
            paintCursor(view)
        }

        /// The keyboard can't be called while SwiftUI is still drawing.
        func settleFocus(of view: PageTextView) {
            guard parent.isFocused != view.isFirstResponder else { return }
            Task { @MainActor [weak self, weak view] in
                guard let self, let view, view.window != nil else { return }
                if parent.isFocused, !view.isFirstResponder { view.becomeFirstResponder() }
                if !parent.isFocused, view.isFirstResponder { view.resignFirstResponder() }
            }
        }

        private func paint(_ view: PageTextView) {
            guard let look else { return }
            let storage = view.textStorage, all = storage.string as NSString
            storage.beginEditing()
            var start = 0, line = 0
            while start < all.length {
                let range = all.lineRange(for: NSRange(location: start, length: 0))
                let words = all.substring(with: range), new = attributes(of: line, look, line: words)
                // Painting a line makes the field lay it out again, so only what changed is painted.
                var same = NSRange()
                let now = storage.attributes(at: range.location, longestEffectiveRange: &same, in: range)
                if same != range || !(now as NSDictionary).isEqual(to: new) { storage.setAttributes(new, range: range) }
                start = range.upperBound
                line += 1
            }
            storage.endEditing()
            showBreaks(look.styled, in: view)
            paintCursor(view)
            view.invalidateIntrinsicContentSize()
        }

        /// Typed words have no sheets, so a dashed line stands for the next one.
        private func showBreaks(_ styled: StyledText, in view: PageTextView) {
            var places: [Int] = [], place = 0
            if !parent.isInk, styled.styles.contains(where: \.startsPage) {
                for (number, line) in styled.text.split(separator: "\n", omittingEmptySubsequences: false).enumerated() {
                    if styled.style(of: number).startsPage { places.append(place) }
                    place += line.utf16.count + 1
                }
            }
            if view.breaks != places { view.breaks = places }
        }

        /// The cursor on an empty line has to stand where its first letter will.
        private func paintCursor(_ view: PageTextView) {
            guard let look, view.markedTextRange == nil else { return }
            let before = (view.text as NSString).substring(to: min(view.selectedRange.location, (view.text as NSString).length))
            view.typingAttributes = attributes(of: before.count { $0 == "\n" }, look, line: "")
        }

        private var fonts: [DynamicTypeSize: (body: UIFont, title: UIFont)] = [:]
        private var sized: [UIFont: [LineStyle.Size: UIFont]] = [:]

        private func font(_ style: LineStyle, _ size: DynamicTypeSize) -> UIFont {
            let usual = font(isTitle: style.isTitle, size)
            if style.size == .normal { return usual }
            if let known = sized[usual]?[style.size] { return known }
            let new = usual.withSize((usual.pointSize * (style.size == .large ? 1.4 : 0.8)).rounded())
            sized[usual, default: [:]][style.size] = new
            return new
        }

        private func font(isTitle: Bool, _ size: DynamicTypeSize) -> UIFont {
            if let known = fonts[size] { return isTitle ? known.title : known.body }
            let traits = UITraitCollection(preferredContentSizeCategory: UIContentSizeCategory(size))
            var title = UIFont.preferredFont(forTextStyle: .title3, compatibleWith: traits)
            if let bold = title.fontDescriptor.withSymbolicTraits(.traitBold) { title = UIFont(descriptor: bold, size: 0) }
            fonts[size] = (.preferredFont(forTextStyle: .body, compatibleWith: traits), title)
            return font(isTitle: isTitle, size)
        }

        private func attributes(of line: Int, _ look: Look, line words: String) -> [NSAttributedString.Key: Any] {
            let style = look.styled.style(of: line), paragraph = NSMutableParagraphStyle()
            let font = font(style, look.typeSize)
            if style.startsPage { paragraph.paragraphSpacingBefore = PageTextView.breakRoom }
            paragraph.alignment = switch style.alignment {
            case .left: .natural
            case .middle: .center
            case .right: .right
            }
            if !style.isTitle, style.alignment == .left, let mark = StyledText.prefix(of: words) {
                paragraph.headIndent = ceil((mark as NSString).size(withAttributes: [.font: font]).width)
            }
            return [.font: font, .foregroundColor: look.color, .paragraphStyle: paragraph]
        }

        // MARK: From the field to the page

        func textView(_ view: UITextView, shouldChangeTextIn range: NSRange, replacementText text: String) -> Bool {
            guard !isChanging, text == "\n", view.markedTextRange == nil, let view = view as? PageTextView else { return true }
            var new = parent.styled
            guard new.text == view.text, let cursor = new.insertReturn(at: Self.characters(range, in: view.text)) else { return true }
            replace(with: new, cursor: cursor, in: view)
            return false
        }

        /// Only the part that differs is replaced, so that shaking to undo still works.
        private func replace(with new: StyledText, cursor: Int, in view: PageTextView) {
            let old = view.text as NSString, now = new.text as NSString
            let before = (old as String).commonPrefix(with: new.text, options: .literal).utf16.count
            var after = 0
            while after < min(old.length, now.length) - before, old.character(at: old.length - 1 - after) == now.character(at: now.length - 1 - after) { after += 1 }
            isChanging = true
            if let start = view.position(from: view.beginningOfDocument, offset: before), let end = view.position(from: view.beginningOfDocument, offset: old.length - after),
               let range = view.textRange(from: start, to: end) {
                view.replace(range, withText: now.substring(with: NSRange(location: before, length: now.length - before - after)))
            }
            isChanging = false
            tell(new)
            show(Look(styled: new, color: parent.shown, typeSize: parent.typeSize), in: view)
            select(cursor..<cursor, in: view)
            tell(cursor..<cursor)
            view.showCursor()
        }

        func textViewDidChange(_ view: UITextView) {
            guard !isChanging, let view = view as? PageTextView else { return }
            var new = parent.styled
            new.setText(view.text)
            tell(new)
            if view.markedTextRange == nil {
                isChanging = true
                look = Look(styled: new, color: parent.shown, typeSize: parent.typeSize)
                paint(view)
                isChanging = false
            }
            tellSelection(view)
            view.showCursor()
        }

        func textViewDidChangeSelection(_ view: UITextView) {
            // While typing, the new place comes before the new text.
            guard !isChanging, let view = view as? PageTextView, view.text == parent.styled.text else { return }
            tellSelection(view)
            paintCursor(view)
        }

        private func tellSelection(_ view: PageTextView) {
            let now = Self.characters(view.selectedRange, in: view.text)
            guard now != selection else { return }
            selection = now
            tell(now)
        }

        private func tell(_ new: StyledText) {
            if new != parent.styled { typed.sent(new) }
            parent.styled = new
        }

        private func tell(_ new: Range<Int>) {
            if new != parent.selection { chosen.sent(new) }
            parent.selection = new
        }

        func textViewDidBeginEditing(_ view: UITextView) { if !parent.isFocused { parent.focusChanged(true) } }
        func textViewDidEndEditing(_ view: UITextView) {
            if parent.isFocused { parent.focusChanged(false) }
            (view as? PageTextView)?.showStart()
        }

        // MARK: Places

        private static func characters(_ range: NSRange, in text: String) -> Range<Int> {
            func count(_ place: Int) -> Int { (text as NSString).substring(to: min(place, (text as NSString).length)).count }
            let start = count(range.location)
            return start..<max(start, count(range.upperBound))
        }

        private static func place(_ range: Range<Int>, in text: String) -> NSRange {
            let start = text.prefix(range.lowerBound).utf16.count
            return NSRange(location: start, length: text.dropFirst(range.lowerBound).prefix(range.count).utf16.count)
        }
    }
}

/// Tells what comes from outside from what was sent there and comes back, perhaps late.
struct Echo<Value: Equatable> {
    private var waiting: [Value] = []
    private var last: Value?

    mutating func sent(_ value: Value) { waiting.append(value) }

    mutating func isNews(_ value: Value) -> Bool {
        defer { last = value }
        if let place = waiting.firstIndex(of: value) {
            if value == waiting.last { waiting = [] } else { waiting.removeFirst(place + 1) }
            return false
        }
        // Drawn before anything that was sent had arrived.
        if !waiting.isEmpty, value == last { return false }
        waiting = []
        return true
    }
}

final class PageTextView: UITextView {
    var appeared: () -> Void = {}
    private var height = 0.0

    static let breakRoom = 28.0
    /// Where a new sheet begins, in UTF-16 places.
    var breaks: [Int] = [] {
        didSet {
            if !isInk { textContainerInset.top = breaks.first == 0 ? Self.breakRoom : 8 }
            setNeedsLayout()
        }
    }
    private let breakLine = CAShapeLayer()

    private func drawBreaks() {
        guard !breaks.isEmpty || breakLine.superlayer != nil else { return }
        if breakLine.superlayer == nil {
            (breakLine.fillColor, breakLine.lineWidth, breakLine.lineDashPattern) = (nil, 1.5, [5, 4])
            breakLine.strokeColor = UIColor(Color(hex: 0x63636A)).cgColor
            layer.addSublayer(breakLine)
        }
        let path = CGMutablePath()
        for place in breaks {
            guard let start = position(from: beginningOfDocument, offset: place) else { continue }
            let y = super.caretRect(for: start).minY - Self.breakRoom / 2
            path.move(to: CGPoint(x: 0, y: max(1, y)))
            path.addLine(to: CGPoint(x: bounds.width, y: max(1, y)))
        }
        breakLine.path = path
    }

    /// Where the ink is. The system then puts its cursor, handles and menus there.
    var ink: InkMap? {
        didSet {
            guard isFirstResponder else { return }
            // Only the cursor is drawn again. Telling the keyboard (`inputDelegate`) would make it drop letters that are being typed.
            for case let cursor as UITextSelectionDisplayInteraction in interactions { cursor.setNeedsSelectionUpdate() }
            showCursor()
        }
    }

    var isInk = false {
        didSet {
            // Their lines and grey words would lie where the typed text is, not where the ink is.
            spellCheckingType = isInk ? .no : .default
            inlinePredictionType = isInk ? .no : .default
            markedTextStyle = isInk ? [.foregroundColor: UIColor.clear, .backgroundColor: UIColor.clear] : nil
            if isInk { textContainerInset = .zero }
        }
    }

    private var scale: Double { ink.map { bounds.width / $0.width } ?? 1 }
    private func place(_ position: UITextPosition) -> Int { offset(from: beginningOfDocument, to: position) }

    private func position(at point: CGPoint, in ink: InkMap) -> UITextPosition? {
        let end = offset(from: beginningOfDocument, to: endOfDocument)
        return position(from: beginningOfDocument, offset: min(end, ink.offset(at: point, scale: scale)))
    }

    override func caretRect(for position: UITextPosition) -> CGRect {
        guard isInk, let ink else { return super.caretRect(for: position) }
        return ink.caret(at: place(position), scale: scale)
    }

    override func firstRect(for range: UITextRange) -> CGRect {
        guard isInk, let ink else { return super.firstRect(for: range) }
        let start = place(range.start)
        return ink.boxes(start..<max(start, place(range.end)), scale: scale).first ?? ink.caret(at: start, scale: scale)
    }

    override func selectionRects(for range: UITextRange) -> [UITextSelectionRect] {
        guard isInk, let ink else { return super.selectionRects(for: range) }
        let start = place(range.start), boxes = ink.boxes(start..<max(start, place(range.end)), scale: scale)
        return boxes.enumerated().map { InkSelectionRect($1, isFirst: $0 == 0, isLast: $0 == boxes.count - 1) }
    }

    override func closestPosition(to point: CGPoint) -> UITextPosition? {
        guard isInk, let ink else { return super.closestPosition(to: point) }
        return position(at: point, in: ink)
    }

    override func closestPosition(to point: CGPoint, within range: UITextRange) -> UITextPosition? {
        guard isInk, let ink else { return super.closestPosition(to: point, within: range) }
        guard let found = position(at: point, in: ink) else { return nil }
        if compare(found, to: range.start) == .orderedAscending { return range.start }
        return compare(found, to: range.end) == .orderedDescending ? range.end : found
    }

    override func characterRange(at point: CGPoint) -> UITextRange? {
        guard isInk, let ink else { return super.characterRange(at: point) }
        guard let start = position(at: point, in: ink) else { return nil }
        let isEnd = compare(start, to: endOfDocument) == .orderedSame
        guard let other = position(from: start, offset: isEnd ? -1 : 1) else { return nil }
        return isEnd ? textRange(from: other, to: start) : textRange(from: start, to: other)
    }

    var hidesKeyboard = false {
        didSet {
            inputView = hidesKeyboard ? UIView() : nil
            if isFirstResponder { reloadInputViews() }
        }
    }

    override func didMoveToWindow() {
        super.didMoveToWindow()
        // A page is as tall as before when the keyboard comes up, and the cursor may be behind it.
        NotificationCenter.default.removeObserver(self, name: UIResponder.keyboardDidShowNotification, object: nil)
        if window != nil { NotificationCenter.default.addObserver(self, selector: #selector(keyboardCameUp), name: UIResponder.keyboardDidShowNotification, object: nil) }
        if window != nil { appeared() }
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        drawBreaks()
        // The keyboard came up, and the cursor may be behind it.
        if isScrollEnabled, isFirstResponder, bounds.height < height { scrollRangeToVisible(selectedRange) }
        height = bounds.height
    }

    @objc private func keyboardCameUp() { showCursor() }

    /// The page was moved up for the keys. Once they are gone, it goes back where the cursor is seen from the top too.
    private func scrollToStart() {
        let cursor = selectedTextRange.map { caretRect(for: $0.end) }
        guard let page = sequence(first: superview, next: { $0?.superview }).lazy.compactMap({ $0 as? UIScrollView }).first, let cursor, cursor.origin.y.isFinite else { return }
        let top = -page.adjustedContentInset.top, height = page.bounds.height - page.adjustedContentInset.top - page.adjustedContentInset.bottom
        if page.contentOffset.y > top, convert(cursor, to: page).maxY < height { page.setContentOffset(CGPoint(x: page.contentOffset.x, y: top), animated: true) }
    }

    func showStart() {
        // On an iPhone a panel takes the place of the keys.
        guard Room.isPossible, !isScrollEnabled else { return }
        Task { @MainActor [weak self] in
            try? await Task.sleep(for: .seconds(0.4))
            guard let self, !isFirstResponder, window != nil else { return }
            scrollToStart()
        }
    }

    /// A field as long as its text lies in the page, and the page has to move.
    func showCursor() {
        guard !isScrollEnabled else { return }
        Task { @MainActor [weak self] in
            guard let self, isFirstResponder, let end = selectedTextRange?.end else { return }
            let cursor = caretRect(for: end)
            guard cursor.origin.y.isFinite, cursor.height > 0 else { return }
            let page = sequence(first: superview, next: { $0?.superview }).lazy.compactMap { $0 as? UIScrollView }.first
            page?.scrollRectToVisible(convert(cursor.insetBy(dx: 0, dy: -12), to: page), animated: false)
        }
    }
}
