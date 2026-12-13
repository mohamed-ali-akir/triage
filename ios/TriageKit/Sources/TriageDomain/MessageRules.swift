import Foundation

/// The rules of a message, the same as on the server: checked before sending, so that a mistake
/// is shown at once and costs no request.
public enum MessageRules {
    public static let minimumLength = 2
    public static let maximumLength = 5_000

    /// The text to send, trimmed like Laravel trims every input.
    ///
    /// The length is counted in Unicode code points, as PHP counts it (`mb_strlen`): a character
    /// such as "👍🏽" counts as two on both sides.
    public static func normalized(_ body: String) throws -> String {
        let text = body.trimmingCharacters(in: .whitespacesAndNewlines)
        let length = text.unicodeScalars.count

        if length < minimumLength {
            throw TriageError.rejected(.messageTooShort(minimum: minimumLength))
        }

        if length > maximumLength {
            throw TriageError.rejected(.messageTooLong(maximum: maximumLength))
        }

        return text
    }
}
