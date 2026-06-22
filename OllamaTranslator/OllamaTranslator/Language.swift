//
//  Language.swift
//  OllamaTranslator
//

import Foundation

enum Language: String, CaseIterable, Identifiable, Codable, Hashable {
    case auto
    case english
    case russian
    case ukrainian
    case german
    case french
    case spanish
    case chinese
    case japanese
    case korean

    var id: String { rawValue }

    var displayName: String {
        switch self {
        case .auto:      return "Auto"
        case .english:   return "English"
        case .russian:   return "Русский"
        case .ukrainian: return "Українська"
        case .german:    return "Deutsch"
        case .french:    return "Français"
        case .spanish:   return "Español"
        case .chinese:   return "中文"
        case .japanese:  return "日本語"
        case .korean:    return "한국어"
        }
    }

    var shortCode: String {
        switch self {
        case .auto:      return "AUTO"
        case .english:   return "EN"
        case .russian:   return "RU"
        case .ukrainian: return "UK"
        case .german:    return "DE"
        case .french:    return "FR"
        case .spanish:   return "ES"
        case .chinese:   return "ZH"
        case .japanese:  return "JA"
        case .korean:    return "KO"
        }
    }

    /// BCP-47 code for speech / locale detection.
    var bcp47: String? {
        switch self {
        case .auto:      return nil
        case .english:   return "en-US"
        case .russian:   return "ru-RU"
        case .ukrainian: return "uk-UA"
        case .german:    return "de-DE"
        case .french:    return "fr-FR"
        case .spanish:   return "es-ES"
        case .chinese:   return "zh-CN"
        case .japanese:  return "ja-JP"
        case .korean:    return "ko-KR"
        }
    }

    /// Name used in the prompt to Ollama (English, unambiguous).
    var promptName: String {
        switch self {
        case .auto:      return "Auto"
        case .english:   return "English"
        case .russian:   return "Russian"
        case .ukrainian: return "Ukrainian"
        case .german:    return "German"
        case .french:    return "French"
        case .spanish:   return "Spanish"
        case .chinese:   return "Chinese"
        case .japanese:  return "Japanese"
        case .korean:    return "Korean"
        }
    }

    static var selectable: [Language] {
        [.english, .russian, .ukrainian, .german, .french, .spanish, .chinese, .japanese, .korean]
    }

    /// Naive script-based guess of the input language. Used in auto mode.
    static func detect(in text: String) -> Language {
        var cyrillic = 0, latin = 0, han = 0, kana = 0, hangul = 0
        for scalar in text.unicodeScalars {
            switch scalar.value {
            case 0x0400...0x04FF: cyrillic += 1
            case 0x0041...0x005A, 0x0061...0x007A: latin += 1
            case 0x4E00...0x9FFF: han += 1
            case 0x3040...0x30FF: kana += 1
            case 0xAC00...0xD7AF: hangul += 1
            default: break
            }
        }
        let top = [
            (Language.russian, cyrillic),
            (.english, latin),
            (.chinese, han),
            (.japanese, kana),
            (.korean, hangul)
        ].max(by: { $0.1 < $1.1 })
        return (top?.1 ?? 0) > 0 ? (top?.0 ?? .english) : .english
    }
}
