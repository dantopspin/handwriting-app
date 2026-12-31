import AVFoundation
import Speech
import SwiftUI

/// Turns speech into text, with Apple's speech recognition.
@Observable
final class Dictation {
    enum State { case starting, listening, denied, failed }

    private(set) var state = State.starting
    private(set) var text = ""
    /// How loud it is, from 0 to 1.
    private(set) var level = 0.0
    var language: Language { didSet { if language != oldValue { UserDefaults.standard.set(language.rawValue, forKey: "dictationLanguage"); restart() } } }

    @ObservationIgnored private var microphone: Microphone?
    @ObservationIgnored private var recognizer: SFSpeechRecognizer?
    @ObservationIgnored private var task: SFSpeechRecognitionTask?
    /// Sentences that will not change any more, and the one being said.
    @ObservationIgnored private var done: [String] = []
    @ObservationIgnored private var current = ""
    /// Results of an older recognition are ignored.
    @ObservationIgnored private var round = 0
    @ObservationIgnored private var failures = 0
    @ObservationIgnored private var isFinishing = false
    /// Languages whose speech model does not load on this iPhone. Apple's service listens instead.
    @ObservationIgnored private var withoutModel: Set<Language> = []
    @ObservationIgnored private var interruptions: Task<Void, Never>?

    enum Language: String, CaseIterable, Identifiable {
        case english = "en", german = "de", french = "fr", spanish = "es", italian = "it", portuguese = "pt"
        var id: Self { self }

        var name: String { Locale(identifier: rawValue).localizedString(forLanguageCode: rawValue)?.localizedCapitalized ?? rawValue }

        /// The person's own region when it speaks this language, such as British English.
        var locale: Locale {
            let own = Locale.preferredLanguages.map(Locale.init(identifier:)).first { $0.language.languageCode?.identifier == rawValue && $0.region != nil }
            if let own, SFSpeechRecognizer(locale: own) != nil { return own }
            let usual: [Self: String] = [.english: "en-US", .german: "de-DE", .french: "fr-FR", .spanish: "es-ES", .italian: "it-IT", .portuguese: "pt-BR"]
            return Locale(identifier: usual[self]!)
        }

        var newLine: String {
            switch self {
            case .english: "new line"
            case .german: "neue Zeile"
            case .french: "nouvelle ligne"
            case .spanish: "nueva línea"
            case .italian: "nuova riga"
            case .portuguese: "nova linha"
            }
        }

        static var usual: Self {
            if let last = UserDefaults.standard.string(forKey: "dictationLanguage").flatMap(Self.init) { return last }
            return Locale.preferredLanguages.lazy.compactMap { Self(rawValue: String($0.prefix(2))) }.first ?? .english
        }
    }

    init() { language = .usual }

    func start() {
        Task {
            guard await Self.isAllowed() else { state = .denied; return }
            guard !isFinishing else { return }
            listen()
        }
        interruptions = Task { [weak self] in
            // A phone call takes the microphone. What was said so far stays.
            for await note in NotificationCenter.default.notifications(named: AVAudioSession.interruptionNotification) {
                if note.userInfo?[AVAudioSessionInterruptionTypeKey] as? UInt == AVAudioSession.InterruptionType.ended.rawValue {
                    self?.restart()
                }
            }
        }
    }

    /// Stops, and waits a moment for the last words.
    func finish() async {
        guard !isFinishing else { return }
        isFinishing = true
        microphone?.stop()
        for _ in 0..<15 where task != nil { try? await Task.sleep(for: .seconds(0.1)) }
        stop()
    }

    func stop() {
        isFinishing = true
        round += 1
        interruptions?.cancel()
        microphone?.stop()
        microphone = nil
        task?.cancel()
        task = nil
        level = 0
        try? AVAudioSession.sharedInstance().setActive(false, options: .notifyOthersOnDeactivation)
    }

