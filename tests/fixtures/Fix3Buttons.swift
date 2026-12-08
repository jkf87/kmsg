import Foundation

@main struct Fix3ButtonTests {
    static func main() throws {
        for (title, count) in [("전송", 1), ("Send", 1), ("1개 전송", 1), ("2개 전송", 2), ("Send 3 files", 3)] {
            let accepted = try FileSendButtonPolicy.accepts(title, expectedCount: count)
            precondition(accepted)
        }
        for (title, count) in [("3개 전송", 2), ("Send 3 files", 2), ("전송", 2), ("0개 전송", 1)] {
            var clicks = 0
            do {
                if try FileSendButtonPolicy.accepts(title, expectedCount: count) { clicks += 1 }
                fatalError("mismatch accepted")
            } catch { precondition(clicks == 0) }
        }
        for title in ["취소", "다시 전송", "1개 전송 취소"] {
            let accepted = try FileSendButtonPolicy.accepts(title, expectedCount: 1)
            precondition(!accepted)
        }
        print("FIX 3 button cases: 12 passed")
    }
}
