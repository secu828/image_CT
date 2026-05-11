import Foundation

struct GeminiService {
    let apiKey: String
    let model: String

    init(apiKey: String? = nil) {
        self.apiKey = apiKey ?? UserDefaults.standard.string(forKey: "geminiAPIKey") ?? ""
        self.model  = UserDefaults.standard.string(forKey: "geminiModel") ?? "gemini-2.5-flash"
    }

    // MARK: - Public API

    func analyzeCharacters(script: String) async throws -> [Character] {
        let prompt = """
        다음 대본을 분석해서 등장인물들의 시각적 프로필을 JSON 배열로 만들어줘.
        이미지는 지브리 스타일 애니메이션으로 생성되므로, 각 항목을 애니메이션 캐릭터 디자인에 적합하게 상세히 작성해줘.

        각 인물마다 반드시 포함할 필드 (모두 한국어로 작성):
        - name: 이름
        - age: 나이 (예: "10대 소녀", "30대 초반 청년")
        - gender: 성별
        - skin_tone: 피부색 (지브리 스타일. 예: "따뜻한 크림색", "밝은 복숭아색", "건강한 갈색")
        - face_features: 얼굴 특징 (애니메이션 스타일 - 큰 눈의 색상·형태, 눈썹, 코, 입술, 얼굴형 상세히)
        - hair_style: 헤어스타일 (색상 + 길이 + 스타일 정확히 명시. 예: "밤색 긴 머리, 양 갈래로 묶음", "검은색 짧은 단발, 앞머리 있음")
        - body_type: 체형 (예: "작고 날씬한 소녀 체형", "보통 키에 단단한 체격의 청년")
        - clothing: 복장 (색상·스타일 정확히 명시. 예: "흰색 블라우스에 붉은 체크 스커트, 갈색 앞치마", "남색 교복 재킷, 흰 셔츠, 회색 바지")
        - accessories: 액세서리 (예: "큰 흰 리본 헤어핀", "원형 금속 귀걸이". 없으면 "없음")
        - distinctive_features: 특징 (예: "왼쪽 뺨에 작은 점", "항상 작은 배낭 휴대". 없으면 "없음")

        반드시 JSON 배열만 반환하고 다른 텍스트는 절대 넣지 마.

        대본:
        \(script)
        """
        let text = try await sendRequest(prompt: prompt, costType: .characterAnalysis)
        return try parseCharacters(from: text)
    }

    func generateScenePrompts(script: String, characters: [Character]) async throws -> [FilmScene] {
        let characterRef = Self.buildCharacterRef(characters)

        let prompt = """
        아래 대본의 전체 스토리를 처음부터 끝까지 빠짐없이 담을 씬 목록을 만들어줘.

        ★ 씬 수 결정 규칙 (가장 중요):
          - 대본 분량과 내용에 맞춰 스토리를 온전히 표현하는 데 필요한 씬 수를 직접 판단해줘.
          - 최소 50개, 최대 200개 범위 내에서 결정해.
          - 짧은 단편 → 50~80개 / 중편 → 80~130개 / 긴 장편 → 130~200개
          - 씬 1은 반드시 스토리의 시작, 마지막 씬은 반드시 스토리의 결말이어야 한다.
          - 스토리의 시작·전개·갈등·절정·결말이 씬 수에 비례해 균등하게 분배되어야 한다.

        ★ 이미지 스타일: 지브리 스튜디오 애니메이션 (Studio Ghibli). 손으로 그린 듯한 따뜻하고 감성적인 느낌.

        ★ 캐릭터 일관성 (반드시 준수):
        등장인물이 있다면 아래 레퍼런스 기반으로 image_prompt에 헤어(색·길이·스타일), 복장(색·스타일), 얼굴 특징을 영어로 명시해줘.
        \(characterRef)

        각 씬마다:
        - scene_number: 1부터 시작하는 정수 (마지막 씬까지 연속)
        - scene_description: 한글 씬 설명 (한두 문장, 스토리 흐름 상 어느 지점인지 알 수 있게)
        - image_prompt: 영어 프롬프트. 반드시 아래 구조:
          "Studio Ghibli anime style, hand-drawn animation, soft watercolor, warm color palette, [배경·분위기], [캐릭터 외모: hair color+style, outfit color+style], [구도·조명], highly detailed, Hayao Miyazaki aesthetic"

        반드시 JSON 배열만 반환하고 다른 텍스트는 절대 넣지 마.

        대본:
        \(script)
        """
        let text = try await sendRequest(prompt: prompt, costType: .scenePrompts)
        return try parseScenes(from: text)
    }

