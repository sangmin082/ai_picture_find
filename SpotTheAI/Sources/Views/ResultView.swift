import SwiftUI

struct ResultView: View {
    let summary: GameSummary
    let newBest: Bool
    let playAgain: () -> Void
    let goHome: () -> Void

    @State private var shareImage: Image?

    var body: some View {
        VStack(spacing: 18) {
            Spacer()

            Text(summary.mode.isDaily ? LocalizedStringKey("오늘의 도전 결과") : LocalizedStringKey("게임 종료"))
                .font(.title2.weight(.bold))
                .foregroundStyle(.white.opacity(0.8))

            if newBest {
                Label("최고 기록 달성!", systemImage: "crown.fill")
                    .font(.headline)
                    .foregroundStyle(Theme.gold)
            }

            Text(verbatim: "\(summary.score)")
                .font(.system(size: 76, weight: .heavy, design: .rounded))
                .foregroundStyle(.white)

            Text("AI 그림 \(summary.correct)개를 찾아냈어요")
                .font(.title3.weight(.semibold))
                .foregroundStyle(Color.accentColor)

            HStack(spacing: 12) {
                StatCell(title: Text("정답률"), value: "\(Int((summary.accuracy * 100).rounded()))%")
                StatCell(title: Text("문제 수"), value: "\(summary.answered)")
                StatCell(title: Text("최고 콤보"), value: "\(summary.bestCombo)")
            }

            Spacer()

            VStack(spacing: 12) {
                if let shareImage {
                    ShareLink(item: shareImage,
                              preview: SharePreview("AI 그림 찾기", image: shareImage)) {
                        Label("결과 공유", systemImage: "square.and.arrow.up")
                    }
                    .buttonStyle(SecondaryButtonStyle())
                }
                Button { GameCenter.shared.showLeaderboards() } label: {
                    Label("리더보드", systemImage: "trophy.fill")
                }
                .buttonStyle(SecondaryButtonStyle())
                if !summary.mode.isDaily {
                    Button(action: playAgain) {
                        Label("다시 하기", systemImage: "arrow.clockwise")
                    }
                    .buttonStyle(PrimaryButtonStyle())
                }
                Button(action: goHome) {
                    Label("홈으로", systemImage: "house.fill")
                }
                .buttonStyle(summary.mode.isDaily ? AnyButtonStyle(PrimaryButtonStyle()) : AnyButtonStyle(SecondaryButtonStyle()))
            }
        }
        .padding(24)
        .task { shareImage = ShareCard.render(summary) }
    }
}

/// Lets a view pick between two button styles at run time.
struct AnyButtonStyle: ButtonStyle {
    private let make: (Configuration) -> AnyView

    init<S: ButtonStyle>(_ style: S) {
        make = { AnyView(style.makeBody(configuration: $0)) }
    }

    func makeBody(configuration: Configuration) -> some View { make(configuration) }
}

struct StatCell: View {
    let title: Text
    let value: String

    var body: some View {
        VStack(spacing: 4) {
            Text(verbatim: value)
                .font(.title2.weight(.bold).monospacedDigit())
                .foregroundStyle(.white)
            title
                .font(.caption)
                .foregroundStyle(.white.opacity(0.6))
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 14)
        .background(Theme.card, in: RoundedRectangle(cornerRadius: 14))
    }
}

/// Image for the share sheet: "나는 AI 그림 N개를 찾아냈다".
struct ShareCard: View {
    let summary: GameSummary

    var body: some View {
        VStack(spacing: 16) {
            Text("AI 그림 찾기")
                .font(.system(size: 22, weight: .heavy, design: .rounded))
                .foregroundStyle(.white.opacity(0.8))
            Spacer()
            Text("나는 AI 그림")
                .font(.system(size: 26, weight: .bold))
                .foregroundStyle(.white)
            Text("\(summary.correct)개")
                .font(.system(size: 92, weight: .heavy, design: .rounded))
                .foregroundStyle(Theme.gold)
            Text("를 찾아냈다")
                .font(.system(size: 26, weight: .bold))
                .foregroundStyle(.white)
            Spacer()
            HStack(spacing: 24) {
                VStack(spacing: 2) {
                    Text(verbatim: "\(summary.score)").font(.system(size: 24, weight: .bold, design: .rounded))
                    Text("점수").font(.system(size: 12))
                }
                VStack(spacing: 2) {
                    Text(verbatim: "\(Int((summary.accuracy * 100).rounded()))%").font(.system(size: 24, weight: .bold, design: .rounded))
                    Text("정답률").font(.system(size: 12))
                }
            }
            .foregroundStyle(.white.opacity(0.85))
            Text("당신은 가짜를 골라낼 수 있나요?")
                .font(.system(size: 14, weight: .semibold))
                .foregroundStyle(Color.accentColor)
        }
        .padding(32)
        .frame(width: 360, height: 450)
        .background(Theme.background)
    }

    @MainActor
    static func render(_ summary: GameSummary) -> Image? {
        let renderer = ImageRenderer(content: ShareCard(summary: summary).environment(\.colorScheme, .dark))
        renderer.scale = 3
        return renderer.uiImage.map(Image.init(uiImage:))
    }
}
