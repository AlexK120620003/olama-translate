//
//  HotkeyManager.swift
//  OllamaTranslator
//
//  Registers a configurable global hotkey via the Carbon Hot Key API.
//  When fired, simulates ⌘C, reads the pasteboard, and routes the text
//  into the popup.
//

import AppKit
import Carbon.HIToolbox
import ApplicationServices

@MainActor
final class HotkeyManager {
    static let shared = HotkeyManager()

    private var hotKeyRef: EventHotKeyRef?
    private var handlerRef: EventHandlerRef?
    private let hotKeyID: UInt32 = 0xC0FFEE
    private var installed = false

    func install() {
        // Re-install with currently stored shortcut, replacing any prior binding.
        uninstall()
        let state = AppState.shared
        guard state.hotkeyEnabled else { return }

        // Sanitise the stored combo: a global hotkey MUST include one of
        // ⌘/⌃/⌥ — otherwise it doesn't qualify as a system shortcut and
        // results in keystrokes leaking into the focused app + beeps.
        let strong = Shortcut.cmd | Shortcut.ctrl | Shortcut.opt
        if (state.hotkeyModifiers & strong) == 0 {
            state.hotkeyModifiers |= Shortcut.opt
            state.persist()
        }

        installEventHandlerIfNeeded()
        registerKey(keyCode: UInt32(state.hotkeyKeyCode),
                    modifiers: state.hotkeyModifiers)
        installed = true

        // Trigger the standard macOS prompt the first time hotkey is enabled
        // so the user is led directly to System Settings → Accessibility.
        ensureAccessibilityPrompted()
    }

    /// Whether the OS currently trusts us to inject keyboard events.
    static var hasAccessibilityPermission: Bool { AXIsProcessTrusted() }

    /// Opens System Settings on the Accessibility pane for OllamaTranslator.
    static func openAccessibilitySettings() {
        let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility")!
        NSWorkspace.shared.open(url)
    }

    /// Force-show the macOS Accessibility request dialog (only fires if the
    /// app isn't already trusted). Safe to call repeatedly.
    private func ensureAccessibilityPrompted() {
        let key = kAXTrustedCheckOptionPrompt.takeUnretainedValue() as String
        let opts: NSDictionary = [key: true]
        _ = AXIsProcessTrustedWithOptions(opts)
    }

    func uninstall() {
        if let h = hotKeyRef {
            UnregisterEventHotKey(h)
            hotKeyRef = nil
        }
        installed = false
    }

    /// Re-register the hotkey with a new combination (e.g. after the user
    /// picks a new shortcut in Settings).
    func updateBinding(keyCode: Int, modifiers: UInt32) {
        let state = AppState.shared
        state.hotkeyKeyCode = keyCode
        state.hotkeyModifiers = modifiers
        state.persist()
        install()
    }

    // MARK: - Private

    private func installEventHandlerIfNeeded() {
        guard handlerRef == nil else { return }
        var spec = EventTypeSpec(eventClass: OSType(kEventClassKeyboard),
                                 eventKind: UInt32(kEventHotKeyPressed))
        InstallEventHandler(GetApplicationEventTarget(), { (_, _, _) -> OSStatus in
            DispatchQueue.main.async { HotkeyManager.shared.handleFire() }
            return noErr
        }, 1, &spec, nil, &handlerRef)
    }

    private func registerKey(keyCode: UInt32, modifiers: UInt32) {
        let hotKeyIDStruct = EventHotKeyID(signature: OSType(0x4F4C4C41), id: hotKeyID) // 'OLLA'
        RegisterEventHotKey(keyCode, modifiers, hotKeyIDStruct,
                            GetApplicationEventTarget(), 0, &hotKeyRef)
    }

    /// Re-entrancy guard so a quick double-tap of the hotkey doesn't fire two
    /// concurrent ⌘C injections.
    private var isCapturing = false

