import Carbon
import Foundation
import WordPeekCore

enum HotkeyAction: UInt32 {
    case lookupWithSpeech = 1
    case lookupSilent = 2
}

final class HotkeyManager {
    private var hotKeyRefs: [UInt32: EventHotKeyRef] = [:]
    private var handlers: [UInt32: () -> Void] = [:]
    private var eventHandlerRef: EventHandlerRef?

    private let hotKeySignature: OSType = 0x57504B31 // "WPK1"

    init() {
        installHandler()
    }

    deinit {
        unregisterAll()
        if let handler = eventHandlerRef {
            RemoveEventHandler(handler)
        }
    }

    func register(action: HotkeyAction, preset: HotkeyPreset, onTrigger: @escaping () -> Void) {
        unregister(action: action)
        handlers[action.rawValue] = onTrigger

        let (keyCode, modifiers) = carbonBinding(for: preset)
        let id = EventHotKeyID(signature: hotKeySignature, id: action.rawValue)

        var ref: EventHotKeyRef?
        let status = RegisterEventHotKey(
            keyCode,
            modifiers,
            id,
            GetApplicationEventTarget(),
            0,
            &ref
        )
        if status == noErr, let ref {
            hotKeyRefs[action.rawValue] = ref
        }
    }

    func unregister(action: HotkeyAction) {
        if let ref = hotKeyRefs.removeValue(forKey: action.rawValue) {
            UnregisterEventHotKey(ref)
        }
        handlers.removeValue(forKey: action.rawValue)
    }

    func unregisterAll() {
        for (_, ref) in hotKeyRefs {
            UnregisterEventHotKey(ref)
        }
        hotKeyRefs.removeAll()
        handlers.removeAll()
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
                if status == noErr && hotKeyID.signature == manager.hotKeySignature,
                   let callback = manager.handlers[hotKeyID.id] {
                    DispatchQueue.main.async {
                        callback()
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
        case .optionF:
            return (UInt32(kVK_ANSI_F), UInt32(optionKey))
        case .optionShiftD:
            return (UInt32(kVK_ANSI_D), UInt32(optionKey | shiftKey))
        case .controlShiftD:
            return (UInt32(kVK_ANSI_D), UInt32(controlKey | shiftKey))
        case .controlShiftS:
            return (UInt32(kVK_ANSI_S), UInt32(controlKey | shiftKey))
        }
    }
}
