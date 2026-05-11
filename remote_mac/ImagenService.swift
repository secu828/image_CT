import Foundation

struct ImagenService: Sendable {
    let apiKey: String
    let model: String

    init(apiKey: String) {
        self.apiKey = apiKey
        self.model = UserDefaults.standard.string(forKey: "imagenModel")
            ?? "gemini-3.1-flash-image-preview"
    }

    func generateImageData(prompt: String) async throws -> Data {
        guard !apiKey.isEmpty else { throw ImagenError.noAPIKey }

        // imagen-* → generateImages, 그 외 → generateContent
        if isImageGenerationModel {
            return try await generateViaImagen(prompt: prompt)
        } else {
            return try await generateViaGemini(prompt: prompt)
        }
    }

    // imagen-* 모델만 generateImages 엔드포인트 사용, 그 외 gemini-* 모델은 generateContent
    private var isImageGenerationModel: Bool {
        model.hasPrefix("imagen")
    }

    // MARK: - Gemini generateContent (image modality) — standard API key로 사용 가능
    private func generateViaGemini(prompt: String) async throws -> Data {
        guard let url = URL(string: "https://generativelanguage.googleapis.com/v1beta/models/\(model):generateContent?key=\(apiKey)") else {
            throw ImagenError.invalidURL
        }

        let body: [String: Any] = [
            "contents": [["parts": [["text": prompt]]]],
            "generationConfig": ["responseModalities": ["IMAGE", "TEXT"]]
        ]

        let data = try await post(url: url, body: body)

        guard let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else {
            throw ImagenError.requestFailed("응답 파싱 실패")
        }

        // NO_IMAGE: 이 모델은 이미지 생성을 지원하지 않음
        if let candidates = json["candidates"] as? [[String: Any]],
           let first = candidates.first,
           let reason = first["finishReason"] as? String, reason == "NO_IMAGE" {
            throw ImagenError.requestFailed("이 모델은 이미지 출력을 지원하지 않습니다 (\(model)). 설정에서 '사용 가능한 이미지 모델 조회' 버튼으로 올바른 모델을 찾아주세요.")
        }

        guard let candidates = json["candidates"] as? [[String: Any]],
              let content = candidates.first?["content"] as? [String: Any],
              let parts = content["parts"] as? [[String: Any]],
              let imagePart = parts.first(where: { $0["inlineData"] != nil }),
              let inlineData = imagePart["inlineData"] as? [String: Any],
              let b64 = inlineData["data"] as? String,
              let imgData = Data(base64Encoded: b64) else {
            let raw = String(data: data, encoding: .utf8) ?? ""
            throw ImagenError.requestFailed("응답 파싱 실패: \(raw.prefix(400))")
        }

        return imgData
    }

    // MARK: - Imagen 3 generateImages — 별도 Imagen API 접근 권한 필요
    private func generateViaImagen(prompt: String) async throws -> Data {
        guard let url = URL(string: "https://generativelanguage.googleapis.com/v1beta/models/\(model):generateImages?key=\(apiKey)") else {
            throw ImagenError.invalidURL
        }

        let body: [String: Any] = [
            "prompt": prompt,
            "number_of_images": 1,
            "aspect_ratio": "16:9",
            "safety_filter_level": "BLOCK_LOW_AND_ABOVE",
            "person_generation": "ALLOW_ADULT"
        ]

        let data = try await post(url: url, body: body)

        guard let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let generatedImages = json["generatedImages"] as? [[String: Any]],
              let first = generatedImages.first,
              let image = first["image"] as? [String: Any],
              let b64 = image["imageBytes"] as? String,
              let imgData = Data(base64Encoded: b64) else {
            let raw = String(data: data, encoding: .utf8) ?? ""
            throw ImagenError.requestFailed("응답 파싱 실패: \(raw.prefix(400))")
        }

        return imgData
    }

    // MARK: - Shared HTTP helper
    private func post(url: URL, body: [String: Any]) async throws -> Data {
        var req = URLRequest(url: url)
        req.httpMethod = "POST"
        req.setValue("application/json", forHTTPHeaderField: "Content-Type")
        req.httpBody = try JSONSerialization.data(withJSONObject: body)
        req.timeoutInterval = 90

        let (data, response) = try await URLSession.shared.data(for: req)

        guard let http = response as? HTTPURLResponse else { throw ImagenError.requestFailed("응답 없음") }
        if http.statusCode == 429 { throw ImagenError.rateLimited }
        guard http.statusCode == 200 else {
            let msg = String(data: data, encoding: .utf8) ?? ""
            throw ImagenError.requestFailed("HTTP \(http.statusCode): \(msg.prefix(400))")
        }

        return data
    }

    func generateWithRetry(prompt: String, maxRetries: Int = 3) async throws -> Data {
        var lastError: Error = ImagenError.requestFailed("알 수 없는 오류")
        for attempt in 0..<maxRetries {
            do {
                return try await generateImageData(prompt: prompt)
            } catch ImagenError.rateLimited {
                lastError = ImagenError.rateLimited
                if attempt < maxRetries - 1 {
                    try await Task.sleep(nanoseconds: 2_000_000_000)
                }
            } catch {
                throw error
            }
        }
        throw lastError
    }

    // MARK: - Errors

    enum ImagenError: LocalizedError {
        case noAPIKey, invalidURL, requestFailed(String), rateLimited, invalidResponse

        var errorDescription: String? {
            switch self {
            case .noAPIKey: return "API 키가 설정되지 않았습니다."
            case .invalidURL: return "잘못된 API URL"
            case .requestFailed(let m): return "이미지 생성 실패: \(m)"
            case .rateLimited: return "요청 한도 초과 — 잠시 후 재시도합니다"
            case .invalidResponse: return "이미지 응답 형식 오류"
            }
        }
    }
}
