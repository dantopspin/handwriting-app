import CoreGraphics
import HandwritingEngine
import ImageIO
import SwiftUI
import UniformTypeIdentifiers

/// Draws a page for use outside the app: flat paper and ink, without the app's shadows.
/// Everything is drawn in the page's own units, where a sheet is 1000 wide.
nonisolated struct PageExport: Sendable {
    let drawing: PageDrawing
    let ink: InkColor
    let paper: Paper
    /// Leaves out the paper: clear in images, white in PDFs.
    let inkOnly: Bool

    struct Files: Sendable {
        var images: [URL]
        var pdf: URL
        var sheets: Int
    }

    struct Sheet: Equatable {
        var rows: Range<Int>
        /// Where the sheet starts on the page.
        var top: Double
        var height: Double
    }

    private var page: Page { drawing.page }

    /// Cuts a long page between lines of writing, so that no word is split.
    func sheets(height: Double) -> [Sheet] {
        let lines = page.baselines
        guard page.size.height > height, let first = lines.first else {
            return [Sheet(rows: 0..<max(lines.count, 1), top: 0, height: height)]
        }
        // The writing stays off whatever is printed along the bottom.
        let bottom = max(first * 0.62, paper.edge + 1.6 * page.xHeight)
        let written = Set(page.strokes.map(\.row))
        var sheets: [Sheet] = []
        var start = 0
        while start < lines.count {
            let top = start == 0 ? 0 : lines[start] - first
            var end = start + 1
            while end < lines.count, lines[end] - top <= height - bottom { end += 1 }
            // A formula or a table is not cut, unless it is taller than a sheet.
            if let block = page.blocks.first(where: { $0.contains(end) && $0.lowerBound < end }), block.lowerBound > start { end = block.lowerBound }
            sheets.append(Sheet(rows: start..<end, top: top, height: height))
            // An empty line at the top of a new sheet would only look like a mistake.
            start = end
            while start < lines.count, !written.contains(start) { start += 1 }
        }
        return sheets
    }

    /// Makes the files to save and share. Short letters are one image, long ones are several.
    @concurrent func write(named name: String) async throws -> Files {
        let folder = URL.temporaryDirectory.appending(path: "Share/\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)

        let paper = Locale.current.measurementSystem == .us ? CGSize(width: 612, height: 792) : CGSize(width: 595.28, height: 841.89)
        let sheetHeight = page.size.width * paper.height / paper.width
        let pdf = folder.appending(path: "\(name).pdf")
        let pdfSheets = sheets(height: sheetHeight)
        try makePDF(pdfSheets, paper: paper, title: name).write(to: pdf)

        let isShort = page.size.height <= page.size.width * 2
        let imageSheets = isShort ? sheets(height: page.size.height) : pdfSheets
        var images: [URL] = []
        for (index, sheet) in imageSheets.enumerated() {
            try Task.checkCancellation()
            let number = imageSheets.count > 1 ? " \(index + 1)" : ""
            let url = folder.appending(path: "\(name)\(number).\(inkOnly ? "png" : "jpg")")
            try makeImage(sheet).write(to: url)
            images.append(url)
        }
        return Files(images: images, pdf: pdf, sheets: pdfSheets.count)
    }

    static func removeOldFiles() {
        try? FileManager.default.removeItem(at: .temporaryDirectory.appending(path: "Share"))
    }

    private struct Failure: Error {}

    private func makeImage(_ sheet: Sheet) throws -> Data {
        let scale = 2.4
        let size = CGSize(width: (page.size.width * scale).rounded(), height: (sheet.height * scale).rounded())
        let alpha: CGImageAlphaInfo = inkOnly ? .premultipliedLast : .noneSkipLast
        guard let space = CGColorSpace(name: CGColorSpace.sRGB),
              let context = CGContext(data: nil, width: Int(size.width), height: Int(size.height), bitsPerComponent: 8,
                                      bytesPerRow: 0, space: space, bitmapInfo: alpha.rawValue) else { throw Failure() }
        context.translateBy(x: 0, y: size.height)
        context.scaleBy(x: scale, y: -scale)
        draw(sheet, in: context)
        let data = NSMutableData()
        let type = inkOnly ? UTType.png : UTType.jpeg
        guard let image = context.makeImage(),
              let file = CGImageDestinationCreateWithData(data, type.identifier as CFString, 1, nil) else { throw Failure() }
        CGImageDestinationAddImage(file, image, [kCGImageDestinationLossyCompressionQuality: 0.92] as CFDictionary)
        guard CGImageDestinationFinalize(file) else { throw Failure() }
        return data as Data
    }

    private func makePDF(_ sheets: [Sheet], paper: CGSize, title: String) throws -> Data {
        let data = NSMutableData()
        var box = CGRect(origin: .zero, size: paper)
        guard let consumer = CGDataConsumer(data: data),
              let context = CGContext(consumer: consumer, mediaBox: &box, [kCGPDFContextTitle: title] as CFDictionary)
        else { throw Failure() }
        for sheet in sheets {
            context.beginPDFPage(nil)
            context.translateBy(x: 0, y: paper.height)
            context.scaleBy(x: paper.width / page.size.width, y: -paper.width / page.size.width)
            draw(sheet, in: context)
            context.endPDFPage()
        }
        context.closePDF()
        return data as Data
    }

    /// Draws one sheet with its top left corner at zero and y pointing down.
    private func draw(_ sheet: Sheet, in context: CGContext) {
        let area = CGRect(x: 0, y: 0, width: page.size.width, height: sheet.height)
        func color(_ color: Color) -> CGColor { color.resolve(in: EnvironmentValues()).cgColor }
        context.saveGState()
        defer { context.restoreGState() }
        context.clip(to: area)

        if !inkOnly {
            paper.draw(in: context, height: area.height)
            if let grain = Material3D.grainTile {
                context.saveGState()
                context.clip(to: area)
                context.draw(grain, in: CGRect(x: 0, y: 0, width: 190, height: 190), byTiling: true)
                context.restoreGState()
            }
            if let first = page.firstPrintedLine {
                for line in paper.lines(first: first, step: page.lineSpacing, height: area.height) { context.draw(line) }
            }
        }
        context.saveGState()
        context.translateBy(x: 0, y: -sheet.top)
        context.setBlendMode(.multiply)
        for highlight in page.highlights where sheet.rows.contains(highlight.row) {
            context.setFillColor(color(highlight.color.color))
            context.addPath(highlight.outline())
            context.fillPath()
        }
        context.setBlendMode(.normal)
        context.setFillColor(color(ink.color))
        for (stroke, shape) in zip(page.strokes, drawing.strokes) where sheet.rows.contains(stroke.row) {
            context.addPath(shape.cgPath)
            context.fillPath()
        }
        context.restoreGState()
    }
}
