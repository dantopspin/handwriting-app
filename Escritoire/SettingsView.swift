import StoreKit
import SwiftUI

struct SettingsView: View {
    /// Shows the welcome again, once the settings have gone.
    let welcome: () -> Void
    @Environment(HandStore.self) private var hands
    @Environment(\.dismiss) private var dismiss
    @AppStorage("defaultHand") private var defaultHand = ""
    @AppStorage(PenSound.key) private var isPenHeard = true
    @State private var isWritingHand = false
    @Environment(ProStore.self) private var pro
    @State private var offer: ProPanel.Reason?
    @State private var isManaging = false

    var body: some View {
        NavigationStack {
            Form {
                Section { yours.listRowInsets(EdgeInsets()).listRowBackground(Color.clear) }
                Section { proRow }
                Section {
                    NavigationLink { NewPageHandView(chosen: $defaultHand) } label: {
                        LabeledContent { Text(HandChoice(rawValue: defaultHand)?.name ?? String(localized: "To suit the occasion")) } label: { Label("New letters", systemImage: "pencil.and.scribble") }
                    }
                    Toggle(isOn: $isPenHeard) { Label("Pen sound", systemImage: "speaker.wave.2") }
                } footer: {
                    Text(UIDevice.current.userInterfaceIdiom == .pad ? "Plays while a letter writes itself. It stays quiet when your iPad is on silent." : "Plays while a letter writes itself. It stays quiet when your iPhone is on silent.")
                }
                Section {
                    Button { welcome(); dismiss() } label: { Label { Text("Show the welcome again").foregroundStyle(Brand.Colors.text) } icon: { Image(systemName: "play.circle") } }
                    NavigationLink { PrivacyView() } label: { Label("Privacy", systemImage: "hand.raised") }
                    NavigationLink { CreditsView() } label: { Label("Credits", systemImage: "heart") }
                }
            }
            .scrollContentBackground(.hidden)
            // Nothing to pull where everything is in sight.
            .scrollBounceBehavior(.basedOnSize)
            .background(Brand.Colors.ground)
            .navigationTitle("Settings")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { DoneItem { dismiss() } }
            .sheet(item: $offer) { ProPanel(reason: $0) {}.environment(pro) }
            .manageSubscriptionsSheet(isPresented: $isManaging)
            .fullScreenCover(isPresented: $isWritingHand) {
                YourHandView { defaultHand = HandChoice.mine.rawValue }
            }
        }
    }

    /// Opens the stamps, or Apple's own screen to change or cancel.
    private var proRow: some View {
        Button { if pro.isPro { isManaging = true } else { offer = .settings } } label: {
            HStack(spacing: Brand.Space.item) {
                Label { proText } icon: {
                    // Taller than the other icons, without making the row taller.
                    Color.clear.frame(width: 26, height: 20).overlay { Stamp(plan: pro.plan ?? .year, width: 27).rotationEffect(.degrees(-4)) }
                }
                Spacer(minLength: Brand.Space.pair)
                if pro.plan != .good { Image(systemName: "chevron.forward").font(.footnote.weight(.semibold)).foregroundStyle(Color(.tertiaryLabel)) }
            }
            .contentShape(.rect)
        }
        // There is nothing left to change after paying once.
        .allowsHitTesting(pro.plan != .good)
        .accessibilityElement(children: .combine)
    }

    private var proText: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text("Pro").foregroundStyle(Brand.Colors.text)
            Group {
                switch pro.plan {
                case nil: Text("No mark, PDF and printing")
                case .good: Text("On for good. Thank you.")
                case .year, .month: Text("On. Tap to change or cancel.")
                }
            }
            .font(.footnote)
            .foregroundStyle(Brand.Colors.textQuiet)
        }
    }

    /// The part that is the user's own comes first.
    private var yours: some View {
        Button { isWritingHand = true } label: {
            PaperSheet(radius: Brand.Radius.card)
                .overlay {
                    VStack(alignment: .leading, spacing: Brand.Space.inset) {
                        HandLine(text: "Dear Margaret,", hand: hands.isReady ? .mine : .easy, ink: .blueBlack, alignment: .leading).frame(height: 42)
                        HStack {
                            VStack(alignment: .leading, spacing: 2) {
                                Text("Your handwriting").font(.headline)
                                Text(UIDevice.current.userInterfaceIdiom == .pad ? "It stays on this iPad." : "It stays on this iPhone.").font(.footnote)
                            }
                            // Paper stays light in Dark Mode.
                            .foregroundStyle(Color(hex: 0x1D1D1F))
                            Spacer(minLength: Brand.Space.pair)
                            Text(hands.isReady ? "Change" : "Add yours")
                                .font(.subheadline.weight(.semibold))
                                .foregroundStyle(Color(hex: 0x1B55C4))
                                .padding(.horizontal, Brand.Space.inset)
                                .frame(minHeight: 36)
                                .background(Color(hex: 0xE8EFFC), in: .capsule)
                        }
                    }
                    .padding(20)
                }
                .frame(height: 156)
        }
        .buttonStyle(ToolStyle())
        .dynamicTypeSize(...DynamicTypeSize.xxLarge)
        .accessibilityElement(children: .combine)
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
        .navigationTitle("New letters")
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
            Section("Sound of the pens") {
                Text("Made from recordings by black_trillium, khenshom and krb21, who gave them to the public domain.")
                Link("Freesound", destination: URL(string: "https://freesound.org")!)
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
