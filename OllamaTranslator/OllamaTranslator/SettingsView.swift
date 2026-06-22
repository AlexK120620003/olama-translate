//
//  SettingsView.swift
//  OllamaTranslator
//

import SwiftUI

struct SettingsView: View {
    @Environment(AppState.self) private var state
    @Environment(\.colorScheme) private var scheme

    private var simulateModeWarning: String? {
        guard state.provider == .ollama, state.captureMode == .simulateCopy else { return nil }
        return "⚠️ Эта связка (Ollama + симуляция) может вызывать тонкий писк (coil whine) на M-series Mac. Переключись на «Только из буфера обмена» или выбери провайдер Gemini, чтобы убрать звук полностью."
    }

    var body: some View {
        @Bindable var s = state
        ScrollView {
            VStack(alignment: .leading, spacing: 22) {
                // Provider section
                SectionLabel(text: "Провайдер")
                SettingsGroup {
                    SettingsRow(title: "Где считать перевод",
                                subtitle: state.provider == .ollama
                                    ? "Локально — приватно, бесплатно, но греет ноутбук"
                                    : "Google Gemini — быстро и тихо, нужен интернет") {
                        Picker("", selection: $s.provider) {
                            ForEach(AppState.Provider.allCases, id: \.self) { p in
                                Text(p.label).tag(p)
                            }
                        }
                        .pickerStyle(.segmented)
                        .frame(width: 320)
                        .onChange(of: state.provider) { _, _ in
                            state.persist()
                            Task { await TranslationEngine.shared.refreshHealth() }
                        }
                    }
                }

                // Per-provider configuration
                if state.provider == .ollama {
                    SectionLabel(text: "Ollama")
                    SettingsGroup {
                        SettingsRow(title: "Модель Ollama") {
                            Menu {
                                ForEach(state.availableModels, id: \.self) { name in
                                    Button(name) {
                                        state.model = name
                                        state.persist()
                                    }
                                }
                                if state.availableModels.isEmpty {
                                    Text("Сначала установи модель: ollama pull \(state.model)")
                                        .foregroundStyle(.secondary)
                                }
                            } label: { pillLabel(state.model) }
                                .menuStyle(.borderlessButton)
                                .menuIndicator(.hidden)
                                .fixedSize()
                        }

                        SettingsRow(title: "Адрес сервера",
                                    subtitle: state.ollamaURL.replacingOccurrences(of: "http://", with: "")) {
                            HStack(spacing: 6) {
                                Circle().fill(state.serverConnected ? Color(red: 48/255, green: 209/255, blue: 88/255) : .red)
                                    .frame(width: 7, height: 7)
                                Text(state.serverConnected ? "Подключено" : "Нет соединения")
                                    .font(.system(size: 13, weight: .medium))
                                    .foregroundStyle(state.serverConnected ? Color(red: 48/255, green: 209/255, blue: 88/255) : .red)
                            }
                        }

                        SettingsRow(title: "URL Ollama") {
                            TextField("http://localhost:11434", text: $s.ollamaURL)
                                .textFieldStyle(.roundedBorder)
                                .frame(width: 220)
                                .onSubmit {
                                    Task { await TranslationEngine.shared.refreshHealth() }
                                }
                        }
                    }
                } else {
                    SectionLabel(text: "Gemini")
                    SettingsGroup {
                        SettingsRow(title: "Модель Gemini") {
                            Menu {
                                ForEach(GeminiService.supportedModels, id: \.id) { m in
                                    Button(m.label) {
                                        state.geminiModel = m.id
                                        state.persist()
                                    }
                                }
                            } label: { pillLabel(state.activeModelLabel) }
                                .menuStyle(.borderlessButton)
                                .menuIndicator(.hidden)
                                .fixedSize()
                        }

                        SettingsRow(title: "API-ключ Google AI Studio",
                                    subtitle: state.geminiHasKey
                                        ? "Сохранён в Keychain (зашифрован)"
                                        : "Получи на aistudio.google.com → Get API key, вставь сюда") {
                            GeminiAPIKeyField()
                        }

                        SettingsRow(title: "Статус подключения") {
                            HStack(spacing: 6) {
                                Circle().fill(state.geminiConnected ? Color(red: 48/255, green: 209/255, blue: 88/255) : .red)
                                    .frame(width: 7, height: 7)
                                Text(state.geminiConnected ? "Подключено" : (state.geminiHasKey ? "Не отвечает" : "Нет ключа"))
                                    .font(.system(size: 13, weight: .medium))
                                    .foregroundStyle(state.geminiConnected ? Color(red: 48/255, green: 209/255, blue: 88/255) : .red)
                            }
                        }
                    }
                }

                // Language + theme
                SectionLabel(text: "Языки и тема")
                SettingsGroup {
                    SettingsRow(title: "Источник по умолчанию") {
                        LanguageMenu(language: $s.translateSource)
                    }
                    SettingsRow(title: "Цель по умолчанию") {
                        LanguageMenu(language: $s.translateTarget)
                    }
                    SettingsRow(title: "Тема") {
                        Picker("", selection: $s.theme) {
                            ForEach(ThemeMode.allCases, id: \.self) { mode in
                                Text(mode.label).tag(mode)
                            }
                        }
                        .pickerStyle(.segmented)
                        .frame(width: 280)
                        .onChange(of: state.theme) { _, _ in state.persist() }
                    }
                }

                // Hotkeys and launch
                SectionLabel(text: "Горячие клавиши и запуск")
                SettingsGroup {
                    SettingsRow(title: "Глобальный хоткей",
                                subtitle: state.hotkeyEnabled
                                    ? "Сейчас: \(Shortcut.description(keyCode: state.hotkeyKeyCode, modifiers: state.hotkeyModifiers))"
                                    : "Отключено") {
                        Toggle("", isOn: $s.hotkeyEnabled)
                            .labelsHidden()
                            .toggleStyle(.switch)
                            .tint(Color.olamaAccent)
                            .onChange(of: state.hotkeyEnabled) { _, _ in
                                HotkeyManager.shared.install()
                                state.persist()
                            }
                    }
                    if state.hotkeyEnabled {
                        SettingsRow(title: "Комбинация клавиш",
                                    subtitle: Shortcut.collisionWarning(
                                        keyCode: state.hotkeyKeyCode,
                                        modifiers: state.hotkeyModifiers)) {
                            HotkeyPicker()
                        }
                        SettingsRow(title: "Разрешение Accessibility",
                                    subtitle: HotkeyManager.hasAccessibilityPermission
                                        ? "Дано — хоткей может читать выделенный текст из других приложений"
                                        : "Не дано — без него хоткей будет переводить только содержимое буфера обмена") {
                            AccessibilityStatusBadge()
                        }
                        SettingsRow(title: "Способ чтения текста",
                                    subtitle: simulateModeWarning ??
                                        (state.captureMode == .simulateCopy
                                            ? "Хоткей сам выполнит ⌘C на выделении"
                                            : "Сначала скопируй текст ⌘C, потом нажми хоткей. Полезно если симуляция бипкает в каком-то приложении.")) {
                            Menu {
                                ForEach(AppState.CaptureMode.allCases, id: \.self) { mode in
                                    Button(mode.label) {
                                        state.captureMode = mode
                                        state.persist()
                                    }
                                }
                            } label: {
                                HStack(spacing: 6) {
                                    Text(state.captureMode == .simulateCopy ? "Симулировать ⌘C" : "Только буфер")
                                        .font(.system(size: 13))
                                    Image(systemName: "chevron.down")
                                        .font(.system(size: 10, weight: .semibold))
                                        .opacity(0.6)
                                }
                                .padding(.horizontal, 12)
                                .frame(height: 30)
                                .background(
                                    RoundedRectangle(cornerRadius: 8, style: .continuous)
                                        .fill(scheme == .dark ? Color.white.opacity(0.14) : Color.black.opacity(0.05))
                                )
                                .overlay(
                                    RoundedRectangle(cornerRadius: 8, style: .continuous)
                                        .strokeBorder(scheme == .dark ? Color.white.opacity(0.18) : Color.black.opacity(0.1), lineWidth: 0.5)
                                )
                            }
                            .menuStyle(.borderlessButton)
                            .menuIndicator(.hidden)
                            .fixedSize()
                        }
                    }
                    SettingsRow(title: "Показывать в строке меню") {
                        Toggle("", isOn: $s.showInMenuBar)
                            .labelsHidden()
                            .toggleStyle(.switch)
                            .tint(Color.olamaAccent)
                    }
                    SettingsRow(title: "Запускать при входе") {
                        Toggle("", isOn: $s.launchAtLogin)
                            .labelsHidden()
                            .toggleStyle(.switch)
                            .tint(Color.olamaAccent)
                    }
                }

                Text("Чтобы пункт «Translate with Ollama» появился в системном меню «Services», скопируйте собранное приложение в /Applications и запустите его хотя бы один раз. macOS зарегистрирует сервис автоматически.")
                    .font(.system(size: 12))
                    .foregroundStyle(.secondary)
                    .padding(.top, 6)
            }
            .padding(24)
            .frame(maxWidth: .infinity, alignment: .topLeading)
        }
    }
}

