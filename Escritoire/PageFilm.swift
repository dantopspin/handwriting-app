import AVFoundation
import HandwritingEngine
import SwiftUI

nonisolated extension Page {
    /// How much faster than a real hand the pen writes. Short notes are written at a natural speed; long pages never take more than 16 seconds.
    var pace: Double { max(2.2, duration / 16) }
}

/// A film of the pen writing the page.
nonisolated extension PageExport {
    private struct FilmFailure: Error {}

    private static let rate = 30
    /// The finished page stays for a moment.
    private static let rest = 1.6

    /// - Returns: an MP4 that plays everywhere. A long page moves up while it is written.
    @concurrent func film(named name: String) async throws -> URL {
        let folder = URL.temporaryDirectory.appending(path: "Share/\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let url = folder.appending(path: "\(name).mp4")

        let page = drawing.page
        // Very long pages are filmed a little smaller, so that they fit into memory.
        let scale = min(1.08, 24_000 / page.size.height)
        func even(_ length: Double) -> Int { max(2, Int(length / 2) * 2) }
        let width = even(page.size.width * scale), whole = even(page.size.height * scale)
        let height = min(whole, even(Double(width) * 16 / 9))

        guard let space = CGColorSpace(name: CGColorSpace.sRGB) else { throw FilmFailure() }
        let layout = CGImageAlphaInfo.noneSkipFirst.rawValue | CGBitmapInfo.byteOrder32Little.rawValue
        // Everything that is finished stays on this sheet. Each frame only adds the stroke under the pen.
        guard let sheet = CGContext(data: nil, width: width, height: whole, bitsPerComponent: 8, bytesPerRow: 0, space: space, bitmapInfo: layout),
              let pixels = sheet.data else { throw FilmFailure() }
        sheet.translateBy(x: 0, y: Double(whole))
        sheet.scaleBy(x: scale, y: -scale)
        // Between two sheets the desk is seen.
        sheet.setFillColor(color(Color(hex: 0xDEDBD3)))
        sheet.fill([CGRect(x: 0, y: 0, width: page.size.width, height: page.size.height)])
        for paper in page.papers {
            sheet.saveGState()
            sheet.translateBy(x: 0, y: paper.top)
            sheet.clip(to: CGRect(x: 0, y: 0, width: page.size.width, height: paper.height))
            drawPaper(paper, in: sheet)
            sheet.restoreGState()
        }

        let writer = try AVAssetWriter(outputURL: url, fileType: .mp4)
        let input = AVAssetWriterInput(mediaType: .video, outputSettings: [
            AVVideoCodecKey: AVVideoCodecType.h264, AVVideoWidthKey: width, AVVideoHeightKey: height,
            AVVideoCompressionPropertiesKey: [AVVideoAverageBitRateKey: 4_500_000, AVVideoProfileLevelKey: AVVideoProfileLevelH264HighAutoLevel],
            AVVideoColorPropertiesKey: [AVVideoColorPrimariesKey: AVVideoColorPrimaries_ITU_R_709_2, AVVideoTransferFunctionKey: AVVideoTransferFunction_ITU_R_709_2,
                                        AVVideoYCbCrMatrixKey: AVVideoYCbCrMatrix_ITU_R_709_2]
        ])
        input.expectsMediaDataInRealTime = false
        let frames = AVAssetWriterInputPixelBufferAdaptor(assetWriterInput: input, sourcePixelBufferAttributes: [
            kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_32BGRA,
            kCVPixelBufferWidthKey as String: width, kCVPixelBufferHeightKey as String: height
        ])
        writer.add(input)
        guard writer.startWriting() else { throw writer.error ?? FilmFailure() }
        writer.startSession(atSourceTime: .zero)
        var isFinished = false
        defer { if !isFinished { writer.cancelWriting() } }

        let strokes = page.strokes, highlights = page.highlights
        let end = max(strokes.map(\.end).max() ?? 0, highlights.map(\.end).max() ?? 0)
        let moving = Int((end / page.pace * Double(Self.rate)).rounded(.up))
        var next = 0, top = 0.0
        var waiting = Array(highlights.indices)

        for frame in 0...(moving + Int(Self.rest * Double(Self.rate))) {
            try Task.checkCancellation()
            let time = Double(frame) / Double(Self.rate) * page.pace
            for index in waiting where highlights[index].end <= time { draw(highlights[index], until: .infinity, in: sheet) }
            waiting.removeAll { highlights[$0].end <= time }
            while next < strokes.count, strokes[next].end <= time {
                fill([drawing.strokes[next].cgPath], ink: drawing.ink(of: next) ?? ink, in: sheet)
                next += 1
            }
            if next < strokes.count {
                // The line under the pen stays a little below the middle.
                let goal = page.baselines[strokes[next].row] * scale - 0.6 * Double(height)
                top += (min(max(goal, 0), Double(whole - height)) - top) * 0.15
            }

            while !input.isReadyForMoreMediaData {
                guard writer.status == .writing else { throw writer.error ?? FilmFailure() }
                try await Task.sleep(for: .milliseconds(4))
            }
            guard let pool = frames.pixelBufferPool else { throw FilmFailure() }
            var made: CVPixelBuffer?
            CVPixelBufferPoolCreatePixelBuffer(nil, pool, &made)
            guard let buffer = made else { throw FilmFailure() }
            // Says which colours these are, so that the paper looks the same in the film as in a picture.
            CVBufferSetAttachment(buffer, kCVImageBufferColorPrimariesKey, kCVImageBufferColorPrimaries_ITU_R_709_2, .shouldPropagate)
            CVBufferSetAttachment(buffer, kCVImageBufferTransferFunctionKey, kCVImageBufferTransferFunction_sRGB, .shouldPropagate)
            CVPixelBufferLockBaseAddress(buffer, [])
            guard let target = CVPixelBufferGetBaseAddress(buffer) else { throw FilmFailure() }
            let row = CVPixelBufferGetBytesPerRow(buffer), first = Int(top.rounded())
            for line in 0..<height { memcpy(target + line * row, pixels + (first + line) * sheet.bytesPerRow, width * 4) }
            if next < strokes.count || !waiting.isEmpty,
               let context = CGContext(data: target, width: width, height: height, bitsPerComponent: 8, bytesPerRow: row, space: space, bitmapInfo: layout) {
                context.translateBy(x: 0, y: Double(height + first))
                context.scaleBy(x: scale, y: -scale)
                for index in waiting where highlights[index].start < time { draw(highlights[index], until: time - highlights[index].start, in: context) }
                if next < strokes.count, strokes[next].start < time {
                    let stroke = strokes[next]
                    fill([Ink.outline(stroke.points, width: page.penWidth * stroke.weight, nib: drawing.nib, until: time - stroke.start)], ink: drawing.ink(of: next) ?? ink, in: context)
                }
            }
            CVPixelBufferUnlockBaseAddress(buffer, [])
            guard frames.append(buffer, withPresentationTime: CMTime(value: CMTimeValue(frame), timescale: CMTimeScale(Self.rate))) else {
                throw writer.error ?? FilmFailure()
            }
        }
        input.markAsFinished()
        isFinished = true
        await writer.finishWriting()
        guard writer.status == .completed else { throw writer.error ?? FilmFailure() }
        return url
    }

    private func draw(_ highlight: HandwritingEngine.Highlight, until time: Double, in context: CGContext) {
        context.saveGState()
        context.setBlendMode(.multiply)
        context.setFillColor(color(highlight.color.color))
        context.addPath(highlight.outline(until: time))
        context.fillPath()
        context.restoreGState()
    }
}
