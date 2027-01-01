import SwiftUI
import UIKit

enum MathKey: Hashable {
    case symbol(String), fraction, power, root, back, forward, delete
}

/// Takes the place of the keyboard while a formula is typed. A connected keyboard works too.
struct MathInput: UIViewRepresentable {
    @Binding var isActive: Bool
    let press: (MathKey) -> Void

    func makeUIView(context: Context) -> InputView { InputView() }

    func updateUIView(_ view: InputView, context: Context) {
        view.press = press
        view.focusChanged = { if isActive != $0 { isActive = $0 } }
        guard isActive != view.isFirstResponder else { return }
        // Not while SwiftUI is still updating.
        Task { @MainActor in
            if isActive, !view.isFirstResponder { _ = view.becomeFirstResponder() }
            if !isActive, view.isFirstResponder { _ = view.resignFirstResponder() }
        }
    }

    final class InputView: UIView, UIKeyInput {
        var press: (MathKey) -> Void = { _ in }
        var focusChanged: (Bool) -> Void = { _ in }
        private var showsLetters = false
        private lazy var keys = KeysView(MathKeys(press: { [weak self] in self?.click($0) }, letters: { [weak self] in self?.show(letters: true) }))
        private lazy var bar = KeysView(LettersBar(press: { [weak self] in self?.click($0) }, maths: { [weak self] in self?.show(letters: false) }))

        override var canBecomeFirstResponder: Bool { true }
        override var inputView: UIView? { showsLetters ? nil : keys }
        override var inputAccessoryView: UIView? { showsLetters ? bar : nil }
        var hasText: Bool { true }
        var autocorrectionType = UITextAutocorrectionType.no
        var autocapitalizationType = UITextAutocapitalizationType.none
        var spellCheckingType = UITextSpellCheckingType.no

        override func becomeFirstResponder() -> Bool {
            showsLetters = false
            let done = super.becomeFirstResponder()
            if done { focusChanged(true) }
            return done
        }

        override func resignFirstResponder() -> Bool {
            let done = super.resignFirstResponder()
            if done { focusChanged(false) }
            return done
        }

        private func click(_ key: MathKey) {
            UIDevice.current.playInputClick()
            press(key)
        }

        private func show(letters: Bool) {
            showsLetters = letters
            reloadInputViews()
        }

        func insertText(_ text: String) {
            for character in text {
                switch character {
                case "/": press(.fraction)
                case "^": press(.power)
                case "√": press(.root)
                case "*": press(.symbol("×"))
                case "-", "–", "—": press(.symbol("−"))
                case "\n", "\t": press(.forward)
                case " ": press(.forward)
                default: press(.symbol(String(character)))
                }
            }
        }

        func deleteBackward() { press(.delete) }

        override var keyCommands: [UIKeyCommand]? {
            [(UIKeyCommand.inputLeftArrow, #selector(goBack)), (UIKeyCommand.inputRightArrow, #selector(goForward))].map { input, action in
                let command = UIKeyCommand(input: input, modifierFlags: [], action: action)
                command.wantsPriorityOverSystemBehavior = true
                return command
            }
        }

        @objc private func goBack() { press(.back) }
        @objc private func goForward() { press(.forward) }
    }

    /// SwiftUI keys in the keyboard's place, with the keyboard's click.
    private final class KeysView: UIInputView, UIInputViewAudioFeedback {
        private let host: UIViewController
        var enableInputClicksWhenVisible: Bool { true }

        init(_ content: some View) {
            let host = UIHostingController(rootView: content)
            host.sizingOptions = .intrinsicContentSize
            host.view.backgroundColor = .clear
            host.view.translatesAutoresizingMaskIntoConstraints = false
            self.host = host
            super.init(frame: .zero, inputViewStyle: .keyboard)
            allowsSelfSizing = true
            translatesAutoresizingMaskIntoConstraints = false
            addSubview(host.view)
            NSLayoutConstraint.activate([
                host.view.topAnchor.constraint(equalTo: topAnchor), host.view.bottomAnchor.constraint(equalTo: bottomAnchor),
                host.view.leadingAnchor.constraint(equalTo: leadingAnchor), host.view.trailingAnchor.constraint(equalTo: trailingAnchor)
            ])
        }

        required init?(coder: NSCoder) { nil }
    }
}

/// The maths keys as drawn, and one row more to move and delete.
private struct MathKeys: View {
    let press: (MathKey) -> Void
    let letters: () -> Void

    private static let rows = [["7", "8", "9", "÷"], ["4", "5", "6", "×"], ["1", "2", "3", "−"], ["0", ".", "=", "+"]]

