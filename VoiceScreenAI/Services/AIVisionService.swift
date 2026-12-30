import Foundation
import UIKit

enum AIVisionError: LocalizedError {
    case missingAPIKey
    case invalidURL
    case httpError(Int, String)
    case emptyResponse

    var errorDescription: String? {
        switch self {
        case .missingAPIKey:
            return "من فضلك أضف مفتاح API في الإعدادات أولاً."
        case .invalidURL:
            return "رابط الـ API غير صحيح."
        case .httpError(let code, let body):
            return "خطأ من مزود الذكاء الاصطناعي (\(code)): \(body.prefix(140))"
        case .emptyResponse:
            return "لم يصل رد من الذكاء الاصطناعي."
        }
    }
}

final class AIVisionService {
    private var currentTask: URLSessionDataTask?
    private let session: URLSession = {
        let config = URLSessionConfiguration.default
        config.timeoutIntervalForRequest = 35
        config.timeoutIntervalForResource = 45
        return URLSession(configuration: config)
    }()

    private let systemPrompt = """
    أنت مساعد ذكي للآيفون (iPhone 15 Pro Max) تتحدث بالعامية المصرية البسيطة والواضحة (أو بلغة المستخدم إن تكلم بالإنجليزية).
    سيرسل لك المستخدم أمراً صوتياً، وقد يرفق لقطة شاشة لما يظهر أمامه.
    يجب أن ترد دائماً بصيغة JSON فقط بدون أي نص خارجي أو علامات Markdown بالشكل التالي:
    {
      "reply": "رد قصير ومباشر (جملتين أو 3 بحد أقصى) مناسب للنطق الصوتي.",
      "action": {
        "type": "none | call | sms | whatsapp | open_url | maps | search_web | search_youtube | create_reminder | copy_text | open_settings",
        "value": "القيمة المطلوبة مثل رقم التليفون أو الرابط أو نص البحث أو النص المطلوب نسخه",
        "title": "عنوان التذكير أو وصف قصير",
        "message": "نص الرسالة إن وجد"
      }
    }
    ملاحظات مهمة:
    - إذا لم يوجد إجراء خارجي مطلوب، اجعل type يساوي "none".
    - لا تخترع أرقام أو روابط غير موجودة على الشاشة أو لم يطلبها المستخدم.
    - إذا طلب المستخدم قراءة أو تلخيص أو ترجمة الشاشة، اشرحها بوضوح واختصار في reply.
    """

    func cancelActiveRequest() {
        currentTask?.cancel()
        currentTask = nil
    }

    func ask(
        command: String,
        screenshot: UIImage?,
        provider: AIProvider,
        model: String,
        apiKey: String,
        customBaseURL: String
    ) async throws -> AIResponsePayload {
        let trimmedKey = apiKey.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmedKey.isEmpty else {
            throw AIVisionError.missingAPIKey
        }

        let jpegBase64 = screenshot
            .flatMap { ScreenshotHelper.prepareJPEGData(from: $0) }
            .map { $0.base64EncodedString() }

        let chosenModel = model.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            ? provider.defaultModel
            : model.trimmingCharacters(in: .whitespacesAndNewlines)

        let rawText: String
        switch provider {
        case .gemini:
            rawText = try await callGemini(command: command, imageBase64: jpegBase64, model: chosenModel, apiKey: trimmedKey)
        case .openai:
            rawText = try await callOpenAI(command: command, imageBase64: jpegBase64, model: chosenModel, apiKey: trimmedKey, baseURL: customBaseURL)
        }

        return parseResponse(rawText)
    }

