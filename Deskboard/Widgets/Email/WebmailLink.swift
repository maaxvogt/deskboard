import Foundation

/// Deep link into an Open-Xchange webmail (IONOS, 1&1, Strato and most other
/// hosters run it) for one INBOX message, addressed by its IMAP UID:
///
///     <base>/appsuite/#!!&app=io.ox/mail&folder=default0/INBOX&id=default0/INBOX.<uid>
///
/// The base is whatever the user pasted from their browser, so a trailing
/// slash, an `/appsuite` suffix and a leftover `#…` fragment are all trimmed
/// off. Without a UID the link would open an arbitrary message, so it is
/// dropped instead.
enum WebmailLink {
    static func url(base: String, uid: Int) -> URL? {
        let root = normalized(base)
        guard !root.isEmpty, uid > 0 else { return nil }
        let folder = "default0/INBOX".addingPercentEncoding(withAllowedCharacters: .alphanumerics) ?? ""
        return URL(string: "\(root)/appsuite/#!!&app=io.ox/mail&folder=\(folder)&id=\(folder).\(uid)")
    }

    static func normalized(_ base: String) -> String {
        var value = base.trimmingCharacters(in: .whitespaces)
        if let hash = value.firstIndex(of: "#") { value = String(value[value.startIndex..<hash]) }
        while value.hasSuffix("/") { value.removeLast() }
        if value.lowercased().hasSuffix("/appsuite") { value.removeLast("/appsuite".count) }
        guard !value.isEmpty else { return "" }
        if !value.lowercased().hasPrefix("http") { value = "https://" + value }
        return value
    }
}
