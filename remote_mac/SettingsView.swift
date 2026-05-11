import SwiftUI

private let knownGeminiModels = [
    "gemini-2.5-flash",
    "gemini-2.5-pro",
    "gemini-2.0-flash-lite",
    "gemini-1.5-flash",
    "gemini-1.5-pro",
]

private let knownImagenModels = [
    "gemini-3.1-flash-image-preview",
    "gemini-2.0-flash-exp-image-generation",
    "gemini-2.0-flash-exp",
    "gemini-2.0-flash",
    "imagen-3.0-generate-002",
    "imagen-3.0-generate-001",
]

private let localLLMPresets: [(name: String, endpoint: String)] = [
    ("Ollama (기본)", "http://localhost:11434"),
    ("LM Studio (기본)", "http://localhost:1234"),
    ("Jan (기본)", "http://localhost:1337"),
]

struct SettingsView: View {
    @AppStorage("geminiAPIKey")      private var savedKey: String          = ""
    @AppStorage("geminiModel")       private var savedModel: String        = "gemini-2.5-flash"
    @AppStorage("imagenModel")       private var savedImagenModel: String  = "gemini-3.1-flash-image-preview"
    @AppStorage("llmProvider")       private var savedProvider: String     = "gemini"
    @AppStorage("localLLMEndpoint")  private var savedLocalEndpoint: String = "http://localhost:11434"
    @AppStorage("localLLMModel")     private var savedLocalModel: String   = ""

    @State private var inputKey: String           = ""
    @State private var inputModel: String         = ""
    @State private var inputImagenModel: String   = ""
    @State private var inputProvider: String      = "gemini"
    @State private var inputLocalEndpoint: String = ""
    @State private var inputLocalModel: String    = ""
    @State private var showSaved = false

    // 이미지 모델 목록 조회
    @State private var isFetchingModels = false
    @State private var fetchedImageModels: [String] = []
    @State private var fetchError: String? = nil

    // 로컬 LLM 연결 테스트
    @State private var isTestingConnection = false
    @State private var connectionResult: String? = nil
    @State private var connectionSuccess = false

