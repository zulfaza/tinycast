import Foundation
import Testing

@testable import Tinycast

struct EmojiInlineCompletionTests {
    struct Match: Sendable, CustomTestStringConvertible {
        let text: String
        let caret: Int
        let query: String
        let range: NSRange
        var testDescription: String { "\(text) @\(caret)" }
    }

    @Test(arguments: [
        Match(text: "hello :wave", caret: 11, query: "wave", range: NSRange(location: 6, length: 5)),
        Match(text: "😀 :wave", caret: 8, query: "wave", range: NSRange(location: 3, length: 5)),
        Match(text: "say :+1:", caret: 8, query: "+1", range: NSRange(location: 4, length: 4)),
        Match(text: "😀 say :+1:", caret: 11, query: "+1", range: NSRange(location: 7, length: 4)),
        Match(text: "say :wave later", caret: 9, query: "wave", range: NSRange(location: 4, length: 5))
    ])
    func aColonTokenBeforeTheCaretIsFoundInUTF16(_ match: Match) throws {
        let token = try #require(
            EmojiCompletionToken.precedingCaret(in: match.text, caretUTF16Offset: match.caret))
        #expect(token.query == match.query)
        #expect(token.replacementRange == match.range)
    }

    @Test func replacingAMidCaretTokenKeepsTheTextAfterIt() throws {
        let text = "say :wave later"
        let token = try #require(EmojiCompletionToken.precedingCaret(in: text, caretUTF16Offset: 9))
        let replaced = (text as NSString).replacingCharacters(in: token.replacementRange, with: "👋")
        #expect(replaced == "say 👋 later")
    }

    @Test(arguments: [
        ("http://wave", 11), ("😀 :wave", 1), ("word:wave", 9), ("say :", 5)
    ])
    func noTokenWithoutABoundaryAQueryOrAWholeCharacter(_ text: String, _ caret: Int) {
        #expect(EmojiCompletionToken.precedingCaret(in: text, caretUTF16Offset: caret) == nil)
    }

    @Test func anActiveSelectionIsNeverReplaced() {
        #expect(
            EmojiCompletionToken.precedingCaret(in: "say :wave", caretUTF16Offset: 9, selectedLength: 1)
                == nil)
    }
}
