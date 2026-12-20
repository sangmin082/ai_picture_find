import SwiftUI

struct HomeView: View {
    let start: (GameMode) -> Void
    @State private var settings = Settings.shared
    @State private var showSettings = false

    private var todayKey: Int { DailyChallenge.dayKey() }

    var body: some View {
        VStack(spacing: 20) {
            HStack {
                Spacer()
                Button { GameCenter.shared.showLeaderboards() } label: {
                    Image(systemName: "trophy.fill")
                        .font(.title2)
                        .foregroundStyle(.white.opacity(0.8))
                        .padding(10)
                }
                .accessibilityLabel(Text("리더보드"))
                Button { showSettings = true } label: {
                    Image(systemName: "gearshape.fill")
                        .font(.title2)
                        .foregroundStyle(.white.opacity(0.8))
                        .padding(10)
                }
                .accessibilityLabel(Text("설정"))
            }

            Spacer()

            VStack(spacing: 10) {
                Text("AI 그림 찾기")
                    .font(.system(size: 44, weight: .heavy, design: .rounded))
                    .foregroundStyle(.white)
                Text("가짜를 골라라")
                    .font(.title3.weight(.semibold))
                    .foregroundStyle(Color.accentColor)
                Text("그림 4장 중 AI가 만든 1장을 찾으세요")
                    .font(.subheadline)
                    .foregroundStyle(.white.opacity(0.6))
                    .padding(.top, 4)
            }
            .multilineTextAlignment(.center)

            VStack(spacing: 4) {
                Text("최고 점수")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.white.opacity(0.6))
                Text(verbatim: "\(settings.bestScore)")
                    .font(.system(size: 40, weight: .bold, design: .rounded))
                    .foregroundStyle(Theme.gold)
                    .contentTransition(.numericText())
            }
            .padding(.vertical, 16)
            .frame(maxWidth: .infinity)
            .background(Theme.card, in: RoundedRectangle(cornerRadius: 20))

            Spacer()

            VStack(spacing: 12) {
                Button { start(.classic) } label: {
                    Label("시작", systemImage: "play.fill")
                }
                .buttonStyle(PrimaryButtonStyle())

                dailyButton
            }

            #if DEBUG
            if ContentStore.shared.usesPlaceholders {
                Text(verbatim: "DEBUG: placeholder AI images in use")
                    .font(.caption2)
                    .foregroundStyle(.orange)
            }
            #endif
        }
        .padding(24)
        .sheet(isPresented: $showSettings) { SettingsView() }
        .onAppear {
            if ["settings", "credits"].contains(DebugOptions.screen ?? "") { showSettings = true }
        }
    }

    @ViewBuilder private var dailyButton: some View {
        if settings.hasPlayedDaily(on: todayKey) {
            VStack(spacing: 4) {
                Label("오늘의 도전 완료", systemImage: "checkmark.seal.fill")
                    .font(.headline)
                Text("오늘 점수 \(settings.dailyScore)점 · 내일 다시 도전하세요")
                    .font(.caption)
                    .foregroundStyle(.white.opacity(0.6))
            }
            .foregroundStyle(.white.opacity(0.8))
            .frame(maxWidth: .infinity)
            .padding(.vertical, 12)
            .background(Theme.card, in: RoundedRectangle(cornerRadius: 16))
        } else {
            Button { start(.daily(dayKey: todayKey)) } label: {
                VStack(spacing: 2) {
                    Label("오늘의 도전", systemImage: "calendar")
                    Text("모두 같은 10문제 · 하루 한 번")
                        .font(.caption)
                        .opacity(0.7)
                }
            }
            .buttonStyle(SecondaryButtonStyle())
        }
    }
}