private struct SettingsGroup<Content: View>: View {
    @ViewBuilder var content: Content
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        VStack(spacing: 0) {
            content
        }
        .background(
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .fill(scheme == .dark ? Color.white.opacity(0.08) : Color.black.opacity(0.04))
        )
        .overlay(
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .strokeBorder(scheme == .dark ? Color.white.opacity(0.12) : Color.black.opacity(0.08), lineWidth: 0.5)
        )
    }
}

private struct SettingsRow<Trailing: View>: View {
    let title: String
    var subtitle: String? = nil
    @ViewBuilder var trailing: Trailing

    var body: some View {
        VStack(spacing: 0) {
            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    Text(title)
                        .font(.system(size: 14))
                    if let subtitle {
                        Text(subtitle)
                            .font(.system(size: 12))
                            .foregroundStyle(.secondary)
                    }
                }
                Spacer()
                trailing
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 13)
            Divider().opacity(0.4)
        }
    }
}

private struct LanguageMenu: View {
    @Binding var language: Language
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
                Image(systemName: "chevron.down").font(.system(size: 10, weight: .semibold)).opacity(0.6)
            }
            .font(.system(size: 13))
            .padding(.horizontal, 12)
            .frame(height: 30)
            .background(
                RoundedRectangle(cornerRadius: 8, style: .continuous)
                    .fill(scheme == .dark ? Color.white.opacity(0.14) : Color.black.opacity(0.05))
            )
            .overlay(
                RoundedRectangle(cornerRadius: 8, style: .continuous)
                    .strokeBorder(scheme == .dark ? Color.white.opacity(0.18) : Color.black.opacity(0.1), lineWidth: 0.5)
            )
        }
        .menuStyle(.borderlessButton)
        .menuIndicator(.hidden)
        .fixedSize()
    }
}

