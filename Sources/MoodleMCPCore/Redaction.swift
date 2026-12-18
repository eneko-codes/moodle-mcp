import Foundation

public enum Redaction {

    public static let droppedKeys: Set<String> = ["userprivateaccesskey", "token", "privatetoken", "wstoken"]

    public static func scrub(_ text: String, token: String? = nil) -> String {
        var result = text
        if let token, token.count >= 8 {
            result = result.replacingOccurrences(of: token, with: "[redacted]")
        }
        let separator = #"(?:&amp;|[?&#]|%3F|%26)"#
        let parameter = #"(?:ws)?token(?:=|%3D)[^&#%\\\s"'<>()]*"#
        result = result.replacingOccurrences(
            of: "(\(separator))\(parameter)(?:&amp;|&|%26)", with: "$1",
            options: [.regularExpression, .caseInsensitive])
        result = result.replacingOccurrences(
            of: separator + parameter, with: "", options: [.regularExpression, .caseInsensitive])
        result = result.replacingOccurrences(
            of: #""?userprivateaccesskey"?\s*[:=]\s*"?[A-Za-z0-9]*"?"#, with: "",
            options: [.regularExpression, .caseInsensitive])
        return result
    }

    public static func stripToken(from url: String) -> String {
        guard var components = URLComponents(string: url) else { return scrub(url) }
        components.queryItems = components.queryItems?.filter {
            !["token", "wstoken"].contains($0.name.lowercased())
        }
        if components.queryItems?.isEmpty == true { components.queryItems = nil }
        return components.string ?? scrub(url)
    }

    static func dropSecrets(_ value: Any) -> Any {
        if let object = value as? [String: Any] {
            var cleaned: [String: Any] = [:]
            for (key, inner) in object where !droppedKeys.contains(key.lowercased()) {
                cleaned[key] = dropSecrets(inner)
            }
            return cleaned
        }
        if let array = value as? [Any] { return array.map(dropSecrets) }
        return value
    }
}
