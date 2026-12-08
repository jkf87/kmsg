import ApplicationServices.HIServices

/// One press only. A disappearing sheet can invalidate the AXPress reply itself.
struct FileSendConfirmation {
    static func sendOnce(
        press: () throws -> Void,
        waitForSheetClosed: () -> Bool,
        log: (String) -> Void
    ) throws {
        var transientPressError: String?
        do {
            try press()
        } catch AccessibilityError.axError(let code) where code == .cannotComplete || code == .invalidUIElement {
            let label = code == .cannotComplete ? "cannotComplete" : "invalidUIElement"
            transientPressError = label
            log("press returned \(label); checking sheet closure without retry")
        }
        // Always check after a successful press or either transient AX error.
        guard waitForSheetClosed() else {
            throw Failure(message: "File send confirmation did not complete; sheet remained open. No press retry performed; inspect chat before retrying")
        }
        if let transientPressError {
            log("press returned \(transientPressError); sheet closed → sent")
        }
    }

    struct Failure: Error, CustomStringConvertible {
        let message: String
        var description: String { message }
    }
}