// MARK: - Accessibility status

private struct AccessibilityStatusBadge: View {
    @State private var granted: Bool = HotkeyManager.hasAccessibilityPermission
    @State private var ticker: Timer?

    var body: some View {
        HStack(spacing: 8) {
            HStack(spacing: 5) {
                Circle()
                    .fill(granted ? Color(red: 48/255, green: 209/255, blue: 88/255) : .red)
                    .frame(width: 7, height: 7)
                Text(granted ? "Дано" : "Не дано")
                    .font(.system(size: 13, weight: .medium))
                    .foregroundStyle(granted ? Color(red: 48/255, green: 209/255, blue: 88/255) : .red)
            }
            if !granted {
                Button("Открыть Настройки") {
                    HotkeyManager.openAccessibilitySettings()
                }
                .buttonStyle(ChipButtonStyle(prominent: true))
            }
        }
        .onAppear {
            // Re-poll periodically while the user is in Settings — the moment
            // they grant permission in System Settings, the badge flips.
            ticker = Timer.scheduledTimer(withTimeInterval: 1.5, repeats: true) { _ in
                Task { @MainActor in
                    granted = HotkeyManager.hasAccessibilityPermission
                }
            }
        }
        .onDisappear { ticker?.invalidate() }
    }
}

// MARK: - Pill-shaped menu label (used by model pickers)

@MainActor
private func pillLabel(_ text: String) -> some View {
    PillLabel(text: text)
}

private struct PillLabel: View {
    let text: String
    @Environment(\.colorScheme) private var scheme
    var body: some View {
        HStack(spacing: 8) {
            Text(text)
            Image(systemName: "chevron.down")
                .font(.system(size: 10, weight: .semibold))
                .opacity(0.6)
        }
        .font(.system(size: 13))
        .padding(.horizontal, 12)
        .frame(height: 30)
        .background(
            RoundedRectangle(cornerRadius: 8, style: .continuous)
                .fill(scheme == .dark ? Color.white.opacity(0.14) : Color.black.opacity(0.05))
        )
        .overlay(
            RoundedRectangle(cornerRadius: 8, style: .continuous)
                .strokeBorder(scheme == .dark ? Color.white.opacity(0.18) : Color.black.opacity(0.1), lineWidth: 0.5)
        )
    }
}

// MARK: - Gemini API key field

private struct GeminiAPIKeyField: View {
    @Environment(AppState.self) private var state
    @State private var draftKey: String = ""
    @State private var revealed: Bool = false

