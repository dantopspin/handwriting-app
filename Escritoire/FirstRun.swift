import HandwritingEngine
import SwiftUI

/// From the welcome to a finished letter: a name, what it is for, the pen writes, and the user signs. Nothing else is asked.
struct FirstRun: View {
    enum Ending {
        /// To the letters on the desk.
        case home
        /// All ways to begin a letter.
        case newLetter
        /// An empty page that greets this person.
        case ownWords(String)
        /// The letter just written, open for typing.
        case change(Letter)
    }

    let hand: (Occasion) -> HandChoice
    let finish: (Ending) -> Void
    @Environment(HandStore.self) private var hands
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var step = Step.welcome
    @State private var person = ""
    @State private var letter: Letter?

    private enum Step { case welcome, name, occasion, letter }

    var body: some View {
        ZStack {
            switch step {
            case .welcome:
                WelcomeView { go(.name) }.transition(.opacity)
            case .name:
                FirstLetter(action: "Continue", name: person) { person = $0; go(.occasion) } other: { finish(.newLetter) }
                    .overlay(alignment: .topLeading) { back(to: .welcome) }
                    .transition(.opacity)
            case .occasion:
                occasions.transition(.opacity)
            case .letter:
                if let letter { FirstPage(letter: letter, person: person, back: { go(.occasion) }, finish: finish).transition(.opacity) }
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .deskBackground()
    }

    private func go(_ next: Step) {
        withAnimation(reduceMotion ? Brand.Motion.reduced : Brand.Motion.travel) { step = next }
    }

    private func back(to step: Step) -> some View {
        DeskButton(name: "Back", symbol: "chevron.backward") { go(step) }.padding(.horizontal, Brand.Space.inset)
    }

    private var occasions: some View {
        VStack(alignment: .leading, spacing: 0) {
            back(to: .name)
            ScrollView {
                VStack(alignment: .leading, spacing: Brand.Space.inset) {
                    Text("What is it for?").brandType(.title).foregroundStyle(Brand.Colors.onDesk).accessibilityAddTraits(.isHeader)
                    OccasionGrid(hand: hand) { occasion in
                        let hand = hand(occasion)
                        letter = Letter(occasion: occasion, hand: hand, handVersion: hands.version(for: hand), text: "Dear \(person),\n\n\(occasion.firstWords)")
                        go(.letter)
                    }
                    Button("Use my own words") { finish(.ownWords(person)) }
                        .foregroundStyle(Brand.Colors.action)
                        .frame(maxWidth: .infinity, minHeight: Brand.Size.touch)
                }
                .frame(maxWidth: 640)
                .padding(.horizontal, Brand.Space.inset)
                .padding(.vertical, Brand.Space.inset)
                .frame(maxWidth: .infinity)
            }
            .scrollBounceBehavior(.basedOnSize)
        }
    }
}

/// The pen writes the first letter, the user signs it, and it is done. All on one page that never goes away.
private struct FirstPage: View {
    let letter: Letter
    let person: String
    let back: () -> Void
    let finish: (FirstRun.Ending) -> Void
    @Environment(HandStore.self) private var hands
    @Environment(\.modelContext) private var context
    @Environment(\.horizontalSizeClass) private var sizeClass
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @AppStorage("yourName") private var yourName = ""
    @AppStorage("hasBegun") private var hasBegun = false
    @AppStorage("offersHand") private var offersHand = false
    @State private var stage = Stage.writing
    @State private var drawing: PageDrawing?
    @State private var started: Date?
    /// The letter without a name under it.
    @State private var words = ""
    @State private var signature = ""
    @State private var isSending = false
    /// The names are asked for once the send screen has gone.
    @State private var wantsCards = false
    @State private var isMakingCards = false
    @FocusState private var isTyping: Bool

    private enum Stage { case writing, signing, done }
    private static let foot = "foot", head = "head"

    private var name: String { signature.trimmingCharacters(in: .whitespacesAndNewlines) }
    private var motion: Animation { reduceMotion ? Brand.Motion.reduced : Brand.Motion.travel }

    var body: some View {
        ScrollViewReader { scroll in
            PageScroll(paper: letter.paper, size: letter.size, page: drawing?.page, below: below, showsWhole: !isOnPaper) { scale in
                ink(scale)
                // Where the page is scrolled to: its greeting, and the name under it.
                VStack(spacing: 0) {
                    Color.clear.frame(height: 1).id(Self.head)
                    Color.clear.frame(height: end * scale)
                    Color.clear.frame(height: 1).id(Self.foot)
                }
                .accessibilityHidden(true)
                Color.clear
                    .contentShape(.rect)
                    // A tap while the page is being written only shows the finished page.
                    .onTapGesture { if stage == .writing { started = nil } else { isTyping = false } }
                    .accessibilityElement()
                    .accessibilityLabel("Your page")
                    .accessibilityValue(letter.text)
            }
            // On an iPad the whole sheet lies above the buttons.
            .padding(.bottom, isOnPaper ? 0 : 2 * Brand.Size.button + Brand.Space.group)
            // It keeps its size behind the keyboard. Every change of it would send the page back to its top.
            .ignoresSafeArea(.keyboard, edges: .bottom)
            .task(id: stage) {
                // Once the keyboard has come or gone.
                try? await Task.sleep(for: .seconds(0.3))
                guard !Task.isCancelled, stage != .writing else { return }
                show(in: scroll)
            }
        }
        .overlay(alignment: .bottom) { foot }
        .overlay(alignment: .topLeading) {
            Group {
                if stage == .done {
                    DeskButton(name: "Close", symbol: "xmark") { finish(.home) }
                } else {
                    DeskButton(name: "Back", symbol: "chevron.backward", action: back)
                }
            }
            .padding(.horizontal, Brand.Space.inset)
        }
        .penSound(drawing, since: started)
        .task { await write() }
        .task(id: signature) { await sign() }
        .fullScreenCover(isPresented: $isSending, onDismiss: {
            if wantsCards { wantsCards = false; isMakingCards = true } else { finish(.home) }
        }) {
            if let drawing {
                SendView(letter: letter, drawing: drawing) {
                    wantsCards = true
                    isSending = false
                }
            }
        }
        .fullScreenCover(isPresented: $isMakingCards, onDismiss: { finish(.home) }) { CardsView(letter: letter) }
    }

    /// The name while it is typed, and then the letter from its start.
    private func show(in scroll: ScrollViewProxy) {
        guard stage != .writing else { return }
        // Well above the keyboard and the question, also on a small iPhone.
        withAnimation(motion) { scroll.scrollTo(stage == .signing ? Self.foot : Self.head, anchor: stage == .signing ? UnitPoint(x: 0.5, y: 0.38) : .top) }
    }

    /// Room to move the page up, and to read all of it above the buttons.
    private var below: Double {
        switch stage {
        case .writing: 0
        case .signing: 360
        case .done: 120
        }
    }

    /// The foot of the writing, with room for one more line while there is no name yet.
    private var end: Double {
        guard let page = drawing?.page, let last = page.baselines.last else { return 0 }
        // The same place with and without a name.
        return last + page.lineSpacing * (page.words.count > words.split(whereSeparator: \.isWhitespace).count ? 0.5 : 1.5)
    }

    private func ink(_ scale: Double) -> some View {
        TimelineView(.animation(paused: started == nil)) { timeline in
            ZStack(alignment: .topLeading) {
                if let drawing {
                    let length = drawing.page.duration / drawing.page.pace, time = started.map { timeline.date.timeIntervalSince($0) }
                    PageInk(drawing: drawing, ink: letter.ink, paper: letter.paper, time: time.map { $0 * drawing.page.pace })
                    if let time {
                        WritingPen(page: drawing.page, width: 62 * scale, scale: scale, time: time, length: length, away: CGPoint(x: 1300 * scale, y: 1300 * scale))
                    }
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        }
    }

    // MARK: At the foot

    /// From edge to edge it stands on paper, which stays light in Dark Mode.
    private var isOnPaper: Bool { sizeClass != .regular }

    private var foot: some View {
        VStack(spacing: Brand.Space.pair) {
            switch stage {
            case .writing:
                Text("Tap to see it finished")
                    .font(.subheadline)
                    .foregroundStyle(Brand.Colors.onDeskQuiet)
                    .frame(minHeight: Brand.Size.touch)
                    .opacity(started == nil ? 0 : 1)
            case .signing: signing
            case .done: sending
            }
        }
        .frame(maxWidth: 480)
        .padding(.horizontal, Brand.Space.inset)
        .padding(.vertical, Brand.Space.pair)
        .frame(maxWidth: .infinity)
        .background { if stage != .writing { fade } }
        .transformEnvironment(\.colorScheme) { if isOnPaper { $0 = .light } }
    }

    /// The writing disappears softly behind what stands at the foot.
    private var fade: some View {
        let ground = isOnPaper ? letter.paper.shade.last ?? .white : Brand.Colors.desk
        return LinearGradient(stops: [.init(color: ground.opacity(0), location: 0), .init(color: ground, location: 0.25)], startPoint: .top, endPoint: .bottom)
            .padding(.top, -Brand.Space.section)
            .ignoresSafeArea(edges: .bottom)
            .allowsHitTesting(false)
    }

    @ViewBuilder private var signing: some View {
        if let missing = drawing?.page.missing, !missing.isEmpty {
            Text("The pen can’t write: \(missing.prefix(8).map(String.init).joined(separator: " "))")
                .font(.footnote)
                .foregroundStyle(Brand.Colors.text)
                .padding(.horizontal, Brand.Space.inset)
                .padding(.vertical, Brand.Space.pair)
                .floating(in: .rect(cornerRadius: Brand.Radius.tile))
        }
        Text("How do you sign it?").brandType(.name).foregroundStyle(Brand.Colors.onDesk).accessibilityAddTraits(.isHeader)
        HStack(spacing: Brand.Space.pair) {
            TextField("Your name", text: $signature, prompt: Text("Your name").foregroundStyle(Brand.Colors.textQuiet))
                .foregroundStyle(Brand.Colors.text)
                .focused($isTyping)
                .textContentType(.givenName)
                .autocorrectionDisabled()
                .submitLabel(.done)
                .onSubmit { if !name.isEmpty { keep() } }
                .frame(minHeight: Brand.Size.touch)
            // Without a name it stays as it is.
            Button(name.isEmpty ? "Skip" : "Sign", action: keep)
                .fontWeight(.semibold)
                .buttonStyle(.borderedProminent)
                .buttonBorderShape(.capsule)
                .controlSize(.large)
        }
        .padding(.leading, 20)
        .padding(.trailing, Brand.Space.bind)
        .padding(.vertical, Brand.Space.bind)
        .background { Capsule().fill(Brand.Colors.surface).brandDepth(.control) }
    }

    @ViewBuilder private var sending: some View {
        Button { isSending = true } label: { Text("Send it to \(person)").lineLimit(2) }.buttonStyle(MainButtonStyle())
        Button("Change the words") { finish(.change(letter)) }
            .foregroundStyle(Brand.Colors.action)
            .frame(minHeight: Brand.Size.touch)
    }

    // MARK: Writing

    private func write() async {
        guard drawing == nil else { return }
        words = letter.text
        await check()
        let new = await draw()
        guard !Task.isCancelled else { return }
        drawing = new
        if !reduceMotion {
            let length = new.page.duration / new.page.pace, start = Date.now + WritingPen.coming
            started = start
            let end = start + length + WritingPen.leaving
            while started != nil, .now < end, !Task.isCancelled { try? await Task.sleep(for: .seconds(0.05)) }
        }
        guard !Task.isCancelled else { return }
        started = nil
        try? await Task.sleep(for: .seconds(0.4))
        guard !Task.isCancelled else { return }
        signature = yourName
        withAnimation(motion) { stage = .signing }
        isTyping = true
    }

    /// Words that are hard to read are written again before anybody sees them, if that is quick.
    private func check() async {
        let writer = CheckedWriter(composer: Composer(style: letter.style), rounds: 4)
        let blocks = letter.blocks, seed = UInt64(bitPattern: Int64(letter.seed)), hand = await hands.hand(of: letter)
        var attempts: [Int: Int]?
        let job = Task { attempts = await writer.write(blocks, in: hand, seed: seed).attempts }
        for _ in 0..<40 where attempts == nil { try? await Task.sleep(for: .seconds(0.05)) }
        if let attempts { letter.attempts = attempts } else { job.cancel() }
    }

    private func draw() async -> PageDrawing {
        await PageDrawing.make(letter.blocks, hand: await hands.hand(of: letter), style: letter.style, seed: letter.seed, attempts: letter.attempts, nib: letter.pen.nib)
    }

    /// The name turns to ink while it is typed.
    private func sign() async {
        guard stage != .done, !words.isEmpty, drawing != nil else { return }
        letter.text = name.isEmpty ? words : words + "\n" + name
        let new = await draw()
        if !Task.isCancelled { drawing = new }
    }

    private func keep() {
        isTyping = false
        if !name.isEmpty { yourName = name }
        letter.text = name.isEmpty ? words : words + "\n" + name
        letter.lastWritten = .now
        context.insert(letter)
        try? context.save()
        // Not again when somebody only looks at the welcome once more.
        if !hasBegun { (hasBegun, offersHand) = (true, !hands.isReady) }
        withAnimation(motion) { stage = .done }
        Task { drawing = await draw() }
    }
}

/// Offered once, after the first letter: the user's own handwriting.
struct HandOffer: View {
    /// One line, for the top of an iPad.
    var isSlim = false
    let add: () -> Void
    let close: () -> Void

    var body: some View {
        if isSlim { slim } else { card }
    }

    private var slim: some View {
        HStack(spacing: Brand.Space.item) {
            Text("Write in your own hand").font(.subheadline.weight(.semibold)).foregroundStyle(Brand.Colors.text)
            Button(action: add) {
                Text("Add yours").font(.subheadline.weight(.semibold)).foregroundStyle(Brand.Colors.action).frame(minHeight: Brand.Size.touch).contentShape(.rect)
            }
            .buttonStyle(ToolStyle())
            cross
        }
        .lineLimit(1)
        .minimumScaleFactor(0.7)
        .padding(.leading, Brand.Space.inset)
        .frame(height: Brand.Size.touch)
        .background { Capsule().fill(Brand.Colors.surface).brandDepth(.control) }
        .dynamicTypeSize(...DynamicTypeSize.xxLarge)
        .accessibilityElement(children: .contain)
    }

    private var cross: some View {
        Button(action: close) {
            Image(systemName: "xmark")
                .font(.footnote.weight(.bold))
                .foregroundStyle(Brand.Colors.textQuiet)
                .frame(width: Brand.Size.touch, height: Brand.Size.touch)
                .contentShape(.rect)
        }
        .buttonStyle(ToolStyle())
        .accessibilityLabel("Close")
    }

    private var card: some View {
        VStack(alignment: .leading, spacing: Brand.Space.item) {
            VStack(alignment: .leading, spacing: Brand.Space.bind) {
                Text("Write in your own hand").brandType(.name).foregroundStyle(Brand.Colors.text).accessibilityAddTraits(.isHeader)
                Text("\(HandStore.basics.count) short phrases, with your finger.").brandType(.note).foregroundStyle(Brand.Colors.textQuiet)
            }
            .padding(.trailing, Brand.Space.section)
            Button(action: add) {
                Text("Add yours")
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(Brand.Colors.action)
                    .padding(.horizontal, Brand.Space.inset)
                    .frame(minHeight: Brand.Size.touch)
                    .background(Brand.Colors.action.opacity(0.12), in: .capsule)
                    .contentShape(.capsule)
            }
            .buttonStyle(ToolStyle())
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(Brand.Space.inset)
        .overlay(alignment: .topTrailing) { cross }
        .background { RoundedRectangle(cornerRadius: Brand.Radius.card).fill(Brand.Colors.surface).brandDepth(.control) }
        .dynamicTypeSize(...DynamicTypeSize.accessibility1)
        .accessibilityElement(children: .contain)
    }
}

private extension Occasion {
    /// A short letter that suits anybody. Only the two names are missing.
    var firstWords: String {
        switch self {
        case .thankYou: "Thank you. You were kind when it mattered, and I have been meaning to tell you so.\n\nIt meant more to me than you probably know. I won't forget it.\n\nWarmly,"
        case .birthday: "Happy birthday! I hope today brings good cake, good company and at least one surprise that you actually like.\n\nYou deserve a day that is all about you. Enjoy every minute.\n\nWith love,"
        case .love: "I was in the middle of an ordinary day when I thought of you, and then it wasn't so ordinary.\n\nThat's all. I just wanted you to know it still happens, all the time.\n\nYours,"
        case .everyday: "I thought of you today, so I am writing instead of just thinking it.\n\nHow are you, really? Tell me everything when we next talk. I will bring the coffee.\n\nSee you soon,"
        case .wedding: "Congratulations! It was a joy to hear your news.\n\nI wish you both a long and happy life together, with plenty of laughter and only the small kind of arguments.\n\nWith love,"
        case .holidays: "Happy holidays! I hope yours are full of good food, warm rooms and people who make you laugh.\n\nThank you for being part of my year. Here's to the next one.\n\nWith love,"
        case .condolence: "I am so sorry for your loss. I wish I knew the right words.\n\nYou don't have to answer this. I am here, today and in the weeks to come.\n\nWith love,"
        case .study: "Good luck with your exam. You have done the work, and it is all in there.\n\nSleep well, eat breakfast and read every question twice. I am proud of you already.\n\nYou can do it,"
        }
    }
}
