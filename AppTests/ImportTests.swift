import Foundation
import PDFKit
import Testing
import UIKit
@testable import Escritoire

private func line(_ text: String, x: Double = 0, y: Double, width: Double = 100, height: Double = 12) -> TextImport.Line {
    TextImport.Line(text: text, box: CGRect(x: x, y: y, width: width, height: height))
}

private final class Here {}
private func file(_ name: String) throws -> URL { try #require(Bundle(for: Here.self).url(forResource: name, withExtension: nil)) }
private func words(_ url: URL) async throws -> String { try await TextImport.read(url).contents.map { PagePart(content: $0).plain }.joined(separator: "\n") }

private func save(_ data: Data, as ending: String) throws -> URL {
    let url = URL.temporaryDirectory.appending(path: UUID().uuidString + "." + ending)
    try data.write(to: url)
    return url
}

/// A page with words at these places.
private func pdf(_ places: [(String, CGPoint)], locked: Bool = false) -> Data {
    let format = UIGraphicsPDFRendererFormat()
    if locked { format.documentInfo = [kCGPDFContextUserPassword as String: "secret", kCGPDFContextOwnerPassword as String: "secret"] }
    return UIGraphicsPDFRenderer(bounds: CGRect(x: 0, y: 0, width: 595, height: 842), format: format).pdfData { page in
        page.beginPage()
        for (text, place) in places { text.draw(at: place, withAttributes: [.font: UIFont.systemFont(ofSize: 14)]) }
    }
}

/// Words that all stand at the same height stopped the app.
@Test func linesAtTheSameHeight() {
    #expect(TextImport.paragraphs([]) == "")
    #expect(TextImport.paragraphs([line("Name", y: 0)]) == "Name")
    #expect(TextImport.paragraphs([line("Name", y: 0), line("Date", x: 200, y: 0)]) == "Name Date")
    #expect(TextImport.paragraphs([line("low", y: 50), line("high", x: 200, y: 0)]).contains("high"))
}

@Test func boxesWithoutASizeAreNoProblem() {
    let odd: [CGRect] = [.null, .infinite, .zero, CGRect(x: Double.nan, y: 0, width: 1, height: 1)]
    for a in odd {
        for b in odd {
            let lines = [TextImport.Line(text: "a", box: a), TextImport.Line(text: "b", box: b), line("c", y: 20)]
            #expect(TextImport.paragraphs(TextImport.inColumns(lines)).contains("c"))
        }
    }
}

@Test func leftColumnComesFirst() {
    let lines = (0..<4).flatMap { [line("left\($0)", y: Double($0) * 15), line("right\($0)", x: 300, y: Double($0) * 15)] }
    let text = TextImport.paragraphs(TextImport.inColumns(lines))
    #expect(text.firstRange(of: "left3")!.lowerBound < text.firstRange(of: "right0")!.lowerBound)
}

@Test func pdfWithOneRow() async throws {
    let text = try await words(save(pdf([("Name", CGPoint(x: 50, y: 50)), ("Date", CGPoint(x: 400, y: 50))]), as: "pdf"))
    #expect(text.contains("Name") && text.contains("Date"))
}

@Test func scannedPdf() async throws {
    let picture = UIGraphicsImageRenderer(size: CGSize(width: 1190, height: 1684)).image { page in
        UIColor.white.setFill(); page.fill(CGRect(x: 0, y: 0, width: 1190, height: 1684))
        "Thank you for coming".draw(at: CGPoint(x: 120, y: 200), withAttributes: [.font: UIFont.systemFont(ofSize: 60)])
    }
    let data = UIGraphicsPDFRenderer(bounds: CGRect(x: 0, y: 0, width: 595, height: 842)).pdfData { page in page.beginPage(); picture.draw(in: page.pdfContextBounds) }
    #expect(try await words(save(data, as: "pdf")).contains("Thank you for coming"))
}

@Test func lockedAndEmptyAndBroken() async throws {
    await #expect(throws: TextImport.Problem.locked) { try await words(save(pdf([("Hi", .zero)], locked: true), as: "pdf")) }
    await #expect(throws: TextImport.Problem.empty) { try await words(save(Data(" \n".utf8), as: "txt")) }
    for ending in ["pdf", "doc", "docx", "xls", "xlsx", "ppt", "pptx", "odt", "pages", "epub"] {
        await #expect(throws: TextImport.Problem.self) { try await words(save(Data("not what it says".utf8), as: ending)) }
    }
}

@Test(arguments: ["letter.doc", "list.docx", "sheet.ods", "list.odt", "slides.ppt", "slides.pptx", "letter.rtf", "sheet.xls", "sheet.xlsx", "book.epub"])
func everyKindOfFile(_ name: String) async throws {
    #expect(try await !words(file(name)).isEmpty)
}

/// Found by damaging good files at random: the first two stopped the app, and the last one kept it busy for half a minute.
@Test(.timeLimit(.minutes(1)), arguments: ["damaged-repeat.ods", "damaged-column.xlsx", "damaged-circle.doc"])
func damagedFiles(_ name: String) async throws {
    _ = try? await words(file(name))
}
