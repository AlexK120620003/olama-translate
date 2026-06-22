//
//  TranslationEngine.swift
//  OllamaTranslator
//
//  Bridges AppState <-> OllamaService for the four UI surfaces.
//

import Foundation

@MainActor
final class TranslationEngine {
    static let shared = TranslationEngine()

    private var translateTask: Task<Void, Never>?
    private var chatTask: Task<Void, Never>?
    private var editorTask: Task<Void, Never>?

    private init() {}

    /// Accumulates streamed tokens and flushes them in ~50 ms batches so the
    /// UI re-renders only ~20 times/sec instead of on every token. Cuts
    /// SwiftUI layout cost dramatically on long outputs and helps reduce the
    /// sustained GPU activity that makes M-series MacBooks coil-whine.
    final class TokenBatcher {
        private var buffer = ""
        private var pending = false
        private let apply: @MainActor (String) -> Void
        private let interval: TimeInterval

        init(interval: TimeInterval = 0.05,
             apply: @MainActor @escaping (String) -> Void) {
            self.interval = interval
            self.apply = apply
        }

        @MainActor
        func feed(_ piece: String) {
            buffer.append(piece)
            guard !pending else { return }
            pending = true
            DispatchQueue.main.asyncAfter(deadline: .now() + interval) { [weak self] in
                guard let self else { return }
                let chunk = self.buffer
                self.buffer = ""
                self.pending = false
                self.apply(chunk)
            }
        }

        /// Force-flush any buffered tokens immediately. Called at stream end.
        @MainActor
        func flush() {
            guard !buffer.isEmpty else { return }
            let chunk = buffer
            buffer = ""
            apply(chunk)
        }
    }

    // MARK: - Health

    func refreshHealth() async {
        let state = AppState.shared
        await OllamaService.shared.setBaseURL(state.ollamaURL)
        let ollamaOK = await OllamaService.shared.ping()
        state.serverConnected = ollamaOK
        if ollamaOK {
            if let list = try? await OllamaService.shared.listModels() {
                state.availableModels = list
                if !list.contains(state.model), let first = list.first {
                    state.model = first
                    state.persist()
                }
            }
        }
        state.geminiHasKey =
            (KeychainHelper.read(account: KeychainHelper.Account.geminiAPIKey) ?? "").isEmpty == false
        state.geminiConnected = state.geminiHasKey ? await GeminiService.shared.ping() : false
    }

    // MARK: - Provider dispatch

    /// Run the active provider's streaming endpoint. Encapsulates the
    /// switch over Ollama / Gemini so callers don't repeat themselves.
    private func runStream(prompt: String, onToken: @Sendable @escaping (String) async -> Void) async throws {
        let provider = AppState.shared.provider
        let model = provider == .ollama
            ? AppState.shared.model
            : AppState.shared.geminiModel
        switch provider {
        case .ollama:
            try await OllamaService.shared.generateStream(model: model, prompt: prompt, onToken: onToken)
        case .gemini:
            try await GeminiService.shared.generateStream(model: model, prompt: prompt, onToken: onToken)
        }
    }

    private func errorMessage(_ error: Error) -> String {
        if let e = error as? OllamaError { return e.errorDescription ?? "\(error)" }
        if let e = error as? GeminiError { return e.errorDescription ?? "\(error)" }
        return error.localizedDescription
    }

    // MARK: - Translate tab

    func runTranslate() {
        let state = AppState.shared
        let text = state.translateInput.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty else { return }
        translateTask?.cancel()
        state.translateOutput = ""
        state.translateError = nil
        state.isTranslating = true
        let source = state.translateSource
        let target = state.translateTarget
        let model = state.model
        let prompt = PromptBuilder.translate(text: text, source: source, target: target)

        let batcher = TokenBatcher { chunk in
            AppState.shared.translateOutput.append(chunk)
        }

        translateTask = Task { [weak self] in
            guard let self else { return }
            defer {
                Task { @MainActor in batcher.flush() }
                state.isTranslating = false
            }
            do {
                try await self.runStream(prompt: prompt) { piece in
                    await MainActor.run { batcher.feed(piece) }
                }
            } catch {
                state.translateError = self.errorMessage(error)
            }
            _ = self
        }
    }

    func cancelTranslate() {
        translateTask?.cancel()
        AppState.shared.isTranslating = false
    }

    // MARK: - Popup translation (used by NSServices / hotkey)

    func translateForPopup(text: String,
                           source: Language,
                           target: Language,
                           onToken: @MainActor @escaping (String) -> Void,
                           onError: @MainActor @escaping (String) -> Void,
                           onDone: @MainActor @escaping () -> Void) {
        let prompt = PromptBuilder.translate(text: text, source: source, target: target)
        let batcher = TokenBatcher { chunk in onToken(chunk) }
        Task { [weak self] in
            guard let self else { return }
            do {
                try await self.runStream(prompt: prompt) { piece in
                    await MainActor.run { batcher.feed(piece) }
                }
                await MainActor.run {
                    batcher.flush()
                    onDone()
                }
            } catch {
                let msg = self.errorMessage(error)
                await MainActor.run {
                    batcher.flush()
                    onError(msg)
                }
            }
        }
    }

    // MARK: - Chat tab

    func sendChat() {
        let state = AppState.shared
        let text = state.chatDraft.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty, !state.isChatStreaming else { return }
        let history = state.chatMessages
        state.chatMessages.append(ChatMessage(role: .user, text: text))
        state.chatDraft = ""
        let assistantId = ChatMessage(role: .assistant, text: "")
        state.chatMessages.append(assistantId)
        state.isChatStreaming = true

        let prompt = PromptBuilder.chat(history: history, newMessage: text)

        let batcher = TokenBatcher { chunk in
            if let idx = AppState.shared.chatMessages.lastIndex(where: { $0.role == .assistant }) {
                AppState.shared.chatMessages[idx].text.append(chunk)
            }
        }

        chatTask?.cancel()
        chatTask = Task { [weak self] in
            guard let self else { return }
            defer {
                Task { @MainActor in batcher.flush() }
                state.isChatStreaming = false
            }
            do {
                try await self.runStream(prompt: prompt) { piece in
                    await MainActor.run { batcher.feed(piece) }
                }
            } catch {
                let msg = self.errorMessage(error)
                if let idx = state.chatMessages.lastIndex(where: { $0.role == .assistant }) {
                    state.chatMessages[idx].text = "⚠️ " + msg
                }
            }
        }
    }

    func cancelChat() {
        chatTask?.cancel()
        AppState.shared.isChatStreaming = false
    }

    // MARK: - Editor tab

    func runEditorTranslate() {
        let state = AppState.shared
        let text = state.editorTopText.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty else { return }
        editorTask?.cancel()
        state.editorBottomText = ""
        state.isEditorTranslating = true
        let prompt = PromptBuilder.translate(text: text, source: state.editorSource, target: state.editorTarget)
        let batcher = TokenBatcher { chunk in
            AppState.shared.editorBottomText.append(chunk)
        }

        editorTask = Task { [weak self] in
            guard let self else { return }
            defer {
                Task { @MainActor in batcher.flush() }
                state.isEditorTranslating = false
            }
            do {
                try await self.runStream(prompt: prompt) { piece in
                    await MainActor.run { batcher.feed(piece) }
                }
            } catch {
                state.editorBottomText = "⚠️ " + self.errorMessage(error)
            }
        }
    }
}
