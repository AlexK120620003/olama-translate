//
//  ServiceProvider.swift
//  OllamaTranslator
//
//  Handles the macOS Services menu entry "Translate with Ollama".
//

import AppKit

@MainActor
final class ServiceProvider: NSObject {
    static let shared = ServiceProvider()

    func register() {
        NSApp.servicesProvider = self
        NSUpdateDynamicServices()
    }

    /// Selector exposed via Info.plist (NSMessage = "translateText").
    /// Note: the runtime selector is `translateText:userData:error:`.
    @objc func translateText(_ pboard: NSPasteboard,
                             userData: String?,
                             error: AutoreleasingUnsafeMutablePointer<NSString>) {
        let types: [NSPasteboard.PasteboardType] = [.string]
        guard pboard.canReadObject(forClasses: [NSString.self], options: nil),
              let str = pboard.string(forType: types[0]),
              !str.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        else {
            error.pointee = NSString(string: "Не удалось прочитать выделенный текст.")
            return
        }
        PopupWindowManager.shared.show(forText: str)
    }
}