    var body: some View {
        Form {
            // MARK: 텍스트 모델 제공자
            Section("텍스트 모델 제공자") {
                VStack(alignment: .leading, spacing: 8) {
                    Text("캐릭터 분석 / 씬 프롬프트 생성에 사용할 LLM 엔진")
                        .font(.caption).foregroundColor(.secondary)

                    Picker("제공자", selection: $inputProvider) {
                        Text("Gemini API").tag("gemini")
                        Text("로컬 LLM (OpenAI 호환)").tag("local")
                    }
                    .pickerStyle(.segmented)
                }
                .padding(.vertical, 4)
            }

            // MARK: Gemini API 키 (Gemini 선택 시)
            if inputProvider == "gemini" {
                Section {
                    VStack(alignment: .leading, spacing: 10) {
                        Text("Gemini API 키")
                            .font(.headline)
                        Text("텍스트 모델 및 이미지 생성 모두 같은 키를 사용합니다.")
                            .font(.caption).foregroundColor(.secondary)

                        SecureField("API 키 입력", text: $inputKey)
                            .textFieldStyle(.roundedBorder)

                        HStack(spacing: 12) {
                            Button("저장") { saveAll() }
                                .buttonStyle(.borderedProminent)
                                .disabled(inputKey.isEmpty)

                            Button("초기화") { inputKey = ""; savedKey = "" }
                                .foregroundColor(.red)

                            if showSaved {
                                Label("저장되었습니다", systemImage: "checkmark.circle.fill")
                                    .foregroundColor(.green).transition(.opacity)
                            }
                        }

                        if !savedKey.isEmpty {
                            Label("현재 키: \(savedKey.prefix(8))…", systemImage: "key.fill")
                                .font(.caption).foregroundColor(.secondary)
                        }
                    }
                    .padding(.vertical, 4)
                }

                // MARK: Gemini 텍스트 모델
                Section("텍스트 모델 (Gemini)") {
                    VStack(alignment: .leading, spacing: 8) {
                        Picker("모델 선택", selection: $inputModel) {
                            ForEach(knownGeminiModels, id: \.self) { m in
                                Text(m).tag(m)
                            }
                            if !knownGeminiModels.contains(inputModel) {
                                Text(inputModel + " (직접 입력)").tag(inputModel)
                            }
                        }
                        .pickerStyle(.menu)

                        TextField("모델 ID 직접 입력 (예: gemini-2.5-pro)", text: $inputModel)
                            .textFieldStyle(.roundedBorder)
                            .font(.system(.body, design: .monospaced))

                        Text("현재 저장된 모델: \(savedModel)")
                            .font(.caption).foregroundColor(.secondary)

                        Button("저장") { saveAll() }
                            .buttonStyle(.borderedProminent)
                            .disabled(inputKey.isEmpty)
                    }
                    .padding(.vertical, 4)
                }
            }

            // MARK: 로컬 LLM 설정 (로컬 선택 시)
            if inputProvider == "local" {
                Section("로컬 LLM 설정") {
                    VStack(alignment: .leading, spacing: 10) {
                        Text("Ollama, LM Studio, Jan 등 OpenAI 호환 API를 지원하는 서버를 사용합니다.")
                            .font(.caption).foregroundColor(.secondary)

                        // 프리셋 버튼
                        HStack(spacing: 8) {
                            ForEach(localLLMPresets, id: \.name) { preset in
                                Button(preset.name) {
                                    inputLocalEndpoint = preset.endpoint
                                }
                                .buttonStyle(.bordered)
                                .font(.caption)
                            }
                        }

                        VStack(alignment: .leading, spacing: 4) {
                            Text("서버 주소").font(.caption.bold())
                            TextField("예: http://localhost:11434", text: $inputLocalEndpoint)
                                .textFieldStyle(.roundedBorder)
                                .font(.system(.body, design: .monospaced))
                        }

                        VStack(alignment: .leading, spacing: 4) {
                            Text("모델 이름").font(.caption.bold())
                            Text("Ollama: ollama list 로 확인 / LM Studio: 로드된 모델명 입력")
                                .font(.caption).foregroundColor(.secondary)
                            TextField("예: llama3, mistral, qwen2.5", text: $inputLocalModel)
                                .textFieldStyle(.roundedBorder)
                                .font(.system(.body, design: .monospaced))
                        }

                        HStack(spacing: 12) {
                            Button("저장") { saveAll() }
                                .buttonStyle(.borderedProminent)
                                .disabled(inputLocalEndpoint.isEmpty || inputLocalModel.isEmpty)

                            Button {
                                Task { await testLocalConnection() }
                            } label: {
                                if isTestingConnection {
                                    HStack(spacing: 6) {
                                        ProgressView().scaleEffect(0.7)
                                        Text("테스트 중…")
                                    }
                                } else {
                                    Label("연결 테스트", systemImage: "network")
                                }
                            }
                            .disabled(inputLocalEndpoint.isEmpty || isTestingConnection)

                            if showSaved {
                                Label("저장되었습니다", systemImage: "checkmark.circle.fill")
                                    .foregroundColor(.green).transition(.opacity)
                            }
                        }

                        if let result = connectionResult {
                            Label(result, systemImage: connectionSuccess ? "checkmark.circle.fill" : "xmark.circle.fill")
                                .font(.caption)
                                .foregroundColor(connectionSuccess ? .green : .red)
                        }

                        if !savedLocalModel.isEmpty {
                            Text("현재 저장: \(savedLocalEndpoint)  |  모델: \(savedLocalModel)")
                                .font(.caption).foregroundColor(.secondary)
                        }
                    }
                    .padding(.vertical, 4)
                }
            }

            // MARK: 이미지 모델 (항상 Gemini)
            Section("이미지 모델") {
                VStack(alignment: .leading, spacing: 8) {
                    Text("이미지 생성은 항상 Gemini / Imagen API를 사용합니다.")
                        .font(.caption).foregroundColor(.secondary)

                    Picker("이미지 모델", selection: $inputImagenModel) {
                        ForEach(knownImagenModels, id: \.self) { m in
                            Text(m).tag(m)
                        }
                        ForEach(fetchedImageModels.filter { !knownImagenModels.contains($0) }, id: \.self) { m in
                            Text(m + " ✓").tag(m)
                        }
                        if !knownImagenModels.contains(inputImagenModel) && !fetchedImageModels.contains(inputImagenModel) {
                            Text(inputImagenModel + " (직접 입력)").tag(inputImagenModel)
                        }
                    }
                    .pickerStyle(.menu)

                    TextField("모델 ID 직접 입력", text: $inputImagenModel)
                        .textFieldStyle(.roundedBorder)
                        .font(.system(.body, design: .monospaced))

                    Text("현재 저장된 모델: \(savedImagenModel)")
                        .font(.caption).foregroundColor(.secondary)

                    HStack(spacing: 8) {
                        Button {
                            Task { await fetchImageModels() }
                        } label: {
                            if isFetchingModels {
                                HStack(spacing: 6) {
                                    ProgressView().scaleEffect(0.7)
                                    Text("조회 중…")
                                }
                            } else {
                                Label("API 키로 사용 가능한 이미지 모델 조회", systemImage: "magnifyingglass")
                            }
                        }
                        .disabled(savedKey.isEmpty || isFetchingModels)
                    }

                    if let err = fetchError {
                        Text(err).font(.caption).foregroundColor(.red).textSelection(.enabled)
                    }

                    if !fetchedImageModels.isEmpty {
                        VStack(alignment: .leading, spacing: 4) {
                            Text("이미지 생성 지원 모델 (\(fetchedImageModels.count)개):")
                                .font(.caption.bold()).foregroundColor(.accentColor)
                            ForEach(fetchedImageModels, id: \.self) { m in
                                Button {
                                    inputImagenModel = m
                                } label: {
                                    HStack {
                                        Text(m)
                                            .font(.system(.caption, design: .monospaced))
                                            .foregroundColor(.primary)
                                        Spacer()
                                        if inputImagenModel == m {
                                            Image(systemName: "checkmark").foregroundColor(.accentColor)
                                        }
                                    }
                                    .padding(.vertical, 2)
                                }
                                .buttonStyle(.plain)
                            }
                        }
                        .padding(8)
                        .background(Color.secondary.opacity(0.08))
                        .cornerRadius(6)
                    }
                }
                .padding(.vertical, 4)
            }

            // MARK: 사용 API 안내
            Section("사용 API") {
                VStack(alignment: .leading, spacing: 8) {
                    if inputProvider == "gemini" {
                        Label("Gemini — 캐릭터 분석 / 씬 프롬프트 생성", systemImage: "text.bubble")
                    } else {
                        Label("로컬 LLM — 캐릭터 분석 / 씬 프롬프트 생성", systemImage: "cpu")
                    }
                    Label("Gemini / Imagen — 이미지 생성", systemImage: "photo.stack")
                    Divider()
                    Link("Google AI Studio에서 API 키 발급받기 →",
                         destination: URL(string: "https://aistudio.google.com/app/apikey")!)
                        .font(.caption)
                    Link("Ollama 설치 및 모델 다운로드 →",
                         destination: URL(string: "https://ollama.com")!)
                        .font(.caption)
                }
            }
        }
        .formStyle(.grouped)
        .padding()
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .onAppear {
            inputKey           = savedKey
            inputModel         = savedModel
            inputImagenModel   = savedImagenModel
            inputProvider      = savedProvider
            inputLocalEndpoint = savedLocalEndpoint
            inputLocalModel    = savedLocalModel
        }
        .animation(.default, value: showSaved)
        .animation(.default, value: inputProvider)
    }

