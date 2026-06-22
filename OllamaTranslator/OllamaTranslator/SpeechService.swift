//
//  SpeechService.swift
//  OllamaTranslator
//

import AVFoundation

@MainActor
final class SpeechService {
    static let shared = SpeechService()
    private let synth = AVSpeechSynthesizer()

    func speak(_ text: String, language: Language) {
        guard !text.isEmpty else { return }
        if synth.isSpeaking { synth.stopSpeaking(at: .immediate) }
        let utter = AVSpeechUtterance(string: text)
        if let code = language.bcp47, let voice = AVSpeechSynthesisVoice(language: code) {
            utter.voice = voice
        }
        utter.rate = AVSpeechUtteranceDefaultSpeechRate
        synth.speak(utter)
    }

    func stop() {
        if synth.isSpeaking { synth.stopSpeaking(at: .immediate) }
    }
}
