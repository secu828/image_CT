import SwiftUI

struct CostView: View {
    @ObservedObject private var tracker = CostTracker.shared

    private let dateFormatter: DateFormatter = {
        let f = DateFormatter()
        f.dateFormat = "HH:mm:ss"
        return f
    }()

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {

            // MARK: Header
            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    Text("API 비용 집계")
                        .font(.title2).bold()
                    Text("Gemini 2.0 Flash + Imagen 3 사용 비용 (추정치)")
                        .font(.caption).foregroundColor(.secondary)
                }
                Spacer()
                Button(role: .destructive) { tracker.reset() } label: {
                    Label("초기화", systemImage: "trash")
                }
                .disabled(tracker.records.isEmpty)
            }

            // MARK: Summary Cards
            HStack(spacing: 10) {
                CostSummaryCard(
                    title: "총 비용",
                    usd: tracker.totalCostUSD,
                    subtitle: "\(tracker.records.count)건 호출",
                    color: .accentColor
                )
                CostSummaryCard(
                    title: "Gemini (텍스트)",
                    usd: tracker.geminiCostUSD,
                    subtitle: "입력 \(tracker.totalInputTokens.formatted())  출력 \(tracker.totalOutputTokens.formatted()) 토큰",
                    color: .blue
                )
                CostSummaryCard(
                    title: "Imagen 3 (이미지)",
                    usd: tracker.imagenCostUSD,
                    subtitle: "\(tracker.totalImages)장 생성",
                    color: .purple
                )
            }

            // MARK: Per-type breakdown
            GroupBox("호출 유형별 분류") {
                Grid(alignment: .leading, verticalSpacing: 6) {
                    GridRow {
                        Text("유형").font(.caption).foregroundColor(.secondary)
                        Text("호출 수").font(.caption).foregroundColor(.secondary)
                        Text("비용 (USD)").font(.caption).foregroundColor(.secondary)
                        Text("비용 (KRW)").font(.caption).foregroundColor(.secondary)
                    }
                    Divider()
                    ForEach(APICallType.allCases, id: \.self) { type in
                        GridRow {
                            Text(type.rawValue).font(.subheadline)
                            Text("\(tracker.callCount(for: type))건")
                                .font(.subheadline).foregroundColor(.secondary)
                            Text(String(format: "$%.5f", tracker.cost(for: type)))
                                .font(.subheadline.monospacedDigit())
                            Text(String(format: "₩%.0f", tracker.cost(for: type) * APIPricing.usdToKrw))
                                .font(.subheadline.monospacedDigit()).foregroundColor(.secondary)
                        }
                    }
                    Divider()
                    GridRow {
                        Text("합계").font(.subheadline.bold())
                        Text("\(tracker.records.count)건").font(.subheadline.bold())
                        Text(String(format: "$%.5f", tracker.totalCostUSD))
                            .font(.subheadline.bold().monospacedDigit()).foregroundColor(.accentColor)
                        Text(String(format: "₩%.0f", tracker.totalCostUSD * APIPricing.usdToKrw))
                            .font(.subheadline.bold().monospacedDigit()).foregroundColor(.accentColor)
                    }
                }
                .padding(.vertical, 4)
            }

            // MARK: Call log
            HStack {
                Text("호출 로그")
                    .font(.headline)
                Spacer()
                Text("최신순")
                    .font(.caption).foregroundColor(.secondary)
            }

            if tracker.records.isEmpty {
                Spacer()
                VStack(spacing: 8) {
                    Image(systemName: "dollarsign.circle").font(.system(size: 40)).foregroundColor(.secondary)
                    Text("아직 API를 호출하지 않았습니다")
                        .foregroundColor(.secondary)
                }
                .frame(maxWidth: .infinity)
                Spacer()
            } else {
                List(tracker.records.reversed()) { record in
                    CallRecordRow(record: record, dateFormatter: dateFormatter)
                }
                .listStyle(.inset(alternatesRowBackgrounds: true))
            }

            // MARK: Pricing note
            Text("* 가격은 추정치입니다. Gemini 2.0 Flash: $0.075/1M 입력 토큰, $0.30/1M 출력 토큰 / Imagen 3 (imagen-3.0-generate-002): $0.04/장 / 환율: $1 = ₩1,350 기준")
                .font(.caption2)
                .foregroundColor(.secondary)
        }
        .padding()
    }
}

// MARK: - Sub-views

struct CostSummaryCard: View {
    let title: String
    let usd: Double
    let subtitle: String
    let color: Color

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(title)
                .font(.caption).foregroundColor(.secondary)
            Text(String(format: "$%.4f", usd))
                .font(.title2.bold().monospacedDigit())
                .foregroundColor(color)
            Text(String(format: "₩%.0f", usd * APIPricing.usdToKrw))
                .font(.subheadline.monospacedDigit()).foregroundColor(.secondary)
            Text(subtitle)
                .font(.caption2).foregroundColor(.secondary)
                .lineLimit(1)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(12)
        .background(Color(.windowBackgroundColor))
        .clipShape(RoundedRectangle(cornerRadius: 8))
        .overlay(RoundedRectangle(cornerRadius: 8).stroke(Color.secondary.opacity(0.2)))
    }
}

struct CallRecordRow: View {
    let record: APICallRecord
    let dateFormatter: DateFormatter

    var typeColor: Color {
        switch record.callType {
        case .characterAnalysis: return .blue
        case .scenePrompts:      return .teal
        case .imageGeneration:   return .purple
        }
    }

    var body: some View {
        HStack(spacing: 12) {
            RoundedRectangle(cornerRadius: 3)
                .fill(typeColor)
                .frame(width: 4)
                .frame(height: 36)

            VStack(alignment: .leading, spacing: 2) {
                Text(record.callType.rawValue)
                    .font(.subheadline)
                Text(record.tokenDescription)
                    .font(.caption).foregroundColor(.secondary)
            }

            Spacer()

            VStack(alignment: .trailing, spacing: 2) {
                Text(String(format: "$%.5f", record.costUSD))
                    .font(.subheadline.bold().monospacedDigit())
                Text(dateFormatter.string(from: record.timestamp))
                    .font(.caption2.monospacedDigit()).foregroundColor(.secondary)
            }
        }
        .padding(.vertical, 2)
    }
}
