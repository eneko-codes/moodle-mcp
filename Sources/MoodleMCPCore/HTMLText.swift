import Foundation

public enum HTMLText {

    public static func plain(_ html: String) -> String {
        var text = html
        text = replace(#"(?is)<(script|style)\b.*?</\1>"#, in: text, with: "")
        text = replace(#"(?s)<!--.*?-->"#, in: text, with: "")
        text = replace(#"[ \t\r\n]+"#, in: text, with: " ")
        text = replace(
            #"(?is)<a\b[^>]*?\bhref\s*=\s*["']([^"']*)["'][^>]*>(.*?)</a>"#, in: text,
            with: "$2 ($1)")
        text = replace(#"(?i)<br\s*/?>"#, in: text, with: "\n")
        text = replace(#"(?i)<li\b[^>]*>"#, in: text, with: "\n- ")
        text = replace(#"(?i)</li>"#, in: text, with: "")
        text = replace(#"(?i)</(p|div|h[1-6]|tr|ul|ol|table|blockquote)>"#, in: text, with: "\n")
        text = replace(#"(?i)<(p|div|h[1-6]|tr|ul|ol|table|blockquote)\b[^>]*>"#, in: text, with: "\n")
        text = replace(#"(?i)</t[dh]>"#, in: text, with: "\t")
        text = replace(#"(?s)<[^>]+>"#, in: text, with: "")
        text = decodeEntities(text)
        text = replace(#"[ \t\x{00A0}]+\n"#, in: text, with: "\n")
        text = replace(#"\n[ \x{00A0}]+"#, in: text, with: "\n")
        text = replace(#"[ \x{00A0}]{2,}"#, in: text, with: " ")
        text = replace(#"\n{3,}"#, in: text, with: "\n\n")
        return Redaction.scrub(text.trimmingCharacters(in: .whitespacesAndNewlines))
    }

    static func decodeEntities(_ text: String) -> String {
        let named: [String: String] = [
            "amp": "&", "lt": "<", "gt": ">", "quot": "\"", "apos": "'", "nbsp": " ", "ndash": "–",
            "mdash": "—", "hellip": "…", "laquo": "«", "raquo": "»", "euro": "€", "iexcl": "¡",
            "iquest": "¿", "aacute": "á", "eacute": "é", "iacute": "í", "oacute": "ó", "uacute": "ú",
            "Aacute": "Á", "Eacute": "É", "Iacute": "Í", "Oacute": "Ó", "Uacute": "Ú", "ntilde": "ñ",
            "Ntilde": "Ñ", "uuml": "ü", "Uuml": "Ü", "ordm": "º", "ordf": "ª", "middot": "·",
            "rsquo": "’", "lsquo": "‘", "rdquo": "”", "ldquo": "“", "bull": "•", "copy": "©",
        ]
        guard let regex = try? NSRegularExpression(pattern: #"&(#x[0-9A-Fa-f]+|#[0-9]+|[A-Za-z]+);"#) else { return text }
        let source = text as NSString
        var result = ""
        var cursor = 0
        for match in regex.matches(in: text, range: NSRange(location: 0, length: source.length)) {
            result += source.substring(with: NSRange(location: cursor, length: match.range.location - cursor))
            let entity = source.substring(with: match.range(at: 1))
            var replacement: String?
            if entity.hasPrefix("#x") || entity.hasPrefix("#X") {
                replacement = UInt32(entity.dropFirst(2), radix: 16).flatMap(Unicode.Scalar.init).map { String(Character($0)) }
            } else if entity.hasPrefix("#") {
                replacement = UInt32(entity.dropFirst()).flatMap(Unicode.Scalar.init).map { String(Character($0)) }
            } else {
                replacement = named[entity]
            }
            result += replacement ?? source.substring(with: match.range)
            cursor = match.range.location + match.range.length
        }
        result += source.substring(from: cursor)
        return result
    }

    private static func replace(_ pattern: String, in text: String, with template: String) -> String {
        text.replacingOccurrences(of: pattern, with: template, options: .regularExpression)
    }
}

