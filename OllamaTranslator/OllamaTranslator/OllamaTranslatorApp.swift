//
//  OllamaTranslatorApp.swift
//  OllamaTranslator
//

import SwiftUI
import AppKit

@main
struct OllamaTranslatorApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) private var appDelegate
    @State private var state = AppState.shared

    var body: some Scene {
        WindowGroup("Olama Translate", id: "main") {
            ContentView()
                .environment(state)
                .preferredColorScheme(state.theme.colorScheme)
                .frame(minWidth: 880, minHeight: 560)
        }
        .windowStyle(.hiddenTitleBar)
        .windowResizability(.contentSize)
        .commands { CommandGroup(replacing: .newItem) {} }

        MenuBarExtra("Olama Translate", systemImage: "character.bubble") {
            MenuBarMenu()
                .environment(state)
        }
        .menuBarExtraStyle(.menu)
    }
}

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    func applicationDidFinishLaunching(_ notification: Notification) {
        // Allow programmatic activation even though LSUIElement = true.
        NSApp.setActivationPolicy(.accessory)

        ServiceProvider.shared.register()
        HotkeyManager.shared.install()

        // Single ping at launch so the menu bar dot reflects reality.
        // No periodic polling — health is refreshed on demand
        // (opening the window, showing the popup, opening the menu bar menu).
        Task { await TranslationEngine.shared.refreshHealth() }
    }

    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows: Bool) -> Bool {
        if !hasVisibleWindows {
            NSApp.activate(ignoringOtherApps: true)
            for window in NSApp.windows where window.title.contains("Olama") {
                window.makeKeyAndOrderFront(nil)
            }
        }
        return true
    }
}

private struct MenuBarMenu: View {
    @Environment(AppState.self) private var state
    @Environment(\.openWindow) private var openWindow

    var body: some View {
        Button("Открыть Olama Translate") {
            openMainWindow()
        }
        .keyboardShortcut("o", modifiers: [.command])

        Divider()

        Button("Перевести из буфера…") {
            let pb = NSPasteboard.general
            let text = pb.string(forType: .string) ?? ""
            PopupWindowManager.shared.show(forText: text)
        }
        .keyboardShortcut("v", modifiers: [.command, .shift])

        Divider()

        // Status row — refreshed lazily, only when the menu actually opens.
        Group {
            let connected = state.provider == .ollama ? state.serverConnected : state.geminiConnected
            if connected {
                Label(state.provider == .ollama ? "Ollama подключена" : "Gemini подключён",
                      systemImage: "circle.fill")
                    .foregroundStyle(.green)
            } else {
                Label(state.provider == .ollama ? "Ollama недоступна" : "Gemini не отвечает",
                      systemImage: "circle.fill")
                    .foregroundStyle(.red)
            }
            Text("Модель: \(state.activeModelLabel)")
        }
        .onAppear {
            Task { await TranslationEngine.shared.refreshHealth() }
        }

        Divider()

        Button("Выйти") { NSApp.terminate(nil) }
            .keyboardShortcut("q", modifiers: [.command])
    }

    private func openMainWindow() {
        NSApp.setActivationPolicy(.regular)
        NSApp.activate(ignoringOtherApps: true)
        if let existing = NSApp.windows.first(where: { $0.title.contains("Olama") || $0.identifier?.rawValue == "main" }) {
            existing.makeKeyAndOrderFront(nil)
        } else {
            openWindow(id: "main")
        }
    }
}
