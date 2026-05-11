import Foundation
import Combine

// MARK: - Session Model

struct AnalysisSession: Identifiable, Codable {
    var id: UUID = UUID()
    var title: String
    var createdAt: Date = Date()
    var updatedAt: Date = Date()
    var script: String
    var characters: [Character]
    var scenes: [FilmScene]
    var completedImageCount: Int = 0

    var stepsCompleted: Int {
        if completedImageCount > 0 { return 4 }
        if !scenes.isEmpty { return 3 }
        if !characters.isEmpty { return 2 }
        if !script.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty { return 1 }
        return 0
    }

    var stepLabel: String {
        switch stepsCompleted {
        case 1: return "대본 입력"
        case 2: return "캐릭터 분석"
        case 3: return "씬 프롬프트"
        case 4: return "이미지 생성"
        default: return "비어 있음"
        }
    }

    static func autoTitle(from script: String) -> String {
        let line = script
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .components(separatedBy: .newlines)
            .first(where: { !$0.trimmingCharacters(in: .whitespaces).isEmpty }) ?? ""
        let prefix = String(line.prefix(30)).trimmingCharacters(in: .whitespaces)
        if prefix.isEmpty {
            let f = DateFormatter(); f.dateFormat = "yyyy.MM.dd HH:mm"
            return "세션 \(f.string(from: Date()))"
        }
        return line.count > 30 ? prefix + "…" : prefix
    }
}

// MARK: - History Manager

@MainActor
class HistoryManager: ObservableObject {
    static let shared = HistoryManager()
    private init() { loadAll() }

    @Published private(set) var sessions: [AnalysisSession] = []

    // MARK: Directory

    private var historyDir: URL {
        let base = FileManager.default
            .urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("history")
        try? FileManager.default.createDirectory(at: base, withIntermediateDirectories: true)
        return base
    }

    private func fileURL(for id: UUID) -> URL {
        historyDir.appendingPathComponent("\(id.uuidString).json")
    }

    // MARK: CRUD

    /// 현재 세션을 생성하거나 갱신 (id가 일치하면 덮어씀)
    @discardableResult
    func upsert(_ session: AnalysisSession) -> AnalysisSession {
        var s = session
        s.updatedAt = Date()
        if let idx = sessions.firstIndex(where: { $0.id == s.id }) {
            sessions[idx] = s
        } else {
            sessions.insert(s, at: 0)
        }
        sessions.sort { $0.updatedAt > $1.updatedAt }
        persist(s)
        return s
    }

    func delete(_ session: AnalysisSession) {
        sessions.removeAll { $0.id == session.id }
        try? FileManager.default.removeItem(at: fileURL(for: session.id))
    }

    func rename(_ session: AnalysisSession, to title: String) {
        guard var s = sessions.first(where: { $0.id == session.id }) else { return }
        s.title = title
        upsert(s)
    }

    // MARK: Persistence

    private func persist(_ session: AnalysisSession) {
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        if let data = try? encoder.encode(session) {
            try? data.write(to: fileURL(for: session.id))
        }
    }

    private func loadAll() {
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        guard let files = try? FileManager.default.contentsOfDirectory(
            at: historyDir, includingPropertiesForKeys: nil, options: .skipsHiddenFiles
        ) else { return }
        sessions = files
            .filter { $0.pathExtension == "json" }
            .compactMap { url -> AnalysisSession? in
                guard let data = try? Data(contentsOf: url) else { return nil }
                return try? decoder.decode(AnalysisSession.self, from: data)
            }
            .sorted { $0.updatedAt > $1.updatedAt }
    }
}