    /// 캐릭터 레퍼런스 문자열을 효율적으로 빌드 (static으로 재사용 가능)
    private static func buildCharacterRef(_ characters: [Character]) -> String {
        characters.map { c in
            "[\(c.name)] hair:\(c.hairStyle) | outfit:\(c.clothing) | face:\(c.faceFeatures) | accessories:\(c.accessories)"
        }.joined(separator: "\n")
    }

    // MARK: - Private

    private func sendRequest(prompt: String, costType: APICallType) async throws -> String {
        let provider = UserDefaults.standard.string(forKey: "llmProvider") ?? "gemini"
        if provider == "local" {
            return try await sendLocalRequest(prompt: prompt)
        }
        return try await sendGeminiRequest(prompt: prompt, costType: costType)
    }

    private func sendGeminiRequest(prompt: String, costType: APICallType) async throws -> String {
        guard !apiKey.isEmpty else { throw GeminiError.noAPIKey }
        guard let url = URL(string: "https://generativelanguage.googleapis.com/v1beta/models/\(model):generateContent?key=\(apiKey)") else {
            throw GeminiError.invalidURL
        }

        let body: [String: Any] = [
            "contents": [["parts": [["text": prompt]]]],
            "generationConfig": ["responseMimeType": "application/json"]
        ]

        var req = URLRequest(url: url)
        req.httpMethod = "POST"
        req.setValue("application/json", forHTTPHeaderField: "Content-Type")
        req.httpBody = try JSONSerialization.data(withJSONObject: body)
        req.timeoutInterval = 180

        let (data, response) = try await URLSession.shared.data(for: req)

        guard let http = response as? HTTPURLResponse else { throw GeminiError.requestFailed("응답 없음") }
        guard http.statusCode == 200 else {
            let body = String(data: data, encoding: .utf8) ?? ""
            throw GeminiError.requestFailed("HTTP \(http.statusCode): \(body.prefix(300))")
        }

        guard let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let candidates = json["candidates"] as? [[String: Any]],
              let content = candidates.first?["content"] as? [String: Any],
              let parts = content["parts"] as? [[String: Any]],
              let text = parts.first?["text"] as? String else {
            throw GeminiError.invalidResponse
        }

        // 토큰 사용량 → 비용 집계
        if let usage = json["usageMetadata"] as? [String: Any] {
            let input  = usage["promptTokenCount"]     as? Int ?? 0
            let output = usage["candidatesTokenCount"] as? Int ?? 0
            CostTracker.shared.addGemini(type: costType, inputTokens: input, outputTokens: output)
        }

        return text
    }

