import CoreImage
import HandwritingEngine
import ImageIO
import SwiftData
import Synchronization
import UIKit
import UniformTypeIdentifiers
import Vision

/// Papers somebody photographed. They are kept in the app's own folder and never sent anywhere.
nonisolated final class OwnPapers: Sendable {
    static let shared = OwnPapers()

    private struct Entry: Codable {
        var id, name, top, bottom: String
        /// Deleted, but letters are still written on it.
        var isHidden: Bool?
    }

    private let folder: URL
    private var list: URL { folder.appending(path: "papers.json") }
    private let known = Mutex<[Entry]?>(nil)
    nonisolated(unsafe) private let pictures: NSCache<NSString, CGImage> = {
        let cache = NSCache<NSString, CGImage>()
        cache.countLimit = 3
        return cache
    }()

    init(folder: URL = .applicationSupportDirectory.appending(path: "Papers")) { self.folder = folder }

    /// Those to choose from, the newest first.
    var all: [Paper] { entries.filter { $0.isHidden != true }.map(Self.paper) }

    /// Also one that was deleted, for the letters written on it.
    func named(_ id: String) -> Paper? { entries.first { $0.id == id }.map(Self.paper) }

    private static func paper(_ entry: Entry) -> Paper { Paper(photo: entry.id, name: entry.name, top: entry.top, bottom: entry.bottom) }

    private var entries: [Entry] { known.withLock { (try? read(&$0)) ?? [] } }

    private func read(_ known: inout [Entry]?) throws -> [Entry] {
        if let known { return known }
        var saved: [Entry]?
        if FileManager.default.fileExists(atPath: list.path) {
            // What is there but can't be read right now is never written over.
            let data = try Data(contentsOf: list)
            saved = try? JSONDecoder().decode([Entry].self, from: data)
            if saved == nil { try FileManager.default.moveItem(at: list, to: folder.appending(path: "papers-damaged-\(Int(Date.now.timeIntervalSince1970)).json")) }
        }
        let entries = saved ?? found()
        if saved == nil, !entries.isEmpty { try? JSONEncoder().encode(entries).write(to: list, options: .atomic) }
        known = entries
        return entries
    }

    /// The papers whose pictures are there, when the list of them is not.
    private func found() -> [Entry] {
        let files = (try? FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: [.creationDateKey])) ?? []
        func date(_ file: URL) -> Date { (try? file.resourceValues(forKeys: [.creationDateKey]).creationDate) ?? .distantPast }
        var entries: [Entry] = []
        for file in files.filter({ $0.pathExtension == "jpg" }).sorted(by: { date($0) < date($1) }) {
            let id = file.deletingPathExtension().lastPathComponent
            guard let image = picture(id), let colors = Self.colors(of: image) else { continue }
            entries.insert(Entry(id: id, name: Self.newName(beside: entries), top: colors.top, bottom: colors.bottom), at: 0)
        }
        return entries
    }

    private func change(_ edit: (inout [Entry]) -> Void) throws {
        try known.withLock { known in
            var entries = try read(&known)
            edit(&entries)
            try JSONEncoder().encode(entries).write(to: list, options: .atomic)
            known = entries
        }
    }

    private static func newName(beside entries: [Entry]) -> String {
        let names = Set(entries.map(\.name)), first = String(localized: "My paper")
        return names.contains(first) ? (2...).lazy.map { "\(first) \($0)" }.first { !names.contains($0) }! : first
    }

    private func file(_ id: String) -> URL { folder.appending(path: id + ".jpg") }

    func picture(_ id: String) -> CGImage? {
        if let ready = pictures.object(forKey: id as NSString) { return ready }
        guard let source = CGImageSourceCreateWithURL(file(id) as CFURL, nil),
              let image = CGImageSourceCreateImageAtIndex(source, 0, [kCGImageSourceShouldCacheImmediately: true] as CFDictionary) else { return nil }
        pictures.setObject(image, forKey: id as NSString)
        return image
    }

    // MARK: Changes

    enum Problem: Error { case unreadable }

    /// - Parameter isCut: the camera has already found the sheet in the picture.
    @concurrent func add(_ data: Data, isCut: Bool) async throws -> Paper {
        // Before its picture is there, or a list that is missing would already have it.
        _ = try known.withLock { try read(&$0) }
        guard let image = Self.upright(data) else { throw Problem.unreadable }
        let sheet = isCut ? image : Self.cut(image)
        // A roll or a panorama is no sheet of paper.
        let tall = Double(sheet.height) / Double(sheet.width)
        guard (0.4...3).contains(tall), let colors = Self.colors(of: sheet) else { throw Problem.unreadable }
        let id = "own-" + UUID().uuidString
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let out = NSMutableData()
        guard let file = CGImageDestinationCreateWithData(out, UTType.jpeg.identifier as CFString, 1, nil) else { throw Problem.unreadable }
        CGImageDestinationAddImage(file, sheet, [kCGImageDestinationLossyCompressionQuality: 0.88] as CFDictionary)
        guard CGImageDestinationFinalize(file) else { throw Problem.unreadable }
        try (out as Data).write(to: self.file(id), options: .atomic)
        do {
            try change { entries in entries.insert(Entry(id: id, name: Self.newName(beside: entries), top: colors.top, bottom: colors.bottom), at: 0) }
        } catch {
            try? FileManager.default.removeItem(at: self.file(id))
            throw error
        }
        guard let new = named(id) else { throw Problem.unreadable }
        return new
    }

    func rename(_ id: String, to name: String) {
        let name = String(name.trimmingCharacters(in: .whitespacesAndNewlines).prefix(40))
        guard !name.isEmpty else { return }
        try? change { entries in for index in entries.indices where entries[index].id == id { entries[index].name = name } }
    }

    /// It can't be chosen any more. Its picture stays for as long as a letter needs it.
    func delete(_ id: String) {
        try? change { entries in for index in entries.indices where entries[index].id == id { entries[index].isHidden = true } }
    }

    /// Only from the first screen: a letter that is open may still go back to one of these.
    @MainActor func removeUnused(in context: ModelContext) {
        guard entries.contains(where: { $0.isHidden == true }), let letters = try? context.fetch(FetchDescriptor<Letter>()) else { return }
        removeUnused(besides: Set(letters.map(\.paperID)))
    }

    func removeUnused(besides used: Set<String>) {
        let unused = Set(entries.filter { $0.isHidden == true && !used.contains($0.id) }.map(\.id))
        guard !unused.isEmpty, (try? change { $0.removeAll { unused.contains($0.id) } }) != nil else { return }
        for id in unused {
            try? FileManager.default.removeItem(at: file(id))
            pictures.removeObject(forKey: id as NSString)
        }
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
