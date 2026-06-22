//
//  AppState.swift
//  OllamaTranslator
//

import SwiftUI
import Observation

enum AppTab: String, CaseIterable, Identifiable {
    case translate, chat, editor, settings
    var id: String { rawValue }

    var title: String {
        switch self {
        case .translate: return "Перевод"
        case .chat:      return "Чат"
        case .editor:    return "Редактор"
        case .settings:  return "Настройки"
        }
    }

    var icon: String {
        switch self {
        case .translate: return "character.bubble"
        case .chat:      return "message"
        case .editor:    return "square.and.pencil"
        case .settings:  return "slider.horizontal.3"
        }
    }
}

enum ThemeMode: String, CaseIterable {
    case system, light, dark

    var label: String {
        switch self {
        case .system: return "Системная"
        case .light:  return "Светлая"
        case .dark:   return "Тёмная"
        }
    }

    var colorScheme: ColorScheme? {
        switch self {
        case .system: return nil
        case .light:  return .light
        case .dark:   return .dark
        }
    }
}

struct ChatMessage: Identifiable, Hashable {
    enum Role { case user, assistant }
    let id = UUID()
    let role: Role
    var text: String
}

@Observable
@MainActor
final class AppState {
    static let shared = AppState()

    // Navigation
    var selectedTab: AppTab = .translate

    // Theme — persisted via AppStorage wrapper on the view side.
    var theme: ThemeMode = .dark

    // Provider switching
    var provider: Provider = .ollama

    enum Provider: String, CaseIterable, Hashable {
        case ollama, gemini
        var label: String {
            switch self {
            case .ollama: return "Ollama (локально)"
            case .gemini: return "Google Gemini (API)"
            }
        }
    }

    // Ollama configuration
    var ollamaURL: String = "http://localhost:11434"
    var model: String = "qwen2.5:3b"
    var availableModels: [String] = []
    var serverConnected: Bool = false

    // Gemini configuration
    var geminiModel: String = GeminiService.defaultModel
    var geminiConnected: Bool = false
    var geminiHasKey: Bool = false

    /// The display name shown in the menu bar / popup / tab headers.
    var activeModelLabel: String {
        switch provider {
        case .ollama: return model
        case .gemini:
            return GeminiService.supportedModels.first(where: { $0.id == geminiModel })?.label ?? geminiModel
        }
    }

    // Translator
    var translateSource: Language = .english
    var translateTarget: Language = .russian
    var translateInput: String = ""
    var translateOutput: String = ""
    var isTranslating: Bool = false
    var translateError: String?

    // Chat
    var chatMessages: [ChatMessage] = []
    var chatDraft: String = ""
    var isChatStreaming: Bool = false

    // Editor
    var editorSource: Language = .english
    var editorTarget: Language = .russian
    var editorTopText: String = ""
    var editorBottomText: String = ""
    var editorActiveSide: EditorSide = .top
    var isEditorTranslating: Bool = false

    // Hotkey
    var hotkeyEnabled: Bool = true
    /// Carbon virtual key code (e.g. kVK_ANSI_T = 17). Default: T.
    var hotkeyKeyCode: Int = 17
    /// Carbon modifier mask. Default: cmdKey | optionKey.
    var hotkeyModifiers: UInt32 = UInt32(0x100 | 0x800) // cmdKey | optionKey

    var showInMenuBar: Bool = true
    var launchAtLogin: Bool = false

    /// How the hotkey grabs text. `.simulateCopy` = inject ⌘C (works in most apps,
    /// can beep in Electron/non-standard text widgets). `.clipboardOnly` = never
    /// inject anything, just read whatever the user already copied with ⌘C.
    var captureMode: CaptureMode = .simulateCopy

    enum CaptureMode: String, CaseIterable {
        case simulateCopy
        case clipboardOnly

        var label: String {
            switch self {
            case .simulateCopy:  return "Симулировать ⌘C (по умолчанию)"
            case .clipboardOnly: return "Только из буфера обмена"
            }
        }
    }

    enum EditorSide { case top, bottom }

    private init() {
        // Load persisted preferences
        let d = UserDefaults.standard
        if let raw = d.string(forKey: "theme"), let t = ThemeMode(rawValue: raw) { theme = t }
        if let m = d.string(forKey: "model"), !m.isEmpty { model = m }
        if let s = d.string(forKey: "translateSource"), let l = Language(rawValue: s) { translateSource = l }
        if let s = d.string(forKey: "translateTarget"), let l = Language(rawValue: s) { translateTarget = l }
        if d.object(forKey: "hotkeyEnabled") != nil { hotkeyEnabled = d.bool(forKey: "hotkeyEnabled") }
        if d.object(forKey: "hotkeyKeyCode") != nil { hotkeyKeyCode = d.integer(forKey: "hotkeyKeyCode") }
        if d.object(forKey: "hotkeyModifiers") != nil {
            hotkeyModifiers = UInt32(d.integer(forKey: "hotkeyModifiers"))
        }
        if let raw = d.string(forKey: "captureMode"),
           let mode = CaptureMode(rawValue: raw) {
            captureMode = mode
        }
        if let raw = d.string(forKey: "provider"),
           let p = Provider(rawValue: raw) { provider = p }
        if let m = d.string(forKey: "geminiModel"), !m.isEmpty { geminiModel = m }
        geminiHasKey = (KeychainHelper.read(account: KeychainHelper.Account.geminiAPIKey) ?? "").isEmpty == false
    }

    func persist() {
        let d = UserDefaults.standard
        d.set(theme.rawValue, forKey: "theme")
        d.set(model, forKey: "model")
        d.set(translateSource.rawValue, forKey: "translateSource")
        d.set(translateTarget.rawValue, forKey: "translateTarget")
        d.set(hotkeyEnabled, forKey: "hotkeyEnabled")
        d.set(hotkeyKeyCode, forKey: "hotkeyKeyCode")
        d.set(Int(hotkeyModifiers), forKey: "hotkeyModifiers")
        d.set(captureMode.rawValue, forKey: "captureMode")
        d.set(provider.rawValue, forKey: "provider")
        d.set(geminiModel, forKey: "geminiModel")
    }

    func swapTranslateLanguages() {
        let src = translateSource
        translateSource = translateTarget == .auto ? .english : translateTarget
        translateTarget = src == .auto ? .english : src
        if !translateOutput.isEmpty {
            let old = translateInput
            translateInput = translateOutput
            translateOutput = old
        }
        persist()
    }

    func swapEditorLanguages() {
        let src = editorSource
        editorSource = editorTarget
        editorTarget = src
        let tmp = editorTopText
        editorTopText = editorBottomText
        editorBottomText = tmp
    }
}
