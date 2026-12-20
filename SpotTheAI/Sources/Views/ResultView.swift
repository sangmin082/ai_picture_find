import SwiftUI

struct ResultView: View {
    let summary: GameSummary
    let newBest: Bool
    let playAgain: () -> Void
    let goHome: () -> Void

    @State private var shareImage: Image?

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(summary.mode.isDaily ? LocalizedStringKey("오늘의 도전 결과") : LocalizedStringKey("게임 종료"))
                .font(Theme.label)
                .tracking(2)
                .foregroundStyle(Theme.muted)
                .padding(.top, 28)

            HStack(alignment: .top) {
                Text(verbatim: "\(summary.score)")
                    .accessibilityIdentifier("result-score")
                    .font(Theme.numeral(92))
                    .foregroundStyle(Theme.ink)
                    .minimumScaleFactor(0.5)
                    .lineLimit(1)
                Spacer()
                if newBest {
                    Stamp(text: Text("최고 기록"), size: 17)
                        .padding(.top, 22)
                }
            }

            Text("AI 그림 \(summary.correct)개를 찾아냈어요")
                .font(Theme.display(22))
                .foregroundStyle(Theme.vermilion)
                .padding(.bottom, 28)

            Rule()
            StatRow(title: Text("정답률"), value: "\(Int((summary.accuracy * 100).rounded()))%")
            Rule()
            StatRow(title: Text("문제 수"), value: "\(summary.answered)")
            Rule()
            StatRow(title: Text("최고 콤보"), value: "\(summary.bestCombo)")
            Rule()

            Spacer(minLength: 16)

            VStack(spacing: 10) {
                if summary.mode.isDaily {
                    Button(action: goHome) { Text("홈으로") }
                        .buttonStyle(PrimaryButtonStyle())
                } else {
                    Button(action: playAgain) { Text("다시 하기") }
                        .buttonStyle(PrimaryButtonStyle())
                        .accessibilityIdentifier("play-again")
                }
                HStack(spacing: 10) {
                    if let shareImage {
                        ShareLink(item: shareImage,
                                  preview: SharePreview("AI 그림 찾기", image: shareImage)) {
                            Text("결과 공유")
                        }
                        .buttonStyle(SecondaryButtonStyle())
                    }
                    Button { GameCenter.shared.showLeaderboards() } label: { Text("리더보드") }
                        .buttonStyle(SecondaryButtonStyle())
                }
                if !summary.mode.isDaily {
                    Button(action: goHome) {
                        Text("홈으로")
                            .font(.system(size: 15))
                            .underline()
                            .foregroundStyle(Theme.muted)
                            .padding(.vertical, 8)
                    }
                    .accessibilityIdentifier("home")
                }
            }
        }
        .padding(.horizontal, 24)
        .padding(.bottom, 12)
        .task { shareImage = ShareCard.render(summary) }
    }
}

struct StatRow: View {
    let title: Text
    let value: String

    var body: some View {
        HStack(alignment: .firstTextBaseline) {
            title
                .font(.system(size: 15))
                .foregroundStyle(Theme.muted)
            Spacer()
            Text(verbatim: value)
                .font(Theme.numeral(24))
                .foregroundStyle(Theme.ink)
        }
        .padding(.vertical, 13)
    }
}

/// Image for the share sheet: "나는 AI 그림 N개를 찾아냈다".
struct ShareCard: View {
    let summary: GameSummary

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(verbatim: "SPOT THE AI")
                .font(Theme.label)
                .tracking(2.5)
                .foregroundStyle(Theme.muted)
            Spacer()
            Text("나는 AI 그림")
                .font(Theme.display(26))
            HStack(alignment: .firstTextBaseline, spacing: 12) {
                Text("\(summary.correct)개")
                    .font(Theme.numeral(96))
                    .foregroundStyle(Theme.vermilion)
                Spacer()
                Stamp(text: Text(verbatim: "AI"), size: 26)
            }
            Text("를 찾아냈다")
                .font(Theme.display(26))
            Spacer()
            Rule()
            HStack {
                Text("점수")
                Spacer()
                Text(verbatim: "\(summary.score)").font(Theme.numeral(18)).foregroundStyle(Theme.ink)
            }
            .padding(.vertical, 9)
            Rule()
            HStack {
                Text("정답률")
                Spacer()
                Text(verbatim: "\(Int((summary.accuracy * 100).rounded()))%").font(Theme.numeral(18)).foregroundStyle(Theme.ink)
            }
            .padding(.vertical, 9)
            Rule()
            Text("당신은 가짜를 골라낼 수 있나요?")
                .font(.system(size: 13))
                .italic()
                .padding(.top, 14)
        }
        .font(.system(size: 13))
        .foregroundStyle(Theme.ink)
        .padding(28)
        .frame(width: 360, height: 450)
        .background(Theme.wall)
        .overlay { Rectangle().strokeBorder(Theme.ink, lineWidth: 1).padding(10) }
    }

    @MainActor
    static func render(_ summary: GameSummary) -> Image? {
        let renderer = ImageRenderer(content: ShareCard(summary: summary).environment(\.colorScheme, .light))
        renderer.scale = 3
        return renderer.uiImage.map(Image.init(uiImage:))
    }
}
