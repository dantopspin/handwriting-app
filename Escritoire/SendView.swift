import HandwritingEngine
import Photos
import SwiftUI

/// Sending feels like posting a letter: it lies in its envelope, with one choice and one button.
struct SendView: View {
    let letter: Letter
    let drawing: PageDrawing
    /// Closes this screen and asks for names.
    let makeCards: () -> Void

    @Environment(\.dismiss) private var dismiss
    @Environment(\.openURL) private var openURL
    @Environment(ProStore.self) private var pro
    @Environment(\.horizontalSizeClass) private var sizeClass
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @AppStorage(PenSound.key) private var isHeard = true
    @State private var kind = Kind.film
    @State private var inkOnly = false
    @State private var madeFilm: Made<URL>?
    @State private var madeFiles: Made<PageExport.Files>?
    /// The letter starts above its envelope, lies in it, and disappears in it when it is sent.
    @State private var place = Place.above
    @State private var writingSince: Date?
    @State private var shared: Shared?
    @State private var message: LocalizedStringKey?
    @State private var isSaving = false
    @State private var successes = 0
    @State private var problem: Problem?
    @State private var offer: ProPanel.Reason?
    /// The envelope has been turned over and shows the name and the stamp.
    @State private var isFront = false
    @State private var hasJustPaid = false

    enum Kind: CaseIterable, Identifiable {
        case film, picture, print
        var id: Self { self }
        var name: LocalizedStringKey {
            switch self {
            case .film: "Film"
            case .picture: "Picture"
            case .print: "Print"
            }
        }
        var symbol: String {
            switch self {
            case .film: "play.fill"
            case .picture: "photo"
            case .print: "printer"
            }
        }
    }

    private enum Place { case above, inside, sent }
    private struct Shared: Identifiable { let id = UUID(); let urls: [URL] }

    private enum Problem: Identifiable {
        case film, making, saving, notAllowed, printing
        var id: Self { self }

        var title: LocalizedStringKey {
            switch self {
            case .film: "The film couldn’t be made"
            case .making: "The letter couldn’t be prepared"
            case .saving: "The letter wasn’t saved"
            case .notAllowed: "Photos is turned off for this app"
            case .printing: "The letter couldn’t be printed"
            }
        }

        var advice: LocalizedStringKey {
            switch self {
            case .film: "Check that there is free storage, then try again. You can also send a picture."
            case .making, .saving: "Check that there is free storage, then try again."
            case .notAllowed: "Turn on Photos in Settings to save your letters there."
            case .printing: "Check the printer, then try again."
            }
        }
    }

    /// - Parameters:
    ///   - offer, isStamped: for looking at the screen while Pro is offered, and just after it was bought.
    init(letter: Letter, drawing: PageDrawing, kind: Kind = .film, offer: ProPanel.Reason? = nil, isStamped: Bool = false, makeCards: @escaping () -> Void) {
        (self.letter, self.drawing, self.makeCards) = (letter, drawing, makeCards)
        _kind = State(initialValue: kind)
        _offer = State(initialValue: offer)
        _isFront = State(initialValue: isStamped)
        _hasJustPaid = State(initialValue: isStamped)
    }

    private var name: String? { Greeting.name(in: letter.text) }

    /// What stands above the envelope.
    private var address: String {
        if let name { return String(localized: "For \(name)") }
        return letter.title.count <= 24 ? letter.title : letter.occasion.name
    }

