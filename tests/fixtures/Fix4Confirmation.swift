import ApplicationServices.HIServices

@main struct Fix4ConfirmationTests {
    static func main() throws {
        // Both transient AX errors, with sheet gone / remaining. Never press twice.
        for code in [AXError.cannotComplete, .invalidUIElement] {
            for closed in [true, false] {
                var presses = 0
                var waits = 0
                var logs: [String] = []
                var succeeded = false
                do {
                    try FileSendConfirmation.sendOnce(press: {
                        presses += 1
                        throw AccessibilityError.axError(code)
                    }, waitForSheetClosed: { waits += 1; return closed }, log: { logs.append($0) })
                    succeeded = true
                } catch { precondition(!closed) }
                precondition(succeeded == closed)
                precondition(presses == 1 && waits == 1) // zero re-clicks, including failures
                let label = code == .cannotComplete ? "cannotComplete" : "invalidUIElement"
                precondition(logs.contains("press returned \(label); sheet closed → sent") == closed)
            }
        }
        // Ordinary successful press still requires the sheet to disappear.
        for closed in [true, false] {
            var presses = 0
            var waits = 0
            var succeeded = false
            do {
                try FileSendConfirmation.sendOnce(press: { presses += 1 }, waitForSheetClosed: { waits += 1; return closed }, log: { _ in })
                succeeded = true
            } catch { precondition(!closed) }
            precondition(succeeded == closed && presses == 1 && waits == 1)
        }
        // Unrelated errors (including safety failures) must never become a success.
        var presses = 0
        var waits = 0
        do {
            try FileSendConfirmation.sendOnce(press: {
                presses += 1
                throw AccessibilityError.axError(.apiDisabled)
            }, waitForSheetClosed: { waits += 1; return true }, log: { _ in })
            fatalError("unrelated error swallowed")
        } catch { precondition(presses == 1 && waits == 0) }
        print("FIX 4 confirmation cases: 7 passed")
    }
}
