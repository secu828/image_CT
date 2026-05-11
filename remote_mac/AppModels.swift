import SwiftUI
import Combine
import AppKit

// MARK: - Data Models

struct Character: Identifiable, Codable {
    var id: UUID = UUID()
    var name: String
    var age: String
    var gender: String
    var skinTone: String           // 피부색 (예: 밝은 올리브, 갈색)
    var faceFeatures: String       // 얼굴 특징 (얼굴형, 눈/코/입 묘사)
    var hairStyle: String          // 헤어 (색상 + 길이 + 스타일)
    var bodyType: String           // 체형 (키, 체격)
    var clothing: String           // 복장 (색상·스타일·소재 상세)
    var accessories: String        // 액세서리 (안경, 귀걸이, 시계 등)
    var distinctiveFeatures: String // 특징 (흉터, 문신, 점 등)

    enum CodingKeys: String, CodingKey {
        case id, name, age, gender, clothing, accessories
        case skinTone           = "skin_tone"
        case faceFeatures       = "face_features"
        case hairStyle          = "hair_style"
        case bodyType           = "body_type"
        case distinctiveFeatures = "distinctive_features"
    }

    init(id: UUID = UUID(), name: String, age: String, gender: String,
         skinTone: String, faceFeatures: String, hairStyle: String,
         bodyType: String, clothing: String, accessories: String,
         distinctiveFeatures: String) {
        self.id = id; self.name = name; self.age = age; self.gender = gender
        self.skinTone = skinTone; self.faceFeatures = faceFeatures
        self.hairStyle = hairStyle; self.bodyType = bodyType
        self.clothing = clothing; self.accessories = accessories
        self.distinctiveFeatures = distinctiveFeatures
    }
}

struct FilmScene: Identifiable, Codable {
    var id: UUID = UUID()
    var sceneNumber: Int
    var sceneDescription: String
    var imagePrompt: String

    enum CodingKeys: String, CodingKey {
        case id
        case sceneNumber = "scene_number"
        case sceneDescription = "scene_description"
        case imagePrompt = "image_prompt"
    }
}

enum ImageStatus {
    case pending, generating, completed, failed(String)

    var isCompleted: Bool { if case .completed = self { return true }; return false }
    var isFailed: Bool { if case .failed = self { return true }; return false }
    var errorMessage: String? { if case .failed(let m) = self { return m }; return nil }
}

struct GeneratedImage: Identifiable {
    var id: UUID = UUID()
    var sceneNumber: Int
    var image: NSImage?
    var status: ImageStatus = .pending

    var isCompleted: Bool { status.isCompleted }
    var isFailed: Bool { status.isFailed }
    var errorMessage: String? { status.errorMessage }
}

// MARK: - Free function for concurrent image generation (nonisolated)

func runImagenTask(idx: Int, prompt: String, apiKey: String) async -> (Int, Result<Data, Error>) {
    let service = ImagenService(apiKey: apiKey)
    do {
        let data = try await service.generateWithRetry(prompt: prompt)
        return (idx, .success(data))
    } catch {
        return (idx, .failure(error))
    }
}

// MARK: - App State

@MainActor
class AppState: ObservableObject {
    @Published var script: String = ""
    @Published var characters: [Character] = []
    @Published var scenes: [FilmScene] = []
    @Published var generatedImages: [GeneratedImage] = []
    @Published var currentStep: Int = 0

    @Published var isAnalyzingCharacters = false
    @Published var isGeneratingPrompts = false
    @Published var isGeneratingImages = false

    @Published var characterError: String?
    @Published var promptsError: String?
    @Published var imagesError: String?

    // 현재 작업 중인 세션 ID (이력 연동)
    var currentSessionId: UUID? = nil

    var completedCount: Int { generatedImages.filter(\.isCompleted).count }
    var failedCount: Int { generatedImages.filter(\.isFailed).count }
    var totalCount: Int { generatedImages.count }

