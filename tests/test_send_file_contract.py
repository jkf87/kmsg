import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]


class SendFileContractTests(unittest.TestCase):
    def test_validation_precedes_app_access(self):
        source = (ROOT / 'Sources/kmsg/Commands/SendFileCommand.swift').read_text()
        run = source[source.index('    func run() throws'):]
        self.assertLess(run.index('try validatedURLs()'), run.index('AccessibilityPermission.ensureGranted()'))
        self.assertLess(run.index('if dryRun'), run.index('NSPasteboard.general'))

    def test_image_and_file_share_confirmation_helpers(self):
        for name in ['SendImageCommand', 'SendFileCommand']:
            source = (ROOT / f'Sources/kmsg/Commands/{name}.swift').read_text()
            self.assertIn('AttachmentTransfer()', source)
            self.assertIn('waitForFileSendCompletion' if name == 'SendFileCommand' else 'waitForSendCompletion', source)

    def test_file_requires_confirmation_and_reuses_text_send(self):
        source = (ROOT / 'Sources/kmsg/Commands/SendFileCommand.swift').read_text()
        self.assertIn('guard let sheet = transfer.waitForFileConfirmationSheet', source)
        self.assertIn('textSender.sendMessageToWindow(resolution.window', source)
        self.assertLess(source.index('focusWithVerification(input'), source.index('runner.pressPaste()'))
        self.assertIn('writeObjects(urls.map { $0 as NSURL })', source)

    def test_mcp_schema_and_dispatch(self):
        source = (ROOT / 'Sources/kmsg/Commands/MCPServerCommand.swift').read_text()
        self.assertIn('"name": "kmsg_send_file"', source)
        self.assertIn('resultObject = callKmsgSendFile(arguments)', source)
        self.assertIn('"required": ["chat", "file_paths"]', source)
        self.assertIn('"sent": !dryRun', source)
        self.assertIn('validator.validatedURLs()', source)

    def test_dry_run_returns_before_auth_and_resolver(self):
        source = (ROOT / 'Sources/kmsg/Commands/SendFileCommand.swift').read_text()
        branch = source[source.index('        if dryRun {'):source.index('        let kakao = try useOpenWindow')]
        self.assertIn('KakaoTalkApp(autoLaunch: false)', branch)
        self.assertIn('inspectCandidates', branch)
        self.assertIn('return', branch)
        for forbidden in ['requireAuthenticated', 'resolve(', 'activate()', 'press', 'focus(', 'closeWindow']:
            self.assertNotIn(forbidden, branch)
        helper = source[source.index('    private func inspectCandidates'):source.index('    private func verifyTarget')]
        self.assertIn('ChatListScanner().scan', helper)
        self.assertIn('찾은 방 이름 후보', helper)
        self.assertNotIn('runner.', helper)

    def test_open_window_is_exact_and_unique(self):
        source = (ROOT / 'Sources/kmsg/Commands/SendFileCommand.swift').read_text()
        branch = source[source.index('        if useOpenWindow {'):source.index('        } else if let chatID')]
        self.assertIn('safety.accepts(title: $0.title)', branch)
        self.assertIn('matches.count == 1', branch)
        self.assertNotIn('resolver.resolve', branch)

    def test_chat_id_and_no_keyboard_fallback(self):
        source = (ROOT / 'Sources/kmsg/Commands/SendFileCommand.swift').read_text()
        self.assertIn('record(for: chatID)', source)
        self.assertIn('resolver.resolve(chatID: chatID)', source)
        self.assertIn('allowKeyFallback: false', source)
        resolver = (ROOT / 'Sources/kmsg/KakaoTalk/ChatWindowResolver.swift').read_text()
        self.assertIn('allowKeyFallback: Bool = true', resolver)
        search = resolver[resolver.index('    private func triggerSearchResultOpen('):resolver.index('    private func tryActivateSearchResult(')]
        self.assertLess(search.index('guard allowKeyFallback else'), search.index('runner.pressEnterKey()'))
        self.assertLess(search.index('guard allowKeyFallback else'), search.index('runner.pressDownArrowKey()'))
        row = resolver[resolver.index('    private func triggerChatListRowOpen('):resolver.index('    private func standardizeReadableWindow(')]
        self.assertLess(row.index('guard allowKeyFallback else'), row.index('runner.pressEnterKey()'))

    def test_paste_and_confirm_are_inside_guarded_actions(self):
        source = (ROOT / 'Sources/kmsg/Commands/SendFileCommand.swift').read_text()
        self.assertRegex(source, r'try withVerifiedTarget\(safety, window: resolution.window, kakao: kakao\) \{\s+runner.pressPaste\(\)')
        self.assertRegex(source, r'try withVerifiedTarget\(safety, window: window, kakao: kakao, confirmationSheet: sheet\) \{')
        self.assertIn('safety.perform(actualTitle: focusedChatWindow?.title', source)
        self.assertIn('CFEqual($0.axElement, window.axElement)', source)
        self.assertIn('NSWorkspace.shared.frontmostApplication', source)

    def test_message_keeps_guard_before_enter_and_disables_forced_typing(self):
        source = (ROOT / 'Sources/kmsg/KakaoTalk/TextMessageSender.swift').read_text()
        self.assertIn('safetyCheck: (() throws -> Void)? = nil', source)
        self.assertIn('if safetyCheck != nil { throw', source)
        self.assertIn('try safetyCheck?()\n        var sendSucceeded', source)
        self.assertIn('try safetyCheck?()\n            sendSucceeded', source)

    def test_safety_behavior_without_kakao(self):
        import subprocess
        import tempfile
        with tempfile.TemporaryDirectory(prefix='fix1-safety-') as directory:
            binary = str(Path(directory) / 'safety-tests')
            build = subprocess.run(['swiftc', '-parse-as-library', '-sdk', '/Library/Developer/CommandLineTools/SDKs/MacOSX.sdk', '-module-cache-path', '/private/tmp/kmsg-swift-cache', str(ROOT / 'Sources/kmsg/KakaoTalk/FileChatSafety.swift'), str(ROOT / 'tests/fixtures/Fix1Safety.swift'), '-o', binary], capture_output=True, text=True)
            self.assertEqual(build.returncode, 0, build.stderr)
            run = subprocess.run([binary], capture_output=True, text=True)
            self.assertEqual(run.returncode, 0, run.stderr)
            self.assertIn('12 checks passed', run.stdout)

    def test_runtime_services_do_not_construct_parsable_commands(self):
        for filename in ['Sources/kmsg/Commands/SendFileCommand.swift',
                         'Sources/kmsg/Commands/MCPServerCommand.swift',
                         'Sources/kmsg/KakaoTalk/TextMessageSender.swift',
                         'Sources/kmsg/KakaoTalk/FileAttachmentValidator.swift']:
            source = (ROOT / filename).read_text()
            for name in ['SendCommand', 'SendFileCommand', 'SendImageCommand']:
                self.assertNotIn(name + '()', source)
        for name in ['TextMessageSender', 'FileAttachmentValidator']:
            source = (ROOT / f'Sources/kmsg/KakaoTalk/{name}.swift').read_text()
            for forbidden in ['import ArgumentParser', 'ParsableCommand', '@Argument', '@Option', '@Flag']:
                self.assertNotIn(forbidden, source)

    def test_cli_and_mcp_share_plain_validator(self):
        cli = (ROOT / 'Sources/kmsg/Commands/SendFileCommand.swift').read_text()
        mcp = (ROOT / 'Sources/kmsg/Commands/MCPServerCommand.swift').read_text()
        self.assertIn('FileAttachmentValidator(paths: filePaths).validatedURLs()', cli)
        self.assertIn('let validator = FileAttachmentValidator(paths: paths)', mcp)
        self.assertIn('TextMessageSender(recipient: requested, message: message ?? "", noCache: noCache)', cli)

    def test_send_delegates_runtime_operations_to_plain_sender(self):
        source = (ROOT / 'Sources/kmsg/Commands/SendCommand.swift').read_text()
        self.assertIn('let sender = TextMessageSender(', source)
        self.assertIn('sender.sendMessageToWindow(', source)
        self.assertIn('sender.prepareCacheIfNeeded(', source)
        self.assertIn('sender.closeWindowsIfNeeded(', source)

    def test_file_sheet_discovery_is_direct_and_waits_six_seconds(self):
        source = (ROOT / 'Sources/kmsg/KakaoTalk/AttachmentTransfer.swift').read_text()
        direct = source[source.index('    func directConfirmationSheets'):source.index('    func waitForFileConfirmationSheet')]
        self.assertIn('kAXSheetsAttribute', direct)
        self.assertIn('window.children', direct)
        self.assertNotIn('findFirst', direct)
        self.assertNotIn('findAll', direct)
        wait = source[source.index('    func waitForFileConfirmationSheet'):source.index('    func findFileSendButton')]
        self.assertIn('timeout: 6.0', wait)
        self.assertIn('sheets.count == 1', wait)

    def test_file_send_button_never_uses_chat_body(self):
        source = (ROOT / 'Sources/kmsg/KakaoTalk/AttachmentTransfer.swift').read_text()
        search = source[source.index('    func findFileSendButton'):source.index('    func waitForFileSendCompletion')]
        self.assertIn('confirmationSheet.role == kAXSheetRole', search)
        self.assertIn('confirmationSheet.findAll(role: kAXButtonRole)', search)
        self.assertNotIn('window.findAll', search)
        self.assertIn('expectedCount: expectedCount', search)
        self.assertIn('candidates.count == 1', search)

    def test_count_and_safety_guard_precede_click_and_sheet_disappearance(self):
        source = (ROOT / 'Sources/kmsg/Commands/SendFileCommand.swift').read_text()
        self.assertIn('runner: runner, expectedCount: urls.count)', source)
        self.assertIn('runner: runner, expectedCount: 1)', source)
        confirm = source[source.index('    private func confirm'):source.index('    private func attach')]
        self.assertLess(confirm.index('findFileSendButton'), confirm.index('withVerifiedTarget'))
        self.assertLess(confirm.index('FileSendButtonPolicy.accepts'), confirm.index('try button.press()'))
        self.assertLess(confirm.index('try button.press()'), confirm.index('waitForFileSendCompletion'))
        transfer = (ROOT / 'Sources/kmsg/KakaoTalk/AttachmentTransfer.swift').read_text()
        completion = transfer[transfer.index('    func waitForFileSendCompletion'):transfer.index('    func waitForConfirmationSheet')]
        self.assertIn('!directConfirmationSheets', completion)
        self.assertIn('areSameAXElement($0, confirmationSheet)', completion)

    def test_focused_sheet_requires_target_parent_and_current_membership(self):
        source = (ROOT / 'Sources/kmsg/Commands/SendFileCommand.swift').read_text()
        self.assertIn('focused.role == kAXSheetRole', source)
        self.assertIn('CFEqual(focused.axElement, confirmationSheet.axElement)', source)
        self.assertIn('CFEqual(parent.axElement, window.axElement)', source)
        self.assertIn('directConfirmationSheets(in: window).contains', source)
        self.assertIn('sameWindow: focusedChatWindow.map', source)
        self.assertIn('appIsFrontmost: NSWorkspace.shared.frontmostApplication', source)

    def test_file_button_policy_behavior(self):
        import subprocess
        import tempfile
        with tempfile.TemporaryDirectory(prefix='fix3-buttons-') as directory:
            binary = str(Path(directory) / 'button-tests')
            build = subprocess.run(['swiftc', '-parse-as-library', '-sdk', '/Library/Developer/CommandLineTools/SDKs/MacOSX.sdk', '-module-cache-path', '/private/tmp/kmsg-swift-cache', str(ROOT / 'Sources/kmsg/KakaoTalk/FileSendButtonPolicy.swift'), str(ROOT / 'tests/fixtures/Fix3Buttons.swift'), '-o', binary], capture_output=True, text=True)
            self.assertEqual(build.returncode, 0, build.stderr)
            run = subprocess.run([binary], capture_output=True, text=True)
            self.assertEqual(run.returncode, 0, run.stderr)
            self.assertIn('FIX 3 button cases: 12 passed', run.stdout)

    def test_image_keeps_legacy_sheet_path(self):
        image = (ROOT / 'Sources/kmsg/Commands/SendImageCommand.swift').read_text()
        self.assertIn('AttachmentTransfer().waitForConfirmationSheet', image)
        self.assertIn('AttachmentTransfer().findSendButton', image)
        self.assertNotIn('waitForFileConfirmationSheet', image)
        source = (ROOT / 'Sources/kmsg/KakaoTalk/AttachmentTransfer.swift').read_text()
        legacy = source[source.index('    func waitForConfirmationSheet'):]
        self.assertIn('timeout: 1.5', legacy)
        self.assertIn('title == "전송" || title == "Send"', legacy)

    def test_file_confirmation_presses_once_and_waits_after_transient_errors(self):
        source = (ROOT / 'Sources/kmsg/Commands/SendFileCommand.swift').read_text()
        confirm = source[source.index('    private func confirm'):source.index('    private func attach')]
        self.assertIn('FileSendConfirmation.sendOnce(press:', confirm)
        self.assertEqual(confirm.count('try button.press()'), 1)
        self.assertNotIn('clickWithRetry', confirm)
        helper = (ROOT / 'Sources/kmsg/KakaoTalk/FileSendConfirmation.swift').read_text()
        self.assertEqual(helper.count('try press()'), 1)
        self.assertIn('code == .cannotComplete || code == .invalidUIElement', helper)
        self.assertIn('guard waitForSheetClosed()', helper)
        self.assertNotIn('for ', helper)
        transfer = (ROOT / 'Sources/kmsg/KakaoTalk/AttachmentTransfer.swift').read_text()
        completion = transfer[transfer.index('    func waitForFileSendCompletion'):transfer.index('    func waitForConfirmationSheet')]
        self.assertIn('timeout: 6.0', completion)

    def test_press_error_and_sheet_closure_behavior(self):
        import subprocess
        import tempfile
        with tempfile.TemporaryDirectory(prefix='fix4-confirmation-') as directory:
            binary = str(Path(directory) / 'confirmation-tests')
            build = subprocess.run(['swiftc', '-parse-as-library', '-sdk', '/Library/Developer/CommandLineTools/SDKs/MacOSX.sdk', '-module-cache-path', '/private/tmp/kmsg-swift-cache', str(ROOT / 'Sources/kmsg/Accessibility/AXError+Extension.swift'), str(ROOT / 'Sources/kmsg/KakaoTalk/FileSendConfirmation.swift'), str(ROOT / 'tests/fixtures/Fix4Confirmation.swift'), '-o', binary], capture_output=True, text=True)
            self.assertEqual(build.returncode, 0, build.stderr)
            run = subprocess.run([binary], capture_output=True, text=True)
            self.assertEqual(run.returncode, 0, run.stderr)
            self.assertIn('FIX 4 confirmation cases: 7 passed', run.stdout)
