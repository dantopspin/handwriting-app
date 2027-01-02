import StoreKit
import SwiftUI

/// Three stamps over the letter that is being sent. It says what Pro does for what was just tapped.
struct ProPanel: View {
    enum Reason: String, Identifiable, CaseIterable {
        case mark, print, pdf, ink, printCards, pdfCards, settings
        var id: Self { self }
    }

    let reason: Reason
    /// Who the letter is for.
    var name: String?
    let bought: () -> Void

    @Environment(ProStore.self) private var pro
    @Environment(\.purchase) private var purchase
    @Environment(\.dismiss) private var dismiss
    @State private var chosen = ProStore.Plan.year
    @State private var isBusy = false
    @State private var hasTried = false
    @State private var notice: Notice?
    @State private var isShowingPrivacy = false
    @State private var isDone = false

    /// As high as what is in it, once that is known.
    @State private var height = 470.0
    /// The room iOS keeps at the foot for the home bar. It comes on top of a sheet's height.
    @State private var foot = 0.0

    private enum Notice: Identifiable {
        case failed, waiting, nothing, notRestored
        var id: Self { self }
        var title: LocalizedStringKey {
            switch self {
            case .failed: "The App Store didn’t answer"
            case .waiting: "Waiting for a yes"
            case .nothing: "No purchase found"
            case .notRestored: "Your purchases couldn’t be checked"
            }
        }
        var advice: LocalizedStringKey {
            switch self {
            case .failed: "You haven’t been charged by this app. Check your connection, then try again."
            case .waiting: "Pro turns on by itself once the purchase is approved."
            case .nothing: "There is no Pro on this Apple Account. Check that you use the one you bought it with."
            case .notRestored: "Check your connection, then try again."
            }
        }
    }

    var body: some View {
        ScrollView {
            VStack(spacing: 0) {
                heading
                stamps.padding(.top, Brand.Space.inset)
                comparison
                button
                small
            }
            .frame(maxWidth: 480)
            .frame(maxWidth: .infinity)
            .padding(.horizontal, 20)
            .padding(.top, 20)
            .padding(.bottom, Brand.Space.item)
            .onGeometryChange(for: Double.self) { $0.size.height } action: { height = $0 }
        }
        .scrollBounceBehavior(.basedOnSize)
        // The links may stand in that room, or there is a gap under them.
        .ignoresSafeArea(.container, edges: isTall ? [] : .bottom)
        .onGeometryChange(for: Double.self) { $0.safeAreaInsets.bottom } action: { foot = $0 }
        .background(Brand.Colors.ground)
        .presentationDetents([isTall ? .large : .height(height - foot)])
        .presentationCornerRadius(Brand.Radius.sheet)
        .presentationBackground(Brand.Colors.ground)
        .interactiveDismissDisabled(isBusy)
        .sensoryFeedback(.selection, trigger: chosen)
        .sheet(isPresented: $isShowingPrivacy) { NavigationStack { PrivacyView().toolbar { DoneItem { isShowingPrivacy = false } } } }
        .alert(notice?.title ?? "", isPresented: Binding { notice != nil } set: { if !$0 { notice = nil } }, presenting: notice) { _ in Button("OK") {} } message: { Text($0.advice) }
        .task { await load() }
        // Approved by a parent, or bought on another device, while this is open.
        .onChange(of: pro.isPro) { if pro.isPro, !isBusy { finish() } }
    }

    /// Very large text needs the whole screen, and scrolls there.
    private var isTall: Bool { height > Room.screen.height - 100 }

    // MARK: What it is

