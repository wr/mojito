import CoreGraphics
import Foundation
import Testing
@testable import Mojito

/// Choosing the caret rect from an app's `AXBoundsForRange` answers. The
/// fixtures are what TextEdit returned for a document holding `:::bees` with
/// the caret at the end (AX top-left coordinates).
@MainActor
struct CaretLocatorTests {

    private struct FakeText {
        var text: String
        var rects: [String: CGRect]

        func bounds(_ range: CFRange) -> CGRect? { rects["\(range.location),\(range.length)"] }
        func character(_ index: Int) -> String? {
            guard index >= 0, index < text.count else { return nil }
            return String(text[text.index(text.startIndex, offsetBy: index)])
        }
    }

    private func resolve(_ fake: FakeText, caret: Int, length: Int = 0) -> CGRect? {
        CaretLocator.resolveCaret(
            selection: CFRange(location: caret, length: length),
            bounds: fake.bounds,
            character: fake.character
        )
    }

    @Test func endOfTextAnchorsOnPrecedingGlyphNotZeroLengthRange() {
        let fake = FakeText(text: ":::bees", rects: [
            "7,0": CGRect(x: 475.0234375, y: 244, width: 0, height: 14),   // one line too high
            "6,1": CGRect(x: 469.0234375, y: 258, width: 6, height: 14),
        ])
        #expect(resolve(fake, caret: 7) == CGRect(x: 475.0234375, y: 258, width: 0, height: 14))
    }

    @Test func midTextUsesTheNextGlyph() {
        let next = CGRect(x: 449, y: 258, width: 6, height: 14)
        let fake = FakeText(text: ":::bees", rects: [
            "3,1": next,
            "2,1": CGRect(x: 443, y: 258, width: 6, height: 14),
        ])
        #expect(resolve(fake, caret: 3) == next)
    }

    @Test func caretAfterLineBreakDoesNotJumpToPreviousLine() {
        let zeroLength = CGRect(x: 439, y: 272, width: 0, height: 14)
        let fake = FakeText(text: "hi\n", rects: [
            "3,0": zeroLength,
            "2,1": CGRect(x: 451, y: 258, width: 4, height: 14),   // the newline, on line 1
        ])
        #expect(resolve(fake, caret: 3) == zeroLength)
    }

    /// Chrome's answers for a textarea holding "ab\ncd" with the caret after
    /// "ab": the line break's rect sits at the start of the next line.
    @Test func caretBeforeLineBreakStaysOnItsLine() {
        let fake = FakeText(text: "ab\ncd", rects: [
            "2,1": CGRect(x: 65, y: 254, width: 0, height: 18),
            "1,1": CGRect(x: 74, y: 235, width: 8, height: 19),
            "2,0": CGRect(x: 82, y: 235, width: 0, height: 19),
        ])
        #expect(resolve(fake, caret: 2) == CGRect(x: 82, y: 235, width: 0, height: 19))
    }

    @Test func unreadablePrecedingCharacterFallsBackToZeroLengthRange() {
        let zeroLength = CGRect(x: 475, y: 244, width: 0, height: 14)
        let fake = FakeText(text: "", rects: [
            "7,0": zeroLength,
            "6,1": CGRect(x: 469, y: 258, width: 6, height: 14),
        ])
        #expect(resolve(fake, caret: 7) == zeroLength)
    }

    @Test func emptyFieldUsesZeroLengthRange() {
        let zeroLength = CGRect(x: 439, y: 258, width: 0, height: 14)
        let fake = FakeText(text: "", rects: ["0,0": zeroLength])
        #expect(resolve(fake, caret: 0) == zeroLength)
    }

    @Test func selectionMeasuresTheSelectedRange() {
        let selected = CGRect(x: 443, y: 258, width: 18, height: 14)
        let fake = FakeText(text: ":::bees", rects: ["2,3": selected])
        #expect(resolve(fake, caret: 2, length: 3) == selected)
    }
}
