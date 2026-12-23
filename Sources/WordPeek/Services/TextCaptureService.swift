import AppKit
import ApplicationServices
import Carbon
import Foundation
import WordPeekCore

struct CapturedSelection {
    let text: String
    let sourceAppName: String
    let accessibilityGranted: Bool
}

@MainActor
final class TextCaptureService {
    static let shared = TextCaptureService()

    func isAccessibilityTrusted(prompt: Bool = false) -> Bool {
        if prompt {
            let options = [kAXTrustedCheckOptionPrompt.takeUnretainedValue() as String: true] as CFDictionary
            return AXIsProcessTrustedWithOptions(options)
        }
        return AXIsProcessTrusted()
    }

    func openAccessibilitySettings() {
        if let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility") {
            NSWorkspace.shared.open(url)
        }
    }

    /// Captures selected text from any macOS application (browsers, PDFs, native & Electron apps).
    /// 1. Tries Accessibility API (AXUIElement) first without touching the clipboard.
    /// 2. Falls back to saving clipboard -> simulating Cmd+C -> reading -> restoring clipboard.
    func captureSelection() async -> CapturedSelection {
        let frontApp = NSWorkspace.shared.frontmostApplication
        let appName = frontApp?.localizedName ?? ""
        let trusted = isAccessibilityTrusted(prompt: false)

        if trusted {
            if let axText = readSelectedTextViaAccessibility(pid: frontApp?.processIdentifier),
               !axText.isEmpty {
                return CapturedSelection(
                    text: TextNormalizer.clean(axText),
                    sourceAppName: appName,
                    accessibilityGranted: true
                )
            }

            if let clipboardText = await readSelectedTextViaClipboardFallback(),
               !clipboardText.isEmpty {
                return CapturedSelection(
                    text: TextNormalizer.clean(clipboardText),
                    sourceAppName: appName,
                    accessibilityGranted: true
                )
            }
        }

        return CapturedSelection(
            text: "",
            sourceAppName: appName,
            accessibilityGranted: trusted
        )
    }

    // MARK: - Layer 1: Accessibility API

    private func readSelectedTextViaAccessibility(pid: pid_t?) -> String? {
        let systemWide = AXUIElementCreateSystemWide()
        if let text = selectedText(fromContainer: systemWide), !text.isEmpty {
            return text
        }
        if let pid {
            let appElement = AXUIElementCreateApplication(pid)
            if let text = selectedText(fromContainer: appElement), !text.isEmpty {
                return text
            }
        }
        return nil
    }

    private func selectedText(fromContainer container: AXUIElement) -> String? {
        var focusedRef: CFTypeRef?
        let focusStatus = AXUIElementCopyAttributeValue(
            container,
            kAXFocusedUIElementAttribute as CFString,
            &focusedRef
        )
        guard focusStatus == .success, let focusedRef,
              CFGetTypeID(focusedRef) == AXUIElementGetTypeID() else {
            return nil
        }

        let focusedElement = focusedRef as! AXUIElement
        var selectedRef: CFTypeRef?
        let textStatus = AXUIElementCopyAttributeValue(
            focusedElement,
            kAXSelectedTextAttribute as CFString,
            &selectedRef
        )
        if textStatus == .success, let text = selectedRef as? String {
            let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
            if !trimmed.isEmpty {
                return trimmed
            }
        }
        return nil
    }

    // MARK: - Layer 2: Clipboard Fallback (Cmd + C)

    private func readSelectedTextViaClipboardFallback() async -> String? {
        let pasteboard = NSPasteboard.general
        let savedItems = snapshotPasteboard(pasteboard)
        let initialChangeCount = pasteboard.changeCount

        sendCommandC()

        var captured: String?
        // Poll up to ~200ms in 20ms intervals for apps like Electron/Chrome to populate pasteboard
        for _ in 0..<10 {
            try? await Task.sleep(nanoseconds: 20_000_000)
            if pasteboard.changeCount != initialChangeCount {
                captured = pasteboard.string(forType: .string)
                break
            }
        }

        // Restore original clipboard if we mutated it
        if pasteboard.changeCount != initialChangeCount {
            restorePasteboard(pasteboard, items: savedItems)
        }

        guard let captured else { return nil }
        let trimmed = captured.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? nil : trimmed
    }

    private func sendCommandC() {
        // Use .privateState so physically held hotkey modifiers (e.g. Option) do not leak into Cmd+C
        let source = CGEventSource(stateID: .privateState)
        let keyCodeC = CGKeyCode(kVK_ANSI_C)

        guard let keyDown = CGEvent(keyboardEventSource: source, virtualKey: keyCodeC, keyDown: true),
              let keyUp = CGEvent(keyboardEventSource: source, virtualKey: keyCodeC, keyDown: false) else {
            return
        }

        keyDown.flags = .maskCommand
        keyUp.flags = .maskCommand

        keyDown.post(tap: .cghidEventTap)
        keyUp.post(tap: .cghidEventTap)
    }

    private func snapshotPasteboard(_ pasteboard: NSPasteboard) -> [[NSPasteboard.PasteboardType: Data]] {
        guard let items = pasteboard.pasteboardItems else { return [] }
        return items.map { item in
            var dict: [NSPasteboard.PasteboardType: Data] = [:]
            for type in item.types {
                if let data = item.data(forType: type) {
                    dict[type] = data
                }
            }
            return dict
        }
    }

    private func restorePasteboard(_ pasteboard: NSPasteboard, items: [[NSPasteboard.PasteboardType: Data]]) {
        pasteboard.clearContents()
        guard !items.isEmpty else { return }
        let restored: [NSPasteboardItem] = items.map { dict in
            let pbItem = NSPasteboardItem()
            for (type, data) in dict {
                pbItem.setData(data, forType: type)
            }
            return pbItem
        }
        pasteboard.writeObjects(restored)
    }
}