    private var heading: some View {
        VStack(alignment: .leading, spacing: Brand.Space.bind) {
            HStack(alignment: .top, spacing: Brand.Space.item) {
                Text(title)
                    .font(.title2.bold())
                    .foregroundStyle(Brand.Colors.text)
                    .fixedSize(horizontal: false, vertical: true)
                    .frame(maxWidth: .infinity, minHeight: 40, alignment: .leading)
                    .accessibilityAddTraits(.isHeader)
                Button { dismiss() } label: {
                    Image(systemName: "xmark")
                        .font(.system(size: 15, weight: .semibold))
                        .foregroundStyle(Brand.Colors.text)
                        .frame(width: Brand.Size.touch, height: Brand.Size.touch)
                        .background(Brand.Colors.surface, in: .circle)
                        .contentShape(.circle)
                }
                .buttonStyle(ToolStyle())
                .disabled(isBusy)
                .accessibilityLabel("Close")
            }
            Text(promise)
                .font(.callout)
                .foregroundStyle(Brand.Colors.textQuiet)
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    private var title: LocalizedStringKey {
        switch reason {
        case .mark: "A letter only from you"
        case .settings: "Letters only from you"
        case .print: if let short { "Print \(short)’s letter" } else { "Print your letter" }
        case .pdf: if let short { "\(short)’s letter as a PDF" } else { "Your letter as a PDF" }
        case .ink: "Just the ink"
        case .printCards: "Print all your cards"
        case .pdfCards: "Your cards in one PDF"
        }
    }

    private var short: String? { name.flatMap { $0.count <= 14 ? $0 : nil } }

    private var promise: LocalizedStringKey {
        switch reason {
        case .mark, .settings: "Pro leaves out “\(PageExport.mark)”. You also get PDF, printing and ink without the paper."
        case .print, .printCards: "Pro prints with no mark from us. You also get PDF and ink without the paper."
        case .pdf, .pdfCards: "Pro makes it with no mark from us. You also get printing and ink without the paper."
        case .ink: "Pro leaves out the paper. You also get PDF, printing and letters with no mark from us."
        }
    }

    // MARK: The stamps

    private var stamps: some View {
        HStack(spacing: 10) {
            ForEach(ProStore.Plan.allCases) { plan in
                Button { chosen = plan } label: { tile(plan) }
                    .buttonStyle(ToolStyle())
                    .accessibilityElement(children: .ignore)
                    .accessibilityLabel([plan.name, pro.offers[plan]?.price, pro.offers[plan].map { note(plan, $0) }].compactMap(\.self).joined(separator: ", "))
                    .accessibilityAddTraits(plan == chosen ? [.isButton, .isSelected] : .isButton)
                    .accessibilityAction { chosen = plan }
            }
        }
        .disabled(isBusy)
    }

    private func tile(_ plan: ProStore.Plan) -> some View {
        let offer = pro.offers[plan]
        return VStack(spacing: 2) {
            Stamp(plan: plan, width: 92).padding(.bottom, Brand.Space.bind)
            Text(offer?.price ?? "$00.00")
                .font(.headline)
                .foregroundStyle(Brand.Colors.text)
                .redacted(reason: offer == nil ? .placeholder : [])
            Text(offer.map { note(plan, $0) } ?? " ")
                .font(.footnote)
                .foregroundStyle(Brand.Colors.textQuiet)
        }
        .lineLimit(1)
        .minimumScaleFactor(0.6)
        .padding(.horizontal, Brand.Space.bind)
        .padding(.vertical, Brand.Space.item)
        .frame(maxWidth: .infinity)
        .background(Brand.Colors.surface, in: .rect(cornerRadius: 20))
        .overlay { if plan == chosen { RoundedRectangle(cornerRadius: 20).strokeBorder(Brand.Colors.action, lineWidth: 2.5) } }
        .contentShape(.rect(cornerRadius: 20))
    }

    private func note(_ plan: ProStore.Plan, _ offer: ProStore.Offer) -> String {
        switch plan {
        case .year: offer.saving.map { String(localized: "\($0.percent)% less") } ?? String(localized: "Once a year")
        case .month: offer.first.map { String(localized: "First one \($0)") } ?? String(localized: "Once a month")
        case .good: String(localized: "Pay once")
        }
    }

    private var comparison: some View {
        Group {
            if chosen == .year, let saving = pro.offers[.year]?.saving { Text("Twelve months at \(saving.month) cost \(saving.twelve).") } else { Text(verbatim: " ").accessibilityHidden(true) }
        }
        .font(.footnote)
        .foregroundStyle(Brand.Colors.textQuiet)
        .multilineTextAlignment(.center)
        .padding(.vertical, Brand.Space.pair)
    }

    // MARK: Buying

    private var button: some View {
        Button { Task { await pay() } } label: {
            if isBusy || (offer == nil && !hasTried) { ProgressView() } else if let offer { Text(call(offer)) } else { Text("Load the prices again") }
        }
        .buttonStyle(MainButtonStyle())
        .disabled(isBusy || (offer == nil && !hasTried))
    }

    private var offer: ProStore.Offer? { pro.offers[chosen] }

    private func call(_ offer: ProStore.Offer) -> LocalizedStringKey {
        switch chosen {
        case .year: "Get a year for \(offer.price)"
        case .month: if let first = offer.first { "Get the first month for \(first)" } else { "Get a month for \(offer.price)" }
        case .good: "Get Pro for good for \(offer.price)"
        }
    }

    private var terms: LocalizedStringKey {
        guard let offer else { return hasTried ? "The prices couldn’t be loaded. Check your connection." : " " }
        return switch chosen {
        case .year: "Renews at \(offer.price) each year. Cancel any time in Settings."
        case .month: offer.first == nil ? "Renews at \(offer.price) each month. Cancel any time in Settings." : "Then \(offer.price) each month. Cancel any time in Settings."
        case .good: "One payment. Nothing renews."
        }
    }

    private var small: some View {
        VStack(spacing: 0) {
            Text(terms)
                .font(.footnote)
                .foregroundStyle(Brand.Colors.textQuiet)
                .multilineTextAlignment(.center)
                .padding(.top, Brand.Space.pair)
            HStack(spacing: Brand.Space.group) {
                Button("Restore") { Task { await restore() } }.frame(minHeight: Brand.Size.touch).contentShape(.rect)
                // Apple's own terms for apps; they apply unless an app brings others.
                Link("Terms", destination: URL(string: "https://www.apple.com/legal/internet-services/itunes/dev/stdeula/")!).frame(minHeight: Brand.Size.touch).contentShape(.rect)
                Button("Privacy") { isShowingPrivacy = true }.frame(minHeight: Brand.Size.touch).contentShape(.rect)
            }
            .font(.subheadline.weight(.medium))
            .foregroundStyle(Brand.Colors.action)
            .disabled(isBusy)
        }
    }

    private func load() async {
        // The prices stay the same while somebody reads them.
        if pro.offers.isEmpty { await pro.loadPrices() }
        hasTried = true
    }

    private func pay() async {
        guard pro.offers[chosen] != nil else {
            hasTried = false
            return await load()
        }
        isBusy = true
        defer { isBusy = false }
        do {
            switch try await pro.buy(chosen, with: purchase) {
            case .bought: finish()
            case .waiting: notice = .waiting
            case .left: break
            }
        } catch {
            notice = .failed
        }
    }

    private func restore() async {
        isBusy = true
        defer { isBusy = false }
        do {
            if try await pro.restore() { finish() } else { notice = .nothing }
        } catch StoreKitError.userCancelled {
        } catch {
            notice = .notRestored
        }
    }

    /// The purchase itself and the news of it can both arrive.
    private func finish() {
        guard !isDone else { return }
        isDone = true
        bought()
        dismiss()
    }
}

/// Says that the free version leaves a mark, and how to lose it.
struct MarkNote: View {
    let takeOff: () -> Void

    var body: some View {
        Button(action: takeOff) {
            (Text("With a small mark at the foot.") + Text(verbatim: " ") + Text("Take it off").bold())
                .font(.subheadline)
                .multilineTextAlignment(.center)
                .frame(minHeight: Brand.Size.touch)
                .contentShape(.rect)
        }
        .buttonStyle(ToolStyle())
        .accessibilityHint("Shows what Pro costs")
    }
}

/// In plain words, where things go. Keep it true when something new leaves the device.
struct PrivacyView: View {
    var body: some View {
        Form {
            Section { Text("Your letters, names and handwriting are stored in this app on your device. We can’t see them. Nothing is counted or tracked.") }
            Section("When something leaves the app") {
                Text("When you send, save or print a letter yourself.")
                Text("When you save a copy of your handwriting. You choose where.")
                Text("When you dictate in a language your device can’t understand by itself. Apple then turns the speech into text.")
                Text("When you buy Pro. Apple takes the payment; we never see your card.")
                Text("When your device makes a backup, if you have turned that on.")
            }
        }
        .scrollContentBackground(.hidden)
        .background(Brand.Colors.ground)
        .navigationTitle("Privacy")
        .navigationBarTitleDisplayMode(.inline)
    }
}
