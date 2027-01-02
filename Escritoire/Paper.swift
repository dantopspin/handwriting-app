import CoreGraphics
import Foundation
import HandwritingEngine
import SwiftUI

/// One kind of paper. Papers.json is made by papers/make_app.py; everything on it is drawn, nothing is a picture.
nonisolated struct Paper: Decodable, Identifiable, Hashable, Sendable {
    let id: String
    let name: String
    let group: Group
    /// The colours of the sheet, as hex.
    private let top: String
    private let bottom: String
    let ruling: Ruling?
    let border: Border?
    let pattern: Pattern?
    /// Somebody's own sheet: the name of its picture.
    var photo: String?

    static func == (a: Paper, b: Paper) -> Bool { a.id == b.id }
    func hash(into hasher: inout Hasher) { hasher.combine(id) }

    enum Group: String, Decodable, CaseIterable, Sendable {
        case plain = "Plain", lines = "Lines and grids", borders = "Borders", waves = "Waves", dots = "Dots", flowers = "Flowers"
        case trellis = "Trellis", woven = "Woven", japan = "Japan", tiles = "Tiles", winter = "Stars and winter", parties = "Parties"

        var papers: [Paper] { Paper.byGroup[self] ?? [] }
    }

    enum Ruling: String, Decodable, Sendable { case ruled, wide, margin, legal, index, grid, fine, dots, graph }
    enum Border: String, Decodable, Sendable { case navy, double, gold, claret, soft, corners, dash, black }

    struct Pattern: Decodable, Sendable {
        /// Over the whole sheet, around it, or along its top and bottom.
        enum Place: String, Decodable, Sendable { case all, frame, rows }
        struct Layer: Decodable, Sendable { let color: String, path: String }

        let place: Place
        let width, height, scale: Double
        let layers: [Layer]
        /// Drawn with lines that end this way, or filled.
        let stroke: String?
        let line: String?
        /// The part of the tile that is a whole row, and how far the row is moved sideways.
        let from, to, shift: Double?
    }

    // MARK: All papers

    static let all: [Paper] = {
        guard let url = Bundle.main.url(forResource: "Papers", withExtension: "json"), let data = try? Data(contentsOf: url) else { return [] }
        return (try? JSONDecoder().decode([Paper].self, from: data)) ?? []
    }()
    private static let byID = Dictionary(uniqueKeysWithValues: all.map { ($0.id, $0) })
    private static let byGroup = Dictionary(grouping: all, by: \.group)
    static let blank = Paper(id: "white", name: "White", group: .plain, top: "FFFFFF", bottom: "FAFAF9", ruling: nil, border: nil, pattern: nil)

    static func named(_ id: String) -> Paper? { byID[id] ?? (id.isEmpty ? nil : OwnPapers.shared.named(id)) }

    /// The same sheet with nothing printed on it.
    /// The colours of the bare sheet, from its top to its foot.
    var shade: [Color] { [top, bottom].map { Color(hex: UInt32($0, radix: 16) ?? 0xFFFFFF) } }

    var plain: Paper { Paper(id: id + " plain", name: name, group: group, top: top, bottom: bottom, ruling: nil, border: nil, pattern: nil) }

    var colors: (top: Color, bottom: Color) { (Color(cgColor: .hex(top)), Color(cgColor: .hex(bottom))) }

    // MARK: Room for the writing

    /// How far the print reaches in from the top and bottom, in units of a page 1000 wide.
    var edge: Double {
        switch pattern?.place {
        case .frame: 88
        case .rows: 158
        case .all: 0
        case nil: border == nil ? 0 : Self.borderInset
        }
    }

    private static let borderInset = 64.0

    /// The writing has one size on each paper, whatever is written. So no word moves while another is typed.
    func style(_ fit: Fit = Fit(), size: PageSize = .usual) -> PageStyle {
        var style = PageStyle(margin: 96, largestXHeight: 26, smallestXHeight: 26, lineHeight: 3.6, minimumHeight: 1180, emptyLine: 0.75, neatness: fit.neatness)
        style.slant = fit.slant
        if let ruling {
            style.lineHeight = ruling == .wide ? 4.4 : 3.4
            // Everything keeps to the printed lines.
            style.emptyLine = 1
            if ruling == .margin || ruling == .legal { style.indent = 134 }
        }
        if photo != nil {
            // Most sheets have something along their edges.
            style.margin = 128
            style.headroom = 128
            (style.largestXHeight, style.smallestXHeight) = (24.5, 24.5)
        }
        if border != nil {
            style.margin = 128
            style.headroom = 128
            (style.largestXHeight, style.smallestXHeight) = (24.5, 24.5)
        }
        switch pattern?.place {
        case .frame:
            style.margin = 160
            style.headroom = 160
            (style.largestXHeight, style.smallestXHeight) = (22.5, 22.5)
        case .rows:
            style.margin = 120
            style.headroom = 215
            (style.largestXHeight, style.smallestXHeight) = (24, 24)
        case .all, nil: break
        }
        let usual = style.left
        switch fit.margins {
        case .less: style.margin = max(style.margin * 0.62, pattern?.place == .rows ? 0 : edge + 36)
        case .normal: break
        case .more: style.margin += 72
        }
        // A printed margin is the margin on its side.
        if style.indent > 0 { style.indent = usual - style.margin }
        // Printed lines stay where they are.
        if ruling == nil { style.lineHeight *= [.less: 0.89, .normal: 1, .more: 1.3][fit.lines] ?? 1 }
        if size == .envelope {
            // It is wide and low: a name and an address have to fit.
            style.largestXHeight *= 0.78
            style.smallestXHeight *= 0.78
        }
        style.largestXHeight *= fit.writing.factor
        style.smallestXHeight *= fit.writing.factor
        let close = PageSize.closeness(height: size.height)
        style.headroom *= close
        style.sheetHeight = size.height
        // The writing stays off whatever is printed along the foot of a sheet.
        let least = max(edge * close + 1.6 * style.largestXHeight, PageExport.markRoom + 1.5 * style.largestXHeight)
        style.tightFootroom = least
        style.footroom = max((style.headroom + 2.4 * style.largestXHeight) * 0.62, least)
        return style
    }

    // MARK: Printed lines

    /// - Parameters:
    ///   - first: the first line of writing.
    ///   - step: from one line of writing to the next.
    ///   - thinnest: no line is thinner than this.
    func lines(first: Double, step: Double, height: Double, thinnest: Double = 0) -> [(path: Path, color: Color, width: Double)] {
        guard let ruling, step > 1 else { return [] }
        let blue = Color(red: 0.42, green: 0.5, blue: 0.68).opacity(0.35), red = Color(red: 0.788, green: 0.349, blue: 0.42).opacity(0.7)
        let green = Color(red: 0.5, green: 0.68, blue: 0.53)
        let width = max(1.6, thinnest)
        func rows(_ part: Double, from start: Double) -> Path {
            Path { path in
                for y in stride(from: start, to: height, by: step / part) {
                    path.move(to: CGPoint(x: 0, y: y))
                    path.addLine(to: CGPoint(x: 1000, y: y))
                }
            }
        }
        func columns(_ xs: some Sequence<Double>) -> Path {
            Path { path in
                for x in xs {
                    path.move(to: CGPoint(x: x, y: 0))
                    path.addLine(to: CGPoint(x: x, y: height))
                }
            }
        }
        /// Squares fill the sheet from its top edge, and still meet the writing.
        func start(_ part: Double) -> Double { first.truncatingRemainder(dividingBy: step / part) }
        func squares(_ part: Double) -> Path {
            var path = rows(part, from: start(part))
            path.addPath(columns(stride(from: step / part / 2, to: 1000, by: step / part)))
            return path
        }
        switch ruling {
        case .ruled, .wide: return [(rows(1, from: first), blue, width)]
        case .margin: return [(rows(1, from: first), blue, width), (columns([192]), red, width)]
        case .legal: return [(rows(1, from: first), blue, width), (columns([182, 208]), red, width)]
        case .index:
            let top = Path { $0.move(to: CGPoint(x: 0, y: first)); $0.addLine(to: CGPoint(x: 1000, y: first)) }
            return [(rows(1, from: first + step), blue, width), (top, red, width * 1.4)]
        case .grid: return [(squares(2), blue, width)]
        case .fine: return [(squares(4), blue.opacity(0.8), width * 0.8)]
        case .graph:
            var bold = rows(1, from: start(1))
            bold.addPath(columns(stride(from: step / 10, to: 1000, by: step)))
            return [(squares(5), green.opacity(0.35), width * 0.8), (bold, green.opacity(0.7), width)]
        case .dots:
            // Dots are lines of no length with round ends.
            let gap = step / 2, size = max(7.5, thinnest * 2.4)
            let dots = Path { path in
                for y in stride(from: start(2), to: height, by: gap) {
                    for x in stride(from: gap / 2, to: 1000, by: gap) { path.addEllipse(in: CGRect(x: x - size / 2, y: y - size / 2, width: size, height: size)) }
                }
            }
            return [(dots, Color(red: 0.557, green: 0.604, blue: 0.706).opacity(thinnest > 0 ? 1 : 0.7), 0)]
        }
    }

    /// Lines for a sheet without writing: where they start and how far apart they are.
    var sampleLines: (first: Double, step: Double) {
        switch ruling {
        case .wide: (256, 167)
        case .grid, .fine, .dots: (230, 256)
        case .graph: (230, 320)
        default: (231, 115)
        }
    }

    // MARK: Drawing

    /// Draws the sheet with everything printed on it but its lines, in units of a page 1000 wide, with y pointing down.
    /// - Parameter thinnest: borders are never thinner than this.
    func draw(in context: CGContext, height: Double, thinnest: Double = 0) {
        let area = CGRect(x: 0, y: 0, width: 1000, height: height)
        shade(area, in: context)
        if let photo, let image = OwnPapers.shared.picture(photo) { draw(image, in: context, area: area) }
        if let pattern { draw(pattern, in: context, area: area) }
        if let border { draw(border, in: context, area: area, thinnest: thinnest) }
    }

    /// The picture is as wide as the sheet. A longer page goes on with the same sheet, every other one upside down, so that the edges meet.
    private func draw(_ image: CGImage, in context: CGContext, area: CGRect) {
        let own = area.width * Double(image.height) / Double(image.width)
        // A little longer is only stretched.
        let height = area.height > own && area.height <= own * 1.25 ? area.height : own
        context.saveGState()
        defer { context.restoreGState() }
        context.clip(to: area)
        context.interpolationQuality = .high
        for (number, top) in stride(from: 0, to: area.height, by: height).enumerated() {
            context.saveGState()
            // Pictures are drawn with y pointing up.
            if number.isMultiple(of: 2) {
                context.translateBy(x: 0, y: top + height)
                context.scaleBy(x: 1, y: -1)
            } else {
                context.translateBy(x: 0, y: top)
            }
            context.draw(image, in: CGRect(x: 0, y: -0.5, width: area.width, height: height + 1))
            context.restoreGState()
        }
    }

    /// The bare sheet. Only solid colours: a PDF would draw a see-through gradient as a solid one.
    private func shade(_ area: CGRect, in context: CGContext) {
        guard let space = CGColorSpace(name: CGColorSpace.sRGB),
              let gradient = CGGradient(colorsSpace: space, colors: [CGColor.hex(top), .hex(bottom)] as CFArray, locations: [0, 1]) else { return }
        context.drawLinearGradient(gradient, start: .zero, end: CGPoint(x: 0, y: area.maxY), options: [])
    }

    private func draw(_ pattern: Pattern, in context: CGContext, area: CGRect) {
        /// The tile is stretched a little so that a whole number of them fits.
        func whole(_ length: Double, _ tile: Double) -> Double { length / max(1, (length / tile).rounded()) }
        let paths = pattern.layers.map { (CGPath.commands($0.path), CGColor.hex($0.color)) }
        var tile = CGSize(width: pattern.width * pattern.scale, height: pattern.height * pattern.scale)
        switch pattern.place {
        case .all:
            fill(area, with: tile, origin: .zero, paths, pattern, in: context)
        case .frame:
            let close = PageSize.closeness(height: area.height)
            tile = CGSize(width: whole(area.width, tile.width), height: whole(area.height, tile.height))
            fill(area, with: tile, origin: .zero, paths, pattern, in: context)
            context.saveGState()
            context.clip(to: area.insetBy(dx: 74 * close, dy: 74 * close))
            shade(area, in: context)
            context.restoreGState()
            context.setStrokeColor(.hex(pattern.line ?? top))
            context.setLineWidth(2.5)
            context.stroke(area.insetBy(dx: 85 * close, dy: 85 * close))
        case .rows:
            let close = PageSize.closeness(height: area.height), from = pattern.from ?? 0, band = 132 * close, inset = 26 * close
            let stretch = band / (((pattern.to ?? 1) - from) * pattern.height)
            tile = CGSize(width: whole(area.width, pattern.width * stretch), height: pattern.height * stretch)
            for y in [inset, area.maxY - inset - band] {
                fill(CGRect(x: 0, y: y, width: area.width, height: band), with: tile,
                     origin: CGPoint(x: area.width * (pattern.shift ?? 0), y: y - from * tile.height), paths, pattern, in: context)
            }
        }
    }

    private func fill(_ area: CGRect, with tile: CGSize, origin: CGPoint, _ paths: [(CGPath, CGColor)], _ pattern: Pattern, in context: CGContext) {
        let x = tile.width / pattern.width, y = tile.height / pattern.height
        context.saveGState()
        defer { context.restoreGState() }
        context.clip(to: area)
        context.setLineWidth(2.6 / pattern.scale)
        context.setLineCap(pattern.stroke == "round" ? .round : .butt)
        context.setLineJoin(pattern.stroke == "round" ? .round : .miter)
        context.setMiterLimit(4)
        for row in Int(((area.minY - origin.y) / tile.height).rounded(.down))..<Int(((area.maxY - origin.y) / tile.height).rounded(.up)) {
            for column in Int(((area.minX - origin.x) / tile.width).rounded(.down))..<Int(((area.maxX - origin.x) / tile.width).rounded(.up)) {
                context.saveGState()
                context.translateBy(x: origin.x + Double(column) * tile.width, y: origin.y + Double(row) * tile.height)
                context.scaleBy(x: x, y: y)
                // A hair larger than the tile, so that no seam shows between two of them.
                context.clip(to: CGRect(x: -0.5 / x, y: -0.5 / y, width: pattern.width + 1 / x, height: pattern.height + 1 / y))
                for (path, color) in paths {
                    context.addPath(path)
                    if pattern.stroke == nil {
                        context.setFillColor(color)
                        context.fillPath()
                    } else {
                        context.setStrokeColor(color)
                        context.strokePath()
                    }
                }
                context.restoreGState()
            }
        }
    }

    private func draw(_ border: Border, in context: CGContext, area: CGRect, thinnest: Double) {
        func frame(_ inset: Double, _ width: Double, _ color: String, radius: Double = 0, dash: [CGFloat] = []) {
            let width = max(width, thinnest * width / 4)
            context.saveGState()
            context.setStrokeColor(.hex(color))
            context.setLineWidth(width)
            context.setLineDash(phase: 0, lengths: dash)
            context.addPath(CGPath(roundedRect: area.insetBy(dx: inset, dy: inset), cornerWidth: radius, cornerHeight: radius, transform: nil))
            context.strokePath()
            context.restoreGState()
        }
        let inset = Self.borderInset * PageSize.closeness(height: area.height), navy = "14213D"
        switch border {
        case .navy: frame(inset, 4, navy)
        case .double: frame(inset - 16, 5.5, navy); frame(inset + 4, 2.4, navy)
        case .gold: frame(inset, 5, "A8853C")
        case .claret: frame(inset, 4, "6E1428")
        case .soft: frame(inset, 4, navy, radius: 100)
        case .dash: frame(inset, 4, "5B6B8C", radius: 12, dash: [30, 30])
        case .black: frame(19, 26, "1B1B1B")
        case .corners:
            let box = area.insetBy(dx: inset, dy: inset), arm = 154.0
            context.setStrokeColor(.hex(navy))
            context.setLineWidth(max(4.4, thinnest * 1.1))
            for (corner, x, y) in [(CGPoint(x: box.minX, y: box.minY), arm, arm), (CGPoint(x: box.maxX, y: box.minY), -arm, arm),
                                   (CGPoint(x: box.maxX, y: box.maxY), -arm, -arm), (CGPoint(x: box.minX, y: box.maxY), arm, -arm)] {
                context.move(to: CGPoint(x: corner.x, y: corner.y + y))
                context.addLine(to: corner)
                context.addLine(to: CGPoint(x: corner.x + x, y: corner.y))
                context.strokePath()
            }
        }
    }
}