    private func restart() {
        guard !isFinishing, state != .denied, state != .starting else { return }
        keepCurrent()
        microphone?.stop()
        microphone = nil
        task?.cancel()
        listen()
    }

    private func listen() {
        round += 1
        let round = round
        guard let recognizer = SFSpeechRecognizer(locale: language.locale), recognizer.isAvailable else { state = .failed; return }
        self.recognizer = recognizer
        let request = SFSpeechAudioBufferRecognitionRequest()
        request.shouldReportPartialResults = true
        request.addsPunctuation = true
        request.taskHint = .dictation
        // Speech stays on the iPhone whenever it can.
        request.requiresOnDeviceRecognition = recognizer.supportsOnDeviceRecognition && !withoutModel.contains(language)
        let microphone = Microphone(request: request) { [weak self] level in
            Task { @MainActor in if self?.round == round { self?.level = level } }
        }
        do { try microphone.start() } catch { state = .failed; return }
        self.microphone = microphone
        state = .listening
        task = Self.recognize(request, with: recognizer) { [weak self] heard in
            Task { @MainActor in if self?.round == round { self?.hear(heard) } }
        }
    }

    private struct Heard: Sendable {
        var text: String?
        var isSentence = false
        var isLast = false
        var hasNoModel = false
    }

    /// Not on the main actor, because the answers come on another thread.
    private nonisolated static func recognize(_ request: SFSpeechRecognitionRequest, with recognizer: SFSpeechRecognizer, heard: @escaping @Sendable (Heard) -> Void) -> SFSpeechRecognitionTask {
        recognizer.recognitionTask(with: request) { result, error in
            #if DEBUG
            if let error { NSLog("DICTATION %d %@", request.requiresOnDeviceRecognition ? 1 : 0, error as NSError) }
            #endif
            // Only a model that fails to load counts. Silence and cancelling are errors too, and must not send speech away.
            let problem = error as NSError?
            let hasNoModel = request.requiresOnDeviceRecognition && problem?.domain == "kLSRErrorDomain" && problem?.code != 301
            heard(Heard(text: result?.bestTranscription.formattedString, isSentence: result?.speechRecognitionMetadata != nil,
                        isLast: error != nil || result?.isFinal == true, hasNoModel: hasNoModel))
        }
    }

    private func hear(_ heard: Heard) {
        if let new = heard.text, !new.isEmpty {
            failures = 0
            // Some recognizers go on with the same text after a pause, and others start a new one.
            if let last = done.last, new.hasPrefix(last) { done.removeLast() }
            current = new
            if heard.isSentence { keepCurrent() }
            show()
        }
        guard heard.isLast else { return }
        keepCurrent()
        task = nil
        guard !isFinishing else { return }
        if heard.hasNoModel, withoutModel.insert(language).inserted { restart(); return }
        // It ends by itself after a long silence or a minute. The person is still speaking.
        failures += 1
        if failures > 4 { stop(); state = .failed; return }
        guard failures > 1 else { restart(); return }
        // Something is wrong, such as no connection. A short wait gives it a chance to pass.
        let round = round
        Task {
            try? await Task.sleep(for: .seconds(0.4))
            if self.round == round { restart() }
        }
    }

    private func keepCurrent() {
        if !current.isEmpty { done.append(current) }
        current = ""
    }

    private func show() {
        let all = (done + [current]).filter { !$0.isEmpty }.joined(separator: " ")
        let new = Self.withNewLines(all, saying: language.newLine)
        if new != text { text = new }
    }

    static func withNewLines(_ text: String, saying command: String) -> String {
        guard let pattern = try? Regex("[ ]*\\b\(command)\\b[.,]?[ ]*").ignoresCase() else { return text }
        var lines = text.split(separator: pattern, omittingEmptySubsequences: false).map(String.init)
        for index in lines.indices.dropFirst() { lines[index] = lines[index].prefix(1).uppercased() + lines[index].dropFirst() }
        return lines.joined(separator: "\n")
    }

