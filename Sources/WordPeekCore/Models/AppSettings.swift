import Foundation

public enum SpeechAccent: String, CaseIterable, Identifiable, Codable {
    case us = "en-US"
    case uk = "en-GB"

    public var id: String { rawValue }

    public var shortLabel: String {
        switch self {
        case .us: return "美音"
        case .uk: return "英音"
        }
    }

    public var youdaoType: Int {
        switch self {
        case .us: return 2
        case .uk: return 1
        }
    }
}

public enum HotkeyPreset: String, CaseIterable, Identifiable, Codable {
    case optionD = "option_d"
    case optionQ = "option_q"
    case optionS = "option_s"
    case controlShiftD = "control_shift_d"

    public var id: String { rawValue }

    public var displayName: String {
        switch self {
        case .optionD: return "⌥ Option + D"
        case .optionQ: return "⌥ Option + Q"
        case .optionS: return "⌥ Option + S"
        case .controlShiftD: return "⌃ Control + ⇧ Shift + D"
        }
    }
}

public final class AppSettings: ObservableObject {
    public static let shared = AppSettings()

    private let defaults: UserDefaults

    private enum Keys {
        static let autoSpeak = "wordpeek.autoSpeak"
        static let preferredAccent = "wordpeek.preferredAccent"
        static let useOnlinePronunciation = "wordpeek.useOnlinePronunciation"
        static let hotkeyPreset = "wordpeek.hotkeyPreset"
    }

    @Published public var autoSpeak: Bool {
        didSet { defaults.set(autoSpeak, forKey: Keys.autoSpeak) }
    }

    @Published public var preferredAccent: SpeechAccent {
        didSet { defaults.set(preferredAccent.rawValue, forKey: Keys.preferredAccent) }
    }

    @Published public var useOnlinePronunciation: Bool {
        didSet { defaults.set(useOnlinePronunciation, forKey: Keys.useOnlinePronunciation) }
    }

    @Published public var hotkeyPreset: HotkeyPreset {
        didSet {
            defaults.set(hotkeyPreset.rawValue, forKey: Keys.hotkeyPreset)
            NotificationCenter.default.post(name: .wordPeekHotkeyDidChange, object: hotkeyPreset)
        }
    }

    public init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        if defaults.object(forKey: Keys.autoSpeak) == nil {
            self.autoSpeak = true
        } else {
            self.autoSpeak = defaults.bool(forKey: Keys.autoSpeak)
        }

        if let rawAccent = defaults.string(forKey: Keys.preferredAccent),
           let accent = SpeechAccent(rawValue: rawAccent) {
            self.preferredAccent = accent
        } else {
            self.preferredAccent = .us
        }

        if defaults.object(forKey: Keys.useOnlinePronunciation) == nil {
            self.useOnlinePronunciation = true
        } else {
            self.useOnlinePronunciation = defaults.bool(forKey: Keys.useOnlinePronunciation)
        }

        if let rawHotkey = defaults.string(forKey: Keys.hotkeyPreset),
           let preset = HotkeyPreset(rawValue: rawHotkey) {
            self.hotkeyPreset = preset
        } else {
            self.hotkeyPreset = .optionD
        }
    }
}

public extension Notification.Name {
    static let wordPeekHotkeyDidChange = Notification.Name("wordpeek.hotkeyDidChange")
}
