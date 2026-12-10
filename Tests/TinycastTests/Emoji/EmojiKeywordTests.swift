import Foundation
import Testing

@testable import Tinycast

@MainActor
struct EmojiKeywordTests {
    private let scratch: ScratchDirectory
    private let frequent: FrequentEmojiStore

    init() throws {
        scratch = try ScratchDirectory("emoji-keyword")
        frequent = FrequentEmojiStore(fileURL: scratch.url.appending(path: "frequency.json"))
    }

    @Test func aValidKeywordIsNormalized() throws {
        let keyword = try #require(EmojiKeyword(glyph: "A", value: "festivity"))
        #expect(keyword.value == "festivity")
    }

    @Test(arguments: ["", "one,two"])
    func anEmptyOrCommaKeywordIsRejected(_ value: String) {
        #expect(EmojiKeyword(glyph: "A", value: value) == nil)
    }

    @Test func aCustomKeywordFindsItsGlyphAndEveryTermStaysRequired() async throws {
        let index = EmojiIndex()
        await index.load("A|party popper|ac|0|celebration\nB|birthday cake|fd|0|cake")
        let party = try #require(EmojiKeyword(glyph: "A", value: "festivity"))
        #expect(index.search("fest", frequent: frequent, customKeywords: [party]).first?.glyph == "A")
        #expect(index.search("festivity cake", frequent: frequent, customKeywords: [party]).isEmpty)
    }

    @Test func theStoreDeduplicatesRoundTripsAndRemoves() throws {
        let file = scratch.url.appending(path: "keywords.json")
        let store = EmojiKeywordStore(fileURL: file)
        #expect(store.add(glyph: "A", keyword: "celebration"))
        #expect(!store.add(glyph: "A", keyword: " celebration "))
        let expected = try #require(EmojiKeyword(glyph: "A", value: "celebration"))
        #expect(store.records == [expected])
        #expect(EmojiKeywordStore(fileURL: file).records == store.records)
        #expect(store.remove(expected))
        #expect(store.records.isEmpty)
    }
}
