import SwiftUI
import PDFKit
import UniformTypeIdentifiers

struct ScriptInputView: View {
    @EnvironmentObject var appState: AppState
    @State private var isImporting = false
    @State private var isTargeted = false

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            // Header
            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    Text("1단계: 대본 입력")
                        .font(.title2).bold()
                    Text("한글 대본을 붙여넣거나 파일로 불러오세요")
                        .font(.caption).foregroundColor(.secondary)
                }
                Spacer()
                Button {
                    isImporting = true
                } label: {
                    Label("파일 열기 (.txt / .pdf)", systemImage: "doc.badge.plus")
                }
                .fileImporter(
                    isPresented: $isImporting,
                    allowedContentTypes: [.plainText, .pdf],
                    allowsMultipleSelection: false
                ) { result in
                    switch result {
                    case .success(let urls):
                        if let url = urls.first { loadFile(url: url) }
                    case .failure(let err):
                        appState.characterError = "파일 열기 실패: \(err.localizedDescription)"
                    }
                }
            }

            // Drop hint
            if isTargeted {
                HStack {
                    Spacer()
                    Label("파일을 여기에 놓으세요", systemImage: "arrow.down.circle.dotted")
                        .foregroundColor(.accentColor)
                    Spacer()
                }
                .padding(8)
                .background(Color.accentColor.opacity(0.08))
                .cornerRadius(8)
            }

            // TextEditor
            ZStack(alignment: .topLeading) {
                if appState.script.isEmpty {
                    Text("대본을 여기에 붙여넣거나 파일을 드래그하세요…")
                        .foregroundColor(.secondary)
                        .padding(8)
                        .allowsHitTesting(false)
                }
                TextEditor(text: $appState.script)
                    .font(.body)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
            .overlay(
                RoundedRectangle(cornerRadius: 6)
                    .stroke(isTargeted ? Color.accentColor : Color.secondary.opacity(0.3),
                            lineWidth: isTargeted ? 2 : 1)
            )
            .onDrop(of: [UTType.fileURL, UTType.plainText], isTargeted: $isTargeted) { providers in
                handleDrop(providers: providers)
            }

            // Footer
            HStack {
                Text("\(appState.script.count)자")
                    .font(.caption).foregroundColor(.secondary)
                Spacer()
                if !appState.script.isEmpty {
                    Button("초기화") { appState.script = "" }
                        .foregroundColor(.red)
                }
            }

            if let err = appState.characterError {
                Label(err, systemImage: "exclamationmark.triangle.fill")
                    .foregroundColor(.red)
                    .font(.caption)
                    .textSelection(.enabled)
            }

            // Action button
            Button {
                Task { await analyzeCharacters() }
            } label: {
                if appState.isAnalyzingCharacters {
                    HStack(spacing: 8) {
                        ProgressView().scaleEffect(0.7)
                        Text("캐릭터 분석 중… (잠시 기다려주세요)")
                    }
                    .frame(maxWidth: .infinity)
                } else {
                    Label("분석 시작", systemImage: "wand.and.stars")
                        .frame(maxWidth: .infinity)
                }
            }
            .buttonStyle(.borderedProminent)
            .controlSize(.large)
            .disabled(appState.script.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                      || appState.isAnalyzingCharacters)
        }
        .padding()
    }

    // MARK: - Actions

    private func analyzeCharacters() async {
        appState.isAnalyzingCharacters = true
        appState.characterError = nil
        let service = GeminiService()
        do {
            let chars = try await service.analyzeCharacters(script: appState.script)
            appState.characters = chars
            appState.currentStep = 1
            appState.saveToHistory()   // 캐릭터 분석 완료 → 이력 저장
        } catch {
            appState.characterError = error.localizedDescription
        }
        appState.isAnalyzingCharacters = false
    }

    private func loadFile(url: URL) {
        guard url.startAccessingSecurityScopedResource() else { return }
        defer { url.stopAccessingSecurityScopedResource() }

        let ext = url.pathExtension.lowercased()
        if ext == "pdf" {
            if let doc = PDFDocument(url: url), let text = doc.string, !text.isEmpty {
                appState.script = text
            } else {
                appState.characterError = "PDF에서 텍스트를 추출할 수 없습니다."
            }
        } else {
            if let text = try? String(contentsOf: url, encoding: .utf8) {
                appState.script = text
            } else if let text = try? String(contentsOf: url, encoding: .utf16) {
                appState.script = text
            } else {
                appState.characterError = "파일을 읽을 수 없습니다."
            }
        }
    }

    private func handleDrop(providers: [NSItemProvider]) -> Bool {
        for provider in providers {
            if provider.hasItemConformingToTypeIdentifier(UTType.fileURL.identifier) {
                provider.loadItem(forTypeIdentifier: UTType.fileURL.identifier, options: nil) { item, _ in
                    let url: URL?
                    if let u = item as? URL { url = u }
                    else if let data = item as? Data { url = URL(dataRepresentation: data, relativeTo: nil) }
                    else { url = nil }
                    if let u = url {
                        DispatchQueue.main.async { loadFile(url: u) }
                    }
                }
                return true
            }
            if provider.hasItemConformingToTypeIdentifier(UTType.plainText.identifier) {
                provider.loadItem(forTypeIdentifier: UTType.plainText.identifier, options: nil) { item, _ in
                    if let text = item as? String {
                        DispatchQueue.main.async { appState.script = text }
                    }
                }
                return true
            }
        }
        return false
    }
}
