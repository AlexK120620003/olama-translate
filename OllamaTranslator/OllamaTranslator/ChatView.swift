//
//  ChatView.swift
//  OllamaTranslator
//

import SwiftUI

struct ChatView: View {
    @Environment(AppState.self) private var state
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        @Bindable var s = state
        VStack(spacing: 0) {
            // Toolbar
            HStack(spacing: 10) {
                Menu {
                    ForEach(state.availableModels, id: \.self) { name in
                        Button(name) {
                            state.model = name
                            state.persist()
                        }
                    }
                    if state.availableModels.isEmpty {
                        Text("Нет доступных моделей").foregroundStyle(.secondary)
                    }
                } label: {
                    HStack(spacing: 8) {
                        Circle().fill(Color(red: 40/255, green: 200/255, blue: 64/255)).frame(width: 7, height: 7)
                        Text(state.model)
                            .font(.system(size: 13, weight: .medium))
                        Image(systemName: "chevron.down").font(.system(size: 10, weight: .semibold)).opacity(0.6)
                    }
                    .foregroundStyle(scheme == .dark ? Color(white: 0.95) : Color(white: 0.1))
                    .padding(.horizontal, 12)
                    .frame(height: 32)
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

                Text("Локально · приватно · офлайн")
                    .font(.system(size: 12))
                    .foregroundStyle(.secondary)

                Spacer()

                if !state.chatMessages.isEmpty {
                    Button("Очистить чат") {
                        TranslationEngine.shared.cancelChat()
                        state.chatMessages.removeAll()
                    }
                    .buttonStyle(.plain)
                    .font(.system(size: 12))
                    .foregroundStyle(.secondary)
                }
            }
            .padding(.horizontal, 18)
            .padding(.vertical, 12)
            .overlay(alignment: .bottom) { Divider().opacity(0.4) }

            // Messages
            ScrollViewReader { proxy in
                ScrollView {
                    VStack(alignment: .leading, spacing: 16) {
                        if state.chatMessages.isEmpty {
                            EmptyChatHint()
                                .padding(.top, 40)
                        }
                        ForEach(state.chatMessages) { msg in
                            ChatBubble(message: msg)
                                .id(msg.id)
                        }
                        if state.isChatStreaming {
                            HStack(spacing: 6) {
                                Circle().fill(Color.secondary).frame(width: 6, height: 6)
                                Text("\(state.model) печатает…")
                            }
                            .font(.system(size: 13))
                            .foregroundStyle(.secondary)
                        }
                    }
                    .padding(20)
                }
                .onChange(of: state.chatMessages.last?.text) { _, _ in
                    if let id = state.chatMessages.last?.id {
                        withAnimation(.easeOut(duration: 0.2)) {
                            proxy.scrollTo(id, anchor: .bottom)
                        }
                    }
                }
            }

            // Suggestion chips + composer
            VStack(spacing: 10) {
                HStack(spacing: 8) {
                    SuggestionChip(label: "Объясни") { state.chatDraft = "Объясни: " }
                    SuggestionChip(label: "Перефразируй") { state.chatDraft = "Перефразируй: " }
                    SuggestionChip(label: "Исправь грамматику") { state.chatDraft = "Исправь грамматику: " }
                    Spacer()
                }

                HStack(spacing: 8) {
                    TextField("Спроси что угодно у локальной модели…", text: $s.chatDraft, axis: .vertical)
                        .textFieldStyle(.plain)
                        .font(.system(size: 14))
                        .lineLimit(1...5)
                        .padding(.horizontal, 14)
                        .padding(.vertical, 9)
                        .onSubmit { TranslationEngine.shared.sendChat() }

                    Button {
                        TranslationEngine.shared.sendChat()
                    } label: {
                        Image(systemName: state.isChatStreaming ? "stop.fill" : "paperplane.fill")
                            .font(.system(size: 14, weight: .semibold))
                            .frame(width: 36, height: 36)
                            .foregroundStyle(.white)
                            .background(
                                RoundedRectangle(cornerRadius: 10, style: .continuous)
                                    .fill(Color.olamaAccent)
                            )
                    }
                    .buttonStyle(.plain)
                    .disabled(!state.isChatStreaming && state.chatDraft.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                }
                .padding(.horizontal, 4)
                .padding(.vertical, 4)
                .background(
                    RoundedRectangle(cornerRadius: 14, style: .continuous)
                        .fill(scheme == .dark ? Color.white.opacity(0.08) : Color.black.opacity(0.04))
                )
                .overlay(
                    RoundedRectangle(cornerRadius: 14, style: .continuous)
                        .strokeBorder(scheme == .dark ? Color.white.opacity(0.16) : Color.black.opacity(0.1), lineWidth: 0.5)
                )
            }
            .padding(.horizontal, 16)
            .padding(.bottom, 14)
            .padding(.top, 8)
        }
    }
}

private struct EmptyChatHint: View {
    var body: some View {
        VStack(spacing: 10) {
            AppIconBadge(size: 48, corner: 12)
            Text("Поговори с локальной моделью")
                .font(.system(size: 16, weight: .semibold))
            Text("Спроси про грамматику, попроси перефразировать или объяснить значение.")
                .font(.system(size: 13))
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
                .frame(maxWidth: 380)
        }
        .frame(maxWidth: .infinity)
    }
}

private struct ChatBubble: View {
    let message: ChatMessage
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        HStack {
            if message.role == .user { Spacer(minLength: 40) }
            Text(message.text.isEmpty ? " " : message.text)
                .font(.system(size: 14.5))
                .foregroundStyle(message.role == .user ? Color.white : Color.primary)
                .padding(.horizontal, 15)
                .padding(.vertical, 11)
                .background(bubbleBackground)
                .clipShape(bubbleShape)
                .textSelection(.enabled)
            if message.role == .assistant { Spacer(minLength: 40) }
        }
        .frame(maxWidth: .infinity, alignment: message.role == .user ? .trailing : .leading)
    }

    private var bubbleShape: UnevenRoundedRectangle {
        let r: CGFloat = 16
        if message.role == .user {
            return UnevenRoundedRectangle(cornerRadii: .init(topLeading: r, bottomLeading: r, bottomTrailing: 4, topTrailing: r))
        } else {
            return UnevenRoundedRectangle(cornerRadii: .init(topLeading: r, bottomLeading: 4, bottomTrailing: r, topTrailing: r))
        }
    }

    @ViewBuilder
    private var bubbleBackground: some View {
        if message.role == .user {
            Color.olamaAccent
        } else {
            (scheme == .dark ? Color.white.opacity(0.08) : Color.black.opacity(0.04))
                .overlay(
                    bubbleShape.strokeBorder(scheme == .dark ? Color.white.opacity(0.12) : Color.black.opacity(0.08), lineWidth: 0.5)
                )
        }
    }
}

private struct SuggestionChip: View {
    let label: String
    var action: () -> Void
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        Button(action: action) {
            Text(label)
                .font(.system(size: 12, weight: .medium))
                .padding(.horizontal, 12)
                .padding(.vertical, 6)
                .background(
                    Capsule().fill(scheme == .dark ? Color.white.opacity(0.08) : Color.black.opacity(0.04))
                )
                .overlay(
                    Capsule().strokeBorder(scheme == .dark ? Color.white.opacity(0.14) : Color.black.opacity(0.08), lineWidth: 0.5)
                )
                .foregroundStyle(.primary)
        }
        .buttonStyle(.plain)
    }
}
