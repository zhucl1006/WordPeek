import AppKit
import SwiftUI
import WordPeekCore

@MainActor
final class VocabularyBookWindowController {
    private var window: NSWindow?
    private let store: VocabularyStore

    init(store: VocabularyStore) {
        self.store = store
    }

    func show() {
        if let existing = window {
            NSApp.activate(ignoringOtherApps: true)
            existing.makeKeyAndOrderFront(nil)
            return
        }

        let contentView = VocabularyBookView(store: store)
        let hostingController = NSHostingController(rootView: contentView)

        let win = NSWindow(contentViewController: hostingController)
        win.title = "WordPeek 生词本"
        win.styleMask = [.titled, .closable, .miniaturizable, .resizable]
        win.setContentSize(NSSize(width: 820, height: 560))
        win.minSize = NSSize(width: 740, height: 500)
        win.center()
        win.isReleasedWhenClosed = false

        self.window = win
        NSApp.activate(ignoringOtherApps: true)
        win.makeKeyAndOrderFront(nil)
    }
}
