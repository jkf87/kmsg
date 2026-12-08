import ArgumentParser
import AppKit
import Foundation

struct SendFileCommand: ParsableCommand {
    static let configuration = CommandConfiguration(commandName: "send-file", abstract: "Send files to a chat")

    enum Via: String, ExpressibleByArgument { case paste, attach }

    @Argument(help: "Recipient followed by files; with --chat-id provide only files") var values: [String] = []
    @Option(name: .long, help: "Select a local chat_id from kmsg chats") var chatID: String?
    @Flag(name: .long, help: "Use only an already open window with an exact matching title") var useOpenWindow = false
    var recipient: String? { chatID == nil ? values.first : nil }
    var filePaths: [String] { chatID == nil ? Array(values.dropFirst()) : values }
    @Option(name: .long, help: "Attachment method: paste or attach") var via: Via = .paste
    @Option(name: .long, help: "Text to send after the files") var message: String?
    @Flag(name: .long, help: "Read visible chat list and validate files without UI actions") var dryRun = false
    @Flag(name: .long) var traceAX = false
    @Flag(name: .long) var noCache = false
    @Flag(name: [.short, .long]) var keepWindow = false
    @Flag(name: .long) var deepRecovery = false

    func validate() throws {
        guard chatID != nil || !(recipient ?? "").trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            throw ValidationError("Recipient is required.")
        }
        _ = try validatedURLs()
        if let message, message.isEmpty { throw ValidationError("Message must not be empty.") }
    }

    func validatedURLs() throws -> [URL] {
        try FileAttachmentValidator(paths: filePaths).validatedURLs()
    }

    func run() throws {
        let urls = try validatedURLs() // Must precede permission checks, launch, and authentication.
        guard (dryRun || useOpenWindow ? AccessibilityPermission.isGranted() : AccessibilityPermission.ensureGranted()) else {
            AccessibilityPermission.printInstructions()
            throw ExitCode.failure
        }
        let runner = AXActionRunner(traceEnabled: traceAX)
        let requested: String
        if let chatID {
            guard let record = ChatIdentityRegistryStore.shared.record(for: chatID) else {
                throw ValidationError("Unknown chat_id '\(chatID)'. Refresh with kmsg chats.")
            }
            requested = record.displayName
        } else { requested = recipient ?? "" }
        let safety = try FileChatSafety(requested: requested)
        // Read-only paths must never authenticate, launch, activate, search, or close windows.
        if dryRun {
            let kakao = try KakaoTalkApp(autoLaunch: false)
            try inspectCandidates(kakao: kakao, safety: safety)
            return
        }
        let kakao = try useOpenWindow ? KakaoTalkApp(autoLaunch: false) : AuthBootstrap.requireAuthenticated(traceAX: traceAX)
        let resolver = ChatWindowResolver(kakao: kakao, runner: runner, useCache: !noCache,
                                          deepRecoveryEnabled: deepRecovery, allowKeyFallback: false)
        let resolution: ChatWindowResolution
        if useOpenWindow {
            let matches = kakao.windows.filter { safety.accepts(title: $0.title) }
            guard matches.count == 1, let window = matches.first else {
                throw KakaoTalkError.actionFailed("요청한 방: '\(requested)'; 실제 열린 방: '\(kakao.focusedWindow?.title ?? "<제목 없음>")'; 일치하는 창 \(matches.count)개. 정확히 하나인 경우에만 진행합니다.")
            }
            resolution = ChatWindowResolution(window: window, method: .existingWindow)
        } else if let chatID { resolution = try resolver.resolve(chatID: chatID) }
        else { resolution = try resolver.resolve(query: requested) }
        // No automatic close: a mismatch must not trigger further UI actions on another room.
        let textSender = TextMessageSender(recipient: requested, message: message ?? "", noCache: noCache)
        kakao.activate()
        try resolution.window.focus()
        guard let input = textSender.resolveMessageInputField(chatWindow: resolution.window, kakao: kakao, runner: runner),
              runner.focusWithVerification(input, label: "file message input") else {
            throw KakaoTalkError.actionFailed("[FOCUS_FAIL] Could not focus chat input")
        }
        try verifyTarget(safety, window: resolution.window, kakao: kakao)
        if via == .paste {
            let pasteboard = NSPasteboard.general
            pasteboard.clearContents()
            guard pasteboard.writeObjects(urls.map { $0 as NSURL }) else {
                throw KakaoTalkError.actionFailed("Could not write file URLs to clipboard")
            }
            try withVerifiedTarget(safety, window: resolution.window, kakao: kakao) {
                runner.pressPaste() // All files in one paste operation.
            }
            try confirm(in: resolution.window, kakao: kakao, safety: safety, runner: runner, expectedCount: urls.count)
        } else {
            // The native picker is opened for each file; paste mode supports batching.
            for url in urls {
                try verifyTarget(safety, window: resolution.window, kakao: kakao)
                try attach(url, in: resolution.window, kakao: kakao, runner: runner)
                try confirm(in: resolution.window, kakao: kakao, safety: safety, runner: runner, expectedCount: 1)
            }
        }
        print("✓ Files submitted to '\(requested)' (\(urls.count))")
        if message != nil {
            try verifyTarget(safety, window: resolution.window, kakao: kakao)
            try textSender.sendMessageToWindow(resolution.window, kakao: kakao, runner: runner, safetyCheck: {
                try verifyTarget(safety, window: resolution.window, kakao: kakao)
            })
        }
    }

    private func inspectCandidates(kakao: KakaoTalkApp, safety: FileChatSafety) throws {
        guard let list = kakao.chatListWindow else {
            throw KakaoTalkError.elementNotFound("읽을 수 있는 방 목록이 없습니다. dry-run은 목록을 열거나 검색하지 않습니다.")
        }
        let names = ChatListScanner().scan(in: list, limit: 500).map { $0.discovery.title }
        let candidates = names.filter { $0 == safety.requested || $0 == "나와의 채팅, " + safety.requested }
        print("찾은 방 이름 후보: \(candidates.isEmpty ? "없음" : candidates.joined(separator: " | "))")
        guard candidates.count == 1 else {
            throw KakaoTalkError.actionFailed("요청한 방: '\(safety.requested)'; 목록 후보 \(candidates.count)개. 애매하거나 현재 노출되지 않은 방은 차단합니다.")
        }
    }

    private func verifyTarget(_ safety: FileChatSafety, window: UIElement, kakao: KakaoTalkApp) throws {
        try withVerifiedTarget(safety, window: window, kakao: kakao) {}
    }

    private func withVerifiedTarget<T>(_ safety: FileChatSafety, window: UIElement, kakao: KakaoTalkApp, confirmationSheet: UIElement? = nil, action: () throws -> T) throws -> T {
        let focused = kakao.focusedWindow
        // A sheet is acceptable only for this confirmation, with an exact direct parent
        // and membership in this target window's current sheets. No title-only ancestry.
        let focusedChatWindow: UIElement?
        if let focused, focused.role == kAXSheetRole,
           let confirmationSheet, CFEqual(focused.axElement, confirmationSheet.axElement),
           let parent = focused.parent, CFEqual(parent.axElement, window.axElement),
           AttachmentTransfer().directConfirmationSheets(in: window).contains(where: { CFEqual($0.axElement, focused.axElement) }) {
            focusedChatWindow = parent
        } else { focusedChatWindow = focused }
        guard kakao.windows.filter({ safety.accepts(title: $0.title) }).count == 1 else {
            throw FileChatSafety.Failure(message: "요청한 방: '\(safety.requested)'; 실제 열린 방: '\(focused?.title ?? "<제목 없음>")'. 같은 제목 후보 창이 없거나 여러 개여서 차단합니다.")
        }
        return try safety.perform(actualTitle: focusedChatWindow?.title,
                         targetTitle: window.title,
                         sameWindow: focusedChatWindow.map { CFEqual($0.axElement, window.axElement) } ?? false,
                         appIsFrontmost: NSWorkspace.shared.frontmostApplication?.bundleIdentifier == KakaoTalkApp.bundleIdentifier, action: action)
    }

    private func confirm(in window: UIElement, kakao: KakaoTalkApp, safety: FileChatSafety, runner: AXActionRunner, expectedCount: Int) throws {
        let transfer = AttachmentTransfer()
        guard let sheet = transfer.waitForFileConfirmationSheet(in: window, runner: runner) else {
            throw KakaoTalkError.actionFailed("File confirmation not observed; delivery unverified. Inspect chat before retrying; try --via attach if paste failed.")
        }
        let button = try transfer.findFileSendButton(in: sheet, expectedCount: expectedCount)
        try FileSendConfirmation.sendOnce(press: {
            try withVerifiedTarget(safety, window: window, kakao: kakao, confirmationSheet: sheet) {
                // Re-read ownership and title/count at the last possible point before the press.
                guard transfer.directConfirmationSheets(in: window).contains(where: { CFEqual($0.axElement, sheet.axElement) }) else {
                    throw KakaoTalkError.actionFailed("File confirmation sheet no longer belongs to target chat")
                }
                guard try FileSendButtonPolicy.accepts(button.title ?? "", expectedCount: expectedCount) else {
                    throw KakaoTalkError.actionFailed("File send button changed before click")
                }
                try button.press()
            }
        }, waitForSheetClosed: {
            transfer.waitForFileSendCompletion(in: window, confirmationSheet: sheet, runner: runner)
        }, log: { runner.log($0) })
    }

    private func attach(_ url: URL, in window: UIElement, kakao: KakaoTalkApp, runner: AXActionRunner) throws {
        guard let button = window.findAll(role: kAXButtonRole).first(where: {
            let label = [$0.title, $0.axDescription, $0.identifier].compactMap { $0 }.joined(separator: " ").lowercased()
            return label.contains("첨부") || label.contains("attach") || label.contains("파일") || label.contains("file")
        }), runner.clickWithRetry(button, label: "attach file") else {
            throw KakaoTalkError.elementNotFound("Attachment button not found")
        }
        // Some KakaoTalk versions expose a File menu after the attachment button.
        Thread.sleep(forTimeInterval: 0.2)
        if let item = kakao.applicationElement.findAll(role: kAXMenuItemRole).first(where: {
            ["파일", "파일 보내기", "File", "Send File"].contains($0.title ?? "")
        }) { try item.press() }
        var picker: UIElement?
        guard runner.waitUntil(label: "file picker", timeout: 3, condition: {
            picker = kakao.applicationElement.findFirst(where: {
                $0.role == kAXButtonRole && ["열기", "Open", "선택", "Choose"].contains($0.title ?? "")
            })
            return picker != nil
        }) else { throw KakaoTalkError.elementNotFound("Native file picker not found") }
        let source = CGEventSource(stateID: .hidSystemState)
        for down in [true, false] {
            let event = CGEvent(keyboardEventSource: source, virtualKey: 5, keyDown: down)
            event?.flags = [.maskCommand, .maskShift]
            event?.post(tap: .cghidEventTap)
        }
        Thread.sleep(forTimeInterval: 0.3)
        runner.typeTextDirect(url.path, label: "file path")
        runner.pressEnterKey()
        Thread.sleep(forTimeInterval: 0.3)
        guard let picker, runner.clickWithRetry(picker, label: "open selected file") else {
            throw KakaoTalkError.actionFailed("Could not open selected file")
        }
    }
}
