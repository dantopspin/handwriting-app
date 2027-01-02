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
        var starts: [Int] = [], silent = 4
        for from in stride(from: 0, to: samples.count - step, by: step) {
            let power = samples[from..<(from + step)].reduce(0) { $0 + $1 * $1 } / Float(step)
            if power < 0.016 * 0.016 { silent += 1 } else {
                if silent >= 4 { starts.append(max(0, from - step)) }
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

    /// The strokes of the recording, each from where the pen comes down to where it is no longer heard.
    static func recorded(in samples: [Float]) -> [Range<Int>] {
        let starts = touches(in: samples), step = rate / 100
        return zip(starts, starts.dropFirst() + [samples.count]).compactMap { start, next in
            var end = start
            for from in stride(from: start, to: next - step, by: step) {
                let power = samples[from..<(from + step)].reduce(0) { $0 + $1 * $1 } / Float(step)
                if power >= 0.016 * 0.016 { end = from + 2 * step }
            }
            return end - start > 5 * step ? start..<min(end, next) : nil
        }
    }

    /// One stroke of the recording, where it is heard in the film and how fast it is played.
    struct Piece {
        var time: Range<Double>, recorded: Range<Int>, speed: Double
    }

    /// Every stroke that is heard begins with one that is seen. In a quick film it lasts for a few of them.
    static func pieces(of page: Page, recorded: [Range<Int>]) -> [Piece] {
        guard let longest = recorded.max(by: { $0.count < $1.count }) else { return [] }
        // A little calmer than it was recorded.
        let pace = page.pace, calm = 0.92, breath = 0.13, strokes = page.strokes
        var all: [Piece] = [], next = 0, index = 0
        while index < strokes.count {
            let first = strokes[index], start = first.start / pace, seen = (first.end - first.start) / pace
            // One that is over long before the stroke on the page is left out.
            var heard = longest
            for turn in 0..<recorded.count where Double(recorded[(next + turn) % recorded.count].count) / Double(rate) >= 0.7 * seen {
                heard = recorded[(next + turn) % recorded.count]
                next += turn + 1
                break
            }
            let length = Double(heard.count) / Double(rate), wanted = length / calm
            var end = first.end / pace
            index += 1
            while index < strokes.count, strokes[index].row == first.row {
                let later = strokes[index].end / pace
                guard abs(later - start - wanted) < abs(end - start - wanted) else { break }
                end = later
                index += 1
            }
            // A new line follows at once in a quick film. The pen still has to get there.
            if index < strokes.count, strokes[index].row != first.row { end = min(end, max(start + 0.1, strokes[index].start / pace - breath)) }
            let speed = min(1.05, max(0.8, length / max(0.02, end - start)))
            all.append(Piece(time: start..<min(max(start + 0.02, end), start + length / speed), recorded: heard, speed: speed))
        }
        return all
    }

    static func samples(of page: Page, nib: Nib) -> [Float] {
        let recording = recording(for: nib), pen = load(recording.name, speed: recording.speed)
        let pieces = pieces(of: page, recorded: recorded(in: pen))
        guard let end = pieces.last?.time.upperBound else { return [] }
        // The room stays in the pauses. Without it every pause would be a hole.
        let room = Array(room(in: pen)), count = Int((end + 0.25) * Double(rate)), fade = rate * 3 / 100
        var samples = (0..<count).map { index -> Float in
            guard room.count > 1 else { return 0 }
            let turn = index % (2 * room.count - 2)
            return room[turn < room.count ? turn : 2 * room.count - 2 - turn] * recording.gain * min(1, Float(count - index) / Float(rate / 5))
        }
        for piece in pieces {
            let from = Int(piece.time.lowerBound * Double(rate)), length = min(Int(piece.time.upperBound * Double(rate)), count) - from
            for index in 0..<max(0, length) {
                let place = Double(piece.recorded.lowerBound) + Double(index) * piece.speed, before = Int(place), part = Float(place - Double(before))
                guard before + 1 < pen.count else { break }
                let sound = pen[before] * (1 - part) + pen[before + 1] * part
                let share = min(1, Float(length - index) / Float(fade)) * min(1, Float(index) / 200)
                samples[from + index] += (sound * recording.gain - samples[from + index]) * share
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
        // Headphones play a little later than they are told to.
        let lead = 0.05, late = Date.now.timeIntervalSince(since) + lead + AVAudioSession.sharedInstance().outputLatency
        if late >= 0 {
            guard late < new.duration else { return }
            new.currentTime = late
            new.play(atTime: new.deviceCurrentTime + lead)
        } else {
            new.play(atTime: new.deviceCurrentTime + lead - late)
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
