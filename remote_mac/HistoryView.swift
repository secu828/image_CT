import SwiftUI

struct HistoryView: View {
    @EnvironmentObject var appState: AppState
    @ObservedObject private var history = HistoryManager.shared

    @State private var sessionToDelete: AnalysisSession?
    @State private var sessionToRename: AnalysisSession?
    @State private var renameText = ""
    @State private var showDeleteAlert = false
    @State private var loadedBanner: String?
    @State private var searchText = ""

    private var filteredSessions: [AnalysisSession] {
        guard !searchText.isEmpty else { return history.sessions }
        return history.sessions.filter {
            $0.title.localizedCaseInsensitiveContains(searchText) ||
            $0.script.localizedCaseInsensitiveContains(searchText)
        }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {

            // MARK: Header
            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    Text("분석 이력")
                        .font(.title2).bold()
                    Text("세션을 불러오면 해당 단계부터 이어서 작업할 수 있습니다")
                        .font(.caption).foregroundColor(.secondary)
                }
                Spacer()
                if !history.sessions.isEmpty {
                    Text("총 \(history.sessions.count)개")
                        .foregroundColor(.secondary).font(.caption)
                }
                Button {
                    appState.startNewSession()
                } label: {
                    Label("새 세션 시작", systemImage: "plus.circle")
                }
            }

            // MARK: Search
            if !history.sessions.isEmpty {
                HStack {
                    Image(systemName: "magnifyingglass").foregroundColor(.secondary)
                    TextField("세션 제목 또는 대본 검색", text: $searchText)
                        .textFieldStyle(.plain)
                    if !searchText.isEmpty {
                        Button { searchText = "" } label: {
                            Image(systemName: "xmark.circle.fill").foregroundColor(.secondary)
                        }.buttonStyle(.plain)
                    }
                }
                .padding(6)
                .background(Color(.windowBackgroundColor))
                .clipShape(RoundedRectangle(cornerRadius: 6))
                .overlay(RoundedRectangle(cornerRadius: 6).stroke(Color.secondary.opacity(0.25)))
            }

            // MARK: Banner
            if let banner = loadedBanner {
                Label(banner, systemImage: "checkmark.circle.fill")
                    .foregroundColor(.green)
                    .font(.subheadline)
                    .transition(.move(edge: .top).combined(with: .opacity))
            }

            // MARK: List
            if history.sessions.isEmpty {
                Spacer()
                VStack(spacing: 12) {
                    Image(systemName: "clock.arrow.circlepath")
                        .font(.system(size: 48)).foregroundColor(.secondary)
                    Text("저장된 이력이 없습니다.\n대본 분석을 완료하면 자동으로 저장됩니다.")
                        .foregroundColor(.secondary).multilineTextAlignment(.center)
                }
                .frame(maxWidth: .infinity)
                Spacer()
            } else if filteredSessions.isEmpty {
                Text("검색 결과가 없습니다").foregroundColor(.secondary)
                    .frame(maxWidth: .infinity, alignment: .center).padding(.top, 40)
                Spacer()
            } else {
                List(filteredSessions) { session in
                    SessionRow(
                        session: session,
                        isCurrent: session.id == appState.currentSessionId
                    )
                    .contextMenu {
                        Button("불러오기") { load(session) }
                        Button("이름 변경") { startRename(session) }
                        Divider()
                        Button("삭제", role: .destructive) { confirmDelete(session) }
                    }
                    .swipeActions(edge: .trailing, allowsFullSwipe: false) {
                        Button(role: .destructive) { confirmDelete(session) } label: {
                            Label("삭제", systemImage: "trash")
                        }
                        Button { startRename(session) } label: {
                            Label("이름 변경", systemImage: "pencil")
                        }.tint(.orange)
                    }
                    .onTapGesture(count: 2) { startRename(session) }
                }
                .listStyle(.inset(alternatesRowBackgrounds: true))
            }
        }
        .padding()
        .animation(.easeInOut(duration: 0.25), value: loadedBanner)

        // MARK: Delete Confirmation
        .alert("세션 삭제", isPresented: $showDeleteAlert, presenting: sessionToDelete) { session in
            Button("삭제", role: .destructive) { history.delete(session) }
            Button("취소", role: .cancel) {}
        } message: { session in
            Text("'\(session.title)' 세션을 삭제합니다. 이 작업은 되돌릴 수 없습니다.")
        }

        // MARK: Rename Sheet
        .sheet(item: $sessionToRename) { session in
            RenameSessionSheet(initialTitle: session.title) { newTitle in
                history.rename(session, to: newTitle)
                sessionToRename = nil
            } onCancel: {
                sessionToRename = nil
            }
        }
    }

    // MARK: Actions

    private func load(_ session: AnalysisSession) {
        appState.loadSession(session)
        withAnimation {
            loadedBanner = "'\(session.title)' 불러오기 완료"
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + 3) {
            withAnimation { loadedBanner = nil }
        }
    }

    private func confirmDelete(_ session: AnalysisSession) {
        sessionToDelete = session
        showDeleteAlert = true
    }

    private func startRename(_ session: AnalysisSession) {
        renameText = session.title
        sessionToRename = session
    }
}

