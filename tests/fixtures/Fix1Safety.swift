import Foundation

@main struct SafetyTests {
    static func main() throws {
        let safety = try FileChatSafety(requested: "홍길동")
        var actions = 0
        for (actual, target, same, front) in [("다른 오픈채팅방", "홍길동", true, true), ("홍길동", "다른 방", true, true), ("홍길동", "홍길동", false, true), ("홍길동", "홍길동", true, false), ("", "홍길동", true, true)] {
            do {
                try safety.perform(actualTitle: actual, targetTitle: target, sameWindow: same, appIsFrontmost: front) { actions += 1 }
                fatalError("unsafe action permitted")
            } catch {
                precondition(actions == 0)
                precondition(String(describing: error).contains("요청한 방"))
                precondition(String(describing: error).contains("실제 열린 방"))
            }
        }
        try safety.perform(actualTitle: "홍길동", targetTitle: "홍길동", sameWindow: true, appIsFrontmost: true) { actions += 1 }
        precondition(actions == 1)
        let selfChat = try FileChatSafety(requested: "나와의 채팅, 홍길동")
        precondition(selfChat.accepts(title: "홍길동"))
        precondition(selfChat.accepts(title: "나와의 채팅, 홍길동"))
        precondition(!selfChat.accepts(title: "나와의 채팅"))
        precondition(!safety.accepts(title: "홍길동의 방"))
        precondition(!safety.accepts(title: " 홍길동"))
        do { _ = try FileChatSafety(requested: "나와의 채팅, 홍길동, 다른사람"); fatalError("ambiguous") } catch {}
        print("Safety behavior: 12 checks passed")
    }
}
