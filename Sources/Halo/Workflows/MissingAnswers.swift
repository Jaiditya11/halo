import Foundation

/// A question on a job's form that neither the profile nor the writer could answer.
struct MissingQuestion: Identifiable, Equatable {
    var question: String
    var options: [String] = []
    var limit: Int?
    var id: String { question }
}

/// What a job's form still needs from the user, worked out from the job folder's own files.
enum MissingAnswers {
    static func load(_ folder: URL) -> [MissingQuestion] {
        let answered = Set(rows(folder, "answers.json").filter { !text($0["answer"]).isEmpty }.map { key(text($0["question"])) })
        var seen = answered
        return rows(folder, "questions.json").compactMap { row in
            let question = text(row["question"])
            guard !question.isEmpty, row["required"] as? Bool == true || row["asked"] as? Bool == true,
                  row["type"] as? String != "file", !isTheUsersToFill(question), seen.insert(key(question)).inserted else { return nil }
            return MissingQuestion(question: question, options: (row["options"] as? [Any] ?? []).map(text).filter { !$0.isEmpty },
                                   limit: row["limit"] as? Int)
        }
    }

    /// Adds the user's answers to answers.json, marked as theirs.
    static func save(_ answers: [(question: MissingQuestion, answer: String)], in folder: URL) throws {
        let new = Set(answers.map { key($0.question.question) })
        var all = rows(folder, "answers.json").filter { !new.contains(key(text($0["question"]))) }
        for (question, answer) in answers {
            var row: [String: Any] = ["question": question.question, "answer": answer, "required": true, "by": "user"]
            row["limit"] = question.limit
            all.append(row)
        }
        try write(all, folder, "answers.json")
    }

    /// Questions the filler met on the form that the checker hadn't listed.
    static func note(_ questions: [String], in folder: URL) throws {
        var all = rows(folder, "questions.json")
        for question in questions.map(text) where !question.isEmpty {
            if let index = all.firstIndex(where: { key(text($0["question"])) == key(question) }) {
                all[index]["asked"] = true
            } else {
                all.append(["question": question, "type": "text", "asked": true])
            }
        }
        try write(all, folder, "questions.json")
    }

    /// Consent, uploads and secrets are done on the page itself, never typed into Halo.
    static func isTheUsersToFill(_ question: String) -> Bool {
        let pattern = #"^(please )?(upload |attach |add )?(your |a )?(resume|résumé|cv)\b|\b(consent|i agree|agree to|privacy policy|terms (and|&) conditions|password|otp|captcha|date of birth|dob|aadhaar|passport number|pan (number|card)|ssn|social security|bank account)\b"#
        return question.range(of: pattern, options: [.regularExpression, .caseInsensitive]) != nil
    }

    private static func key(_ question: String) -> String {
        question.lowercased()
            .replacingOccurrences(of: #"[*:?.✱]+|\(?(required|optional)\)?\s*$"#, with: "", options: .regularExpression)
            .split(whereSeparator: \.isWhitespace).joined(separator: " ")
    }

    private static func text(_ value: Any?) -> String {
        guard let value, !(value is NSNull) else { return "" }
        return "\(value)".trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private static func rows(_ folder: URL, _ name: String) -> [[String: Any]] {
        guard let data = try? Data(contentsOf: folder.appendingPathComponent(name)) else { return [] }
        return (try? JSONSerialization.jsonObject(with: data)) as? [[String: Any]] ?? []
    }

    private static func write(_ rows: [[String: Any]], _ folder: URL, _ name: String) throws {
        let data = try JSONSerialization.data(withJSONObject: rows, options: [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes])
        try data.write(to: folder.appendingPathComponent(name), options: .atomic)
    }
}
