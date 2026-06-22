# OllamaTranslator — macOS Native Translator App

## Project Overview

Build a native macOS application (Swift + SwiftUI) that works as a system-wide translator using a local Ollama AI model. The app should feel like Apple's built-in Translate feature in Safari — minimal, clean, and integrated into the system.

**Inspiration:** Apple's Safari Translate popup and "Intelligent Translator" from the Mac App Store.

## Tech Stack

- **Language:** Swift
- **UI Framework:** SwiftUI
- **Target:** macOS 14+ (Sonoma and above)
- **Backend:** Ollama running locally at `http://localhost:11434`
- **Model:** `qwen2.5:3b` (default, configurable)
- **Xcode project already created** at `~/Programs/OllamaTranslator/`

## Core Features

### 1. System Service (Right-Click → Translate)
- Register as a macOS **Service** (`NSServices` in Info.plist)
- User selects text in ANY app → right-click → Services → "Translate with Ollama"
- This triggers the app and opens a translation popup

### 2. Translation Popup Window
- A floating panel/popover window (similar to Safari's translate popup)
- Appears near the cursor or center of screen
- Dark themed, compact, rounded corners
- Shows:
  - **Source language label** (auto-detected or selected)
  - **Original text** (with play/speak button using NSSpeechSynthesizer — optional)
  - **Target language label**
  - **Translated text** (streams in progressively from Ollama)
  - **Copy Translation** button
  - **Swap languages** button (↔ icon between source and target)
- Window dismisses on click outside or Escape key

### 3. Language Selection
- Dropdown/picker for source and target languages
- Supported languages: English, Russian, Ukrainian, German, French, Spanish, Chinese, Japanese, Korean
- **Auto-detect mode** (default): detect source language and translate accordingly
  - If source is English → translate to Russian
  - If source is Russian/Ukrainian → translate to English
  - For other languages → translate to English
- Swap button (↔) to quickly reverse source ↔ target

### 4. Chat Tab (Mini Chat with Ollama)
- A second tab/view in the app window: "Chat"
- Simple chat interface to talk with the Ollama model
- Text input at bottom, messages displayed above
- Uses the same Ollama instance and model
- Useful for asking follow-up questions about translations, grammar, context

### 5. Menu Bar Integration (Optional but nice)
- App lives in the **menu bar** (status bar icon)
- Click icon → shows the translator popup
- Or right-click icon → quick settings (change model, language)

## Ollama Integration

### API Endpoint
```
POST http://localhost:11434/api/generate
```

### Request Body
```json
{
  "model": "qwen2.5:3b",
  "prompt": "You are a professional translator. Translate the following text into Russian. Output ONLY the translation. No explanations, no labels, no quotes.\n\nHello, how are you?",
  "stream": true,
  "options": {
    "temperature": 0.3
  }
}
```

### Streaming Response
Each line is a JSON object:
```json
{"model":"qwen2.5:3b","response":"Привет","done":false}
{"model":"qwen2.5:3b","response":",","done":false}
{"model":"qwen2.5:3b","response":" как","done":false}
...
{"model":"qwen2.5:3b","response":"","done":true}
```

Parse each line, extract `response` field, accumulate and display progressively.

### Error Handling
- **Ollama not running:** Show "Ollama is not running. Start it with: ollama serve"
- **Model not found:** Show "Model qwen2.5:3b not found. Install: ollama pull qwen2.5:3b"
- **Network error:** Show connection error message

## Translation Prompt Templates

### Auto-detect mode
```
You are a professional translator.
Detect the language of the text below.
If it is in English, translate to Russian.
If it is in Russian or Ukrainian, translate to English.
For any other language, translate to English.
Output ONLY the translation. No explanations, no labels, no quotes.

{text}
```

### Specific language mode
```
You are a professional translator.
Translate the following text into {targetLanguage}.
Output ONLY the translation. No explanations, no labels, no quotes.

{text}
```

## UI Design Guidelines

- **Style:** Dark theme, similar to macOS system dark mode
- **Window:** Floating panel (NSPanel), compact size (~400x300), rounded corners
- **Typography:** System font (SF Pro), clean hierarchy
- **Colors:** Follow macOS system colors (NSColor.windowBackgroundColor, etc.)
- **Animations:** Smooth fade-in for popup, text streaming animation
- **Layout reference:** Look at Safari's built-in Translate popup for inspiration

## Architecture

```
OllamaTranslator/
├── OllamaTranslatorApp.swift    // App entry point, menu bar setup
├── Models/
│   ├── OllamaService.swift      // HTTP client for Ollama API
│   └── TranslationState.swift   // Observable state management
├── Views/
│   ├── TranslatorView.swift     // Main translation UI
│   ├── ChatView.swift           // Chat tab UI
│   └── PopupWindow.swift        // Floating panel controller
├── Services/
│   ├── ServiceProvider.swift    // macOS Service handler (right-click)
│   └── HotkeyManager.swift     // Global hotkey registration
└── Info.plist                   // NSServices registration
```

## Key Implementation Notes

1. **NSServices** must be registered in Info.plist to appear in the right-click context menu under "Services"
2. Use `NSPanel` with `.floating` style for the popup — it stays above other windows
3. Streaming: use `URLSession` with async/await and `AsyncBytes` for progressive display
4. The app should work as a **menu bar app** (LSUIElement = true in Info.plist) — no Dock icon
5. Use `@Observable` (Swift 5.9+) or `ObservableObject` for state management
6. Register a global hotkey (e.g., ⌃⇧T) using `CGEvent.tapCreate` or a library

## Build & Run

```bash
# Build from command line
cd ~/Programs/OllamaTranslator
xcodebuild -scheme OllamaTranslator -configuration Debug build

# Or open in Xcode
open OllamaTranslator.xcodeproj
# Then Cmd+R to run
```

## Important

- Code comments in English
- The app should handle Ollama being unavailable gracefully
- Minimize memory usage — the app will be running constantly in the menu bar
- Test with: `ollama serve` running, model `qwen2.5:3b` pulled