nonisolated extension CGColor {
    static func hex(_ text: String) -> CGColor {
        let value = UInt32(text, radix: 16) ?? 0
        return CGColor(srgbRed: Double(value >> 16 & 0xFF) / 255, green: Double(value >> 8 & 0xFF) / 255, blue: Double(value & 0xFF) / 255, alpha: 1)
    }
}

nonisolated private extension CGPath {
    /// Only M, L, C and Z, each with its numbers, all divided by spaces.
    static func commands(_ text: String) -> CGPath {
        let path = CGMutablePath(), parts = text.split(separator: " ")
        var next = 0
        func point() -> CGPoint {
            defer { next += 2 }
            return CGPoint(x: Double(parts[next]) ?? 0, y: Double(parts[next + 1]) ?? 0)
        }
        while next < parts.count {
            next += 1
            switch parts[next - 1] {
            case "M": path.move(to: point())
            case "L": path.addLine(to: point())
            case "C":
                let first = point(), second = point()
                path.addCurve(to: point(), control1: first, control2: second)
            default: path.closeSubpath()
            }
        }
        return path
    }
}

// MARK: On screen

/// What is printed on a sheet, made once for each size and kept while there is room.
nonisolated enum PaperPrints {
    struct Key: Hashable, Sendable {
        var paper: String, width: Int, height: Int, isSample: Bool
        /// Pixels in a point.
        var scale: Double
    }

    final class Print: Sendable {
        let image: CGImage
        init(_ image: CGImage) { self.image = image }
    }

    nonisolated(unsafe) private static let made: NSCache<NSString, Print> = {
        let cache = NSCache<NSString, Print>()
        cache.totalCostLimit = 48 << 20
        return cache
    }()

    private static func name(_ key: Key) -> NSString { "\(key.paper) \(key.width) \(key.height) \(key.isSample) \(key.scale)" as NSString }

    static func ready(_ key: Key) -> CGImage? { made.object(forKey: name(key))?.image }

    @concurrent static func make(_ key: Key, of paper: Paper) async -> CGImage? {
        guard !Task.isCancelled else { return nil }
        if let image = ready(key) { return image }
        guard let image = draw(key, of: paper) else { return nil }
        made.setObject(Print(image), forKey: name(key), cost: image.bytesPerRow * image.height)
        return image
    }

    static func draw(_ key: Key, of paper: Paper) -> CGImage? {
        guard key.width > 0, key.height > 0, let space = CGColorSpace(name: CGColorSpace.sRGB),
              let context = CGContext(data: nil, width: key.width, height: key.height, bitsPerComponent: 8, bytesPerRow: 0, space: space,
                                      bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue) else { return nil }
        // A sample of an all-over pattern shows a corner of the sheet, so that the pattern can be seen.
        let shown = key.isSample && paper.pattern?.place == .all ? 560.0 : 1000
        let unit = Double(key.width) / shown, height = Double(key.height) / unit, thinnest = 0.8 * key.scale / unit
        context.translateBy(x: 0, y: Double(key.height))
        context.scaleBy(x: unit, y: -unit)
        paper.draw(in: context, height: height, thinnest: thinnest)
        if key.isSample {
            let lines = paper.sampleLines
            for line in paper.lines(first: lines.first, step: lines.step, height: height, thinnest: thinnest * 0.9) { context.draw(line) }
        }
        return context.makeImage()
    }
}

