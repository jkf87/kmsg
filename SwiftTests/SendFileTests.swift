import XCTest
@testable import kmsg

final class SendFileTests: XCTestCase {
    func testMissingFilesRejected() {
        XCTAssertThrowsError(try SendFileCommand.parse(["room", "/private/tmp/kmsg-does-not-exist-73951"]))
    }

    func testDirectoryRejected() {
        XCTAssertThrowsError(try SendFileCommand.parse(["room", "/private/tmp"]))
    }

    func testNoFilesRejected() {
        XCTAssertThrowsError(try SendFileCommand.parse(["room"]))
    }

    func testInvalidViaRejected() {
        XCTAssertThrowsError(try SendFileCommand.parse(["room", "README.md", "--via", "unknown"]))
    }

    func testMultipleFilesAndOptions() throws {
        let command = try SendFileCommand.parse(["room", "README.md", "USAGE.md", "--message", "자료", "--dry-run", "--via", "attach"])
        XCTAssertEqual(command.filePaths, ["README.md", "USAGE.md"])
        XCTAssertEqual(command.message, "자료")
        XCTAssertTrue(command.dryRun)
        XCTAssertEqual(command.via, .attach)
        XCTAssertEqual(try command.validatedURLs().count, 2)
    }

    func testEmptyRecipientAndMessageRejected() {
        XCTAssertThrowsError(try SendFileCommand.parse([" ", "README.md"]))
        XCTAssertThrowsError(try SendFileCommand.parse(["room", "README.md", "--message", ""]))
    }

    func testMissingFileValidationHasNoParserOrUIState() {
        let validator = FileAttachmentValidator(paths: ["/private/tmp/kmsg-does-not-exist-73951"])
        XCTAssertThrowsError(try validator.validatedURLs()) { error in
            XCTAssertTrue(String(describing: error).contains("Not an existing file"))
        }
    }

    func testRuntimeSenderSettingsAreInitialized() {
        let sender = TextMessageSender(recipient: "room", message: "text", noCache: true)
        XCTAssertNil(sender.chatID)
        XCTAssertTrue(sender.noCache)
        XCTAssertFalse(sender.refreshCache)
        XCTAssertFalse(sender.keepWindow)
        XCTAssertEqual(sender.message, "text")
        sender.prepareCacheIfNeeded(runner: AXActionRunner(traceEnabled: false))
    }

    func testChatIDConsumesOnlyFilePaths() throws {
        let command = try SendFileCommand.parse(["--chat-id", "chat_test", "README.md", "USAGE.md", "--use-open-window"])
        XCTAssertEqual(command.chatID, "chat_test")
        XCTAssertNil(command.recipient)
        XCTAssertEqual(command.filePaths, ["README.md", "USAGE.md"])
        XCTAssertTrue(command.useOpenWindow)
    }

}
