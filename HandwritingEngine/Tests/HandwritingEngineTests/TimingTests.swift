import Foundation
import Testing
@testable import HandwritingEngine

/// Where the time of a checked page goes. Run with HAND_FILES set to hand files, separated by colons.
@Test(.enabled(if: ProcessInfo.processInfo.environment["HAND_FILES"] != nil))
func timeOfACheckedPage() async throws {
    let text = "Dear Margaret,\n\nThank you for the lovely sweater. I wear it every weekend, and it's perfect for our walks by the lake.\n\nWe hope to visit you on 14 January. Shall I bring the apple cake?\n\nWith love,\nSam"
    let clock = ContinuousClock()
    let composer = Composer(style: PageStyle(margin: 96, smallestXHeight: 23, lineHeight: 3.6, minimumHeight: 1180))
    for path in ProcessInfo.processInfo.environment["HAND_FILES"]!.split(separator: ":") {
        let hand = try JSONDecoder().decode(Hand.self, from: Data(contentsOf: URL(fileURLWithPath: String(path))))
        for seed in 1...3 as ClosedRange<UInt64> {
            var page: Page!
            let composing = clock.measure { page = composer.compose(text, in: hand, seed: seed) }
            let drawing = clock.measure { _ = page.readingImage(scale: 1.3) }
            let start = clock.now
            _ = await CheckedWriter.read(page)
            let reading = clock.now - start - drawing
            let all = clock.now
            let result = await CheckedWriter(composer: composer, rounds: 4).write(text, in: hand, seed: seed)
            if seed == 1, ProcessInfo.processInfo.environment["LONG"] != nil {
                let long = Array(repeating: text, count: 12).joined(separator: "\n\n")
                let begin = clock.now
                let result = await CheckedWriter(composer: composer, rounds: 4).write(long, in: hand, seed: seed)
                print("LONG \(result.page.words.count) words, \(result.page.baselines.count) lines: \(clock.now - begin), left \(result.misread.count)")
            }
            print("TIME \(path.split(separator: "/").last!) compose \(composing) draw \(drawing) read \(reading) | all \(clock.now - all) most rewrites \(result.attempts.values.max() ?? 0) left \(result.misread.map { page.words[$0] })")
        }
    }
}
