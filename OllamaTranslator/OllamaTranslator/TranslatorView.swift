//
//  TranslatorView.swift
//  OllamaTranslator
//

import SwiftUI

struct TranslatorView: View {
    @Environment(AppState.self) private var state
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        @Bindable var s = state
        VStack(spacing: 0) {
            // Language selector row
            HStack(spacing: 10) {
                LanguageChip(language: $s.translateSource, label: "Источник")
                Button(action: { state.swapTranslateLanguages() }) {
                    Image(systemName: "arrow.left.arrow.right")
                        .font(.system(size: 13, weight: .semibold))
                        .frame(width: 30, height: 30)
                        .foregroundStyle(Color.olamaAccent)
                        .background(
                            RoundedRectangle(cornerRadius: 8, style: .continuous)
                                .fill(scheme == .dark ? Color.white.opacity(0.08) : Color.black.opacity(0.05))
                        )
                        .overlay(
                            RoundedRectangle(cornerRadius: 8, style: .continuous)
                                .strokeBorder(scheme == .dark ? Color.white.opacity(0.16) : Color.black.opacity(0.1), lineWidth: 0.5)
                        )
                }
                .buttonStyle(.plain)
                .help("Поменять языки местами")

                LanguageChip(language: $s.translateTarget, label: "Цель")

                Spacer()
                ConnectionDot()
            }
            .padding(.horizontal, 18)
            .padding(.vertical, 14)
            .overlay(alignment: .bottom) { Divider().opacity(0.4) }

            // Two-column body
            HStack(spacing: 0) {
                SourcePane()
                Divider().opacity(0.4)
                TargetPane()
            }
        }
    }
}

private struct LanguageChip: View {
    @Binding var language: Language
    let label: String
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        Menu {
            Button("Auto") { language = .auto }
            Divider()
            ForEach(Language.selectable) { lang in
                Button(lang.displayName) { language = lang }
            }
        } label: {
            HStack(spacing: 6) {
                Text(language.displayName)
                    .font(.system(size: 13, weight: .semibold))
                Image(systemName: "chevron.down")
                    .font(.system(size: 9, weight: .semibold))
                    .opacity(0.65)
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 6)
            .foregroundStyle(scheme == .dark ? Color(white: 0.95) : Color(white: 0.1))
            .background(
                RoundedRectangle(cornerRadius: 8, style: .continuous)
                    .fill(scheme == .dark ? Color.white.opacity(0.14) : Color.black.opacity(0.05))
            )
        }
        .menuStyle(.borderlessButton)
        .menuIndicator(.hidden)
        .fixedSize()
        .help(label)
    }
}

struct ConnectionDot: View {
    @Environment(AppState.self) private var state

    var body: some View {
        let connected = state.provider == .ollama ? state.serverConnected : state.geminiConnected
        let suffix = state.provider == .ollama ? "локально" : "Gemini"
        HStack(spacing: 6) {
            Circle()
                .fill(connected ? Color(red: 40/255, green: 200/255, blue: 64/255) : Color.red)
                .frame(width: 6, height: 6)
            Text("\(state.activeModelLabel) · \(suffix)")
                .font(.system(size: 12))
                .foregroundStyle(.secondary)
        }
    }
}

private struct SourcePane: View {
    @Environment(AppState.self) private var state
    @Environment(\.colorScheme) private var scheme
    @State private var debounceTask: Task<Void, Never>?

    var body: some View {
        @Bindable var s = state
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 8) {
                Text(state.translateSource.displayName.uppercased())
                    .font(.system(size: 11, weight: .semibold))
                    .tracking(1.2)
                    .foregroundStyle(.secondary)

                // Live progress indicator instead of a "Translate" button.
                if state.isTranslating {
                    HStack(spacing: 6) {
                        ProgressView().controlSize(.small)
                        Text("Перевожу…")
                            .font(.system(size: 11))
                            .foregroundStyle(.secondary)
                    }
                }
                Spacer()
            }