    var body: some View {
        HStack(spacing: 6) {
            Group {
                if revealed {
                    TextField("AIza…", text: $draftKey)
                } else {
                    SecureField("AIza…", text: $draftKey)
                }
            }
            .textFieldStyle(.roundedBorder)
            .frame(width: 220)

            Button {
                revealed.toggle()
            } label: {
                Image(systemName: revealed ? "eye.slash" : "eye")
                    .font(.system(size: 12))
                    .foregroundStyle(.secondary)
            }
            .buttonStyle(.plain)

            Button("Сохранить") {
                let trimmed = draftKey.trimmingCharacters(in: .whitespacesAndNewlines)
                guard !trimmed.isEmpty else { return }
                KeychainHelper.write(trimmed, account: KeychainHelper.Account.geminiAPIKey)
                state.geminiHasKey = true
                draftKey = ""
                Task { await TranslationEngine.shared.refreshHealth() }
            }
            .buttonStyle(.borderedProminent)
            .controlSize(.small)
            .disabled(draftKey.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)

            if state.geminiHasKey {
                Button("Удалить") {
                    KeychainHelper.delete(account: KeychainHelper.Account.geminiAPIKey)
                    state.geminiHasKey = false
                    state.geminiConnected = false
                }
                .buttonStyle(.bordered)
                .controlSize(.small)
            }
        }
    }
}

// MARK: - Hotkey picker

private struct HotkeyPicker: View {
    @Environment(AppState.self) private var state
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        HStack(spacing: 8) {
            // Modifier toggles — Ctrl, Opt, Shift, Cmd.
            modifierChip("⌃", mask: Shortcut.ctrl)
            modifierChip("⌥", mask: Shortcut.opt)
            modifierChip("⇧", mask: Shortcut.shift)
            modifierChip("⌘", mask: Shortcut.cmd)

            // Key picker.
            Menu {
                ForEach(Shortcut.keyMap, id: \.code) { item in
                    Button(item.label) {
                        HotkeyManager.shared.updateBinding(
                            keyCode: item.code,
                            modifiers: state.hotkeyModifiers
                        )
                    }
                }
            } label: {
                HStack(spacing: 6) {
                    Text(Shortcut.keyLabel(for: state.hotkeyKeyCode))
                        .font(.system(size: 13, weight: .semibold, design: .monospaced))
                    Image(systemName: "chevron.down")
                        .font(.system(size: 9, weight: .semibold))
                        .opacity(0.6)
                }
                .padding(.horizontal, 12)
                .frame(height: 28)
                .background(
                    RoundedRectangle(cornerRadius: 7, style: .continuous)
                        .fill(scheme == .dark ? Color.white.opacity(0.14) : Color.black.opacity(0.05))
                )
                .overlay(
                    RoundedRectangle(cornerRadius: 7, style: .continuous)
                        .strokeBorder(scheme == .dark ? Color.white.opacity(0.18) : Color.black.opacity(0.1), lineWidth: 0.5)
                )
            }
            .menuStyle(.borderlessButton)
            .menuIndicator(.hidden)
            .fixedSize()
        }
    }

    @ViewBuilder
    private func modifierChip(_ glyph: String, mask: UInt32) -> some View {
        let active = (state.hotkeyModifiers & mask) != 0
        Button {
            var newMods = state.hotkeyModifiers ^ mask
            // A global hotkey must include at least one of ⌘/⌃/⌥, otherwise
            // it just types characters globally and causes system beeps.
            // Shift alone is NOT a valid global hotkey modifier on macOS.
            let strongMods = Shortcut.cmd | Shortcut.ctrl | Shortcut.opt
            if (newMods & strongMods) == 0 {
                // The user just turned off the last "strong" modifier. Force
                // Option back on so we always have something valid.
                newMods |= Shortcut.opt
            }
            HotkeyManager.shared.updateBinding(
                keyCode: state.hotkeyKeyCode,
                modifiers: newMods
            )
        } label: {
            Text(glyph)
                .font(.system(size: 13, weight: .semibold, design: .monospaced))
                .frame(width: 28, height: 28)
                .foregroundStyle(active ? Color.white : Color.primary)
                .background(
                    RoundedRectangle(cornerRadius: 7, style: .continuous)
                        .fill(active ? Color.olamaAccent
                              : (scheme == .dark ? Color.white.opacity(0.10) : Color.black.opacity(0.05)))
                )
                .overlay(
                    RoundedRectangle(cornerRadius: 7, style: .continuous)
                        .strokeBorder(scheme == .dark ? Color.white.opacity(0.16) : Color.black.opacity(0.1), lineWidth: 0.5)
                )
        }
        .buttonStyle(.plain)
    }
}