    var body: some View {
        VStack(spacing: Brand.Space.inset) {
            bar
            HandLine(text: Hand.penText(address), hand: letter.hand, version: letter.handVersion, pen: letter.pen, slant: letter.fit.slant, ink: letter.ink, color: .white, neverSkips: true)
                .frame(height: 52)
                .padding(.horizontal, Brand.Space.group)
                .accessibilityHidden(false)
                .accessibilityElement()
                .accessibilityLabel(address)
                .accessibilityAddTraits(.isHeader)
                // It is on the envelope then, or the letter needs the room.
                .opacity(hasJustPaid || isMakingRoom ? 0 : 1)
            GeometryReader { area in
                let width = min(area.size.width, area.size.height / Envelope.ratio, 440)
                ZStack {
                    if isFront, let plan = pro.plan {
                        EnvelopeFront(name: name ?? address, letter: letter, plan: plan, width: min(area.size.width, 440))
                            .onTapGesture { turnBack() }
                            .transition(reduceMotion ? .opacity : TurnOver.transition)
                    } else {
                        envelope(width: width)
                            .transition(reduceMotion ? .opacity : TurnOver.transition)
                    }
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                // The letter stays in sight above the stamps.
                .offset(y: isMakingRoom ? Brand.Space.section - area.frame(in: .named("send")).minY - (area.size.height - Envelope.height(width: width)) / 2 : 0)
            }
            .padding(.horizontal, Brand.Space.section)
            if drawing.isInAnotherHand || !drawing.page.missing.isEmpty, !hasJustPaid, !isMakingRoom {
                Label(drawing.isInAnotherHand ? "Not in its own handwriting" : "Left out: \(drawing.page.missing.prefix(8).map(String.init).joined(separator: " "))", systemImage: "exclamationmark.circle")
                    .font(.subheadline.weight(.medium))
                    .foregroundStyle(.white)
                    .padding(.horizontal, Brand.Space.inset)
            }
            if hasJustPaid { thanks } else { choices }
            actions
        }
        .padding(.bottom, Brand.Space.pair)
        .coordinateSpace(.named("send"))
        .background { ground }
        .preferredColorScheme(.dark)
        .sensoryFeedback(.selection, trigger: kind)
        .sensoryFeedback(.success, trigger: successes)
        .sheet(item: $shared) { ShareFiles(urls: $0.urls, done: posted).presentationDetents([.medium, .large]) }
        .alert(problem?.title ?? "", isPresented: Binding { problem != nil } set: { if !$0 { problem = nil } }, presenting: problem) { problem in
            if problem == .notAllowed {
                Button("Open Settings") { if let url = URL(string: UIApplication.openSettingsURLString) { openURL(url) } }
                Button("Not now", role: .cancel) {}
            } else if problem == .film || problem == .making {
                Button("Try again") { Task { await make() } }
                Button("Not now", role: .cancel) {}
            } else {
                Button("OK") {}
            }
        } message: { Text($0.advice) }
        .task {
            withAnimation(reduceMotion ? nil : .spring(duration: 0.8, bounce: 0.12)) { place = .inside }
            replay()
        }
        .sheet(item: $offer) { reason in ProPanel(reason: reason, name: name) { paid(for: reason) }.environment(pro) }
        .animation(reduceMotion ? nil : Brand.Motion.travel, value: isMakingRoom)
        .task(id: Job(kind: kind, need: need)) { await make() }
        .onChange(of: kind) {
            message = nil
            turnBack()
            withAnimation(reduceMotion ? nil : Brand.Motion.travel) { place = .inside }
            replay()
        }
        // Not behind the list of people to send it to.
        .penSound(drawing, since: shared == nil ? writingSince : nil)
        .onDisappear { PageExport.removeOldFiles() }
    }

    private var ground: some View {
        // The same blue in light and dark, like the inside of a letter box.
        RadialGradient(colors: [Color(hex: 0x2F5FC4), Color(hex: 0x1B3F8F), Color(hex: 0x142E6C)], center: UnitPoint(x: 0.5, y: 0.42), startRadius: 20, endRadius: 620)
            .ignoresSafeArea()
    }

    private var bar: some View {
        HStack {
            Button { dismiss() } label: { round("xmark") }
                .accessibilityLabel("Close")
            Spacer()
            Menu {
                Button("Save to Photos", systemImage: "square.and.arrow.down", action: save).disabled(isSaving)
                if kind == .film {
                    Toggle(isOn: $isHeard) { Label("Pen sound", systemImage: "speaker.wave.2") }
                } else {
                    Button("Copy picture", systemImage: "doc.on.doc", action: copy).disabled(!isReady)
                    Button { if !pro.isPro { offer = .pdf } else if let files { shared = Shared(urls: [files.pdf]) } } label: {
                        Label("Send as PDF", systemImage: "doc")
                        if !pro.isPro { Text("With Pro") }
                    }
                    .disabled(pro.isPro && !isReady)
                }
                if kind == .picture {
                    Toggle(isOn: Binding { inkOnly } set: { if pro.isPro { inkOnly = $0 } else { offer = .ink } }) {
                        Label("Ink only, without the paper", systemImage: "scribble")
                        if !pro.isPro { Text("With Pro") }
                    }
                }
                Divider()
                Button("A card for each name", systemImage: "person.2", action: makeCards)
            } label: { round("ellipsis") }
                .accessibilityLabel("More ways")
        }
        .buttonStyle(ToolStyle())
        .padding(.horizontal, Brand.Space.inset)
        .padding(.top, Brand.Space.bind)
    }

    private func round(_ symbol: String) -> some View {
        Image(systemName: symbol)
            .font(.system(size: 17, weight: .semibold))
            .foregroundStyle(.white)
            .frame(width: 44, height: 44)
            .background(.white.opacity(0.18), in: .circle)
            .contentShape(.circle)
    }

    // MARK: The envelope

    private func envelope(width: Double) -> some View {
        let height = Envelope.height(width: width)
        let top = switch place {
        case .above: -height * 0.3
        case .inside: width * 0.2
        case .sent: height * 0.74
        }
        return OpenEnvelope(occasion: letter.occasion, width: width) {
            sheet(width: width * 0.88)
                .frame(height: height * 1.4, alignment: .top)
                .offset(y: top)
                .frame(height: height, alignment: .top)
                // Nothing of it shows below the envelope.
                .mask(alignment: .bottom) { Rectangle().frame(height: height * 3).padding(.bottom, 2).padding(.horizontal, -Brand.Space.group) }
        }
        .compositingGroup()
        .shadow(color: .black.opacity(0.28), radius: 18, y: 12)
        // Paper is as light as always here.
        .environment(\.colorScheme, .light)
        .contentShape(.rect)
        .onTapGesture { replay() }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Your letter in its envelope")
    }

    private func sheet(width: Double) -> some View {
        let size = drawing.page.size
        return TimelineView(.animation(paused: writingSince == nil)) { timeline in
            PageInk(drawing: drawing, ink: letter.ink, paper: letter.paper, time: writingSince.map { timeline.date.timeIntervalSince($0) * drawing.page.pace })
        }
        .frame(width: width, height: width * size.height / size.width)
        .background { if isInk { RoundedRectangle(cornerRadius: 2).fill(.white.opacity(0.92)) } else { PaperStack(paper: letter.paper, sheets: drawing.page.papers, scale: width / 1000, radius: 2, hasNumbers: false) } }
    }

    /// Shows the pen writing, as the film will.
    private func replay() {
        guard kind == .film, !reduceMotion else { return writingSince = nil }
        let start = Date.now.addingTimeInterval(0.5)
        writingSince = start
        Task {
            try? await Task.sleep(for: .seconds(0.6 + drawing.page.duration / drawing.page.pace))
            if writingSince == start { writingSince = nil }
        }
    }

    private func posted() {
        successes += 1
        withAnimation(reduceMotion ? nil : .spring(duration: 0.7, bounce: 0.05)) { place = .sent }
        message = "All done."
        hasJustPaid = false
        guard pro.isPro else { return }
        // It goes out with its stamp on.
        Task {
            try? await Task.sleep(for: .seconds(reduceMotion ? 0 : 0.6))
            if place == .sent { withAnimation { isFront = true } }
        }
    }

    // MARK: Pro

    /// On a phone the stamps cover the lower part of the screen.
    private var isMakingRoom: Bool { offer != nil && sizeClass != .regular }

    private func paid(for reason: ProPanel.Reason) {
        if reason == .ink { inkOnly = true }
        message = nil
        place = .inside
        successes += 1
        Task {
            // First the stamps go away.
            try? await Task.sleep(for: .seconds(0.4))
            withAnimation { isFront = true; hasJustPaid = true }
        }
    }

    private func turnBack() {
        guard isFront || hasJustPaid else { return }
        withAnimation { isFront = false; hasJustPaid = false; if place == .sent { place = .inside } }
    }

    private var thanks: some View {
        VStack(spacing: Brand.Space.pair) {
            Text("Only from you").font(.title.bold()).accessibilityAddTraits(.isHeader)
            Text("Pro is on, and the mark is off your letters. Your stamp goes on everything you send.")
                .font(.callout)
                .foregroundStyle(.white.opacity(0.86))
        }
        .foregroundStyle(.white)
        .multilineTextAlignment(.center)
        .fixedSize(horizontal: false, vertical: true)
        .frame(maxWidth: 440)
        .padding(.horizontal, Brand.Space.section)
        .padding(.bottom, Brand.Space.group)
    }

    // MARK: The choice and the button

    private var choices: some View {
        VStack(spacing: Brand.Space.bind) {
            HStack(spacing: 0) {
                ForEach(Kind.allCases) { one in
                    Button { withAnimation(Brand.Motion.change) { kind = one } } label: {
                        Label(one.name, systemImage: one.symbol)
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(.white)
                            .lineLimit(1)
                            .minimumScaleFactor(0.7)
                            .frame(maxWidth: .infinity, minHeight: Brand.Size.touch)
                            .background(.white.opacity(one == kind ? 0.28 : 0), in: .capsule)
                            .contentShape(.capsule)
                    }
                    .buttonStyle(ToolStyle())
                    .accessibilityAddTraits(one == kind ? .isSelected : [])
                }
            }
            .padding(3)
            .background(.white.opacity(0.14), in: .capsule)
            if message == nil, !pro.isPro, kind != .print {
                MarkNote { offer = .mark }.foregroundStyle(.white.opacity(0.9))
            } else {
                Text(message ?? caption)
                    .font(.subheadline)
                    .foregroundStyle(.white.opacity(0.86))
                    .multilineTextAlignment(.center)
                    .frame(minHeight: Brand.Size.touch)
            }
        }
        .frame(maxWidth: 440)
        .padding(.horizontal, Brand.Space.section)
    }

    private var caption: LocalizedStringKey {
        switch kind {
        case .film: if let name { "\(name) will watch the pen write it." } else { "A film of the pen writing it." }
        case .picture:
            if isInk { "Only the ink, on a clear background." }
            else if let files, files.images.count > 1 { "\(files.images.count) pictures, one for each page." }
            else { "The finished page, ready to look at." }
        case .print: if let files, files.sheets > 1 { "\(files.sheets) sheets of paper." } else { "One sheet of paper, for a real envelope." }
        }
    }

    private var isReady: Bool { kind == .film ? film != nil : files != nil }
    private var needsPro: Bool { kind == .print && !pro.isPro }

    private var actions: some View {
        Button(action: send) {
            Group {
                if !isReady, !needsPro { HStack(spacing: Brand.Space.pair) { ProgressView().tint(Color(hex: 0x1B3F8F)); Text(kind == .film ? "Making the film…" : "Preparing…") } }
                else if kind == .print { Text("Print the letter") }
                else if let name, name.count <= 20 { Text("Send to \(name)") }
                else { Text("Send") }
            }
            .font(Brand.Text.label.font)
            .foregroundStyle(Color(hex: 0x1B3F8F))
            .frame(maxWidth: .infinity, minHeight: Brand.Size.button)
            .background(.white, in: .capsule)
            .contentShape(.capsule)
        }
        .buttonStyle(ToolStyle())
        .disabled(!isReady && !needsPro)
        .frame(maxWidth: 440)
        .padding(.horizontal, Brand.Space.section)
        .dynamicTypeSize(...DynamicTypeSize.accessibility2)
    }

    private func send() {
        guard !needsPro else { return offer = .print }
        // What is sent next starts from the open envelope again.
        turnBack()
        switch kind {
        case .film: if let film { shared = Shared(urls: [film]) }
        case .picture: if let files { shared = Shared(urls: files.images) }
        case .print: printLetter()
        }
    }

    // MARK: Files

    /// All that makes one file different from another.
    private struct Need: Equatable { var drawing: UUID, isFilm: Bool, isInk: Bool, isMarked: Bool, isHeard: Bool }
    private struct Made<Value> { let need: Need, value: Value }
    private struct Job: Equatable { var kind: Kind, need: Need }

    private var filmNeed: Need { Need(drawing: drawing.id, isFilm: true, isInk: false, isMarked: !pro.isPro, isHeard: isHeard) }
    private var filesNeed: Need { Need(drawing: drawing.id, isFilm: false, isInk: isInk, isMarked: !pro.isPro, isHeard: false) }
    private var need: Need { kind == .film ? filmNeed : filesNeed }

    // Files made for anything else than what is chosen now do not count, so they are never sent.
    private var film: URL? { madeFilm?.need == filmNeed ? madeFilm?.value : nil }
    private var files: PageExport.Files? { madeFiles?.need == filesNeed ? madeFiles?.value : nil }

    private func make() async {
        let need = need
        guard !isReady else { return }
        let export = PageExport(drawing: drawing, ink: letter.ink, paper: letter.paper, inkOnly: need.isInk, isMarked: need.isMarked)
        do {
            if need.isFilm {
                let new = try await export.film(named: fileName, isHeard: need.isHeard)
                if !Task.isCancelled { madeFilm = Made(need: need, value: new) }
            } else {
                let new = try await export.write(named: fileName)
                if !Task.isCancelled { madeFiles = Made(need: need, value: new) }
            }
        } catch is CancellationError {
        } catch {
            if !Task.isCancelled { problem = need.isFilm ? .film : .making }
        }
    }

    private var isInk: Bool { inkOnly && pro.isPro && kind == .picture }
    private var fileName: String { PageExport.fileName(letter.title) }

    private func save() {
        guard isReady, !isSaving else { return }
        isSaving = true
        let isFilm = kind == .film, urls = isFilm ? [film].compactMap(\.self) : files?.images ?? []
        Task {
            defer { isSaving = false }
            guard await PHPhotoLibrary.requestAuthorization(for: .addOnly) == .authorized else { return problem = .notAllowed }
            do {
                try await PhotoSaver.save(urls, as: isFilm ? .video : .photo)
                message = "Saved to Photos."
                successes += 1
            } catch {
                problem = .saving
            }
        }
    }

    private func copy() {
        guard let files else { return }
        let type = isInk ? "public.png" : "public.jpeg"
        let items = files.images.compactMap { try? Data(contentsOf: $0) }.map { [type: $0] }
        guard items.count == files.images.count else { return problem = .making }
        UIPasteboard.general.items = items
        message = "Copied."
        successes += 1
    }

    private func printLetter() {
        guard let files, let data = try? Data(contentsOf: files.pdf) else { return problem = .making }
        let printer = UIPrintInteractionController()
        let info = UIPrintInfo.printInfo()
        info.jobName = fileName
        info.outputType = .general
        printer.printInfo = info
        printer.printingItem = data
        printer.present(animated: true) { _, isDone, error in
            if error != nil { problem = .printing } else if isDone {
                posted()
                message = "Sent to the printer."
            }
        }
    }
}

/// Photos runs its changes on a thread of its own, so this must not belong to the main thread.
nonisolated enum PhotoSaver {
    static func save(_ files: [URL], as kind: PHAssetResourceType = .photo) async throws {
        try await PHPhotoLibrary.shared().performChanges {
            for url in files {
                PHAssetCreationRequest.forAsset().addResource(with: kind, fileURL: url, options: nil)
            }
        }
    }
}
