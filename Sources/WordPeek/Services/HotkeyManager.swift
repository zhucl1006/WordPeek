import Carbon
import Foundation
import WordPeekCore

final class HotkeyManager {
    private var hotKeyRef: EventHotKeyRef?
    private var eventHandlerRef: EventHandlerRef?
    private var onTrigger: (() -> Void)?

    private let hotKeySignature: OSType = 0x57504B31 // "WPK1"
    private let hotKeyID: UInt32 = 1

    init() {
        installHandler()
    }

    deinit {
        unregister()
        if let handler = eventHandlerRef {
            RemoveEventHandler(handler)
        }
    }

    func register(preset: HotkeyPreset, onTrigger: @escaping () -> Void) {
        self.onTrigger = onTrigger
        unregister()

        let (keyCode, modifiers) = carbonBinding(for: preset)
        let id = EventHotKeyID(signature: hotKeySignature, id: hotKeyID)

        var ref: EventHotKeyRef?
        let status = RegisterEventHotKey(
            keyCode,
            modifiers,
            id,
            GetApplicationEventTarget(),
            0,
            &ref
        )
        if status == noErr {
            self.hotKeyRef = ref
        }
    }

    func unregister() {
        if let ref = hotKeyRef {
            UnregisterEventHotKey(ref)
            hotKeyRef = nil
        }
    }

    private func installHandler() {
        var eventType = EventTypeSpec(
            eventClass: OSType(kEventClassKeyboard),
            eventKind: UInt32(kEventHotKeyPressed)
        )
        let userData = Unmanaged.passUnretained(self).toOpaque()
        InstallEventHandler(
            GetApplicationEventTarget(),
            { _, event, userData -> OSStatus in
                guard let event, let userData else { return OSStatus(eventNotHandledErr) }
                let manager = Unmanaged<HotkeyManager>.fromOpaque(userData).takeUnretainedValue()
                var hotKeyID = EventHotKeyID()
                let status = GetEventParameter(
                    event,
                    EventParamName(kEventParamDirectObject),
                    EventParamType(typeEventHotKeyID),
                    nil,
                    MemoryLayout<EventHotKeyID>.size,
                    nil,
                    &hotKeyID
                )
                if status == noErr && hotKeyID.signature == manager.hotKeySignature && hotKeyID.id == manager.hotKeyID {
                    DispatchQueue.main.async {
                        manager.onTrigger?()
                    }
                    return noErr
                }
                return OSStatus(eventNotHandledErr)
            },
            1,
            &eventType,
            userData,
            &eventHandlerRef
        )
    }

    private func carbonBinding(for preset: HotkeyPreset) -> (UInt32, UInt32) {
        switch preset {
        case .optionD:
            return (UInt32(kVK_ANSI_D), UInt32(optionKey))
        case .optionQ:
            return (UInt32(kVK_ANSI_Q), UInt32(optionKey))
        case .optionS:
            return (UInt32(kVK_ANSI_S), UInt32(optionKey))
        case .controlShiftD:
            return (UInt32(kVK_ANSI_D), UInt32(controlKey | shiftKey))
        }
    }
}
