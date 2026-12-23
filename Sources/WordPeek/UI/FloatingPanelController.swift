import AppKit
import SwiftUI
import WordPeekCore

@MainActor
final class LookupPopupViewModel: ObservableObject {
    @Published var inputText: String = ""
    @Published var result: LookupResult?
    @Published var isLoading: Bool = false
    @Published var sourceAppName: String = ""
    @Published var accessibilityGranted: Bool = true
    @Published var isPinned: Bool = false
    @Published var statusBanner: String?

    let store: VocabularyStore
    let speech: SpeechService
    let settings: AppSettings

    private var lookupTask: Task<Void, Never>?

    init(
        store: VocabularyStore,
        speech: SpeechService = .shared,
        settings: AppSettings = .shared
    ) {
        self.store = store
        self.speech = speech
        self.settings = settings
    }

    var isSaved: Bool {
        guard let query = result?.query, !query.isEmpty else { return false }
        return store.contains(word: query)
    }

    func lookup(
        query: String,
        sourceApp: String,
        accessibilityGranted: Bool,
        speakOverride: Bool? = nil
    ) {
        self.accessibilityGranted = accessibilityGranted
        self.sourceAppName = sourceApp
        self.statusBanner = nil

        let cleaned = TextNormalizer.clean(query)
        self.inputText = cleaned

        guard !cleaned.isEmpty else {
            self.result = nil
            self.isLoading = false
            return
        }

        performLookup(for: cleaned, speakOverride: speakOverride)
    }

    func performManualLookup() {
        let cleaned = TextNormalizer.clean(inputText)
        guard !cleaned.isEmpty else { return }
        self.inputText = cleaned
        self.statusBanner = nil
        performLookup(for: cleaned, speakOverride: nil)
    }

    private func performLookup(for cleaned: String, speakOverride: Bool?) {
        lookupTask?.cancel()

        // 1. Instant offline macOS system dictionary lookup
        let offlineBase = LookupService.shared.lookupSystemDictionary(for: cleaned)
        self.result = offlineBase
        self.isLoading = true

        // 2. Pronounce according to hotkey override or manual autoSpeak setting
        let shouldSpeak = speakOverride ?? settings.autoSpeak
        if shouldSpeak {
            speech.speak(
                text: cleaned,
                accent: settings.preferredAccent,
                preferredAudioURL: settings.preferredAccent == .us ? offlineBase.audioURLUS : offlineBase.audioURLUK,
                useOnline: settings.useOnlinePronunciation
            )
        } else {
            speech.stop()
        }

        // 3. Async online enrichment (Chinese meaning, IPA, examples, human audio)
        lookupTask = Task { [weak self] in
            let enriched = await LookupService.shared.lookupOnline(for: cleaned, base: offlineBase)
            guard let self, !Task.isCancelled else { return }
            self.result = enriched
            self.isLoading = false
        }
    }

    func speak(accent: SpeechAccent) {
        guard let result else { return }
        let url = accent == .us ? result.audioURLUS : result.audioURLUK
        speech.speak(
            text: result.query,
            accent: accent,
            preferredAudioURL: url,
            useOnline: settings.useOnlinePronunciation
        )
    }

    func speakText(_ text: String) {
        speech.speak(
            text: text,
            accent: settings.preferredAccent,
            useOnline: settings.useOnlinePronunciation
        )
    }

    func toggleSave() {
        guard let result, !result.query.isEmpty else { return }
        if store.contains(word: result.query) {
            store.remove(word: result.query)
            statusBanner = "已从生词本移除"
        } else {
            store.save(from: result, sourceApp: sourceAppName)
            statusBanner = "已收录到生词本"
        }
        objectWillChange.send()
    }
}

final class FloatingLookupPanel: NSPanel {
    var onEscape: (() -> Void)?

    override var canBecomeKey: Bool { true }
    override var canBecomeMain: Bool { false }

    override func cancelOperation(_ sender: Any?) {
        onEscape?()
    }
}

@MainActor
final class FloatingPanelController {
    private var panel: FloatingLookupPanel?
    private var globalClickMonitor: Any?
    private var localKeyMonitor: Any?

    let viewModel: LookupPopupViewModel
    private let onOpenVocabularyBook: () -> Void
    private let onOpenAccessibilitySettings: () -> Void

    private let panelSize = NSSize(width: 400, height: 415)

    init(
        store: VocabularyStore,
        onOpenVocabularyBook: @escaping () -> Void,
        onOpenAccessibilitySettings: @escaping () -> Void
    ) {
        self.viewModel = LookupPopupViewModel(store: store)
        self.onOpenVocabularyBook = onOpenVocabularyBook
        self.onOpenAccessibilitySettings = onOpenAccessibilitySettings
    }

