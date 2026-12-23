import AVFoundation
import Foundation

@MainActor
public final class SpeechService: NSObject, ObservableObject {
    public static let shared = SpeechService()

    @Published public private(set) var isSpeaking: Bool = false
    @Published public private(set) var activeAccent: SpeechAccent?

    private let synthesizer = AVSpeechSynthesizer()
    private var audioPlayer: AVAudioPlayer?
    private var playbackTask: Task<Void, Never>?
    private let cacheDirectory: URL

    public override init() {
        let fm = FileManager.default
        let caches = fm.urls(for: .cachesDirectory, in: .userDomainMask).first
            ?? fm.temporaryDirectory
        let dir = caches.appendingPathComponent("WordPeek/audio", isDirectory: true)
        try? fm.createDirectory(at: dir, withIntermediateDirectories: true)
        self.cacheDirectory = dir
        super.init()
        synthesizer.delegate = self
    }

    public func stop() {
        playbackTask?.cancel()
        playbackTask = nil
        audioPlayer?.stop()
        audioPlayer = nil
        if synthesizer.isSpeaking {
            synthesizer.stopSpeaking(at: .immediate)
        }
        isSpeaking = false
        activeAccent = nil
    }

    public func speak(
        text: String,
        accent: SpeechAccent,
        preferredAudioURL: URL? = nil,
        useOnline: Bool = AppSettings.shared.useOnlinePronunciation
    ) {
        let cleaned = TextNormalizer.clean(text)
        guard !cleaned.isEmpty else { return }

        stop()
        isSpeaking = true
        activeAccent = accent

        // For short words/phrases with online pronunciation enabled, try real human MP3 first
        let canUseOnline = useOnline && cleaned.count <= 100
        if canUseOnline {
            let url = preferredAudioURL ?? defaultYoudaoAudioURL(for: cleaned, accent: accent)
            if let url {
                playbackTask = Task { [weak self] in
                    guard let self else { return }
                    let played = await self.playRemoteAudio(url: url, cacheKey: "\(accent.rawValue)_\(cleaned.lowercased())")
                    if !played && !Task.isCancelled {
                        self.speakWithSystemTTS(text: cleaned, accent: accent)
                    }
                }
                return
            }
        }

        speakWithSystemTTS(text: cleaned, accent: accent)
    }

    private func defaultYoudaoAudioURL(for text: String, accent: SpeechAccent) -> URL? {
        guard let encoded = text.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed) else {
            return nil
        }
        return URL(string: "https://dict.youdao.com/dictvoice?audio=\(encoded)&type=\(accent.youdaoType)")
    }

    private func playRemoteAudio(url: URL, cacheKey: String) async -> Bool {
        let safeFileName = cacheKey
            .replacingOccurrences(of: #"[^A-Za-z0-9_\-]"#, with: "_", options: .regularExpression)
            .prefix(80)
        let cachedFile = cacheDirectory.appendingPathComponent("\(safeFileName).mp3")

        var audioData: Data?
        if let existing = try? Data(contentsOf: cachedFile), existing.count > 256 {
            audioData = existing
        } else {
            var request = URLRequest(url: url)
            request.timeoutInterval = 4
            if let (data, response) = try? await URLSession.shared.data(for: request),
               let http = response as? HTTPURLResponse,
               (200..<300).contains(http.statusCode),
               data.count > 256 {
                audioData = data
                try? data.write(to: cachedFile, options: .atomic)
            }
        }

        guard let data = audioData, !Task.isCancelled else { return false }

        do {
            let player = try AVAudioPlayer(data: data)
            player.delegate = self
            player.prepareToPlay()
            if player.play() {
                self.audioPlayer = player
                return true
            }
        } catch {
            try? FileManager.default.removeItem(at: cachedFile)
        }
        return false
    }

    private func speakWithSystemTTS(text: String, accent: SpeechAccent) {
        let utterance = AVSpeechUtterance(string: text)
        utterance.voice = AVSpeechSynthesisVoice(language: accent.rawValue)
            ?? AVSpeechSynthesisVoice(language: "en-US")
        utterance.rate = AVSpeechUtteranceDefaultSpeechRate * 0.92
        synthesizer.speak(utterance)
    }
}

extension SpeechService: AVSpeechSynthesizerDelegate {
    nonisolated public func speechSynthesizer(_ synthesizer: AVSpeechSynthesizer, didFinish utterance: AVSpeechUtterance) {
        Task { @MainActor in
            self.isSpeaking = false
            self.activeAccent = nil
        }
    }

    nonisolated public func speechSynthesizer(_ synthesizer: AVSpeechSynthesizer, didCancel utterance: AVSpeechUtterance) {
        Task { @MainActor in
            self.isSpeaking = false
            self.activeAccent = nil
        }
    }
}

extension SpeechService: AVAudioPlayerDelegate {
    nonisolated public func audioPlayerDidFinishPlaying(_ player: AVAudioPlayer, successfully flag: Bool) {
        Task { @MainActor in
            self.isSpeaking = false
            self.activeAccent = nil
            self.audioPlayer = nil
        }
    }

    nonisolated public func audioPlayerDecodeErrorDidOccur(_ player: AVAudioPlayer, error: Error?) {
        Task { @MainActor in
            self.isSpeaking = false
            self.activeAccent = nil
            self.audioPlayer = nil
        }
    }
}
