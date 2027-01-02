import SwiftUI

/// What a page looks like: the handwriting, the ink, the paper and how the writing sits on it, in one panel under the page.
enum Look: String, CaseIterable, Identifiable {
    case hand, ink, paper, adjust
    var id: Self { self }

    var name: LocalizedStringKey {
        switch self {
        case .hand: "Hand"
        case .ink: "Ink"
        case .paper: "Paper"
        case .adjust: "Adjust"
        }
    }
}

struct LookSheet: View {
    @Bindable var letter: Letter
    @Binding var look: Look
    let sheets: Int?
    let chooseHand: (HandChoice) -> Void
    let choosePaper: (Paper) -> Void
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            LookChoices(letter: letter, look: look, sheets: sheets, chooseHand: chooseHand, choosePaper: choosePaper)
            .background(Brand.Colors.ground)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .principal) {
                    LookPicker(look: $look).frame(width: 272)
                }
                DoneItem { dismiss() }
            }
        }
        .presentationDetents([.custom(Panel.Long.self), .large])
        .presentationBackgroundInteraction(.enabled(upThrough: .custom(Panel.Long.self)))
        // A drag moves the list. The bar on top makes the panel taller.
        .presentationContentInteraction(.scrolls)
        .presentationDragIndicator(.visible)
        .presentationBackground(Brand.Colors.ground)
    }
}

struct LookPicker: View {
    @Binding var look: Look

    var body: some View {
        Picker("Look of the page", selection: $look) {
            ForEach(Look.allCases) { Text($0.name).tag($0) }
        }
        .pickerStyle(.segmented)
    }
}

/// Everything to choose from for one of the four.
struct LookChoices: View {
    let letter: Letter
    let look: Look
    let sheets: Int?
    let chooseHand: (HandChoice) -> Void
    let choosePaper: (Paper) -> Void

    var body: some View {
        Group {
            switch look {
            case .hand: HandSheet(letter: letter, choose: chooseHand)
            case .ink: PenSheet(letter: letter)
            case .paper: PapersSheet(letter: letter, choose: choosePaper)
            case .adjust: AdjustSheet(letter: letter, sheets: sheets)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
    }
}

/// The three buttons that open the panel. Each shows what is chosen now.
struct LookTools: View {
    let letter: Letter
    let open: (Look) -> Void

    var body: some View {
        tool(.hand, letter.hand.name) {
            HandLine(text: "hello", hand: letter.hand, version: letter.handVersion, slant: letter.fit.slant, ink: letter.ink, color: Brand.Colors.text).frame(width: 46, height: 24)
        }
        tool(.ink, "\(letter.pen.name), \(letter.ink.name)") {
            Circle().fill(letter.ink.color).frame(width: 22, height: 22).overlay { Circle().strokeBorder(Brand.Colors.surface, lineWidth: 1) }
        }
        tool(.paper, letter.paper.name) {
            PaperSheet(paper: letter.paper, isSample: true, radius: Brand.Radius.paper).frame(width: 20, height: 24)
        }
    }

    private func tool(_ look: Look, _ now: String, @ViewBuilder picture: () -> some View) -> some View {
        Button { open(look) } label: { ToolLabel(name: look.name, picture: picture) }
            .buttonStyle(ToolStyle())
            .accessibilityValue(now)
    }
}
