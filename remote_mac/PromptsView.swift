import SwiftUI

struct PromptsView: View {
    @EnvironmentObject var appState: AppState

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    Text("3단계: 씬 프롬프트")
                        .font(.title2).bold()
                    Text("각 씬의 이미지 프롬프트를 확인하고 편집할 수 있습니다")
                        .font(.caption).foregroundColor(.secondary)
                }
                Spacer()
                if !appState.scenes.isEmpty {
                    Text("총 \(appState.scenes.count)개 씬")
                        .foregroundColor(.secondary)
                }
            }

            if appState.isGeneratingPrompts {
                Spacer()
                VStack(spacing: 12) {
                    ProgressView()
                    Text("씬 프롬프트 생성 중…\n대본이 길면 수 분 걸릴 수 있습니다")
                        .multilineTextAlignment(.center).foregroundColor(.secondary)
                }
                .frame(maxWidth: .infinity)
                Spacer()
            } else if appState.scenes.isEmpty {
                Spacer()
                VStack(spacing: 10) {
                    Image(systemName: "list.bullet.rectangle.portrait")
                        .font(.system(size: 48)).foregroundColor(.secondary)
                    Text("2단계에서 씬 프롬프트를 생성하면 여기에 표시됩니다")
                        .foregroundColor(.secondary).multilineTextAlignment(.center)
                }
                .frame(maxWidth: .infinity)
                Spacer()
            } else {
                List {
                    ForEach($appState.scenes) { $scene in
                        ScenePromptRow(scene: $scene)
                    }
                }
                .listStyle(.inset(alternatesRowBackgrounds: true))

                if let err = appState.imagesError {
                    Label(err, systemImage: "exclamationmark.triangle.fill")
                        .foregroundColor(.red).font(.caption).textSelection(.enabled)
                }

                Button {
                    Task { await startImageGeneration() }
                } label: {
                    Label("이미지 \(appState.scenes.count)장 생성 시작", systemImage: "photo.stack")
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(.borderedProminent)
                .controlSize(.large)
                .disabled(appState.isGeneratingImages)
            }
        }
        .padding()
    }

    private func startImageGeneration() async {
        appState.currentStep = 3
        await appState.generateAllImages()
    }
}

// MARK: - Scene Row

struct ScenePromptRow: View {
    @Binding var scene: FilmScene
    @State private var isExpanded = false

    var body: some View {
        DisclosureGroup(isExpanded: $isExpanded) {
            VStack(alignment: .leading, spacing: 8) {
                Group {
                    Text("한글 설명").font(.caption).foregroundColor(.secondary)
                    TextEditor(text: $scene.sceneDescription)
                        .font(.body)
                        .frame(minHeight: 40, maxHeight: 80)
                        .overlay(RoundedRectangle(cornerRadius: 4).stroke(Color.secondary.opacity(0.3)))
                }
                Group {
                    Text("이미지 프롬프트 (영어)").font(.caption).foregroundColor(.secondary)
                    TextEditor(text: $scene.imagePrompt)
                        .font(.system(.body, design: .monospaced))
                        .frame(minHeight: 60, maxHeight: 120)
                        .overlay(RoundedRectangle(cornerRadius: 4).stroke(Color.secondary.opacity(0.3)))
                }
            }
            .padding(.vertical, 4)
        } label: {
            HStack(spacing: 10) {
                Text(String(format: "%3d", scene.sceneNumber))
                    .font(.system(.body, design: .monospaced))
                    .foregroundColor(.accentColor)
                    .frame(width: 36, alignment: .trailing)
                Text(scene.sceneDescription)
                    .lineLimit(1)
                    .foregroundColor(.primary)
            }
        }
    }
}