nonisolated extension CGContext {
    /// A line without a width is filled.
    func draw(_ line: (path: Path, color: Color, width: Double)) {
        let color = line.color.resolve(in: EnvironmentValues()).cgColor
        addPath(line.path.cgPath)
        if line.width == 0 {
            setFillColor(color)
            fillPath()
        } else {
            setStrokeColor(color)
            setLineWidth(line.width)
            strokePath()
        }
    }
}

/// The face of a sheet. Its colour is there at once; the print follows as soon as it is drawn.
struct PaperFace: View {
    let paper: Paper
    /// For choosing: larger patterns, and lines although nothing is written.
    var isSample = false
    @Environment(\.displayScale) private var displayScale
    @State private var last: CGImage?

    private var isPrinted: Bool { paper.pattern != nil || paper.border != nil || paper.photo != nil || isSample && paper.ruling != nil }

    var body: some View {
        let colors = paper.colors
        Rectangle().fill(Material3D.gradient(colors.top, colors.bottom))
            .overlay {
                if isPrinted {
                    GeometryReader { area in
                        let key = key(area.size)
                        ZStack {
                            // Until a new paper is drawn the one before it stays, so nothing flashes.
                            if let image = PaperPrints.ready(key) ?? last { Image(decorative: image, scale: 1).resizable() }
                        }
                        .frame(width: area.size.width, height: area.size.height)
                        .task(id: key) {
                            let image = await PaperPrints.make(key, of: paper)
                            if !Task.isCancelled, let image { last = image }
                        }
                    }
                }
            }
    }

    private func key(_ size: CGSize) -> PaperPrints.Key {
        // A very long page is drawn a little less sharp, because it would need too much memory otherwise.
        let most = 9_000_000.0, pixels = size.width * size.height * displayScale * displayScale
        let scale = pixels > most ? displayScale * (most / pixels).squareRoot() : displayScale
        return PaperPrints.Key(paper: paper.id, width: Int((size.width * scale).rounded()), height: Int((size.height * scale).rounded()), isSample: isSample, scale: scale)
    }
}

nonisolated extension Paper {
    /// A sheet somebody photographed.
    init(photo: String, name: String, top: String, bottom: String) {
        self.init(id: photo, name: name, group: .plain, top: top, bottom: bottom, ruling: nil, border: nil, pattern: nil, photo: photo)
    }
}