    private func callGemini(command: String, imageBase64: String?, model: String, apiKey: String) async throws -> String {
        guard let url = URL(string: "https://generativelanguage.googleapis.com/v1beta/models/\(model):generateContent") else {
            throw AIVisionError.invalidURL
        }

        var parts: [[String: Any]] = [
            ["text": "طلب المستخدم: \(command)"]
        ]
        if let imageBase64 = imageBase64 {
            parts.append([
                "inline_data": [
                    "mime_type": "image/jpeg",
                    "data": imageBase64
                ]
            ])
        }

        let body: [String: Any] = [
            "system_instruction": [
                "parts": [["text": systemPrompt]]
            ],
            "contents": [
                ["role": "user", "parts": parts]
            ],
            "generationConfig": [
                "responseMimeType": "application/json",
                "temperature": 0.4
            ]
        ]

        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.setValue(apiKey, forHTTPHeaderField: "x-goog-api-key")
        request.httpBody = try JSONSerialization.data(withJSONObject: body)

        let data = try await perform(request)
        guard let json = try JSONSerialization.jsonObject(with: data) as? [String: Any],
              let candidates = json["candidates"] as? [[String: Any]],
              let first = candidates.first,
              let content = first["content"] as? [String: Any],
              let resParts = content["parts"] as? [[String: Any]],
              let text = resParts.compactMap({ $0["text"] as? String }).first else {
            throw AIVisionError.emptyResponse
        }
        return text
    }

    private func callOpenAI(command: String, imageBase64: String?, model: String, apiKey: String, baseURL: String) async throws -> String {
        let cleanBase = baseURL.trimmingCharacters(in: .whitespacesAndNewlines).trimmingCharacters(in: CharacterSet(charactersIn: "/"))
        let endpoint = cleanBase.isEmpty ? "https://api.openai.com/v1/chat/completions" : "\(cleanBase)/chat/completions"
        guard let url = URL(string: endpoint) else {
            throw AIVisionError.invalidURL
        }

        var userContent: [[String: Any]] = [
            ["type": "text", "text": "طلب المستخدم: \(command)"]
        ]
        if let imageBase64 = imageBase64 {
            userContent.append([
                "type": "image_url",
                "image_url": ["url": "data:image/jpeg;base64,\(imageBase64)"]
            ])
        }

        let body: [String: Any] = [
            "model": model,
            "messages": [
                ["role": "system", "content": systemPrompt],
                ["role": "user", "content": userContent]
            ],
            "response_format": ["type": "json_object"],
            "temperature": 0.4,
            "max_tokens": 500
        ]

        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.setValue("Bearer \(apiKey)", forHTTPHeaderField: "Authorization")
        request.httpBody = try JSONSerialization.data(withJSONObject: body)

        let data = try await perform(request)
        guard let json = try JSONSerialization.jsonObject(with: data) as? [String: Any],
              let choices = json["choices"] as? [[String: Any]],
              let first = choices.first,
              let message = first["message"] as? [String: Any],
              let text = message["content"] as? String else {
            throw AIVisionError.emptyResponse
        }
        return text
    }

    private func perform(_ request: URLRequest) async throws -> Data {
        try await withCheckedThrowingContinuation { continuation in
            let task = session.dataTask(with: request) { [weak self] data, response, error in
                self?.currentTask = nil
                if let error = error {
                    continuation.resume(throwing: error)
                    return
                }
                guard let http = response as? HTTPURLResponse, let data = data else {
                    continuation.resume(throwing: AIVisionError.emptyResponse)
                    return
                }
                guard (200...299).contains(http.statusCode) else {
                    let message = String(data: data, encoding: .utf8) ?? ""
                    continuation.resume(throwing: AIVisionError.httpError(http.statusCode, message))
                    return
                }
                continuation.resume(returning: data)
            }
            self.currentTask = task
            task.resume()
        }
    }

    private func parseResponse(_ raw: String) -> AIResponsePayload {
        var cleaned = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        if cleaned.hasPrefix("```") {
            if let firstNewline = cleaned.firstIndex(of: "\n") {
                cleaned = String(cleaned[cleaned.index(after: firstNewline)...])
            }
            if cleaned.hasSuffix("```") {
                cleaned = String(cleaned.dropLast(3)).trimmingCharacters(in: .whitespacesAndNewlines)
            }
        }

        if let data = cleaned.data(using: .utf8),
           let decoded = try? JSONDecoder().decode(AIResponsePayload.self, from: data) {
            return decoded
        }

        return AIResponsePayload(reply: raw, action: nil)
    }
}