    private func handleFire() {
        guard !isCapturing else { return }

        let state = AppState.shared

        // Mode B: just read whatever is already in the clipboard. Never inject
        // anything → impossible to produce system beeps. The user must ⌘C
        // their selection manually first.
        if state.captureMode == .clipboardOnly {
            let text = NSPasteboard.general.string(forType: .string) ?? ""
            PopupWindowManager.shared.show(forText: text)
            return
        }

        // If our own app is frontmost, skip the synthetic ⌘C — there's no
        // Edit→Copy bound to a text selection in our window, and macOS will
        // play the system "no can do" beep. Just translate the clipboard.
        if let id = NSWorkspace.shared.frontmostApplication?.bundleIdentifier,
           id == Bundle.main.bundleIdentifier {
            let text = NSPasteboard.general.string(forType: .string) ?? ""
            PopupWindowManager.shared.show(forText: text)
            return
        }

        // Without Accessibility permission, CGEvent injection silently fails
        // (the system delivers our synthetic ⌘C nowhere).
        if !AXIsProcessTrusted() {
            PopupWindowManager.shared.showAccessibilityNeeded()
            return
        }

        isCapturing = true
        runCopyWhenModifiersReleased()
    }

    private func runCopyWhenModifiersReleased() {
        // CGEventSource.flagsState reads the live hardware modifier state,
        // unlike NSEvent.modifierFlags which can lag by several frames.
        let stillHeld: () -> Bool = {
            let f = CGEventSource.flagsState(.combinedSessionState)
            return f.contains(.maskCommand)
                || f.contains(.maskControl)
                || f.contains(.maskAlternate)
                || f.contains(.maskShift)
        }

        // Poll up to 600 ms in 15 ms steps for the user to lift all modifiers.
        func attempt(_ remaining: Int) {
            if !stillHeld() {
                self.performCopyAndTranslate()
                return
            }
            if remaining <= 0 {
                // User is still mashing keys. Abort silently rather than
                // injecting ⌘C into a held-modifier soup (would beep).
                self.isCapturing = false
                return
            }
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.015) {
                attempt(remaining - 1)
            }
        }
        attempt(40)
    }

    private func performCopyAndTranslate() {
        let pb = NSPasteboard.general
        let savedItems = pb.pasteboardItems?.map { item -> [NSPasteboard.PasteboardType: Data] in
            var dict: [NSPasteboard.PasteboardType: Data] = [:]
            for t in item.types { if let d = item.data(forType: t) { dict[t] = d } }
            return dict
        } ?? []
        let savedChangeCount = pb.changeCount

        // Simulate ⌘C with NO other modifiers — modifiers are now released.
        // `nil` source = system-default state, most compatible across apps.
        //
        // Use `.cgSessionEventTap` instead of `.cghidEventTap`. The session
        // tap routes through the Window Server's event queue rather than
        // the HID layer — same end result for the focused app, but no
        // USB/HID controller activity. On M-series MacBooks running Ollama
        // simultaneously, the HID path triggers a clearly audible coil-whine
        // harmonic from the voltage regulators; the session path is silent.
        let keyC: CGKeyCode = 8 // 'c'
        let down = CGEvent(keyboardEventSource: nil, virtualKey: keyC, keyDown: true)
        let up   = CGEvent(keyboardEventSource: nil, virtualKey: keyC, keyDown: false)
        down?.flags = .maskCommand
        up?.flags   = .maskCommand
        down?.post(tap: .cgSessionEventTap)
        Thread.sleep(forTimeInterval: 0.015)
        up?.post(tap: .cgSessionEventTap)

        // 250 ms — enough for most apps (Slack, Telegram, Obsidian, browsers).
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.25) {
            let newCount = pb.changeCount
            let copiedFromSelection = (newCount != savedChangeCount)

            // Prefer freshly-copied text, but if the selection didn't trigger
            // a clipboard update (some Electron / SwiftUI fields, or the user
            // had nothing selected), fall back to whatever was already in
            // the clipboard. That way the popup still does something useful
            // instead of showing "select text again".
            let text: String? = {
                if copiedFromSelection {
                    return pb.string(forType: .string)
                }
                // No new copy happened — try the pre-existing clipboard text.
                let preexisting = savedItems
                    .compactMap { dict -> String? in
                        if let data = dict[.string], let s = String(data: data, encoding: .utf8) { return s }
                        return nil
                    }
                    .first
                return preexisting
            }()

            // Restore original clipboard only if we modified it.
            if copiedFromSelection {
                pb.clearContents()
                for item in savedItems {
                    let newItem = NSPasteboardItem()
                    for (t, d) in item { newItem.setData(d, forType: t) }
                    pb.writeObjects([newItem])
                }
            }

            let trimmed = text?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
            PopupWindowManager.shared.show(forText: trimmed)
            self.isCapturing = false
        }
    }
}

