import AppKit
import Foundation

struct AttachmentTransfer {
    // File path: inspect AXSheets / immediate AXSheet children, never the whole window BFS.
    func directConfirmationSheets(in window: UIElement) -> [UIElement] {
        let attributes: [AXUIElement] = window.attributeOptional(kAXSheetsAttribute) ?? []
        let candidates = attributes.map { UIElement($0) } + window.children
        var sheets: [UIElement] = []
        for candidate in candidates where candidate.role == kAXSheetRole {
            if !sheets.contains(where: { areSameAXElement($0, candidate) }) { sheets.append(candidate) }
        }
        return sheets
    }

    func waitForFileConfirmationSheet(in window: UIElement, runner: AXActionRunner) -> UIElement? {
        var sheet: UIElement?
        _ = runner.waitUntil(label: "file confirmation sheet", timeout: 6.0, pollInterval: 0.1) {
            let sheets = directConfirmationSheets(in: window)
            sheet = sheets.count == 1 ? sheets.first : nil
            return sheet != nil
        }
        return sheet
    }

    func findFileSendButton(in confirmationSheet: UIElement, expectedCount: Int) throws -> UIElement {
        guard confirmationSheet.role == kAXSheetRole else {
            throw KakaoTalkError.actionFailed("File send button search requires an AXSheet")
        }
        let candidates = confirmationSheet.findAll(role: kAXButtonRole).filter {
            FileSendButtonPolicy.label($0.title ?? "") != .unrelated
        }
        guard candidates.count == 1, let button = candidates.first else {
            throw KakaoTalkError.elementNotFound("Expected exactly one file send button inside the confirmation sheet")
        }
        guard try FileSendButtonPolicy.accepts(button.title ?? "", expectedCount: expectedCount) else {
            throw KakaoTalkError.elementNotFound("File send button not found inside the confirmation sheet")
        }
        return button
    }

    func waitForFileSendCompletion(in window: UIElement, confirmationSheet: UIElement, runner: AXActionRunner) -> Bool {
        runner.waitUntil(label: "file send completion", timeout: 6.0, pollInterval: 0.1) {
            !directConfirmationSheets(in: window).contains { areSameAXElement($0, confirmationSheet) }
        }
    }

    func waitForConfirmationSheet(in window: UIElement, runner: AXActionRunner) -> UIElement? {
        var sheet: UIElement?
        _ = runner.waitUntil(label: "confirmation sheet", timeout: 1.5, pollInterval: 0.1) {
            sheet = locateConfirmationSheet(in: window)
            return sheet != nil
        }
        return sheet
    }

    func locateConfirmationSheet(in window: UIElement) -> UIElement? {
        if let found = window.attributeOptional(kAXSheetsAttribute).flatMap({ (elements: [AXUIElement]) in elements.first }) {
            return UIElement(found)
        }
        return window.findFirst(where: { $0.role == kAXSheetRole })
    }

    func findSendButton(in confirmationSheet: UIElement) -> UIElement? {
        confirmationSheet.findAll(role: kAXButtonRole).first { button in
            let title = (button.title ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
            return title == "전송" || title == "Send"
        }
    }

    func waitForSendCompletion(
        in window: UIElement,
        confirmationSheet: UIElement,
        runner: AXActionRunner
    ) -> Bool {
        runner.waitUntil(label: "send-image completion", timeout: 1.5, pollInterval: 0.1) {
            locateConfirmationSheet(in: window) == nil || !windowContainsElement(window, target: confirmationSheet)
        }
    }

    func windowContainsElement(_ window: UIElement, target: UIElement) -> Bool {
        window.findFirst(where: { candidate in
            areSameAXElement(candidate, target)
        }) != nil
    }

    func areSameAXElement(_ lhs: UIElement, _ rhs: UIElement) -> Bool {
        CFEqual(lhs.axElement, rhs.axElement)
    }
}
