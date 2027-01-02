import AVFoundation
import HandwritingEngine
import SwiftUI

/// The sound of a pen on paper. Real pens were recorded; their strokes are laid along the lines while the page is written.
nonisolated enum PenSound {
    /// Where the setting is kept.
    static let key = "penSound"
    static let rate = 44_100

    /// The recording for a pen, and how fast it is played: slower is darker and softer.
    private static func recording(for nib: Nib) -> (name: String, speed: Double, gain: Float) {
        switch nib {
        case .fountain: ("sound-fountain", 1, 0.8)
        case .gel: ("sound-pen", 0.94, 0.7)
        case .feltTip: ("sound-marker", 1, 0.6)
        case .pencil: ("sound-pen", 0.84, 0.75)
        default: ("sound-pen", 1.04, 0.8)
        }
    }

    private static func load(_ name: String, speed: Double) -> [Float] {
        guard let url = Bundle.main.url(forResource: name, withExtension: "m4a"), let file = try? AVAudioFile(forReading: url),
              let buffer = AVAudioPCMBuffer(pcmFormat: file.processingFormat, frameCapacity: AVAudioFrameCount(file.length)),
              (try? file.read(into: buffer)) != nil, let channel = buffer.floatChannelData?[0] else { return [] }
        let samples = UnsafeBufferPointer(start: channel, count: Int(buffer.frameLength))
        guard samples.count > 1 else { return [] }
        return (0..<Int(Double(samples.count - 1) / speed)).map { index in
            let place = Double(index) * speed, before = Int(place), part = Float(place - Double(before))
            return samples[before] * (1 - part) + samples[min(before + 1, samples.count - 1)] * part
        }
    }

    /// Where the recorded pen comes down after a moment in the air.
    static func touches(in samples: [Float]) -> [Int] {
        let step = rate / 100
        var starts: [Int] = [], silent = 6
        for from in stride(from: 0, to: samples.count - step, by: step) {
            let power = samples[from..<(from + step)].reduce(0) { $0 + $1 * $1 } / Float(step)
            if power < 0.016 * 0.016 { silent += 1 } else {
                if silent >= 6 { starts.append(max(0, from - step)) }
                silent = 0
            }
        }
        return starts
    }

    /// The longest moment in which only the room is heard.
    private static func room(in samples: [Float]) -> ArraySlice<Float> {
        let step = rate / 100
        var best = 0..<0, from = 0
        for at in stride(from: 0, to: samples.count - step, by: step) {
            let power = samples[at..<(at + step)].reduce(0) { $0 + $1 * $1 } / Float(step)
            if power >= 0.016 * 0.016 { from = at + step } else if at + step - from > best.count { best = from..<(at + step) }
        }
        // Without the last of one stroke and the first of the next.
        return best.count > 6 * step ? samples[(best.lowerBound + 2 * step)..<(best.upperBound - 2 * step)] : []
    }

    /// When the pen is heard, in seconds of the film: along a line or a word, and not on the way to the next one.
    static func stretches(of page: Page) -> [Range<Double>] {
        let pace = page.pace, breath = 0.13
        var all: [Range<Double>] = [], row: Int?
        for stroke in page.strokes {
            // Uneven, or the many lines of a long letter would sound like a machine.
            let shortest = [0.5, 1.1, 0.7, 1.4, 0.6, 0.9, 1.2][all.count % 7]
            let start = stroke.start / pace, end = max(start + 0.02, stroke.end / pace)
            if let last = all.last, last.upperBound - last.lowerBound < shortest || (row == stroke.row && start - last.upperBound < breath) {
                all[all.count - 1] = last.lowerBound..<max(last.upperBound, end)
            } else {
                // A new line follows at once in a quick film. The pen still has to get there.
                if let last = all.last, start - last.upperBound < breath { all[all.count - 1] = last.lowerBound..<max(last.lowerBound + 0.1, start - breath) }
                all.append(start..<end)
            }
            row = stroke.row
        }
        return all
    }

    static func samples(of page: Page, nib: Nib) -> [Float] {
        let recording = recording(for: nib), pen = load(recording.name, speed: recording.speed), starts = touches(in: pen)
        let stretches = stretches(of: page)
        guard let end = stretches.last?.upperBound, let first = starts.first else { return [] }
        // The room stays in the pauses. Without it every pause would be a hole.
        let room = Array(room(in: pen)), count = Int((end + 0.25) * Double(rate)), fade = rate * 3 / 100
        var samples = (0..<count).map { index -> Float in
            guard room.count > 1 else { return 0 }
            let turn = index % (2 * room.count - 2)
            return room[turn < room.count ? turn : 2 * room.count - 2 - turn] * recording.gain * min(1, Float(count - index) / Float(rate / 5))
        }
        var place = first
        for stretch in stretches {
            let from = Int(stretch.lowerBound * Double(rate)), length = min(Int(stretch.upperBound * Double(rate)), count) - from
            // Goes on with the next strokes of the recording, and begins again after the last ones.
            place = starts.first { $0 >= place } ?? first
            for index in 0..<max(0, length) {
                if place >= pen.count { place = first }
                let share = min(1, Float(length - index) / Float(fade)) * min(1, Float(index) / 200)
                samples[from + index] += (pen[place] * recording.gain - samples[from + index]) * share
                place += 1
            }
        }
        return samples
    }

    /// The same sound as a file, for the player.
    static func wave(_ samples: [Float]) -> Data {
        var data = Data(capacity: 44 + samples.count * 2)
        func add<Number: FixedWidthInteger>(_ number: Number) { withUnsafeBytes(of: number.littleEndian) { data.append(contentsOf: $0) } }
        data.append(contentsOf: Array("RIFF".utf8)); add(UInt32(36 + samples.count * 2))
        data.append(contentsOf: Array("WAVEfmt ".utf8)); add(UInt32(16)); add(UInt16(1)); add(UInt16(1))
        add(UInt32(rate)); add(UInt32(rate * 2)); add(UInt16(2)); add(UInt16(16))
        data.append(contentsOf: Array("data".utf8)); add(UInt32(samples.count * 2))
        for sample in samples { add(Int16(max(-1, min(1, sample)) * 32_767)) }
        return data
    }

    @concurrent fileprivate static func file(for page: Page, nib: Nib) async -> Data { wave(samples(of: page, nib: nib)) }

    static func format() throws -> CMAudioFormatDescription {
        try CMAudioFormatDescription(audioStreamBasicDescription: AudioStreamBasicDescription(
            mSampleRate: Double(rate), mFormatID: kAudioFormatLinearPCM, mFormatFlags: kAudioFormatFlagIsFloat | kAudioFormatFlagIsPacked,
            mBytesPerPacket: 4, mFramesPerPacket: 1, mBytesPerFrame: 4, mChannelsPerFrame: 1, mBitsPerChannel: 32, mReserved: 0))
    }

    /// One piece of the sound, for a film.
    static func piece(_ samples: ArraySlice<Float>, format: CMAudioFormatDescription) throws -> CMSampleBuffer {
        let bytes = samples.count * 4
        let block = try CMBlockBuffer(length: bytes)
        try samples.withUnsafeBytes { try block.replaceDataBytes(with: $0) }
        return try CMSampleBuffer(dataBuffer: block, formatDescription: format, numSamples: samples.count,
                                  presentationTimeStamp: CMTime(value: CMTimeValue(samples.startIndex), timescale: CMTimeScale(rate)), packetDescriptions: [])
    }
}