    // MARK: - 저장

    private func saveAll() {
        savedProvider      = inputProvider
        savedKey           = inputKey
        savedModel         = inputModel
        savedImagenModel   = inputImagenModel
        savedLocalEndpoint = inputLocalEndpoint
        savedLocalModel    = inputLocalModel
        showSaved = true
        DispatchQueue.main.asyncAfter(deadline: .now() + 2) { showSaved = false }
    }

    // MARK: - 로컬 LLM 연결 테스트

    private func testLocalConnection() async {
        isTestingConnection = true
        connectionResult = nil
        let endpoint = inputLocalEndpoint.trimmingCharacters(in: CharacterSet(charactersIn: "/"))
        guard let url = URL(string: "\(endpoint)/v1/models") else {
            connectionResult = "잘못된 URL 형식"
            connectionSuccess = false
            isTestingConnection = false
            return
        }
        do {
            let (_, response) = try await URLSession.shared.data(from: url)
            if let http = response as? HTTPURLResponse, http.statusCode == 200 {
                connectionResult = "연결 성공! 서버가 정상 응답합니다."
                connectionSuccess = true
            } else {
                connectionResult = "서버 응답 오류 — 서버가 실행 중인지 확인하세요."
                connectionSuccess = false
            }
        } catch {
            connectionResult = "연결 실패: \(error.localizedDescription)"
            connectionSuccess = false
        }
        isTestingConnection = false
    }

    // MARK: - 이미지 모델 목록 조회

    private func fetchImageModels() async {
        isFetchingModels = true
        fetchError = nil
        fetchedImageModels = []

        guard let url = URL(string: "https://generativelanguage.googleapis.com/v1beta/models?key=\(savedKey)&pageSize=200") else {
            fetchError = "잘못된 URL"
            isFetchingModels = false
            return
        }

        do {
            let (data, response) = try await URLSession.shared.data(from: url)
            guard let http = response as? HTTPURLResponse, http.statusCode == 200 else {
                let msg = String(data: data, encoding: .utf8) ?? ""
                fetchError = "조회 실패: \(msg.prefix(200))"
                isFetchingModels = false
                return
            }

            guard let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
                  let models = json["models"] as? [[String: Any]] else {
                fetchError = "응답 파싱 실패"
                isFetchingModels = false
                return
            }

            let imageModels = models.compactMap { m -> String? in
                guard let name = m["name"] as? String,
                      let methods = m["supportedGenerationMethods"] as? [String],
                      methods.contains("generateContent") || methods.contains("generateImages") else { return nil }
                let shortName = name.replacingOccurrences(of: "models/", with: "")
                let lower = shortName.lowercased()
                guard lower.contains("image") || lower.contains("imagen") || lower.contains("flash") || lower.contains("vision") else { return nil }
                return shortName
            }.sorted()

            fetchedImageModels = imageModels.isEmpty
                ? { fetchError = "이미지 관련 모델을 찾지 못했습니다"; return [] }()
                : imageModels

        } catch {
            fetchError = "네트워크 오류: \(error.localizedDescription)"
        }

        isFetchingModels = false
    }
}