    // MARK: - Session helpers

    /// 현재 상태를 이력에 저장(생성 또는 갱신)
    func saveToHistory() {
        let existingCreatedAt = currentSessionId
            .flatMap { id in HistoryManager.shared.sessions.first { $0.id == id } }?
            .createdAt ?? Date()

        let session = AnalysisSession(
            id: currentSessionId ?? UUID(),
            title: AnalysisSession.autoTitle(from: script),
            createdAt: existingCreatedAt,
            script: script,
            characters: characters,
            scenes: scenes,
            completedImageCount: completedCount
        )
        let saved = HistoryManager.shared.upsert(session)
        currentSessionId = saved.id
    }

    /// 이력에서 세션 불러오기
    func loadSession(_ session: AnalysisSession) {
        script = session.script
        characters = session.characters
        scenes = session.scenes
        generatedImages = []
        currentSessionId = session.id
        currentStep = min(session.stepsCompleted, 3)
        characterError = nil
        promptsError = nil
        imagesError = nil
    }

    /// 새 세션 초기화
    func startNewSession() {
        script = ""
        characters = []
        scenes = []
        generatedImages = []
        currentSessionId = nil
        currentStep = 0
        characterError = nil
        promptsError = nil
        imagesError = nil
    }

    func generateAllImages() async {
        guard !scenes.isEmpty else { return }
        isGeneratingImages = true
        imagesError = nil
        generatedImages = scenes.map { GeneratedImage(sceneNumber: $0.sceneNumber) }

        let activityToken = ProcessInfo.processInfo.beginActivity(
            options: [.userInitiated, .idleSystemSleepDisabled],
            reason: "이미지 생성 중"
        )

        let apiKey = UserDefaults.standard.string(forKey: "geminiAPIKey") ?? ""
        let snapshot = scenes
        let maxConcurrent = 15

        await withTaskGroup(of: (Int, Result<Data, Error>).self) { group in
            let seed = min(maxConcurrent, snapshot.count)
            for i in 0..<seed {
                let idx = i; let prompt = snapshot[i].imagePrompt
                generatedImages[i].status = .generating
                group.addTask { await runImagenTask(idx: idx, prompt: prompt, apiKey: apiKey) }
            }
            var nextIndex = seed

            for await (idx, result) in group {
                switch result {
                case .success(let data):
                    generatedImages[idx].image = NSImage(data: data)
                    generatedImages[idx].status = .completed
                    CostTracker.shared.addImagen(count: 1)
                case .failure(let err):
                    generatedImages[idx].status = .failed(err.localizedDescription)
                    if imagesError == nil { imagesError = "씬 \(idx + 1) 실패: \(err.localizedDescription)" }
                }
                if nextIndex < snapshot.count {
                    let ni = nextIndex; let prompt = snapshot[ni].imagePrompt
                    generatedImages[ni].status = .generating
                    group.addTask { await runImagenTask(idx: ni, prompt: prompt, apiKey: apiKey) }
                    nextIndex += 1
                }
            }
        }

        ProcessInfo.processInfo.endActivity(activityToken)
        isGeneratingImages = false
        saveToHistory()   // 이미지 완료 후 이력 갱신
    }

    func retryImage(at index: Int) async {
        guard index < scenes.count, index < generatedImages.count else { return }
        let apiKey = UserDefaults.standard.string(forKey: "geminiAPIKey") ?? ""
        let prompt = scenes[index].imagePrompt
        generatedImages[index].status = .generating
        let (_, result) = await runImagenTask(idx: index, prompt: prompt, apiKey: apiKey)
        switch result {
        case .success(let data):
            generatedImages[index].image = NSImage(data: data)
            generatedImages[index].status = .completed
            CostTracker.shared.addImagen(count: 1)
        case .failure(let err):
            generatedImages[index].status = .failed(err.localizedDescription)
        }
    }
}
