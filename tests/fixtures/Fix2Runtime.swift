import ArgumentParser
import Foundation

@main struct Fix2RuntimeTests {
    static func main() throws {
        let path = CommandLine.arguments[1]
        for extra in [[], ["--message", "자료 보냅니다"], ["--no-cache"]] {
            let command = try SendFileCommand.parse(["홍길동", path, "--use-open-window", "--keep-window", "--trace-ax"] + extra)
            precondition(!command.dryRun)
            let sender = TextMessageSender(recipient: command.recipient, message: command.message ?? "", noCache: command.noCache)
            // These reads crashed on the old manually initialized ParsableCommand.
            precondition(sender.chatID == nil)
            precondition(!sender.refreshCache)
            precondition(!sender.keepWindow)
            precondition(sender.message == (command.message ?? ""))
            sender.prepareCacheIfNeeded(runner: AXActionRunner(traceEnabled: false))
            let urls = try command.validatedURLs()
            precondition(urls.count == 1)
        }
        let validator = FileAttachmentValidator(paths: [path])
        let checked = try validator.validatedURLs()
        precondition(checked.count == 1)
        for paths in [[], ["/private/tmp"], ["/private/tmp/fix2-no-such-file-84731"]] {
            do { _ = try FileAttachmentValidator(paths: paths).validatedURLs(); fatalError("invalid paths accepted") }
            catch { precondition(!String(describing: error).contains("parsable")) }
        }
        print("FIX 2 runtime: 3 send-file configurations and 4 validator cases passed; no UI access")
    }
}