    var body: some View {
        VStack(spacing: Brand.Space.pair) {
            row(0) {
                key(.fraction, label: "Fraction") { FractionIcon() }
                key(.power, label: "Power") { PowerIcon() }
                key(.root, label: "Root") { RootIcon() }
            }
            row(1) { sign("("); sign(")"); sign("π") }
            row(2) { sign("≤"); sign("≥"); sign("θ") }
            row(3) { sign("x"); sign("y"); sign("±") }
            HStack(spacing: Brand.Space.pair) {
                Button(action: letters) { cap(Text("ABC").font(.body), isDigit: false) }
                    .buttonStyle(KeyStyle())
                    .accessibilityLabel("Letters")
                key(.back, label: "Back") { LineIcon("chevron.backward") }
                key(.forward, label: "Next place") { LineIcon("chevron.forward") }
                key(.delete, label: "Delete") { LineIcon("delete.backward") }
                    .buttonRepeatBehavior(.enabled)
            }
        }
        .padding(.horizontal, Brand.Space.pair)
        .padding(.top, Brand.Space.item)
        .padding(.bottom, Brand.Space.pair)
        .frame(maxWidth: 560)
        .frame(maxWidth: .infinity)
        .background(Brand.Colors.keyboard)
        .dynamicTypeSize(...DynamicTypeSize.xLarge)
    }

    private func row(_ index: Int, @ViewBuilder special: () -> some View) -> some View {
        HStack(spacing: Brand.Space.pair) {
            special()
            ForEach(Self.rows[index], id: \.self) { sign($0) }
        }
    }

    private func sign(_ text: String) -> some View {
        let isDigit = "0123456789.".contains(text)
        return Button { press(.symbol(text)) } label: {
            cap(Text(text).font(.system(size: 22, design: isDigit ? .default : .serif)), isDigit: isDigit)
        }
        .buttonStyle(KeyStyle())
    }

    private func key(_ key: MathKey, label: LocalizedStringKey, @ViewBuilder icon: () -> some View) -> some View {
        Button { press(key) } label: { cap(icon(), isDigit: false) }
            .buttonStyle(KeyStyle())
            .accessibilityLabel(Text(label))
    }

    private func cap(_ content: some View, isDigit: Bool) -> some View {
        content
            .foregroundStyle(isDigit ? Brand.Colors.text : Brand.Colors.action)
            .frame(maxWidth: .infinity, minHeight: Brand.Size.touch)
            .background(isDigit ? Brand.Colors.keyDigit : Brand.Colors.keySign, in: .rect(cornerRadius: Brand.Space.pair))
    }
}

/// Above the letters: the way back to the maths keys, and out of a fraction.
private struct LettersBar: View {
    let press: (MathKey) -> Void
    let maths: () -> Void

    var body: some View {
        HStack(spacing: Brand.Space.pair) {
            Button(action: maths) {
                Label { Text("Maths keys") } icon: { LineIcon("x.squareroot") }.frame(minHeight: Brand.Size.touch).padding(.horizontal, Brand.Space.item)
            }
            Spacer()
            Button { press(.back) } label: { LineIcon("chevron.backward").frame(width: Brand.Size.touch, height: Brand.Size.touch) }.accessibilityLabel("Back")
            Button { press(.forward) } label: { LineIcon("chevron.forward").frame(width: Brand.Size.touch, height: Brand.Size.touch) }
                .accessibilityLabel("Next place")
        }
        .buttonStyle(KeyStyle())
        .foregroundStyle(Brand.Colors.action)
        .padding(.horizontal, Brand.Space.pair)
        .frame(maxWidth: .infinity)
        .background(Brand.Colors.keyboard)
        .dynamicTypeSize(...DynamicTypeSize.xLarge)
    }
}

/// Keys answer at once, like the keyboard's own.
private struct KeyStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label.opacity(configuration.isPressed ? 0.5 : 1).contentShape(.rect)
    }
}

private struct FractionIcon: View {
    var body: some View {
        VStack(spacing: 3) {
            RoundedRectangle(cornerRadius: 2).stroke(lineWidth: 1.6).frame(width: 10, height: 8)
            Rectangle().frame(width: 18, height: 1.6)
            RoundedRectangle(cornerRadius: 2).stroke(lineWidth: 1.6).frame(width: 10, height: 8)
        }
    }
}

private struct PowerIcon: View {
    var body: some View {
        HStack(alignment: .top, spacing: 3) {
            RoundedRectangle(cornerRadius: 2).stroke(lineWidth: 1.6).frame(width: 11, height: 11).padding(.top, 8)
            RoundedRectangle(cornerRadius: 1.5).stroke(lineWidth: 1.6).frame(width: 7, height: 7)
        }
    }
}

private struct RootIcon: View {
    var body: some View {
        ZStack(alignment: .topLeading) {
            Path { path in
                path.move(to: CGPoint(x: 2, y: 13))
                path.addLines([CGPoint(x: 2, y: 13), CGPoint(x: 5, y: 11.5), CGPoint(x: 9, y: 21), CGPoint(x: 13, y: 1), CGPoint(x: 28, y: 1)])
            }
            .stroke(style: StrokeStyle(lineWidth: 1.6, lineJoin: .round))
            RoundedRectangle(cornerRadius: 2).stroke(lineWidth: 1.6).frame(width: 10, height: 11).offset(x: 15, y: 7)
        }
        .frame(width: 30, height: 22)
    }
}
