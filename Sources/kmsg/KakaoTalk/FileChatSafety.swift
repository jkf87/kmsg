import Foundation

/// Deliberately no substring, case folding, participant splitting, or fuzzy matching.
struct FileChatSafety {
    let requested: String
    let titleCandidates: Set<String>

    init(requested: String) throws {
        guard !requested.isEmpty else { throw Failure(message: "요청한 방 이름이 비었습니다.") }
        self.requested = requested
        var candidates: Set<String> = [requested]
        // Only this explicit self-chat list prefix may have a different AXTitle.
        // Bare personal names never expand to group names or '나와의 채팅'.
        let prefix = "나와의 채팅, "
        if requested.hasPrefix(prefix) {
            let name = String(requested.dropFirst(prefix.count))
            guard !name.isEmpty, !name.contains(","), name == name.trimmingCharacters(in: .whitespacesAndNewlines) else {
                throw Failure(message: "요청한 방: '\(requested)'; 나와의 채팅 제목 후보가 애매하여 차단합니다.")
            }
            candidates.insert(name)
        }
        titleCandidates = candidates
    }

    func accepts(title: String?) -> Bool {
        guard let title, !["", "KakaoTalk", "카카오톡", "Main Window"].contains(title) else { return false }
        return titleCandidates.contains(title)
    }

    func check(actualTitle: String?, targetTitle: String?, sameWindow: Bool, appIsFrontmost: Bool) throws {
        guard appIsFrontmost, sameWindow, accepts(title: actualTitle), accepts(title: targetTitle) else {
            throw Failure(message: "요청한 방: '\(requested)'; 실제 열린 방: '\(actualTitle ?? "<제목 없음>")'; 대상 창: '\(targetTitle ?? "<제목 없음>")'. 방 또는 전면 창 불일치로 차단합니다.")
        }
    }

    func perform<T>(actualTitle: String?, targetTitle: String?, sameWindow: Bool, appIsFrontmost: Bool, action: () throws -> T) throws -> T {
        try check(actualTitle: actualTitle, targetTitle: targetTitle, sameWindow: sameWindow, appIsFrontmost: appIsFrontmost)
        return try action()
    }

    struct Failure: Error, CustomStringConvertible {
        let message: String
        var description: String { message }
    }
}
