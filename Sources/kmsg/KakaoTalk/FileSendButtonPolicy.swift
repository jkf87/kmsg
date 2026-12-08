import Foundation

/// Titles accepted only after the caller has restricted the search to an AXSheet.
struct FileSendButtonPolicy {
    enum Label: Equatable { case plain, counted(Int), unrelated }

    static func label(_ title: String) -> Label {
        if title == "전송" || title == "Send" { return .plain }
        for pattern in ["^([0-9]+)개 전송$", "^Send ([0-9]+)(?:\\b|$)"] {
            guard let regex = try? NSRegularExpression(pattern: pattern),
                  let match = regex.firstMatch(in: title, range: NSRange(title.startIndex..., in: title)),
                  let range = Range(match.range(at: 1), in: title) else { continue }
            // Overflow and zero are never valid attachment counts.
            return .counted(Int(title[range]) ?? 0)
        }
        return .unrelated
    }

    static func accepts(_ title: String, expectedCount: Int) throws -> Bool {
        guard expectedCount > 0 else { throw Failure(message: "Expected file count must be positive") }
        switch label(title) {
        case .unrelated: return false
        case .plain:
            guard expectedCount == 1 else {
                throw Failure(message: "Multiple files require a numbered send button to verify the count")
            }
            return true
        case .counted(let count):
            guard count > 0, count == expectedCount else {
                throw Failure(message: "File count mismatch: expected \(expectedCount), confirmation button '\(title)'")
            }
            return true
        }
    }

    struct Failure: Error, CustomStringConvertible {
        let message: String
        var description: String { message }
    }
}