    static func joined(_ before: String, _ text: String, _ after: String) -> String {
        func space(_ one: String, _ two: String) -> String {
            guard let last = one.last, let first = two.first, !last.isWhitespace, !first.isWhitespace, !first.isPunctuation else { return "" }
            return " "
        }
        return before + space(before, text) + text + space(text, after) + after
    }

    private static func isAllowed() async -> Bool {
        #if DEBUG
        if ProcessInfo.processInfo.environment["DICTATE_FILE"] != nil { return await mayRecognize() }
        #endif
        guard await AVAudioApplication.requestRecordPermission() else { return false }
        return await mayRecognize()
    }

    private nonisolated static func mayRecognize() async -> Bool {
        await withCheckedContinuation { answer in
            SFSpeechRecognizer.requestAuthorization { answer.resume(returning: $0 == .authorized) }
        }
    }
}

/// Sends sound to the recognizer. Its sound arrives on a thread of its own.
private nonisolated final class Microphone: @unchecked Sendable {
    private let engine = AVAudioEngine()
    private let request: SFSpeechAudioBufferRecognitionRequest
    private let level: @Sendable (Double) -> Void
    private var isRunning = false
    #if DEBUG
    private var file: Task<Void, Never>?
    #endif

    enum Problem: Error { case noSound }

    init(request: SFSpeechAudioBufferRecognitionRequest, level: @escaping @Sendable (Double) -> Void) {
        self.request = request
        self.level = level
    }

    func start() throws {
        #if DEBUG
        // The simulator has no voice to listen to, so tests play a recording.
        if let path = ProcessInfo.processInfo.environment["DICTATE_FILE"] { return try play(URL(filePath: path)) }
        #endif
        let session = AVAudioSession.sharedInstance()
        try session.setCategory(.record, mode: .measurement, options: .duckOthers)
        try session.setActive(true, options: .notifyOthersOnDeactivation)
        let input = engine.inputNode, format = input.outputFormat(forBus: 0)
        guard format.sampleRate > 0, format.channelCount > 0 else { throw Problem.noSound }
        input.installTap(onBus: 0, bufferSize: 2048, format: format) { [request, level] buffer, _ in
            request.append(buffer)
            level(Self.loudness(buffer))
        }
        engine.prepare()
        try engine.start()
        isRunning = true
    }

    func stop() {
        #if DEBUG
        file?.cancel()
        #endif
        if isRunning {
            engine.inputNode.removeTap(onBus: 0)
            engine.stop()
            isRunning = false
        }
        request.endAudio()
    }

    private static func loudness(_ buffer: AVAudioPCMBuffer) -> Double {
        guard let samples = buffer.floatChannelData?[0], buffer.frameLength > 0 else { return 0 }
        var sum: Float = 0
        for index in 0..<Int(buffer.frameLength) { sum += samples[index] * samples[index] }
        let decibels = 10 * log10(Double(sum) / Double(buffer.frameLength) + 1e-9)
        return min(1, max(0, (decibels + 50) / 35))
    }

    #if DEBUG
    private func play(_ url: URL) throws {
        let sound = try AVAudioFile(forReading: url)
        file = Task.detached { [request, level] in
            while !Task.isCancelled, let buffer = AVAudioPCMBuffer(pcmFormat: sound.processingFormat, frameCapacity: 2048),
                  (try? sound.read(into: buffer)) != nil, buffer.frameLength > 0 {
                request.append(buffer)
                level(Self.loudness(buffer))
                try? await Task.sleep(for: .seconds(Double(buffer.frameLength) / buffer.format.sampleRate))
            }
            level(0)
        }
    }
    #endif
}

/// Under the page while somebody is speaking.
struct DictationPanel: View {
    @Bindable var dictation: Dictation
    let finish: () -> Void
    let cancel: () -> Void
    @Environment(\.openURL) private var openURL
    @State private var isEnding = false

