import Foundation

// MARK: - Data + Base64URL

extension Data {
    /// Decodes unpadded base64url (RFC 4648 §5) text.
    ///
    /// - Parameter base64URLEncodedUnpadded: The base64url text, without `=` padding.
    ///
    init?(base64URLEncodedUnpadded string: String) {
        var base64 = string
            .replacingOccurrences(of: "-", with: "+")
            .replacingOccurrences(of: "_", with: "/")
        let remainder = base64.count % 4
        if remainder == 1 { return nil }
        if remainder > 0 {
            base64 += String(repeating: "=", count: 4 - remainder)
        }
        self.init(base64Encoded: base64)
    }
}
