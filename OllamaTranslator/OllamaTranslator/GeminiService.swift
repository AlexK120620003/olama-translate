//
//  GeminiService.swift
//  OllamaTranslator
//
//  Streaming client for Google Gemini's generative API
//  (generativelanguage.googleapis.com / streamGenerateContent + SSE).
//

import Foundation

enum GeminiError: LocalizedError {
    case missingAPIKey
    case http(Int, String?)
    case transport(Error)
    case cancelled

    var errorDescription: String? {
        switch self {
        case .missingAPIKey:
            return "Не указан API-ключ Gemini. Настройки → Провайдер → API-ключ."
        case .http(let code, let body):
            if let body, !body.isEmpty { return "Gemini вернул HTTP \(code): \(body)" }
            return "Gemini вернул HTTP \(code)"
        case .transport(let err):
            return "Сетевая ошибка: \(err.localizedDescription)"
        case .cancelled:
            return "Запрос отменён"
        }
    }
}

nonisolated struct GeminiStreamChunk: Decodable, Sendable {
    struct Candidate: Decodable, Sendable {
        struct Content: Decodable, Sendable {
            struct Part: Decodable, Sendable { let text: String? }
            let parts: [Part]?
        }
        let content: Content?
        let finishReason: String?
    }
    let candidates: [Candidate]?
}

actor GeminiService {
    static let shared = GeminiService()

    static let supportedModels: [(id: String, label: String)] = [
        ("gemini-2.5-flash",  "Gemini 2.5 Flash"),
        ("gemini-2.5-pro",    "Gemini 2.5 Pro"),
        ("gemini-2.0-flash",  "Gemini 2.0 Flash"),
    ]
    static let defaultModel = "gemini-2.5-flash"

    private lazy var session: URLSession = {
        let cfg = URLSessionConfiguration.default
        cfg.timeoutIntervalForRequest = 60
        cfg.timeoutIntervalForResource = 300
        return URLSession(configuration: cfg)
    }()

    func ping() async -> Bool {
        guard let key = KeychainHelper.read(account: KeychainHelper.Account.geminiAPIKey),
              !key.isEmpty else { return false }
        // Cheapest reachability check: list models endpoint.
        var req = URLRequest(url: URL(string: "https://generativelanguage.googleapis.com/v1beta/models?key=\(key)")!)
        req.timeoutInterval = 4
        do {
            let (_, resp) = try await session.data(for: req)
            return (resp as? HTTPURLResponse)?.statusCode == 200
        } catch {
            return false
        }
    }

    func generateStream(
        model: String,
        prompt: String,
        temperature: Double = 0.3,
        onToken: @Sendable @escaping (String) async -> Void
    ) async throws {
        guard let key = KeychainHelper.read(account: KeychainHelper.Account.geminiAPIKey),
              !key.isEmpty else { throw GeminiError.missingAPIKey }

        let urlString =
            "https://generativelanguage.googleapis.com/v1beta/models/\(model):streamGenerateContent?alt=sse&key=\(key)"
        guard let url = URL(string: urlString) else {
            throw GeminiError.transport(URLError(.badURL))
        }

        var req = URLRequest(url: url)
        req.httpMethod = "POST"
        req.addValue("application/json", forHTTPHeaderField: "Content-Type")
        req.addValue("text/event-stream", forHTTPHeaderField: "Accept")

        let body: [String: Any] = [
            "contents": [
                ["role": "user",
                 "parts": [["text": prompt]]]
            ],
            "generationConfig": [
                "temperature": temperature,
            ],
        ]
        req.httpBody = try JSONSerialization.data(withJSONObject: body)

        do {
            let (bytes, resp) = try await session.bytes(for: req)
            guard let http = resp as? HTTPURLResponse else {
                throw GeminiError.transport(URLError(.badServerResponse))
            }
            if http.statusCode != 200 {
                // Drain a bit of error body for nicer reporting.
                var errBody = ""
                var count = 0
                for try await line in bytes.lines {
                    errBody += line + "\n"
                    count += 1
                    if count > 6 { break }
                }
                throw GeminiError.http(http.statusCode, errBody.isEmpty ? nil : errBody)
            }

            // SSE: lines of the form `data: {json}` separated by blank lines.
            for try await line in bytes.lines {
                guard line.hasPrefix("data:") else { continue }
                let jsonPart = line.dropFirst(5).trimmingCharacters(in: .whitespaces)
                if jsonPart.isEmpty || jsonPart == "[DONE]" { continue }
                guard let data = jsonPart.data(using: .utf8),
                      let chunk = try? JSONDecoder().decode(GeminiStreamChunk.self, from: data)
                else { continue }
                if let parts = chunk.candidates?.first?.content?.parts {
                    for part in parts {
                        if let text = part.text, !text.isEmpty {
                            await onToken(text)
                        }
                    }
                }
            }
        } catch is CancellationError {
            throw GeminiError.cancelled
        } catch let e as GeminiError {
            throw e
        } catch {
            throw GeminiError.transport(error)
        }
    }
}