    func showNearCursor(
        query: String,
        sourceApp: String,
        accessibilityGranted: Bool,
        speakOverride: Bool? = nil
    ) {
        let panel = ensurePanel()
        let keepPinnedPosition = viewModel.isPinned && panel.isVisible

        viewModel.lookup(
            query: query,
            sourceApp: sourceApp,
            accessibilityGranted: accessibilityGranted,
            speakOverride: speakOverride
        )

        if !keepPinnedPosition {
            let targetOrigin = computeOriginNearMouse(panelSize: panel.frame.size)
            panel.setFrameOrigin(targetOrigin)
            panel.orderFrontRegardless()
            panel.makeKey()
        } else {
            // Stay anchored at the user's pinned desktop location without jumping to the cursor
            panel.orderFrontRegardless()
        }
        installMonitors()
    }

    func showEmptySearch() {
        let granted = TextCaptureService.shared.isAccessibilityTrusted(prompt: false)
        showNearCursor(query: "", sourceApp: "", accessibilityGranted: granted)
    }

    func hide() {
        SpeechService.shared.stop()
        panel?.orderOut(nil)
        removeMonitors()
    }

    private func ensurePanel() -> FloatingLookupPanel {
        if let existing = panel {
            return existing
        }

        let rect = NSRect(origin: .zero, size: panelSize)
        let newPanel = FloatingLookupPanel(
            contentRect: rect,
            styleMask: [.nonactivatingPanel, .borderless, .fullSizeContentView],
            backing: .buffered,
            defer: false
        )
        newPanel.isFloatingPanel = true
        newPanel.level = .floating
        newPanel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .transient]
        newPanel.isOpaque = false
        newPanel.backgroundColor = .clear
        newPanel.hasShadow = true
        newPanel.isMovable = true
        newPanel.isMovableByWindowBackground = true
        newPanel.hidesOnDeactivate = false
        newPanel.onEscape = { [weak self] in
            self?.hide()
        }

        let rootView = LookupPopupView(
            viewModel: viewModel,
            store: viewModel.store,
            onClose: { [weak self] in self?.hide() },
            onOpenBook: { [weak self] in
                self?.hide()
                self?.onOpenVocabularyBook()
            },
            onOpenAccessibility: { [weak self] in
                self?.onOpenAccessibilitySettings()
            }
        )
        let hostingView = NSHostingView(rootView: rootView)
        hostingView.frame = rect
        newPanel.contentView = hostingView
        self.panel = newPanel
        return newPanel
    }

    private func computeOriginNearMouse(panelSize: NSSize) -> NSPoint {
        let mouse = NSEvent.mouseLocation
        let screen = NSScreen.screens.first(where: { NSMouseInRect(mouse, $0.frame, false) })
            ?? NSScreen.main
            ?? NSScreen.screens.first

        guard let visibleFrame = screen?.visibleFrame else {
            return NSPoint(x: mouse.x, y: mouse.y - panelSize.height)
        }

        let margin: CGFloat = 14
        var x = mouse.x - 48
        var y = mouse.y - panelSize.height - 18

        // If panel would go below bottom of screen, place above cursor instead
        if y < visibleFrame.minY + margin {
            y = mouse.y + 18
        }

        // Clamp inside screen bounds
        x = max(visibleFrame.minX + margin, min(x, visibleFrame.maxX - panelSize.width - margin))
        y = max(visibleFrame.minY + margin, min(y, visibleFrame.maxY - panelSize.height - margin))

        return NSPoint(x: x, y: y)
    }

    private func installMonitors() {
        removeMonitors()

        globalClickMonitor = NSEvent.addGlobalMonitorForEvents(matching: [.leftMouseDown, .rightMouseDown]) { [weak self] _ in
            Task { @MainActor in
                guard let self, !self.viewModel.isPinned else { return }
                self.hide()
            }
        }

        localKeyMonitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { [weak self] event in
            if event.keyCode == 53 { // Escape
                Task { @MainActor in
                    self?.hide()
                }
                return nil
            }
            return event
        }
    }

    private func removeMonitors() {
        if let globalClickMonitor {
            NSEvent.removeMonitor(globalClickMonitor)
            self.globalClickMonitor = nil
        }
        if let localKeyMonitor {
            NSEvent.removeMonitor(localKeyMonitor)
            self.localKeyMonitor = nil
        }
    }
}
