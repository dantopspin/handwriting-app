import CoreGraphics
import CoreText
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
    /// The free version signs each sheet at its foot. Whoever forgets to say gets the mark, never the other way round.
    var isMarked = true

    /// The name of the app is not decided. This is the only place to change it.
    static let mark = String(localized: "Written with Letters")

    struct Files: Sendable {
        var images: [URL]
        var pdf: URL
        var sheets: Int
    }

    private var page: Page { drawing.page }

    /// Makes the files to save and share. There is one image for each sheet.
    @concurrent func write(named name: String) async throws -> Files {
        let folder = URL.temporaryDirectory.appending(path: "Share/\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)

        let paper = PageSize.of(page).paper, sheets = page.written
        let pdf = folder.appending(path: "\(name).pdf")
        try makePDF(sheets, paper: paper, title: name).write(to: pdf)

        var images: [URL] = []
        for (index, sheet) in sheets.enumerated() {
            try Task.checkCancellation()
            let number = sheets.count > 1 ? " \(index + 1)" : ""
            let url = folder.appending(path: "\(name)\(number).\(inkOnly ? "png" : "jpg")")
            try makeImage(sheet).write(to: url)
            images.append(url)
        }
        return Files(images: images, pdf: pdf, sheets: sheets.count)
    }

    static func removeOldFiles() {
        try? FileManager.default.removeItem(at: .temporaryDirectory.appending(path: "Share"))
    }

    private struct Failure: Error {}

    private func makeImage(_ sheet: Page.Sheet) throws -> Data {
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

    private func makePDF(_ sheets: [Page.Sheet], paper: CGSize, title: String) throws -> Data {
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

    func color(_ color: Color) -> CGColor { color.resolve(in: EnvironmentValues()).cgColor }

    /// An empty sheet with its grain and printed lines.
    func drawPaper(_ sheet: Page.Sheet, in context: CGContext) {
        let height = sheet.height
        let area = CGRect(x: 0, y: 0, width: page.size.width, height: height)
        paper.draw(in: context, height: height)
        if let grain = Material3D.grainTile {
            context.saveGState()
            context.clip(to: area)
            context.draw(grain, in: CGRect(x: 0, y: 0, width: 190, height: 190), byTiling: true)
            context.restoreGState()
        }
        for line in paper.lines(first: page.printedLine(on: sheet), step: page.lineSpacing, height: height) { context.draw(line) }
        if isMarked, !inkOnly { drawMark(height: height, in: context) }
    }

    /// What the mark takes up at the foot of a sheet.
    static let markRoom = 48.0

    /// Where the mark stands on a sheet: below any frame, clear of the writing.
    func markPlace(height: Double) -> CGRect {
        let line = markLine, size = CTLineGetBoundsWithOptions(line, .useOpticalBounds)
        let width = size.width + 28, tall = 40.0
        return CGRect(x: (page.size.width - width) / 2, y: height - tall - 8, width: width, height: tall)
    }

    private var markLine: CTLine {
        let font = CTFontCreateUIFontForLanguage(.system, 25, nil) ?? CTFontCreateWithName("Helvetica" as CFString, 25, nil)
        let text = NSAttributedString(string: Self.mark, attributes: [
            .init(kCTFontAttributeName as String): font, .init(kCTForegroundColorAttributeName as String): CGColor(srgbRed: 0.33, green: 0.31, blue: 0.27, alpha: 1)
        ])
        return CTLineCreateWithAttributedString(text)
    }

    private func drawMark(height: Double, in context: CGContext) {
        let place = markPlace(height: height), line = markLine
        context.saveGState()
        defer { context.restoreGState() }
        // On a printed sheet, or where the frame is close to the edge, it gets a small clean label, so that it can be read.
        if paper.pattern != nil || paper.photo != nil || paper.ruling != nil || paper.border != nil && PageSize.closeness(height: height) < 1 {
            context.setFillColor(color(paper.colors.bottom))
            context.addPath(CGPath(roundedRect: place, cornerWidth: place.height / 2, cornerHeight: place.height / 2, transform: nil))
            context.fillPath()
        }
        // The page's y points down, letters are drawn with y pointing up.
        context.textMatrix = CGAffineTransform(scaleX: 1, y: -1)
        context.textPosition = CGPoint(x: place.minX + 14, y: place.midY + 8.5)
        CTLineDraw(line, context)
    }

    /// Draws one sheet with its top left corner at zero and y pointing down.
    private func draw(_ sheet: Page.Sheet, in context: CGContext) {
        let area = CGRect(x: 0, y: 0, width: page.size.width, height: sheet.height)
        context.saveGState()
        defer { context.restoreGState() }
        context.clip(to: area)

        if !inkOnly {
            drawPaper(sheet, in: context)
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
        let strokes = page.strokes.indices.filter { sheet.rows.contains(page.strokes[$0].row) }
        for (own, strokes) in Dictionary(grouping: strokes, by: { drawing.ink(of: $0) ?? ink }) { fill(strokes.map { drawing.strokes[$0].cgPath }, ink: own, in: context) }
        context.restoreGState()
    }

    /// Fills strokes with one ink, or with lead from a pencil.
    func fill(_ shapes: [CGPath], ink: InkColor, in context: CGContext) {
        context.saveGState()
        defer { context.restoreGState() }
        if drawing.nib.isGrainy, let lead = PencilLead.tile(for: ink), !shapes.isEmpty {
            for shape in shapes { context.addPath(shape) }
            context.clip()
            context.draw(lead, in: CGRect(x: 0, y: 0, width: PencilLead.size, height: PencilLead.size), byTiling: true)
        } else {
            context.setFillColor(color(ink.color))
            for shape in shapes {
                context.addPath(shape)
                context.fillPath()
            }
        }
    }
}
