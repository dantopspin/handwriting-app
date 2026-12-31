import SwiftUI

struct SettingsView: View {
    @Environment(HandStore.self) private var hands
    @Environment(\.dismiss) private var dismiss
    @AppStorage("defaultHand") private var defaultHand = ""
    @State private var isWritingHand = false

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    NavigationLink { NewPageHandView(chosen: $defaultHand) } label: {
                        LabeledContent("New pages", value: HandChoice(rawValue: defaultHand)?.name ?? "To suit the occasion")
                    }
                    Button(hands.isReady ? "Change your letters" : "Teach it your handwriting") { isWritingHand = true }
                } header: {
                    Text("Handwriting")
                } footer: {
                    Text("Your handwriting stays on this iPhone.")
                }
                Section {
                    NavigationLink("Credits") { CreditsView() }
                }
            }
            .scrollContentBackground(.hidden)
            .background(Brand.Colors.ground)
            .navigationTitle("Settings")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { DoneItem { dismiss() } }
            .fullScreenCover(isPresented: $isWritingHand) {
                YourHandView { defaultHand = HandChoice.mine.rawValue }
            }
        }
    }
}

/// The handwriting that new pages start with.
private struct NewPageHandView: View {
    @Binding var chosen: String

    var body: some View {
        ScrollViewReader { scroll in
            ScrollView {
                VStack(spacing: Brand.Space.item) {
                    Button { chosen = "" } label: {
                        Text("To suit the occasion")
                            .foregroundStyle(chosen.isEmpty ? Brand.Colors.action : Brand.Colors.text)
                            .frame(maxWidth: .infinity, minHeight: Brand.Size.button, alignment: .leading)
                            .padding(.horizontal, Brand.Space.inset)
                            .background(Brand.Colors.surface, in: .rect(cornerRadius: Brand.Radius.tile))
                            .overlay { if chosen.isEmpty { RoundedRectangle(cornerRadius: Brand.Radius.tile).strokeBorder(Brand.Colors.action, lineWidth: Brand.Size.ring) } }
                            .contentShape(.rect)
                    }
                    .buttonStyle(ToolStyle())
                    .accessibilityAddTraits(chosen.isEmpty ? .isSelected : [])
                    HandGrid(chosen: HandChoice(rawValue: chosen), text: "Dear Margaret,", ink: .blueBlack) { chosen = $0.rawValue }
                }
                .padding(Brand.Space.inset)
            }
            .onAppear { if let hand = HandChoice(rawValue: chosen) { scroll.scrollTo(hand, anchor: .center) } }
        }
        .background(Brand.Colors.ground)
        .sensoryFeedback(.selection, trigger: chosen)
        .navigationTitle("New pages")
        .navigationBarTitleDisplayMode(.inline)
    }
}

/// Required by the licences of the handwriting this app comes with.
private struct CreditsView: View {
    var body: some View {
        Form {
            Section("Handwriting samples") {
                Text("Easy, Upright, Quick, Slender, Flowing, Tidy, Small and Narrow are adapted from UJI Pen Characters (Version 2) by F. Prat, M. J. Castro, D. Llorens, A. Marzal and J. M. Vilar. The strokes were resized, smoothed and arranged into pages.")
                Link("The dataset", destination: URL(string: "https://archive.ics.uci.edu/dataset/177/uji+pen+characters+version+2")!)
                Link("Creative Commons Attribution 4.0", destination: URL(string: "https://creativecommons.org/licenses/by/4.0/")!)
            }
            Section("Handwriting made from fonts") {
                Text("The other handwritings are adapted from these open fonts. The letters were turned into pen strokes, changed in places and given new names. The designers have not endorsed this app.")
                NavigationLink("Fonts and designers") { FontCreditsView() }
                NavigationLink("SIL Open Font License 1.1") { LicenceView(name: "OFL") }
                NavigationLink("Apache License 2.0") { LicenceView(name: "Apache-2.0") }
            }
            Section("Patterned papers") {
                Text("The patterns are adapted from Pattern Monster, used under the MIT License. They were recoloured, resized and given new names.")
                Link("Pattern Monster", destination: URL(string: "https://pattern.monster")!)
                NavigationLink("MIT License") { LicenceView(name: "PatternMonster-MIT") }
            }
            Section("Preparation of the samples") {
                Text("penStroke, used under the Apache License 2.0.")
                Link("penStroke", destination: URL(string: "https://github.com/forbesjon2/penStroke")!)
                Link("Apache License 2.0", destination: URL(string: "https://www.apache.org/licenses/LICENSE-2.0")!)
            }
            Section("Symbols") {
                Text("A few symbols use the Hershey Fonts, originally created by Dr. A. V. Hershey while working at the U.S. National Bureau of Standards. The format of the font data was originally created by James Hurt, Cognition, Inc.")
            }
        }
        .navigationTitle("Credits")
        .navigationBarTitleDisplayMode(.inline)
    }
}

/// The font behind each handwriting, with its copyright line.
private struct FontCreditsView: View {
    private struct Credit: Decodable, Identifiable {
        var hand, font, designer, copyright, licence: String
        var id: String { hand }
    }

    @State private var credits: [Credit] = []

    var body: some View {
        List(credits) { credit in
            VStack(alignment: .leading, spacing: Brand.Space.bind) {
                Text(credit.hand.capitalized)
                Text("\(credit.font), by \(credit.designer)").font(.subheadline)
                Text("\(credit.copyright). \(credit.licence).").font(.footnote).foregroundStyle(.secondary)
            }
        }
        .navigationTitle("Fonts and designers")
        .navigationBarTitleDisplayMode(.inline)
        .task {
            guard let url = Bundle.main.url(forResource: "FontCredits", withExtension: "json"), let data = try? Data(contentsOf: url) else { return }
            credits = (try? JSONDecoder().decode([Credit].self, from: data)) ?? []
        }
    }
}

private struct LicenceView: View {
    let name: String
    @State private var text = ""

    var body: some View {
        ScrollView {
            Text(text).font(.footnote).textSelection(.enabled).frame(maxWidth: .infinity, alignment: .leading).padding(Brand.Space.inset)
        }
        .navigationBarTitleDisplayMode(.inline)
        .task {
            guard let url = Bundle.main.url(forResource: name, withExtension: "txt") else { return }
            text = (try? String(contentsOf: url, encoding: .utf8)) ?? ""
        }
    }
}
