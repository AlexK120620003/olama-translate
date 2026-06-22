//
//  OllamaService.swift
//  OllamaTranslator
//
//  Streaming HTTP client for Ollama.
//

import Foundation

enum OllamaError: LocalizedError {
    case notRunning
    case modelMissing(String)
    case http(Int)
    case transport(Error)
    case cancelled

    var errorDescription: String? {
        switch self {
        case .notRunning:
            return "Ollama не запущена. Запусти: ollama serve"
        case .modelMissing(let m):
            return "Модель \(m) не найдена. Установи: ollama pull \(m)"
        case .http(let code):
            return "Ошибка сервера Ollama (HTTP \(code))"
        case .transport(let err):
            return "Сетевая ошибка: \(err.localizedDescription)"
        case .cancelled:
            return "Запрос отменён"
        }
    }
}

nonisolated struct OllamaGenerateChunk: Decodable, Sendable {
    let response: String?
    let done: Bool?
    let error: String?
}

nonisolated struct OllamaTagsResponse: Decodable, Sendable {
    nonisolated struct Model: Decodable, Sendable { let name: String }
    let models: [Model]
}

actor OllamaService {
    static let shared = OllamaService()

    private var baseURL: URL = URL(string: "http://localhost:11434")!

    private lazy var session: URLSession = {
        let cfg = URLSessionConfiguration.default
        cfg.timeoutIntervalForRequest = 120
        cfg.timeoutIntervalForResource = 600
        cfg.waitsForConnectivity = false
        return URLSession(configuration: cfg)
    }()

    func setBaseURL(_ s: String) {
        if let u = URL(string: s) { baseURL = u }
    }

    // MARK: - Health & models

    func ping() async -> Bool {
        var req = URLRequest(url: baseURL.appendingPathComponent("api/tags"))
        req.timeoutInterval = 3
        do {
            let (_, resp) = try await session.data(for: req)
            return (resp as? HTTPURLResponse)?.statusCode == 200
        } catch {
            return false
        }
    }

    func listModels() async throws -> [String] {
        let req = URLRequest(url: baseURL.appendingPathComponent("api/tags"))
        do {
            let (data, resp) = try await session.data(for: req)
            guard let http = resp as? HTTPURLResponse else { throw OllamaError.notRunning }
            guard http.statusCode == 200 else { throw OllamaError.http(http.statusCode) }
            let decoded = try JSONDecoder().decode(OllamaTagsResponse.self, from: data)
            return decoded.models.map(\.name)
        } catch let e as OllamaError {
            throw e
        } catch let urlError as URLError where urlError.code == .cannotConnectToHost
            || urlError.code == .cannotFindHost
            || urlError.code == .timedOut
            || urlError.code == .networkConnectionLost {
            throw OllamaError.notRunning
        } catch {
            throw OllamaError.transport(error)
        }
    }

    // MARK: - Generation (streaming)

    func generateStream(
        model: String,
        prompt: String,
        temperature: Double = 0.3,
        onToken: @Sendable @escaping (String) async -> Void
    ) async throws {
        var req = URLRequest(url: baseURL.appendingPathComponent("api/generate"))
        req.httpMethod = "POST"
        req.addValue("application/json", forHTTPHeaderField: "Content-Type")

        let body: [String: Any] = [
            "model": model,
            "prompt": prompt,
            "stream": true,
            "options": ["temperature": temperature]
        ]
        req.httpBody = try JSONSerialization.data(withJSONObject: body)

        do {
            let (bytes, resp) = try await session.bytes(for: req)
            guard let http = resp as? HTTPURLResponse else { throw OllamaError.notRunning }
            if http.statusCode == 404 {
                throw OllamaError.modelMissing(model)
            }
            guard http.statusCode == 200 else { throw OllamaError.http(http.statusCode) }

            for try await line in bytes.lines {
                if line.isEmpty { continue }
                guard let data = line.data(using: .utf8) else { continue }
                guard let chunk = try? JSONDecoder().decode(OllamaGenerateChunk.self, from: data) else { continue }
                if let err = chunk.error {
                    if err.localizedCaseInsensitiveContains("model") {
                        throw OllamaError.modelMissing(model)
                    }
                    throw OllamaError.transport(NSError(domain: "ollama", code: -1,
                                                       userInfo: [NSLocalizedDescriptionKey: err]))
                }
                if let piece = chunk.response, !piece.isEmpty {
                    await onToken(piece)
                }
                if chunk.done == true { break }
            }
        } catch is CancellationError {
            throw OllamaError.cancelled
        } catch let e as OllamaError {
            throw e
        } catch let urlError as URLError where urlError.code == .cannotConnectToHost
            || urlError.code == .cannotFindHost
            || urlError.code == .networkConnectionLost {
            throw OllamaError.notRunning
        } catch {
            throw OllamaError.transport(error)
        }
    }
}

// MARK: - Prompt builders

enum PromptBuilder {
    static func translate(text: String, source: Language, target: Language) -> String {
        if source == .auto {
            return """
            You are a professional translator.
            Detect the language of the text below.
            If it is in English, translate to Russian.
            If it is in Russian or Ukrainian, translate to English.
            For any other language, translate to English.
            Output ONLY the translation. No explanations, no labels, no quotes.

            \(text)
            """
        }
        let tgt = target == .auto ? Language.english : target
        return """
        You are a professional translator.
        Translate the following text from \(source.promptName) into \(tgt.promptName).
        Output ONLY the translation. No explanations, no labels, no quotes.

        \(text)
        """
    }

    static func chat(history: [ChatMessage], newMessage: String) -> String {
        var parts: [String] = ["You are a helpful, concise assistant. Reply in the user's language."]
        for m in history {
            parts.append(m.role == .user ? "User: \(m.text)" : "Assistant: \(m.text)")
        }
        parts.append("User: \(newMessage)")
        parts.append("Assistant:")
        return parts.joined(separator: "\n")
    }
}
