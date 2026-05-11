import SwiftUI
import AppKit
import UniformTypeIdentifiers

struct ImageGenerationView: View {
    @EnvironmentObject var appState: AppState

    private let columns = [GridItem(.adaptive(minimum: 170, maximum: 220), spacing: 8)]

    var body: some View {
        VStack(spacing: 0) {
            // Header
            HStack(spacing: 12) {
                VStack(alignment: .leading, spacing: 2) {
                    Text("4단계: 이미지 생성")
                        .font(.title2).bold()
                    if appState.isGeneratingImages {
                        Text("최대 15개 병렬 생성 중…")
                            .font(.caption).foregroundColor(.secondary)
                    } else if !appState.generatedImages.isEmpty {
                        Text("완료: \(appState.completedCount)  실패: \(appState.failedCount)  전체: \(appState.totalCount)")
                            .font(.caption).foregroundColor(.secondary)
                    }
                }
                Spacer()

                if appState.isGeneratingImages {
                    HStack(spacing: 6) {
                        ProgressView().scaleEffect(0.75)
                        Text("\(appState.completedCount) / \(appState.totalCount)")
                            .monospacedDigit().font(.subheadline)
                    }
                }

                if let err = appState.imagesError {
                    Label(err, systemImage: "exclamationmark.triangle.fill")
                        .foregroundColor(.red)
                        .font(.caption)
                        .textSelection(.enabled)
                }

                Button {
                    saveAllImages()
                } label: {
                    Label("전체 저장", systemImage: "square.and.arrow.down.on.square")
                }
                .disabled(appState.completedCount == 0)
            }
            .padding()

            // Progress bar
            if !appState.generatedImages.isEmpty {
                ProgressView(
                    value: Double(appState.completedCount),
                    total: Double(max(appState.totalCount, 1))
                )
                .padding(.horizontal)
                .padding(.bottom, 6)
            }

            Divider()

            // Content
            if appState.generatedImages.isEmpty {
                Spacer()
                VStack(spacing: 10) {
                    Image(systemName: "photo.stack").font(.system(size: 48)).foregroundColor(.secondary)
                    Text("3단계에서 이미지 생성을 시작하면 여기에 표시됩니다")
                        .foregroundColor(.secondary).multilineTextAlignment(.center)
                }
                .frame(maxWidth: .infinity)
                Spacer()
            } else {
                ScrollView {
                    LazyVGrid(columns: columns, spacing: 8) {
                        ForEach(appState.generatedImages, id: \.id) { entry in
                            ImageCell(
                                entry: entry,
                                onSave: { saveSingleImage(entry) },
                                onRetry: {
                                    if let idx = appState.generatedImages.firstIndex(where: { $0.id == entry.id }) {
                                        Task { await appState.retryImage(at: idx) }
                                    }
                                }
                            )
                        }
                    }
                    .padding()
                }
            }
        }
    }

    // MARK: - Save helpers

    private func saveSingleImage(_ entry: GeneratedImage) {
        guard let image = entry.image else { return }
        let panel = NSSavePanel()
        panel.allowedContentTypes = [.png]
        panel.nameFieldStringValue = "scene_\(String(format: "%03d", entry.sceneNumber)).png"
        panel.begin { response in
            guard response == .OK, let url = panel.url else { return }
            writePNG(image: image, to: url)
        }
    }

    private func saveAllImages() {
        let panel = NSOpenPanel()
        panel.canChooseFiles = false
        panel.canChooseDirectories = true
        panel.canCreateDirectories = true
        panel.prompt = "이 폴더에 저장"
        panel.message = "완료된 이미지 \(appState.completedCount)장을 저장할 폴더를 선택하세요"
        panel.begin { response in
            guard response == .OK, let folder = panel.url else { return }
            for entry in appState.generatedImages where entry.isCompleted {
                if let image = entry.image {
                    let url = folder.appendingPathComponent("scene_\(String(format: "%03d", entry.sceneNumber)).png")
                    writePNG(image: image, to: url)
                }
            }
        }
    }

    private func writePNG(image: NSImage, to url: URL) {
        guard let tiff = image.tiffRepresentation,
              let rep = NSBitmapImageRep(data: tiff),
              let png = rep.representation(using: .png, properties: [:]) else { return }
        try? png.write(to: url)
    }
}

// MARK: - Image Cell

struct ImageCell: View {
    let entry: GeneratedImage
    let onSave: () -> Void
    let onRetry: () -> Void

    var body: some View {
        ZStack(alignment: .bottom) {
            // Image or placeholder
            Group {
                if let img = entry.image {
                    Image(nsImage: img)
                        .resizable()
                        .aspectRatio(16 / 9, contentMode: .fill)
                } else {
                    Rectangle()
                        .fill(Color(.windowBackgroundColor))
                        .aspectRatio(16 / 9, contentMode: .fill)
                        .overlay(cellOverlay)
                }
            }
            .clipShape(RoundedRectangle(cornerRadius: 6))

            // Bottom badge
            HStack {
                Text("#\(entry.sceneNumber)")
                    .font(.system(size: 10, weight: .bold, design: .monospaced))
                    .padding(.horizontal, 5).padding(.vertical, 2)
                    .background(.black.opacity(0.65))
                    .foregroundColor(.white)
                    .clipShape(RoundedRectangle(cornerRadius: 3))
                Spacer()
                statusBadge
            }
            .padding(4)
        }
        .contextMenu {
            if entry.isCompleted {
                Button { onSave() } label: { Label("저장…", systemImage: "square.and.arrow.down") }
            }
            if entry.isFailed {
                Button { onRetry() } label: { Label("재시도", systemImage: "arrow.clockwise") }
                if let msg = entry.errorMessage {
                    Button {
                        NSPasteboard.general.clearContents()
                        NSPasteboard.general.setString(msg, forType: .string)
                    } label: { Label("오류 메시지 복사", systemImage: "doc.on.doc") }
                }
            }
        }
    }

    @ViewBuilder
    private var cellOverlay: some View {
        switch entry.status {
        case .pending:
            Image(systemName: "clock").foregroundColor(.secondary)
        case .generating:
            ProgressView().scaleEffect(0.9)
        case .completed:
            EmptyView()
        case .failed(let msg):
            VStack(spacing: 4) {
                Image(systemName: "exclamationmark.triangle.fill").foregroundColor(.red)
                Text(msg)
                    .font(.system(size: 9))
                    .foregroundColor(.red)
                    .multilineTextAlignment(.center)
                    .lineLimit(4)
                    .padding(.horizontal, 6)
                Button("재시도", action: onRetry)
                    .buttonStyle(.bordered).font(.caption2)
            }
        }
    }

    @ViewBuilder
    private var statusBadge: some View {
        switch entry.status {
        case .generating:
            Image(systemName: "arrow.2.circlepath")
                .font(.system(size: 9, weight: .bold))
                .padding(3)
                .background(.orange.opacity(0.85))
                .foregroundColor(.white)
                .clipShape(Circle())
        case .failed:
            Image(systemName: "exclamationmark")
                .font(.system(size: 9, weight: .bold))
                .padding(3)
                .background(.red.opacity(0.85))
                .foregroundColor(.white)
                .clipShape(Circle())
        case .completed:
            Image(systemName: "checkmark")
                .font(.system(size: 9, weight: .bold))
                .padding(3)
                .background(.green.opacity(0.85))
                .foregroundColor(.white)
                .clipShape(Circle())
        default:
            EmptyView()
        }
    }
}
