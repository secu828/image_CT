import SwiftUI

struct CharacterView: View {
    @EnvironmentObject var appState: AppState

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    Text("2단계: 캐릭터 분석")
                        .font(.title2).bold()
                    Text("Gemini가 분석한 등장인물 프로필 (편집 가능)")
                        .font(.caption).foregroundColor(.secondary)
                }
                Spacer()
                if !appState.characters.isEmpty {
                    Text("총 \(appState.characters.count)명")
                        .foregroundColor(.secondary)
                }
            }

            if appState.isAnalyzingCharacters {
                Spacer()
                ProgressView("캐릭터 분석 중…")
                    .frame(maxWidth: .infinity)
                Spacer()
            } else if appState.characters.isEmpty {
                Spacer()
                VStack(spacing: 10) {
                    Image(systemName: "person.3.sequence")
                        .font(.system(size: 48)).foregroundColor(.secondary)
                    Text("1단계에서 대본을 분석하면 캐릭터 프로필이 여기에 표시됩니다")
                        .foregroundColor(.secondary).multilineTextAlignment(.center)
                }
                .frame(maxWidth: .infinity)
                Spacer()
            } else {
                ScrollView {
                    LazyVStack(spacing: 10) {
                        ForEach(appState.characters.indices, id: \.self) { idx in
                            CharacterCard(character: $appState.characters[idx]) {
                                appState.characters.remove(at: idx)
                            }
                        }
                    }
                    .padding(.vertical, 4)
                }

                if let err = appState.promptsError {
                    Label(err, systemImage: "exclamationmark.triangle.fill")
                        .foregroundColor(.red).font(.caption).textSelection(.enabled)
                }

                Button {
                    Task { await generateScenePrompts() }
                } label: {
                    if appState.isGeneratingPrompts {
                        HStack(spacing: 8) {
                            ProgressView().scaleEffect(0.7)
                            Text("씬 프롬프트 생성 중… (대본이 길면 수 분 걸릴 수 있습니다)")
                        }
                        .frame(maxWidth: .infinity)
                    } else {
                        Label("씬 프롬프트 생성 (50~200개)", systemImage: "list.bullet.rectangle")
                            .frame(maxWidth: .infinity)
                    }
                }
                .buttonStyle(.borderedProminent)
                .controlSize(.large)
                .disabled(appState.isGeneratingPrompts)
            }
        }
        .padding()
    }

    private func generateScenePrompts() async {
        appState.isGeneratingPrompts = true
        appState.promptsError = nil
        let service = GeminiService()
        do {
            let scenes = try await service.generateScenePrompts(
                script: appState.script,
                characters: appState.characters
            )
            appState.scenes = scenes
            appState.currentStep = 2
            appState.saveToHistory()   // 씬 프롬프트 완료 → 이력 저장
        } catch {
            appState.promptsError = error.localizedDescription
        }
        appState.isGeneratingPrompts = false
    }
}

// MARK: - Character Card

struct CharacterCard: View {
    @Binding var character: Character
    var onDelete: () -> Void
    @State private var isExpanded = true

    var body: some View {
        GroupBox {
            DisclosureGroup(isExpanded: $isExpanded) {
                VStack(alignment: .leading, spacing: 0) {
                    SectionLabel("기본 정보")
                    CharacterField("나이",   text: $character.age)
                    CharacterField("성별",   text: $character.gender)
                    CharacterField("체형",   text: $character.bodyType, multiline: true)

                    SectionLabel("외모")
                    CharacterField("피부색", text: $character.skinTone)
                    CharacterField("얼굴",   text: $character.faceFeatures, multiline: true)
                    CharacterField("헤어",   text: $character.hairStyle,    multiline: true)

                    SectionLabel("스타일")
                    CharacterField("복장",   text: $character.clothing,     multiline: true)
                    CharacterField("액세서리", text: $character.accessories, multiline: true)

                    SectionLabel("특징")
                    CharacterField("특징",   text: $character.distinctiveFeatures, multiline: true)
                }
                .padding(.top, 4)
            } label: {
                HStack {
                    Image(systemName: "person.crop.circle.fill")
                        .foregroundColor(.accentColor)
                    TextField("이름", text: $character.name)
                        .font(.headline)
                        .textFieldStyle(.plain)
                    Spacer()
                    Button(action: onDelete) {
                        Image(systemName: "trash")
                            .foregroundColor(.red)
                    }
                    .buttonStyle(.plain)
                }
            }
        }
    }
}

private struct SectionLabel: View {
    let title: String
    init(_ title: String) { self.title = title }
    var body: some View {
        Text(title)
            .font(.caption.bold())
            .foregroundColor(.accentColor)
            .padding(.top, 10)
            .padding(.bottom, 2)
    }
}

struct CharacterField: View {
    let label: String
    @Binding var text: String
    var multiline: Bool = false

    init(_ label: String, text: Binding<String>, multiline: Bool = false) {
        self.label = label; self._text = text; self.multiline = multiline
    }

    var body: some View {
        HStack(alignment: .top, spacing: 8) {
            Text(label)
                .font(.caption).foregroundColor(.secondary)
                .frame(width: 52, alignment: .leading)
            if multiline {
                TextEditor(text: $text)
                    .font(.body)
                    .frame(minHeight: 44, maxHeight: 100)
                    .overlay(RoundedRectangle(cornerRadius: 4).stroke(Color.secondary.opacity(0.3)))
            } else {
                TextField(label, text: $text)
                    .textFieldStyle(.roundedBorder)
            }
        }
    }
}
