import Foundation
import Testing

@testable import Tinycast

@MainActor
struct CustomThemeTests {
    @Test func shippedDefaultsRoundTripWithSeparateAppearances() throws {
        let decoded = try CustomThemeDocument.decode(CustomThemeDocument(theme: .defaults).encoded())
        #expect(decoded == .defaults)
        #expect(decoded.light != decoded.dark)
        #expect(decoded.light.panelBackground.alpha == 0.55)
        #expect(decoded.dark.panelBackground.alpha == 0.40)
        #expect(decoded.light.primaryText.red == 0)
        #expect(decoded.dark.primaryText.red == 1)
    }

    @Test func shippedDefaultsUseGreenSuccessAndRedDestructive() throws {
        let success = try #require(ThemeColor(red: 0, green: 1, blue: 0))
        let destructive = try #require(ThemeColor(red: 1, green: 0, blue: 0))
        let theme = CustomTheme.defaults
        #expect(theme.light.support.success == success)
        #expect(theme.dark.support.success == success)
        #expect(theme.light.support.destructive == destructive)
        #expect(theme.dark.support.destructive == destructive)
    }

    @Test(arguments: [
        (-0.1, 0.0, 0.0, 1.0), (0.0, 0.0, 1.1, 1.0), (0.0, 0.0, 0.0, Double.infinity)
    ])
    func outOfRangeColorComponentsAreRejected(
        _ red: Double, _ green: Double, _ blue: Double, _ alpha: Double
    ) {
        #expect(ThemeColor(red: red, green: green, blue: blue, alpha: alpha) == nil)
    }

    @Test func anEncodedDocumentWithAnotherFormatIsRejected() throws {
        let encoded = try CustomThemeDocument(theme: .defaults).encoded()
        let renamed = String(decoding: encoded, as: UTF8.self)
            .replacingOccurrences(of: "tinycast-theme", with: "other")
        #expect(throws: CustomThemeFileError.invalidFormat) {
            try CustomThemeDocument.decode(Data(renamed.utf8))
        }
    }

    @Test func anUnknownFormatReportsInvalidFormat() {
        #expect(throws: CustomThemeFileError.invalidFormat) {
            try CustomThemeDocument.decode(Data(#"{"format":"other","version":1}"#.utf8))
        }
    }

    @Test func gradientNormalizesItsAngleAndAdjustsAlpha() throws {
        let dark = CustomTheme.defaults.dark
        let gradient = try #require(
            ThemeGradient(first: dark.panelBackground, second: dark.primaryText, angle: -45))
        #expect(gradient.angle == 315)
        #expect(gradient.adjustingAlpha { $0 * 0.5 }.first.alpha == 0.2)
    }

    @Test func previewActivatesAndPersistsTheTheme() throws {
        let scratch = try ScratchDefaults("custom-theme")
        let store = CustomThemeStore(defaults: scratch.defaults)
        var edited = CustomTheme.defaults
        edited.name = "Edited"
        try store.preview(edited)
        #expect(store.theme == edited)
        #expect(scratch.defaults.data(forKey: CustomThemeStorage.userDefaultsKey) != nil)
        #expect(CustomThemeStore(defaults: scratch.defaults).theme == edited)
    }

    @Test func anInvalidImportLeavesTheActiveTheme() throws {
        let scratch = try ScratchDefaults("custom-theme")
        let store = CustomThemeStore(defaults: scratch.defaults)
        var edited = CustomTheme.defaults
        edited.name = "Edited"
        try store.preview(edited)
        #expect(throws: (any Error).self) {
            try store.importTheme(from: Data(#"{"format":"other"}"#.utf8))
        }
        #expect(store.theme == edited)
    }

    @Test func resetClearsTheThemeAndRestoresTheDefaults() throws {
        let scratch = try ScratchDefaults("custom-theme")
        let store = CustomThemeStore(defaults: scratch.defaults)
        var edited = CustomTheme.defaults
        edited.name = "Edited"
        try store.preview(edited)
        store.reset()
        #expect(store.theme == nil)
        #expect(store.editableTheme == .defaults)
        #expect(scratch.defaults.data(forKey: CustomThemeStorage.userDefaultsKey) == nil)
    }
}
