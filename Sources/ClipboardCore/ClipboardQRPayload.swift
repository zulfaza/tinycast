import Foundation

public struct ClipboardQRPayload: Codable, Hashable, Sendable {
    public static let maximumCount = 32
    public static let maximumBytes = 8_192
    public let value: String
    public let isURL: Bool

    public init(value: String) {
        self.init(value: value, isURL: URL(string: value)?.scheme?.isEmpty == false)
    }

    public init(value: String, isURL: Bool) {
        self.value = value
        self.isURL = isURL
    }
}
