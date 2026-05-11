import SwiftUI

struct MainTabView: View {
    @EnvironmentObject var appState: AppState
    @ObservedObject private var costTracker = CostTracker.shared

    var body: some View {
        TabView(selection: $appState.currentStep) {
            ScriptInputView()
                .tabItem { Label("대본 입력", systemImage: "doc.text") }
                .tag(0)

            CharacterView()
                .tabItem { Label("캐릭터 분석", systemImage: "person.3.sequence") }
                .tag(1)

            PromptsView()
                .tabItem { Label("씬 프롬프트", systemImage: "list.bullet.rectangle") }
                .tag(2)

            ImageGenerationView()
                .tabItem { Label("이미지 생성", systemImage: "photo.stack") }
                .tag(3)

            HistoryView()
                .tabItem { Label("이력", systemImage: "clock.arrow.circlepath") }
                .tag(5)

            CostView()
                .tabItem {
                    Label(
                        costTracker.records.isEmpty
                            ? "비용"
                            : String(format: "비용 $%.3f", costTracker.totalCostUSD),
                        systemImage: "dollarsign.circle"
                    )
                }
                .tag(6)

            SettingsView()
                .tabItem { Label("설정", systemImage: "gear") }
                .tag(4)
        }
        .frame(minWidth: 960, minHeight: 720)
    }
}