    // OpenAI 호환 API (Ollama, LM Studio 등)
    private func sendLocalRequest(prompt: String) async throws -> String {
        let endpoint = (UserDefaults.standard.string(forKey: "localLLMEndpoint") ?? "http://localhost:11434")
            .trimmingCharacters(in: CharacterSet(charactersIn: "/"))
        let localModel = UserDefaults.standard.string(forKey: "localLLMModel") ?? ""
        guard !localModel.isEmpty else { throw GeminiError.noLocalModel }
        guard let url = URL(string: "\(endpoint)/v1/chat/completions") else {
            throw GeminiError.invalidURL
        }

        let body: [String: Any] = [
            "model": localModel,
            "messages": [["role": "user", "content": prompt]],
            "stream": false
        ]

        var req = URLRequest(url: url)
        req.httpMethod = "POST"
        req.setValue("application/json", forHTTPHeaderField: "Content-Type")
        req.httpBody = try JSONSerialization.data(withJSONObject: body)
        req.timeoutInterval = 300

        let (data, response) = try await URLSession.shared.data(for: req)

        guard let http = response as? HTTPURLResponse else { throw GeminiError.requestFailed("응답 없음") }
        guard http.statusCode == 200 else {
            let msg = String(data: data, encoding: .utf8) ?? ""
            throw GeminiError.requestFailed("HTTP \(http.statusCode): \(msg.prefix(300))")
        }

        guard let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let choices = json["choices"] as? [[String: Any]],
              let message = choices.first?["message"] as? [String: Any],
              let text = message["content"] as? String else {
            throw GeminiError.invalidResponse
        }

        return text
    }

    private func parseCharacters(from text: String) throws -> [Character] {
        guard let data = extractJSON(from: text).data(using: .utf8),
              let arr = try? JSONSerialization.jsonObject(with: data) as? [[String: Any]] else {
            throw GeminiError.parseError("캐릭터 JSON 파싱 실패: \(text.prefix(200))")
        }
        return arr.compactMap { d in
            Character(
                name: d["name"] as? String ?? "",
                age: (d["age"] as? String) ?? (d["age"] as? Int).map(String.init) ?? "",
                gender: d["gender"] as? String ?? "",
                skinTone: d["skin_tone"] as? String ?? "",
                faceFeatures: d["face_features"] as? String ?? "",
                hairStyle: d["hair_style"] as? String ?? "",
                bodyType: d["body_type"] as? String ?? "",
                clothing: d["clothing"] as? String ?? "",
                accessories: d["accessories"] as? String ?? "",
                distinctiveFeatures: d["distinctive_features"] as? String ?? ""
            )
        }
    }

    private func parseScenes(from text: String) throws -> [FilmScene] {
        guard let data = extractJSON(from: text).data(using: .utf8),
              let arr = try? JSONSerialization.jsonObject(with: data) as? [[String: Any]] else {
            throw GeminiError.parseError("씬 JSON 파싱 실패: \(text.prefix(200))")
        }
        return arr.compactMap { d in
            guard let num = (d["scene_number"] as? Int) ?? (d["scene_number"] as? String).flatMap(Int.init) else { return nil }
            return FilmScene(
                sceneNumber: num,
                sceneDescription: d["scene_description"] as? String ?? "",
                imagePrompt: d["image_prompt"] as? String ?? ""
            )
        }.sorted { $0.sceneNumber < $1.sceneNumber }
    }

    private func extractJSON(from text: String) -> String {
        var s = text.trimmingCharacters(in: .whitespacesAndNewlines)
        if let r = s.range(of: "```json") { s = String(s[r.upperBound...]) }
        else if let r = s.range(of: "```") { s = String(s[r.upperBound...]) }
        if let r = s.range(of: "```") { s = String(s[..<r.lowerBound]) }
        if let start = s.firstIndex(of: "["), let end = s.lastIndex(of: "]") {
            return String(s[start...end])
        }
        return s.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    // MARK: - Errors

    enum GeminiError: LocalizedError {
        case noAPIKey, noLocalModel, invalidURL, requestFailed(String), invalidResponse, parseError(String)

        var errorDescription: String? {
            switch self {
            case .noAPIKey: return "API 키가 설정되지 않았습니다. 설정 탭에서 입력해주세요."
            case .noLocalModel: return "로컬 LLM 모델 이름이 설정되지 않았습니다. 설정 탭에서 입력해주세요."
            case .invalidURL: return "잘못된 API URL"
            case .requestFailed(let m): return "요청 실패: \(m)"
            case .invalidResponse: return "응답 형식 오류"
            case .parseError(let m): return m
            }
        }
    }
}
