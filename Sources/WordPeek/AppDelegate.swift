import AppKit
import SwiftUI
import WordPeekCore

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate, NSMenuDelegate {
    private var statusItem: NSStatusItem?
    private let hotkeyManager = HotkeyManager()
    private let store = VocabularyStore()
    private let settings = AppSettings.shared

    private lazy var bookWindowController = VocabularyBookWindowController(store: store)
    private lazy var floatingPanelController = FloatingPanelController(
        store: store,
        onOpenVocabularyBook: { [weak self] in
            self?.openVocabularyBook()
        },
        onOpenAccessibilitySettings: {
            _ = TextCaptureService.shared.isAccessibilityTrusted(prompt: true)
            TextCaptureService.shared.openAccessibilitySettings()
        }
    )

    private var hotkeyObserver: NSObjectProtocol?

    func applicationDidFinishLaunching(_ notification: Notification) {
        NSApp.setActivationPolicy(.accessory)
        setupMenuBarItem()
        registerGlobalHotkeys()

        hotkeyObserver = NotificationCenter.default.addObserver(
            forName: .wordPeekHotkeyDidChange,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            Task { @MainActor in
                self?.registerGlobalHotkeys()
            }
        }

        // On first launch (or if Accessibility isn't granted yet), show the popup once so the user
        // immediately sees WordPeek is running and can grant permission with one click.
        let hasLaunchedBefore = UserDefaults.standard.bool(forKey: "wordpeek.hasLaunchedBefore")
        let trusted = TextCaptureService.shared.isAccessibilityTrusted(prompt: !hasLaunchedBefore)
        if !hasLaunchedBefore || !trusted {
            UserDefaults.standard.set(true, forKey: "wordpeek.hasLaunchedBefore")
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.35) { [weak self] in
                self?.floatingPanelController.showNearCursor(
                    query: "",
                    sourceApp: "",
                    accessibilityGranted: trusted
                )
            }
        }
    }

    func applicationWillTerminate(_ notification: Notification) {
        hotkeyManager.unregisterAll()
        if let hotkeyObserver {
            NotificationCenter.default.removeObserver(hotkeyObserver)
        }
    }

    // MARK: - Menu Bar

    private func setupMenuBarItem() {
        let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
        if let button = item.button {
            if let image = NSImage(systemSymbolName: "character.book.closed.fill", accessibilityDescription: "WordPeek") {
                image.isTemplate = true
                button.image = image
            } else {
                button.title = "WP"
            }
            button.toolTip = "WordPeek — 划词查词与生词本"
        }

        let menu = NSMenu()
        menu.delegate = self
        item.menu = menu
        self.statusItem = item
    }

    func menuWillOpen(_ menu: NSMenu) {
        menu.removeAllItems()

        let speechHeader = NSMenuItem(
            title: "拾取并发音：\(settings.hotkeyPreset.displayName)",
            action: nil,
            keyEquivalent: ""
        )
        speechHeader.isEnabled = false
        menu.addItem(speechHeader)

        let silentHeader = NSMenuItem(
            title: "拾取不发音：\(settings.silentHotkeyPreset.displayName)",
            action: nil,
            keyEquivalent: ""
        )
        silentHeader.isEnabled = false
        menu.addItem(silentHeader)

        menu.addItem(.separator())

        let quickLookupItem = NSMenuItem(
            title: "打开手动查词弹窗...",
            action: #selector(openQuickLookup),
            keyEquivalent: "f"
        )
        quickLookupItem.target = self
        menu.addItem(quickLookupItem)

        let openBookItem = NSMenuItem(
            title: "打开生词本（\(store.entries.count) 词）",
            action: #selector(openVocabularyBook),
            keyEquivalent: "b"
        )
        openBookItem.target = self
        menu.addItem(openBookItem)

        menu.addItem(.separator())

        let autoSpeakItem = NSMenuItem(
            title: "手动输入/复习时自动朗读",
            action: #selector(toggleAutoSpeak),
            keyEquivalent: ""
        )
        autoSpeakItem.target = self
        autoSpeakItem.state = settings.autoSpeak ? .on : .off
        menu.addItem(autoSpeakItem)

        let accentSubmenu = NSMenu()
        for accent in SpeechAccent.allCases {
            let item = NSMenuItem(
                title: accent.shortLabel,
                action: #selector(selectAccent(_:)),
                keyEquivalent: ""
            )
            item.target = self
            item.representedObject = accent.rawValue
            item.state = settings.preferredAccent == accent ? .on : .off
            accentSubmenu.addItem(item)
        }
        let accentRoot = NSMenuItem(title: "默认口音（\(settings.preferredAccent.shortLabel)）", action: nil, keyEquivalent: "")
        accentRoot.submenu = accentSubmenu
        menu.addItem(accentRoot)

        let speechHotkeySubmenu = NSMenu()
        for preset in HotkeyPreset.speechPresets {
            let item = NSMenuItem(
                title: preset.displayName,
                action: #selector(selectSpeechHotkeyPreset(_:)),
                keyEquivalent: ""
            )
            item.target = self
            item.representedObject = preset.rawValue
            item.state = settings.hotkeyPreset == preset ? .on : .off
            speechHotkeySubmenu.addItem(item)
        }
        let speechHotkeyRoot = NSMenuItem(title: "切换「拾取并发音」快捷键", action: nil, keyEquivalent: "")
        speechHotkeyRoot.submenu = speechHotkeySubmenu
        menu.addItem(speechHotkeyRoot)

        let silentHotkeySubmenu = NSMenu()
        for preset in HotkeyPreset.silentPresets {
            let item = NSMenuItem(
                title: preset.displayName,
                action: #selector(selectSilentHotkeyPreset(_:)),
                keyEquivalent: ""
            )
            item.target = self
            item.representedObject = preset.rawValue
            item.state = settings.silentHotkeyPreset == preset ? .on : .off
            silentHotkeySubmenu.addItem(item)
        }
        let silentHotkeyRoot = NSMenuItem(title: "切换「拾取不发音」快捷键", action: nil, keyEquivalent: "")
        silentHotkeyRoot.submenu = silentHotkeySubmenu
        menu.addItem(silentHotkeyRoot)

        menu.addItem(.separator())

        let trusted = TextCaptureService.shared.isAccessibilityTrusted(prompt: false)
        let permItem = NSMenuItem(
            title: trusted ? "✓ 辅助功能权限已开启" : "⚠︎ 点击开启「辅助功能」权限",
            action: #selector(openAccessibilityPermission),
            keyEquivalent: ""
        )
        permItem.target = self
        menu.addItem(permItem)

        menu.addItem(.separator())

        let quitItem = NSMenuItem(
            title: "退出 WordPeek",
            action: #selector(quitApp),
            keyEquivalent: "q"
        )
        quitItem.target = self
        menu.addItem(quitItem)
    }

    // MARK: - Actions

    private func registerGlobalHotkeys() {
        hotkeyManager.register(action: .lookupWithSpeech, preset: settings.hotkeyPreset) { [weak self] in
            Task { @MainActor in
                await self?.handleGlobalHotkey(shouldSpeak: true)
            }
        }
        hotkeyManager.register(action: .lookupSilent, preset: settings.silentHotkeyPreset) { [weak self] in
            Task { @MainActor in
                await self?.handleGlobalHotkey(shouldSpeak: false)
            }
        }
    }

    private func handleGlobalHotkey(shouldSpeak: Bool) async {
        let capture = await TextCaptureService.shared.captureSelection()
        floatingPanelController.showNearCursor(
            query: capture.text,
            sourceApp: capture.sourceAppName,
            accessibilityGranted: capture.accessibilityGranted,
            speakOverride: shouldSpeak
        )
    }

    @objc private func openQuickLookup() {
        floatingPanelController.showEmptySearch()
    }

    @objc private func openVocabularyBook() {
        bookWindowController.show()
    }

    @objc private func toggleAutoSpeak() {
        settings.autoSpeak.toggle()
    }

    @objc private func selectAccent(_ sender: NSMenuItem) {
        if let raw = sender.representedObject as? String,
           let accent = SpeechAccent(rawValue: raw) {
            settings.preferredAccent = accent
        }
    }

    @objc private func selectSpeechHotkeyPreset(_ sender: NSMenuItem) {
        if let raw = sender.representedObject as? String,
           let preset = HotkeyPreset(rawValue: raw) {
            settings.hotkeyPreset = preset
        }
    }

    @objc private func selectSilentHotkeyPreset(_ sender: NSMenuItem) {
        if let raw = sender.representedObject as? String,
           let preset = HotkeyPreset(rawValue: raw) {
            settings.silentHotkeyPreset = preset
        }
    }

    @objc private func openAccessibilityPermission() {
        _ = TextCaptureService.shared.isAccessibilityTrusted(prompt: true)
        TextCaptureService.shared.openAccessibilitySettings()
    }

    @objc private func quitApp() {
        NSApp.terminate(nil)
    }
}
