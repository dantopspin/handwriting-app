import Foundation
import SwiftData
import Testing
import UIKit
@testable import Escritoire

@MainActor struct PaperStoreTests {
    let folder = URL.temporaryDirectory.appending(path: UUID().uuidString)
    var list: URL { folder.appending(path: "papers.json") }

    private func photo(_ color: UIColor) throws -> Data {
        let size = CGSize(width: 300, height: 400)
        return try #require(UIGraphicsImageRenderer(size: size).image { color.setFill(); $0.fill(CGRect(origin: .zero, size: size)) }.jpegData(compressionQuality: 0.9))
    }

    private func three() async throws -> OwnPapers {
        let papers = OwnPapers(folder: folder)
        for color in [UIColor.white, .yellow, .cyan] { _ = try await papers.add(photo(color), isCut: true) }
        #expect(papers.all.count == 3)
        return papers
    }

    @Test func aDeletedPaperStaysForItsLetters() async throws {
        let papers = try await three(), one = papers.all[1]
        papers.delete(one.id)
        #expect(papers.all.count == 2 && papers.named(one.id) == one)
        // Also after a new start, while a letter is written on it.
        let again = OwnPapers(folder: folder)
        again.removeUnused(besides: [one.id])
        #expect(again.all.count == 2 && again.named(one.id) == one && again.picture(one.id) != nil)
        // And then it goes, with its picture, and no other does.
        again.removeUnused(besides: [])
        #expect(again.named(one.id) == nil && again.picture(one.id) == nil)
        #expect(again.all.count == 2 && again.all.allSatisfy { again.picture($0.id) != nil })
    }

    @Test func aDamagedListLosesNoPaper() async throws {
        let before = Set(try await three().all.map(\.id))
        try Data("[ damaged".utf8).write(to: list)
        let papers = OwnPapers(folder: folder)
        #expect(Set(papers.all.map(\.id)) == before)
        let new = try await papers.add(photo(.green), isCut: true)
        #expect(Set(OwnPapers(folder: folder).all.map(\.id)) == before.union([new.id]))
        #expect(try FileManager.default.contentsOfDirectory(atPath: folder.path).contains { $0.hasPrefix("papers-damaged") })
    }

    @Test func aListThatCannotBeReadIsLeftAlone() async throws {
        _ = try await three()
        let data = try Data(contentsOf: list)
        try FileManager.default.setAttributes([.posixPermissions: 0], ofItemAtPath: list.path)
        let papers = OwnPapers(folder: folder)
        await #expect(throws: (any Error).self) { try await papers.add(photo(.green), isCut: true) }
        try FileManager.default.setAttributes([.posixPermissions: 0o600], ofItemAtPath: list.path)
        #expect(try Data(contentsOf: list) == data)
        // Nothing is left of the one that was not added.
        #expect(try FileManager.default.contentsOfDirectory(atPath: folder.path).count { $0.hasSuffix(".jpg") } == 3)
        #expect(papers.all.count == 3)
    }

    /// Lists from before papers could be hidden.
    @Test func anOldListOpens() throws {
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        try Data(#"[{"id":"own-1","name":"Mine","top":"FFFFFF","bottom":"EEEEEE"}]"#.utf8).write(to: list)
        #expect(OwnPapers(folder: folder).all.map(\.name) == ["Mine"])
    }

    @Test func aLetterKeepsItsPageSize() throws {
        let context = ModelContext(try ModelContainer(for: Letter.self, configurations: ModelConfiguration(isStoredInMemoryOnly: true)))
        let new = Letter(occasion: .everyday, hand: .easy, handVersion: "", text: "Hello")
        #expect(new.sizeName == PageSize.usual.rawValue)
        let card = Letter(occasion: .everyday, hand: .easy, handVersion: "", text: "Hello")
        card.size = .card
        context.insert(new)
        context.insert(card)
        try context.save()
        Letter.keepSizes(in: context)
        #expect(new.size == .usual && card.size == .card)
    }
}