    var body: some View {
        VStack(spacing: Brand.Space.item) {
            VoiceLine(level: dictation.state == .listening ? dictation.level : 0).frame(height: 72)
            message
                .font(.body)
                .foregroundStyle(Brand.Colors.textQuiet)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
            if dictation.state == .listening || dictation.state == .starting {
                Menu {
                    Picker("Language", selection: $dictation.language) {
                        ForEach(Dictation.Language.allCases) { Text($0.name).tag($0) }
                    }
                } label: {
                    HStack(spacing: Brand.Space.bind) {
                        Text(dictation.language.name)
                        Image(systemName: "chevron.up.chevron.down").font(.footnote)
                    }
                    .foregroundStyle(Brand.Colors.action)
                    .frame(minHeight: Brand.Size.touch)
                    .contentShape(.rect)
                }
                .accessibilityLabel("Language you speak")
                .accessibilityValue(dictation.language.name)
            }
            if dictation.state == .denied {
                Button("Open Settings") { if let url = URL(string: UIApplication.openSettingsURLString) { openURL(url) } }
                    .buttonStyle(MainButtonStyle())
            } else {
                Button("Done") { isEnding = true; finish() }
                    .buttonStyle(MainButtonStyle())
                    .disabled(isEnding)
            }
            Button("Cancel", action: cancel)
                .foregroundStyle(Brand.Colors.text)
                .frame(minHeight: Brand.Size.touch)
                .disabled(isEnding)
        }
        .dynamicTypeSize(...DynamicTypeSize.accessibility1)
        .padding(.horizontal)
        .padding(.vertical, Brand.Space.pair)
        .background { UnevenRoundedRectangle(topLeadingRadius: Brand.Radius.sheet, topTrailingRadius: Brand.Radius.sheet).fill(Brand.Colors.ground).ignoresSafeArea() }
        .sensoryFeedback(.start, trigger: dictation.state == .listening) { _, new in new }
    }

    private var message: Text {
        switch dictation.state {
        case .starting: Text("One moment…")
        case .listening: Text("Listening. Say “\(dictation.language.newLine)” to start a new line.")
        case .denied: Text("To dictate, allow the microphone and speech recognition in Settings.")
        case .failed: Text(dictation.text.isEmpty ? "Dictation isn’t available right now." : "Dictation stopped. The words you said are on the page.")
        }
    }
}

/// One line of ink that moves with the voice.
private struct VoiceLine: View {
    let level: Double
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        TimelineView(.animation(minimumInterval: 1 / 30, paused: reduceMotion || level < 0.02)) { timeline in
            Wave(height: 0.05 + 0.95 * level, shift: reduceMotion ? 0 : timeline.date.timeIntervalSinceReferenceDate.truncatingRemainder(dividingBy: 1000) * 5)
                .stroke(Brand.Colors.text, style: StrokeStyle(lineWidth: 2.6, lineCap: .round, lineJoin: .round))
        }
        .animation(.linear(duration: 0.1), value: level)
        .accessibilityHidden(true)
    }

    private struct Wave: Shape {
        var height: Double
        var shift: Double
        nonisolated var animatableData: Double {
            get { height }
            set { height = newValue }
        }

        nonisolated func path(in rect: CGRect) -> Path {
            Path { path in
                for x in stride(from: 0, through: rect.width, by: 3) {
                    let part = x / rect.width
                    let y = sin(x * 0.17 - shift) * pow(sin(part * .pi), 1.4) * (0.35 + 0.65 * abs(sin(x * 0.021 + 0.6 + shift * 0.1)))
                    let point = CGPoint(x: x, y: rect.midY + y * rect.height * 0.46 * height)
                    if x == 0 { path.move(to: point) } else { path.addLine(to: point) }
                }
            }
        }
    }
}
