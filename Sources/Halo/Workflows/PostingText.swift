import CryptoKit
import Foundation

/// The description of a job, read straight from its public posting. No Claude, so it costs no tokens.
enum PostingText {
    /// Nil when the site doesn't offer it in a readable form. Found texts are kept on disk.
    static func load(_ job: Job) async -> String? {
        guard RunPolicy.isFetchable(job.url), let url = URL(string: job.url) else { return nil }
        let name = SHA256.hash(data: Data(job.url.utf8)).map { String(format: "%02x", $0) }.joined()
        let saved = WorkflowPaths.descriptions.appendingPathComponent(name + ".txt")
        if let text = try? String(contentsOf: saved, encoding: .utf8) { return text }

        let html = isHimalayas(url) ? await himalayas(url, role: job.role) : await page(url)
        guard let text = html.map(plain), !text.isEmpty else { return nil }
        try? FileManager.default.createDirectory(at: WorkflowPaths.descriptions, withIntermediateDirectories: true)
        try? Data(text.utf8).write(to: saved, options: .atomic)
        return text
    }

    private static func isHimalayas(_ url: URL) -> Bool { url.host == "himalayas.app" || url.host == "www.himalayas.app" }

    /// Himalayas' pages refuse automated reads; its public job API is meant for them.
    private static func himalayas(_ url: URL, role: String) async -> String? {
        let parts = url.pathComponents // "/", "companies", <company>, "jobs", <job>
        guard parts.count >= 5, parts[1] == "companies", parts[3] == "jobs",
              var search = URLComponents(string: "https://himalayas.app/jobs/api/search") else { return nil }
        search.queryItems = [.init(name: "q", value: role), .init(name: "company", value: parts[2])]
        guard let api = search.url, let data = await get(api),
              let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let jobs = json["jobs"] as? [[String: Any]] else { return nil }
        let match = jobs.first { ($0["applicationLink"] as? String).flatMap(URL.init(string:))?.path == url.path }
        return match?["description"] as? String
    }

    private static func page(_ url: URL) async -> String? {
        guard let data = await get(url) else { return nil }
        return structuredDescription(String(decoding: data, as: UTF8.self))
    }

    private static func get(_ url: URL) async -> Data? {
        var request = URLRequest(url: url, timeoutInterval: 15)
        request.setValue("Halo", forHTTPHeaderField: "User-Agent")
        guard let (data, response) = try? await URLSession.shared.data(for: request),
              (response as? HTTPURLResponse)?.statusCode == 200, data.count < 8_000_000 else { return nil }
        return data
    }

    /// Job sites describe a posting to search engines as a schema.org JobPosting.
    static func structuredDescription(_ html: String) -> String? {
        guard let regex = try? NSRegularExpression(pattern: #"<script[^>]*application/ld\+json[^>]*>(.*?)</script>"#,
                                                   options: [.dotMatchesLineSeparators, .caseInsensitive]) else { return nil }
        for match in regex.matches(in: html, range: NSRange(html.startIndex..., in: html)) {
            guard let range = Range(match.range(at: 1), in: html),
                  let json = try? JSONSerialization.jsonObject(with: Data(html[range].utf8)) else { continue }
            let top = json as? [[String: Any]] ?? (json as? [String: Any]).map { [$0] } ?? []
            for item in top + top.flatMap({ $0["@graph"] as? [[String: Any]] ?? [] }) {
                let types = item["@type"] as? [String] ?? [item["@type"] as? String ?? ""]
                if types.contains("JobPosting"), let text = item["description"] as? String, !text.isEmpty { return text }
            }
        }
        return nil
    }

    /// Readable text from a description's HTML: paragraphs and bullets are kept, everything else goes.
    static func plain(_ html: String) -> String {
        var text = html
        // Some sites escape the markup once more.
        if !text.contains("<"), text.contains("&lt;") { text = unescape(text) }
        func replace(_ pattern: String, _ with: String) {
            text = text.replacingOccurrences(of: pattern, with: with, options: [.regularExpression, .caseInsensitive])
        }
        if text.range(of: #"</?(p|br|li|ul|ol|div|h[1-6])\b"#, options: [.regularExpression, .caseInsensitive]) != nil {
            replace(#"\s+"#, " ")
        }
        replace(#"<(script|style)\b.*?</\1>"#, "")
        replace(#"<li\b[^>]*>(\s*<p\b[^>]*>)?"#, "\n• ")
        replace(#"<br\s*/?>|</(ul|ol|div|tr)>"#, "\n")
        replace(#"</?p\b[^>]*>|<h[1-6]\b[^>]*>|</h[1-6]>"#, "\n\n")
        replace(#"<[^>]+>"#, "")
        text = unescape(text)
        replace(#"[ \t\x{00A0}]+"#, " ")
        replace(#" ?\n ?"#, "\n")
        replace(#"\n+(?=• )"#, "\n")
        replace(#"\n{3,}"#, "\n\n")
        return text.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private static func unescape(_ text: String) -> String {
        var out = text
        let names = ["lt": "<", "gt": ">", "quot": "\"", "apos": "'", "nbsp": " ", "ndash": "–", "mdash": "—",
                     "rsquo": "’", "lsquo": "‘", "ldquo": "“", "rdquo": "”", "bull": "•", "hellip": "…"]
        for (name, value) in names { out = out.replacingOccurrences(of: "&\(name);", with: value) }
        while let range = out.range(of: #"&#(x[0-9a-fA-F]{1,6}|[0-9]{1,7});"#, options: .regularExpression) {
            let code = out[range].dropFirst(2).dropLast()
            let value = code.hasPrefix("x") ? UInt32(code.dropFirst(), radix: 16) : UInt32(code)
            out.replaceSubrange(range, with: value.flatMap(Unicode.Scalar.init).map { String(Character($0)) } ?? "")
        }
        return out.replacingOccurrences(of: "&amp;", with: "&")
    }
}
