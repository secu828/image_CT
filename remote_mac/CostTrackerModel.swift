import Foundation
import Combine

// MARK: - Pricing (approximate, Gemini API 기준)
enum APIPricing {
    static let geminiFlashInputPer1M: Double  = 0.075   // $0.075 / 1M input tokens
    static let geminiFlashOutputPer1M: Double = 0.300   // $0.30  / 1M output tokens
    static let imagenPer1Image: Double        = 0.040   // ~$0.04 / image (imagen-3.0-generate-002)
    static let usdToKrw: Double               = 1_350   // 환율 (참고용)
}

// MARK: - Models

enum APICallType: String, CaseIterable {
    case characterAnalysis = "캐릭터 분석"
    case scenePrompts      = "씬 프롬프트 생성"
    case imageGeneration   = "이미지 생성 (Imagen 3)"
}

struct APICallRecord: Identifiable {
    let id = UUID()
    let timestamp: Date
    let callType: APICallType
    let inputTokens: Int
    let outputTokens: Int
    let imageCount: Int
    let costUSD: Double

    var tokenDescription: String {
        if inputTokens > 0 || outputTokens > 0 {
            return "입력 \(inputTokens.formatted())  출력 \(outputTokens.formatted()) 토큰"
        } else {
            return "\(imageCount)장"
        }
    }

    static func gemini(type: APICallType, inputTokens: Int, outputTokens: Int) -> Self {
        let cost = Double(inputTokens)  / 1_000_000 * APIPricing.geminiFlashInputPer1M
                 + Double(outputTokens) / 1_000_000 * APIPricing.geminiFlashOutputPer1M
        return APICallRecord(timestamp: Date(), callType: type,
                             inputTokens: inputTokens, outputTokens: outputTokens,
                             imageCount: 0, costUSD: cost)
    }

    static func imagen(count: Int = 1) -> Self {
        APICallRecord(timestamp: Date(), callType: .imageGeneration,
                      inputTokens: 0, outputTokens: 0,
                      imageCount: count, costUSD: Double(count) * APIPricing.imagenPer1Image)
    }
}

// MARK: - CostTracker

@MainActor
class CostTracker: ObservableObject {
    static let shared = CostTracker()
    private init() {}

    @Published private(set) var records: [APICallRecord] = []

    // Aggregates
    var totalCostUSD: Double   { records.reduce(0) { $0 + $1.costUSD } }
    var geminiCostUSD: Double  { records.filter { $0.callType != .imageGeneration }.reduce(0) { $0 + $1.costUSD } }
    var imagenCostUSD: Double  { records.filter { $0.callType == .imageGeneration }.reduce(0) { $0 + $1.costUSD } }
    var totalInputTokens: Int  { records.reduce(0) { $0 + $1.inputTokens } }
    var totalOutputTokens: Int { records.reduce(0) { $0 + $1.outputTokens } }
    var totalImages: Int       { records.reduce(0) { $0 + $1.imageCount } }

    // Breakdown per type
    func cost(for type: APICallType) -> Double {
        records.filter { $0.callType == type }.reduce(0) { $0 + $1.costUSD }
    }

    func callCount(for type: APICallType) -> Int {
        records.filter { $0.callType == type }.count
    }

    // Recording
    func addGemini(type: APICallType, inputTokens: Int, outputTokens: Int) {
        records.append(.gemini(type: type, inputTokens: inputTokens, outputTokens: outputTokens))
    }

    func addImagen(count: Int = 1) {
        records.append(.imagen(count: count))
    }

    func reset() { records.removeAll() }
}