// MARK: - Session Row

struct SessionRow: View {
    let session: AnalysisSession
    let isCurrent: Bool

    var body: some View {
        HStack(spacing: 14) {
            // Step dots
            VStack(spacing: 3) {
                ForEach(1...4, id: \.self) { step in
                    RoundedRectangle(cornerRadius: 2)
                        .fill(step <= session.stepsCompleted ? stepColor(step) : Color.secondary.opacity(0.18))
                        .frame(width: 6, height: 14)
                }
            }

            // Info
            VStack(alignment: .leading, spacing: 4) {
                HStack(spacing: 6) {
                    Text(session.title)
                        .font(.subheadline.bold())
                        .lineLimit(1)
                    if isCurrent {
                        Text("현재 작업 중")
                            .font(.caption2.bold())
                            .padding(.horizontal, 5).padding(.vertical, 2)
                            .background(Color.accentColor.opacity(0.15))
                            .foregroundColor(.accentColor)
                            .clipShape(Capsule())
                    }
                    Spacer()
                    Text(session.updatedAt, style: .relative) + Text(" 전")
                        as Text
                }
                HStack(spacing: 10) {
                    stepBadge(session.stepLabel, color: stepColor(session.stepsCompleted))
                    if !session.characters.isEmpty {
                        statLabel("\(session.characters.count)명", icon: "person.2")
                    }
                    if !session.scenes.isEmpty {
                        statLabel("\(session.scenes.count)씬", icon: "list.bullet")
                    }
                    if session.completedImageCount > 0 {
                        statLabel("\(session.completedImageCount)장", icon: "photo.stack")
                    }
                }
                // Script preview
                if !session.script.isEmpty {
                    Text(session.script
                        .trimmingCharacters(in: .whitespacesAndNewlines)
                        .components(separatedBy: .newlines)
                        .first(where: { !$0.isEmpty }) ?? "")
                        .font(.caption).foregroundColor(.secondary)
                        .lineLimit(1)
                }
            }
        }
        .padding(.vertical, 6)
    }

    private func stepColor(_ step: Int) -> Color {
        switch step {
        case 1: return .blue
        case 2: return .teal
        case 3: return .orange
        case 4: return .green
        default: return .secondary
        }
    }

    private func stepBadge(_ label: String, color: Color) -> some View {
        Text(label)
            .font(.caption2.bold())
            .padding(.horizontal, 5).padding(.vertical, 2)
            .background(color.opacity(0.15))
            .foregroundColor(color)
            .clipShape(Capsule())
    }

    private func statLabel(_ text: String, icon: String) -> some View {
        Label(text, systemImage: icon)
            .font(.caption).foregroundColor(.secondary)
    }
}

// MARK: - Rename Sheet

struct RenameSessionSheet: View {
    let initialTitle: String
    let onSave: (String) -> Void
    let onCancel: () -> Void

    @State private var title: String = ""

    var body: some View {
        VStack(spacing: 20) {
            Text("세션 이름 변경").font(.headline)
            TextField("세션 이름", text: $title)
                .textFieldStyle(.roundedBorder)
                .frame(width: 320)
                .onSubmit { if !title.trimmingCharacters(in: .whitespaces).isEmpty { onSave(title) } }
            HStack(spacing: 12) {
                Button("취소", action: onCancel)
                Button("저장") { onSave(title) }
                    .buttonStyle(.borderedProminent)
                    .disabled(title.trimmingCharacters(in: .whitespaces).isEmpty)
            }
        }
        .padding(24)
        .onAppear { title = initialTitle }
    }
}
