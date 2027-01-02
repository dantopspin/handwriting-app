import SwiftUI

/// Where the panel for hand, ink and paper has room. In a small window an iPad works like an iPhone.
enum Room: Equatable {
    /// A sheet that comes up over the page.
    case narrow
    /// Always open beside the page.
    case side
    /// Always open under the page.
    case below

    static let sideWidth = 372.0
    static let belowHeight = 334.0

    init(_ area: CGSize) {
        self = area.width >= 900 && area.width > area.height ? .side : area.width > 700 && area.height >= 900 ? .below : .narrow
    }

    /// An iPhone has no such panel, and is left alone at the moment typing starts.
    static let isPossible = UIDevice.current.userInterfaceIdiom == .pad

    /// Known before the page is drawn. A change of room right after would take the cursor away.
    static var window: CGSize { isPossible ? screen : .zero }

    /// The whole window, on an iPhone too.
    static var screen: CGSize {
        let scenes = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }
        return (scenes.first { $0.activationState == .foregroundActive } ?? scenes.first)?.keyWindow?.bounds.size ?? .zero
    }

    /// The widest a full sheet gets while somebody types on it.
    var typingWidth: Double { self == .side ? 640 : 760 }
}

extension EnvironmentValues {
    /// The panel is wide and low, under the page of an iPad.
    @Entry var isWidePanel = false
    /// The tools stand in the top bar, with their names beside the pictures.
    @Entry var toolsInTopBar = false
}

/// Tells the size of the window. Anything measured in SwiftUI gets lower when a keyboard comes up, also where it ignores the safe area.
struct WindowReader: UIViewRepresentable {
    let changed: (CGSize) -> Void

    func makeUIView(context: Context) -> Reader { Reader() }
    func updateUIView(_ view: Reader, context: Context) { view.changed = changed }

    final class Reader: UIView {
        var changed: (CGSize) -> Void = { _ in }
        private var told = CGSize.zero

        override func didMoveToWindow() { super.didMoveToWindow(); tell() }
        override func layoutSubviews() { super.layoutSubviews(); tell() }
        override func hitTest(_ point: CGPoint, with event: UIEvent?) -> UIView? { nil }

        private func tell() {
            guard Room.isPossible, let size = window?.bounds.size, size != told else { return }
            told = size
            // Not while SwiftUI is still drawing.
            Task { [weak self] in self?.changed(size) }
        }
    }
}

/// Whether keys cover the foot of the screen. The row over a connected keyboard is too low to count.
struct KeyboardWatch: ViewModifier {
    @Binding var isUp: Bool

    func body(content: Content) -> some View {
        content
            .onReceive(NotificationCenter.default.publisher(for: UIResponder.keyboardWillShowNotification)) { set(Self.covers($0)) }
            .onReceive(NotificationCenter.default.publisher(for: UIResponder.keyboardWillHideNotification)) { _ in set(false) }
    }

    private func set(_ new: Bool) {
        if Room.isPossible, new != isUp { withAnimation(Brand.Motion.change) { isUp = new } }
    }

    private static func covers(_ note: Notification) -> Bool {
        ((note.userInfo?[UIResponder.keyboardFrameEndUserInfoKey] as? CGRect)?.height ?? 0) > 150
    }
}

/// Hand, ink, paper and adjust, always open beside or under the page of an iPad, with what there is to say about the page.
struct LookPanel<Message: View>: View {
    let room: Room
    let letter: Letter
    @Binding var look: Look
    let sheets: Int?
    let chooseHand: (HandChoice) -> Void
    let choosePaper: (Paper) -> Void
    /// Stands beside the choices, so that it never lies over the letter.
    @ViewBuilder let message: Message

    var body: some View {
        VStack(spacing: Brand.Space.pair) {
            VStack(spacing: Brand.Space.pair) {
                LookPicker(look: $look)
                    .controlSize(.large)
                    .padding(.horizontal, Brand.Space.inset)
                    .padding(.top, Brand.Space.inset)
                LookChoices(letter: letter, look: look, sheets: sheets, chooseHand: chooseHand, choosePaper: choosePaper)
            }
            .background(Brand.Colors.ground)
            .clipShape(.rect(cornerRadius: Brand.Radius.sheet))
            .background { RoundedRectangle(cornerRadius: Brand.Radius.sheet).fill(Brand.Colors.ground).brandDepth(.control) }
            message
        }
        .frame(width: room == .side ? Room.sideWidth : nil, height: room == .below ? Room.belowHeight : nil)
        .padding(room == .side ? [.trailing, .bottom] : [.horizontal, .bottom], Brand.Space.inset)
        .environment(\.isWidePanel, room == .below)
    }
}