            TextEditor(text: $s.translateInput)
                .font(.system(size: 18))
                .scrollContentBackground(.hidden)
                .background(Color.clear)
                .padding(.horizontal, -4)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .overlay(alignment: .topLeading) {
                    if state.translateInput.isEmpty {
                        Text("Введите текст или вставьте из буфера…")
                            .font(.system(size: 18))
                            .foregroundStyle(.secondary.opacity(0.6))
                            .padding(.top, 8)
                            .padding(.leading, 0)
                            .allowsHitTesting(false)
                    }
                }
                // Debounced auto-translate: wait until typing pauses for
                // ~700 ms before firing a request. Cancels any in-flight
                // debounce on every keystroke so we don't spam Gemini.
                .onChange(of: state.translateInput) { _, newValue in
                    debounceTask?.cancel()
                    let trimmed = newValue.trimmingCharacters(in: .whitespacesAndNewlines)
                    guard !trimmed.isEmpty else {
                        state.translateOutput = ""
                        TranslationEngine.shared.cancelTranslate()
                        return
                    }
                    debounceTask = Task {
                        try? await Task.sleep(nanoseconds: 700_000_000)
                        guard !Task.isCancelled else { return }
                        TranslationEngine.shared.runTranslate()
                    }
                }
                // Re-translate when the user changes source or target lang.
                .onChange(of: state.translateSource) { _, _ in scheduleRetranslate() }
                .onChange(of: state.translateTarget) { _, _ in scheduleRetranslate() }
                .onChange(of: state.provider) { _, _ in scheduleRetranslate() }
                .onChange(of: state.model) { _, _ in scheduleRetranslate() }
                .onChange(of: state.geminiModel) { _, _ in scheduleRetranslate() }

            HStack(spacing: 8) {
                IconBox(systemImage: "speaker.wave.2") {
                    SpeechService.shared.speak(state.translateInput, language: state.translateSource)
                }
                Button("Очистить") {
                    state.translateInput = ""
                    state.translateOutput = ""
                }
                .buttonStyle(.plain)
                .font(.system(size: 13))
                .padding(.horizontal, 14)
                .frame(height: 34)
                .foregroundStyle(.secondary)
                .background(
                    RoundedRectangle(cornerRadius: 9, style: .continuous)
                        .fill(scheme == .dark ? Color.white.opacity(0.08) : Color.black.opacity(0.05))
                )
                .overlay(
                    RoundedRectangle(cornerRadius: 9, style: .continuous)
                        .strokeBorder(scheme == .dark ? Color.white.opacity(0.18) : Color.black.opacity(0.1), lineWidth: 0.5)
                )
                .contentShape(Rectangle())

                Spacer()
            }
        }
        .padding(20)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    }

    /// Fires a translation immediately (no debounce) — used when language /
    /// model changes and the user clearly wants the result refreshed.
    private func scheduleRetranslate() {
        debounceTask?.cancel()
        let trimmed = state.translateInput.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        TranslationEngine.shared.runTranslate()
    }
}

private struct TargetPane: View {
    @Environment(AppState.self) private var state
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(state.translateTarget.displayName.uppercased())
                .font(.system(size: 11, weight: .semibold))
                .tracking(1.2)
                .foregroundStyle(Color.olamaAccent)

            ScrollView {
                Text(state.translateOutput.isEmpty
                     ? "Здесь появится перевод…"
                     : state.translateOutput)
                    .font(.system(size: 18, weight: state.translateOutput.isEmpty ? .regular : .medium))
                    .foregroundStyle(state.translateOutput.isEmpty ? Color.secondary.opacity(0.5) : Color.primary)
                    .frame(maxWidth: .infinity, alignment: .topLeading)
                    .textSelection(.enabled)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)

            if let err = state.translateError {
                Text(err)
                    .font(.system(size: 12))
                    .foregroundStyle(.red)
            }

            HStack(spacing: 8) {
                Button {
                    let pb = NSPasteboard.general
                    pb.clearContents()
                    pb.setString(state.translateOutput, forType: .string)
                } label: {
                    HStack(spacing: 7) {
                        Image(systemName: "doc.on.doc")
                        Text("Копировать")
                    }
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(.white)
                    .padding(.horizontal, 16)
                    .frame(height: 34)
                    .background(
                        RoundedRectangle(cornerRadius: 9, style: .continuous)
                            .fill(Color.olamaAccent)
                    )
                }
                .buttonStyle(.plain)
                .disabled(state.translateOutput.isEmpty)

                IconBox(systemImage: "speaker.wave.2") {
                    SpeechService.shared.speak(state.translateOutput, language: state.translateTarget)
                }

                Spacer()
            }
        }
        .padding(20)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .background(scheme == .dark ? Color.white.opacity(0.03) : Color.black.opacity(0.02))
    }
}

/// 34×34 icon-only square button.
struct IconBox: View {
    let systemImage: String
    var action: () -> Void
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        Button(action: action) {
            Image(systemName: systemImage)
                .font(.system(size: 14, weight: .medium))
                .frame(width: 34, height: 34)
                .foregroundStyle(scheme == .dark ? Color(white: 0.95) : Color(white: 0.15))
                .background(
                    RoundedRectangle(cornerRadius: 9, style: .continuous)
                        .fill(scheme == .dark ? Color.white.opacity(0.08) : Color.black.opacity(0.05))
                )
                .overlay(
                    RoundedRectangle(cornerRadius: 9, style: .continuous)
                        .strokeBorder(scheme == .dark ? Color.white.opacity(0.18) : Color.black.opacity(0.1), lineWidth: 0.5)
                )
        }
        .buttonStyle(.plain)
    }
}
