//
//  PopupView.swift
//  OllamaTranslator
//
//  Compact glass widget shown over the user's selection.
//

import SwiftUI

struct PopupView: View {
    @Bindable var model: PopupViewModel
    var onClose: () -> Void
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        ZStack(alignment: .bottomTrailing) {
            VisualEffectBackground(material: .hudWindow, blendingMode: .behindWindow, state: .active)

            if model.status == .accessibilityNeeded {
                accessibilityBody
            } else {
                normalBody
            }

            // Subtle resize affordance in the bottom-right corner — without
            // it the borderless panel doesn't visually advertise that it's
            // resizable. Just a hint; the actual hit area is the whole edge.
            ResizeAffordance()
                .padding(.trailing, 6)
                .padding(.bottom, 6)
                .allowsHitTesting(false)
        }
        .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 16, style: .continuous)
                .strokeBorder((scheme == .dark ? Color.white.opacity(0.16) : Color.white.opacity(0.7)), lineWidth: 0.5)
        )
        .shadow(color: .black.opacity(0.35), radius: 30, x: 0, y: 18)
    }

    @ViewBuilder
    private var normalBody: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                LanguagePill(source: model.source, target: model.target) {
                    model.swap()
                }
                Spacer()
                IconSquareButton(systemImage: "gearshape",
                                 tint: .secondary,
                                 background: chipBg) {
                    openMainApp()
                }
            }

            // Source and target split the available space and each scrolls
            // independently. As the user resizes the window, both rows grow.
            VStack(spacing: 12) {
                row(label: model.source.displayName,
                    labelColor: .secondary,
                    text: model.sourceText,
                    textColor: .primary,
                    speakLang: model.source,
                    canCopy: !model.sourceText.isEmpty,
                    chipBg: chipBg)
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)

                Divider().opacity(0.4)

                row(label: model.target.displayName,
                    labelColor: Color.olamaAccent,
                    text: displayTarget,
                    textColor: Color.olamaAccent,
                    speakLang: model.target,
                    canCopy: !model.translated.isEmpty,
                    chipBg: Color.olamaAccent.opacity(0.18))
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            }
            .frame(maxHeight: .infinity)
        }
        .padding(16)
    }

    @ViewBuilder
    private var accessibilityBody: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(spacing: 10) {
                Image(systemName: "lock.shield.fill")
                    .font(.system(size: 22))
                    .foregroundStyle(Color.olamaAccent)
                Text("Нужно разрешение Accessibility")
                    .font(.system(size: 14, weight: .semibold))
            }
            Text("Чтобы перевести выделенный текст из любого приложения, OllamaTranslator должен иметь право симулировать ⌘C. macOS блокирует это, пока ты не дашь доступ.")
                .font(.system(size: 12.5))
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)

            VStack(alignment: .leading, spacing: 6) {
                Text("Что нужно сделать:")
                    .font(.system(size: 12, weight: .semibold))
                Text("1. Открой System Settings → Privacy & Security → Accessibility")
                Text("2. Найди OllamaTranslator, выключи и снова включи галочку")
                Text("3. Полностью перезапусти приложение")
            }
            .font(.system(size: 12))
            .foregroundStyle(.secondary)

            HStack(spacing: 8) {
                Button {
                    HotkeyManager.openAccessibilitySettings()
                    onClose()
                } label: {
                    Text("Открыть Настройки")
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundStyle(.white)
                        .padding(.horizontal, 14)
                        .frame(height: 30)
                        .background(Capsule().fill(Color.olamaAccent))
                }
                .buttonStyle(.plain)
                Button("Закрыть") { onClose() }
                    .buttonStyle(.plain)
                    .font(.system(size: 13))
                    .foregroundStyle(.secondary)
                    .padding(.horizontal, 10)
                Spacer()
            }
        }
        .padding(16)
    }

    private var chipBg: Color {
        scheme == .dark ? Color.white.opacity(0.1) : Color.black.opacity(0.06)
    }

    private var displayTarget: String {
        switch model.status {
        case .idle:                 return "Выделите текст и вызовите перевод снова."
        case .streaming:            return model.translated.isEmpty ? "Перевожу…" : model.translated
        case .done:                 return model.translated
        case .failed:               return model.error ?? "Не удалось перевести"
        case .accessibilityNeeded:  return ""
        }
    }

    @ViewBuilder
    private func row(label: String,
                     labelColor: Color,
                     text: String,
                     textColor: Color,
                     speakLang: Language,
                     canCopy: Bool,
                     chipBg: Color) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                Text(label)
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(labelColor)
                Spacer()
                HStack(spacing: 6) {
                    IconSquareButton(systemImage: "doc.on.doc",
                                     tint: labelColor == Color.olamaAccent ? Color.olamaAccent : .primary,
                                     background: chipBg) {
                        let pb = NSPasteboard.general
                        pb.clearContents()
                        pb.setString(text, forType: .string)
                    }
                    .opacity(canCopy ? 1 : 0.4)
                    .disabled(!canCopy)

                    IconSquareButton(systemImage: "speaker.wave.2",
                                     tint: labelColor == Color.olamaAccent ? Color.olamaAccent : .primary,
                                     background: chipBg) {
                        SpeechService.shared.speak(text, language: speakLang)
                    }
                    .opacity(canCopy ? 1 : 0.4)
                    .disabled(!canCopy)
                }
            }
            // Scrollable so long text is fully visible and the user can drag
            // the popup edges to give the text more room.
            ScrollView {
                Text(text)
                    .font(.system(size: 14, weight: textColor == Color.olamaAccent ? .medium : .regular))
                    .foregroundStyle(textColor)
                    .fixedSize(horizontal: false, vertical: true)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .textSelection(.enabled)
            }
            .scrollIndicators(.hidden)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
    }

    private func openMainApp() {
        NSApp.setActivationPolicy(.regular)
        NSApp.activate(ignoringOtherApps: true)
        onClose()
        if let win = NSApp.windows.first(where: { $0.identifier?.rawValue == "main" || $0.title.contains("Olama") }) {
            win.makeKeyAndOrderFront(nil)
        }
    }
}

/// Tiny diagonal-line glyph in the bottom-right corner that hints the popup
/// can be resized. Borderless NSPanels otherwise give zero visual cue.
private struct ResizeAffordance: View {
    @Environment(\.colorScheme) private var scheme
    var body: some View {
        Canvas { ctx, size in
            let color = scheme == .dark
                ? Color.white.opacity(0.35)
                : Color.black.opacity(0.28)
            for i in 0..<3 {
                let off = CGFloat(i) * 3
                var p = Path()
                p.move(to: CGPoint(x: size.width - 1 - off, y: size.height - 1))
                p.addLine(to: CGPoint(x: size.width - 1, y: size.height - 1 - off))
                ctx.stroke(p, with: .color(color), lineWidth: 1.2)
            }
        }
        .frame(width: 12, height: 12)
    }
}