extension View {
    /// Lets the pen be heard while it writes a page by itself.
    func penSound(_ drawing: PageDrawing?, since: Date?) -> some View { modifier(PenIsHeard(drawing: drawing, since: since)) }
}

private struct PenIsHeard: ViewModifier {
    let drawing: PageDrawing?
    let since: Date?
    @AppStorage(PenSound.key) private var isOn = true
    @State private var player: AVAudioPlayer?

    private struct Moment: Equatable { var since: Date?, isOn: Bool }

    func body(content: Content) -> some View {
        content
            .task(id: Moment(since: since, isOn: isOn)) { await play() }
            .onDisappear { stop() }
    }

    private func play() async {
        stop()
        guard isOn, let since, let drawing else { return }
        let file = await PenSound.file(for: drawing.page, nib: drawing.nib)
        guard !Task.isCancelled else { return }
        // Quiet when the phone is on silent, and music goes on playing.
        try? AVAudioSession.sharedInstance().setCategory(.ambient)
        guard let new = try? AVAudioPlayer(data: file), new.prepareToPlay() else { return }
        let late = Date.now.timeIntervalSince(since)
        if late >= 0 {
            guard late < new.duration else { return }
            new.currentTime = late
            new.play()
        } else {
            new.play(atTime: new.deviceCurrentTime - late)
        }
        player = new
    }

    private func stop() {
        guard let old = player else { return }
        player = nil
        old.setVolume(0, fadeDuration: 0.08)
        Task {
            try? await Task.sleep(for: .seconds(0.1))
            old.stop()
        }
    }
}
