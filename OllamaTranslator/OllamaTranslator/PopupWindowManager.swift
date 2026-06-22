//
//  PopupWindowManager.swift
//  OllamaTranslator
//
//  Floating NSPanel hosting the SwiftUI PopupView.
//

import AppKit
import SwiftUI

@MainActor
final class PopupWindowManager: NSObject {
    static let shared = PopupWindowManager()

    private var panel: NSPanel?
    private let model = PopupViewModel()

    /// Default size on first ever invocation. Subsequent invocations restore
    /// whatever size the user last resized to.
    private static let defaultSize = NSSize(width: 380, height: 320)
    private static let minSize = NSSize(width: 320, height: 220)

    func show(forText raw: String) {
        let text = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        model.start(text: text)

        if panel == nil { makePanel() }
        guard let panel else { return }

        // Restore last user-chosen size, or fall back to default.
        let restored = restoreSavedSize() ?? Self.defaultSize

        // Position near the mouse, clamped to the active screen.
        let mouse = NSEvent.mouseLocation
        let screen = NSScreen.screens.first(where: { NSMouseInRect(mouse, $0.frame, false) }) ?? NSScreen.main
        var origin = NSPoint(x: mouse.x + 14, y: mouse.y - restored.height - 14)
        if let visible = screen?.visibleFrame {
            origin.x = min(max(origin.x, visible.minX + 8), visible.maxX - restored.width - 8)
            origin.y = min(max(origin.y, visible.minY + 8), visible.maxY - restored.height - 8)
        }
        panel.setFrame(NSRect(origin: origin, size: restored), display: true)

        NSApp.activate(ignoringOtherApps: true)
        panel.makeKeyAndOrderFront(nil)
    }

    fileprivate func saveCurrentSize() {
        guard let f = panel?.frame else { return }
        UserDefaults.standard.set(f.size.width,  forKey: "popupWidth")
        UserDefaults.standard.set(f.size.height, forKey: "popupHeight")
    }

    private func restoreSavedSize() -> NSSize? {
        let w = UserDefaults.standard.double(forKey: "popupWidth")
        let h = UserDefaults.standard.double(forKey: "popupHeight")
        guard w >= Self.minSize.width, h >= Self.minSize.height else { return nil }
        return NSSize(width: w, height: h)
    }

    func hide() {
        panel?.orderOut(nil)
    }

    /// Open the popup with a clear message asking the user to grant
    /// Accessibility permission. Used when the hotkey fired but the OS
    /// blocked our synthetic ⌘C.
    func showAccessibilityNeeded() {
        model.showAccessibilityNotice()
        if panel == nil { makePanel() }
        guard let panel else { return }

        let mouse = NSEvent.mouseLocation
        let screen = NSScreen.screens.first(where: { NSMouseInRect(mouse, $0.frame, false) }) ?? NSScreen.main
        let size = NSSize(width: 360, height: 280)
        var origin = NSPoint(x: mouse.x + 14, y: mouse.y - size.height - 14)
        if let visible = screen?.visibleFrame {
            origin.x = min(max(origin.x, visible.minX + 8), visible.maxX - size.width - 8)
            origin.y = min(max(origin.y, visible.minY + 8), visible.maxY - size.height - 8)
        }
        panel.setFrame(NSRect(origin: origin, size: size), display: true)
        NSApp.activate(ignoringOtherApps: true)
        panel.makeKeyAndOrderFront(nil)
    }

    private func makePanel() {
        let p = FloatingPanel(
            contentRect: NSRect(origin: .zero, size: Self.defaultSize),
            // .resizable adds the invisible resize affordance at the corners
            // even with a borderless window — so the user can drag any edge.
            styleMask: [.borderless, .nonactivatingPanel, .fullSizeContentView, .resizable],
            backing: .buffered,
            defer: false
        )
        p.isFloatingPanel = true
        p.level = .floating
        p.hidesOnDeactivate = false
        p.becomesKeyOnlyIfNeeded = false
        p.isMovableByWindowBackground = true
        p.titleVisibility = .hidden
        p.titlebarAppearsTransparent = true
        p.backgroundColor = .clear
        p.isOpaque = false
        p.hasShadow = true
        p.minSize = Self.minSize
        p.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .transient]
        p.delegate = self

        let host = NSHostingView(rootView: PopupView(model: model, onClose: { [weak self] in self?.hide() }))
        host.translatesAutoresizingMaskIntoConstraints = false
        p.contentView = host

        panel = p
    }
}

extension PopupWindowManager: NSWindowDelegate {
    nonisolated func windowDidResize(_ notification: Notification) {
        Task { @MainActor in self.saveCurrentSize() }
    }
}

final class FloatingPanel: NSPanel {
    override var canBecomeKey: Bool { true }
    override var canBecomeMain: Bool { false }

    override func resignKey() {
        super.resignKey()
        // Auto-dismiss when the user clicks elsewhere.
        DispatchQueue.main.async {
            self.orderOut(nil)
        }
    }

    override func keyDown(with event: NSEvent) {
        if event.keyCode == 53 { // Escape
            orderOut(nil)
            return
        }
        super.keyDown(with: event)
    }
}

@Observable
@MainActor
final class PopupViewModel {
    var sourceText: String = ""
    var translated: String = ""
    var source: Language = .english
    var target: Language = .russian
    var status: Status = .idle
    var error: String?

    enum Status { case idle, streaming, done, failed, accessibilityNeeded }

    func start(text: String) {
        sourceText = text
        translated = ""
        error = nil
        let detected = Language.detect(in: text)
        source = detected
        target = (detected == .russian || detected == .ukrainian) ? .english : .russian
        guard !text.isEmpty else { status = .idle; return }
        status = .streaming
        runTranslate()
    }

    func showAccessibilityNotice() {
        sourceText = ""
        translated = ""
        error = nil
        status = .accessibilityNeeded
    }

    func swap() {
        let s = source
        source = target
        target = s
        let oldOutput = translated
        if !oldOutput.isEmpty {
            sourceText = oldOutput
        }
        translated = ""
        status = .streaming
        runTranslate()
    }

    private func runTranslate() {
        TranslationEngine.shared.translateForPopup(
            text: sourceText,
            source: source,
            target: target,
            onToken: { [weak self] piece in self?.translated.append(piece) },
            onError: { [weak self] msg in
                self?.error = msg
                self?.status = .failed
            },
            onDone: { [weak self] in self?.status = .done }
        )
    }
}
