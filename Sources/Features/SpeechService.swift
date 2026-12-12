import Foundation
import AVFoundation

/// 回复朗读。用系统 TTS，不联网、不需要额外下载。
@MainActor
final class SpeechService: NSObject, ObservableObject {
    static let shared = SpeechService()

    /// 当前正在朗读的消息 id
    @Published private(set) var speakingID: UUID?

    private let synth = AVSpeechSynthesizer()

    override init() {
        super.init()
        synth.delegate = self
    }

    func isSpeaking(_ id: UUID) -> Bool { speakingID == id }

    func toggle(text: String, id: UUID) {
        if speakingID == id {
            stop()
            return
        }
        stop()
        let clean = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !clean.isEmpty else { return }

        let session = AVAudioSession.sharedInstance()
        try? session.setCategory(.playback, mode: .spokenAudio, options: [.duckOthers])
        try? session.setActive(true)

        let utter = AVSpeechUtterance(string: clean)
        utter.voice = AVSpeechSynthesisVoice(language: "zh-CN")
        utter.rate = 0.5
        utter.postUtteranceDelay = 0.05
        synth.speak(utter)
        speakingID = id
        Haptics.tap()
    }

    func stop() {
        if synth.isSpeaking {
            synth.stopSpeaking(at: .immediate)
        }
        speakingID = nil
        try? AVAudioSession.sharedInstance().setActive(false, options: [.notifyOthersOnDeactivation])
    }
}

extension SpeechService: AVSpeechSynthesizerDelegate {
    nonisolated func speechSynthesizer(_ synthesizer: AVSpeechSynthesizer, didFinish utterance: AVSpeechUtterance) {
        Task { @MainActor in self.speakingID = nil }
    }

    nonisolated func speechSynthesizer(_ synthesizer: AVSpeechSynthesizer, didCancel utterance: AVSpeechUtterance) {
        Task { @MainActor in self.speakingID = nil }
    }
}