// MARK: - Shortcut presentation helpers

enum Shortcut {
    /// Common Carbon modifier masks.
    static let cmd:     UInt32 = UInt32(cmdKey)
    static let opt:     UInt32 = UInt32(optionKey)
    static let ctrl:    UInt32 = UInt32(controlKey)
    static let shift:   UInt32 = UInt32(shiftKey)

    /// Carbon key codes we expose in the UI picker.
    static let keyMap: [(label: String, code: Int)] = [
        ("A", kVK_ANSI_A), ("B", kVK_ANSI_B), ("C", kVK_ANSI_C),
        ("D", kVK_ANSI_D), ("E", kVK_ANSI_E), ("F", kVK_ANSI_F),
        ("G", kVK_ANSI_G), ("H", kVK_ANSI_H), ("I", kVK_ANSI_I),
        ("J", kVK_ANSI_J), ("K", kVK_ANSI_K), ("L", kVK_ANSI_L),
        ("M", kVK_ANSI_M), ("N", kVK_ANSI_N), ("O", kVK_ANSI_O),
        ("P", kVK_ANSI_P), ("Q", kVK_ANSI_Q), ("R", kVK_ANSI_R),
        ("S", kVK_ANSI_S), ("T", kVK_ANSI_T), ("U", kVK_ANSI_U),
        ("V", kVK_ANSI_V), ("W", kVK_ANSI_W), ("X", kVK_ANSI_X),
        ("Y", kVK_ANSI_Y), ("Z", kVK_ANSI_Z),
        ("Space", kVK_Space),
        ("F1", kVK_F1), ("F2", kVK_F2), ("F3", kVK_F3), ("F4", kVK_F4),
        ("F5", kVK_F5), ("F6", kVK_F6), ("F7", kVK_F7), ("F8", kVK_F8),
    ]

    static func keyLabel(for code: Int) -> String {
        keyMap.first(where: { $0.code == code })?.label ?? "?"
    }

    /// True when the shortcut collides with a near-universal app binding such
    /// as Copy/Cut/Paste, Quit, Close or the literal ⌃C interrupt. We warn the
    /// user instead of silently letting it produce system beeps.
    static func collisionWarning(keyCode: Int, modifiers: UInt32) -> String? {
        let label = keyLabel(for: keyCode)
        // ⌃C alone — universal "interrupt" in terminals & IDEs; also breaks
        // our own ⌘C injection (the still-held ⌃ ruins the combo).
        if modifiers == ctrl && label == "C" {
            return "⌃C перехватывают терминал и IDE — выбери другую клавишу."
        }
        // Lone ⌘ + standard editing shortcuts.
        if modifiers == cmd {
            if ["C", "V", "X", "Z", "A", "S", "W", "Q", "N", "F", "T"].contains(label) {
                return "⌘\(label) — стандартный шорткат macOS. Возможны конфликты."
            }
        }
        return nil
    }

    /// Build a human-readable string like "⌘⌥T".
    static func description(keyCode: Int, modifiers: UInt32) -> String {
        var s = ""
        if modifiers & ctrl  != 0 { s += "⌃" }
        if modifiers & opt   != 0 { s += "⌥" }
        if modifiers & shift != 0 { s += "⇧" }
        if modifiers & cmd   != 0 { s += "⌘" }
        s += keyLabel(for: keyCode)
        return s
    }
}
