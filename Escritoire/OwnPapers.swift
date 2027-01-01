import CoreImage
import HandwritingEngine
import ImageIO
import Synchronization
import UIKit
import UniformTypeIdentifiers
import Vision

/// Papers somebody photographed. They are kept in the app's own folder and never sent anywhere.
nonisolated enum OwnPapers {
    private struct Entry: Codable { var id, name, top, bottom: String }

    private static let folder = URL.applicationSupportDirectory.appending(path: "Papers")
    private static let list = folder.appending(path: "papers.json")
    private static let known = Mutex<[Entry]?>(nil)
    nonisolated(unsafe) private static let pictures: NSCache<NSString, CGImage> = {
        let cache = NSCache<NSString, CGImage>()
        cache.countLimit = 3
        return cache
    }()

    /// The newest first.
    static var all: [Paper] { entries.map { Paper(photo: $0.id, name: $0.name, top: $0.top, bottom: $0.bottom) } }

    private static var entries: [Entry] {
        known.withLock { known in
            if let known { return known }
            let read = (try? Data(contentsOf: list)).flatMap { try? JSONDecoder().decode([Entry].self, from: $0) } ?? []
            known = read
            return read
        }
    }

    private static func save(_ entries: [Entry]) throws {
        try JSONEncoder().encode(entries).write(to: list, options: .atomic)
        known.withLock { $0 = entries }
    }

    private static func file(_ id: String) -> URL { folder.appending(path: id + ".jpg") }

    static func picture(_ id: String) -> CGImage? {
        if let ready = pictures.object(forKey: id as NSString) { return ready }
        guard let source = CGImageSourceCreateWithURL(file(id) as CFURL, nil),
              let image = CGImageSourceCreateImageAtIndex(source, 0, [kCGImageSourceShouldCacheImmediately: true] as CFDictionary) else { return nil }
        pictures.setObject(image, forKey: id as NSString)
        return image
    }

    // MARK: Changes

    enum Problem: Error { case unreadable }

    /// - Parameter isCut: the camera has already found the sheet in the picture.
    @concurrent static func add(_ data: Data, isCut: Bool) async throws -> Paper {
        guard let image = upright(data) else { throw Problem.unreadable }
        let sheet = isCut ? image : cut(image)
        // A roll or a panorama is no sheet of paper.
        let tall = Double(sheet.height) / Double(sheet.width)
        guard (0.4...3).contains(tall), let colors = colors(of: sheet) else { throw Problem.unreadable }
        let id = "own-" + UUID().uuidString
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let out = NSMutableData()
        guard let file = CGImageDestinationCreateWithData(out, UTType.jpeg.identifier as CFString, 1, nil) else { throw Problem.unreadable }
        CGImageDestinationAddImage(file, sheet, [kCGImageDestinationLossyCompressionQuality: 0.88] as CFDictionary)
        guard CGImageDestinationFinalize(file) else { throw Problem.unreadable }
        try (out as Data).write(to: self.file(id), options: .atomic)
        let names = Set(entries.map(\.name)), first = String(localized: "My paper")
        let name = names.contains(first) ? (2...).lazy.map { "\(first) \($0)" }.first { !names.contains($0) }! : first
        let new = Entry(id: id, name: name, top: colors.top, bottom: colors.bottom)
        try save([new] + entries)
        return Paper(photo: id, name: name, top: new.top, bottom: new.bottom)
    }

    static func rename(_ id: String, to name: String) {
        let name = String(name.trimmingCharacters(in: .whitespacesAndNewlines).prefix(40))
        guard !name.isEmpty else { return }
        try? save(entries.map { entry in
            var entry = entry
            if entry.id == id { entry.name = name }
            return entry
        })
    }

    static func delete(_ id: String) {
        guard (try? save(entries.filter { $0.id != id })) != nil else { return }
        try? FileManager.default.removeItem(at: file(id))
        pictures.removeObject(forKey: id as NSString)
    }

    // MARK: The picture

    /// The right way up, and no larger than is needed to print it. What the camera wrote about place and time is left out.
    private static func upright(_ data: Data) -> CGImage? {
        guard let source = CGImageSourceCreateWithData(data as CFData, nil) else { return nil }
        return CGImageSourceCreateThumbnailAtIndex(source, 0, [kCGImageSourceCreateThumbnailFromImageAlways: true, kCGImageSourceCreateThumbnailWithTransform: true,
                                                                kCGImageSourceThumbnailMaxPixelSize: 2600] as CFDictionary)
    }

    /// Finds the sheet in a photo and makes it straight. A photo that is all paper stays as it is.
    private static func cut(_ image: CGImage) -> CGImage {
        let request = VNDetectDocumentSegmentationRequest()
        guard (try? VNImageRequestHandler(cgImage: image).perform([request])) != nil, let found = request.results?.first, found.confidence > 0.8 else { return image }
        let box = found.boundingBox, share = box.width * box.height
        guard share > 0.25, share < 0.97 else { return image }
        let size = CGSize(width: image.width, height: image.height)
        func corner(_ point: CGPoint) -> CIVector { CIVector(x: point.x * size.width, y: point.y * size.height) }
        let straight = CIImage(cgImage: image).applyingFilter("CIPerspectiveCorrection", parameters: [
            "inputTopLeft": corner(found.topLeft), "inputTopRight": corner(found.topRight),
            "inputBottomLeft": corner(found.bottomLeft), "inputBottomRight": corner(found.bottomRight),
        ])
        // A hair inside the edges, so that nothing of the table is left.
        let inside = straight.extent.insetBy(dx: straight.extent.width * 0.012, dy: straight.extent.height * 0.012)
        return CIContext().createCGImage(straight, from: inside) ?? image
    }

    /// The colours of the upper and lower half, for the bare sheet while typing. Never so dark that typed words can't be read.
    private static func colors(of image: CGImage) -> (top: String, bottom: String)? {
        var pixels = [UInt8](repeating: 0, count: 8)
        guard let space = CGColorSpace(name: CGColorSpace.sRGB),
              let context = CGContext(data: &pixels, width: 1, height: 2, bitsPerComponent: 8, bytesPerRow: 4, space: space, bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue) else { return nil }
        context.interpolationQuality = .high
        context.draw(image, in: CGRect(x: 0, y: 0, width: 1, height: 2))
        func hex(_ at: Int) -> String {
            let parts = pixels[at..<at + 3].map(Double.init), light = 0.3 * parts[0] + 0.59 * parts[1] + 0.11 * parts[2]
            let lift = light < 200 ? (200 - light) / (255 - light) : 0
            return parts.map { String(format: "%02X", Int($0 + (255 - $0) * lift)) }.joined()
        }
        return (hex(0), hex(4))
    }
}
