//
//  EditorView.swift
//  OllamaTranslator
//

import SwiftUI

struct EditorView: View {
    @Environment(AppState.self) private var state
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        @Bindable var s = state
        VStack(spacing: 10) {
            // Top pane (source)
            VStack(alignment: .leading, spacing: 10) {
                HStack {
                    Text(state.editorSource.displayName.uppercased())
                        .font(.system(size: 11, weight: .semibold))
                        .tracking(1.2)
                        .foregroundStyle(.secondary)
                    Spacer()
                    Button {
                        let pb = NSPasteboard.general
                        pb.clearContents()
                        pb.setString(state.editorTopText, forType: .string)
                    } label: {
                        Label("Копировать", systemImage: "doc.on.doc")
                            .font(.system(size: 12, weight: .medium))
                            .padding(.horizontal, 11)
                            .frame(height: 28)
                            .foregroundStyle(.primary)
                            .background(
                                RoundedRectangle(cornerRadius: 8, style: .continuous)
                                    .fill(scheme == .dark ? Color.white.opacity(0.14) : Color.black.opacity(0.05))
                            )
                            .overlay(
                                RoundedRectangle(cornerRadius: 8, style: .continuous)
                                    .strokeBorder(scheme == .dark ? Color.white.opacity(0.18) : Color.black.opacity(0.1), lineWidth: 0.5)
                            )
                    }
                    .buttonStyle(.plain)
                }
                TextEditor(text: $s.editorTopText)
                    .font(.system(size: 17))
                    .scrollContentBackground(.hidden)
                    .background(Color.clear)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .overlay(alignment: .topLeading) {
                        if state.editorTopText.isEmpty {
                            Text("Пиши здесь на \(state.editorSource.displayName)…")
                                .font(.system(size: 17))
                                .foregroundStyle(.secondary.opacity(0.6))
                                .padding(.top, 8)
                                .allowsHitTesting(false)
                        }
                    }
            }
            .padding(16)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(
                RoundedRectangle(cornerRadius: 14, style: .continuous)
                    .fill(scheme == .dark ? Color.white.opacity(0.08) : Color.black.opacity(0.04))
            )
            .overlay(
                RoundedRectangle(cornerRadius: 14, style: .continuous)
                    .strokeBorder(scheme == .dark ? Color.white.opacity(0.14) : Color.black.opacity(0.08), lineWidth: 0.5)
            )

            // Swap divider
            HStack(spacing: 12) {
                Rectangle().fill(Color.secondary.opacity(0.25)).frame(height: 0.5)
                Button {
                    TranslationEngine.shared.runEditorTranslate()
                } label: {
                    HStack(spacing: 8) {
                        if state.isEditorTranslating {
                            ProgressView().controlSize(.small)
                        } else {
                            Image(systemName: "arrow.left.arrow.right")
                                .font(.system(size: 13, weight: .semibold))
                        }
                        Text("Перевести на \(state.editorTarget.displayName)")
                    }
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(Color.olamaAccent)
                    .padding(.horizontal, 16)
                    .frame(height: 36)
                    .background(
                        Capsule().fill(scheme == .dark ? Color.white.opacity(0.14) : Color.black.opacity(0.05))
                    )
                    .overlay(
                        Capsule().strokeBorder(scheme == .dark ? Color.white.opacity(0.2) : Color.black.opacity(0.12), lineWidth: 0.5)
                    )
                }
                .buttonStyle(.plain)
                .disabled(state.editorTopText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)

                Button {
                    state.swapEditorLanguages()
                } label: {
                    Image(systemName: "arrow.up.arrow.down")
                        .font(.system(size: 13, weight: .semibold))
                        .frame(width: 36, height: 36)
                        .foregroundStyle(.secondary)
                        .background(
                            Capsule().fill(scheme == .dark ? Color.white.opacity(0.1) : Color.black.opacity(0.04))
                        )
                }
                .buttonStyle(.plain)
                .help("Поменять языки")

                Rectangle().fill(Color.secondary.opacity(0.25)).frame(height: 0.5)
            }

            // Bottom pane (target, accented)
            VStack(alignment: .leading, spacing: 10) {
                HStack {
                    Text(state.editorTarget.displayName.uppercased())
                        .font(.system(size: 11, weight: .semibold))
                        .tracking(1.2)
                        .foregroundStyle(Color.olamaAccent)
                    Spacer()
                    Button {
                        let pb = NSPasteboard.general
                        pb.clearContents()
                        pb.setString(state.editorBottomText, forType: .string)
                    } label: {
                        Label("Копировать", systemImage: "doc.on.doc")
                            .font(.system(size: 12, weight: .medium))
                            .padding(.horizontal, 11)
                            .frame(height: 28)
                            .foregroundStyle(.primary)
                            .background(
                                RoundedRectangle(cornerRadius: 8, style: .continuous)
                                    .fill(scheme == .dark ? Color.white.opacity(0.14) : Color.black.opacity(0.05))
                            )
                    }
                    .buttonStyle(.plain)
                }
                TextEditor(text: $s.editorBottomText)
                    .font(.system(size: 17, weight: .medium))
                    .scrollContentBackground(.hidden)
                    .background(Color.clear)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .overlay(alignment: .topLeading) {
                        if state.editorBottomText.isEmpty {
                            Text("Здесь появится перевод…")
                                .font(.system(size: 17))
                                .foregroundStyle(.secondary.opacity(0.5))
                                .padding(.top, 8)
                                .allowsHitTesting(false)
                        }
                    }
                Text("Нажми кнопку выше, чтобы получить перевод, или продолжай писать здесь.")
                    .font(.system(size: 12))
                    .foregroundStyle(.secondary)
            }
            .padding(16)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(
                RoundedRectangle(cornerRadius: 14, style: .continuous)
                    .fill(Color.olamaAccent.opacity(0.08))
            )
            .overlay(
                RoundedRectangle(cornerRadius: 14, style: .continuous)
                    .strokeBorder(Color.olamaAccent.opacity(0.3), lineWidth: 0.5)
            )
        }
        .padding(22)
    }
}
