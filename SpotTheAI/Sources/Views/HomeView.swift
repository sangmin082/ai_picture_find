import SwiftUI

struct HomeView: View {
    let start: (GameMode) -> Void
    let showStages: () -> Void
    let showVersus: () -> Void
    @State private var purchases = PurchaseManager.shared
    @State private var settings = Settings.shared
    @State private var showSettings = false

    private var todayKey: Int { DailyChallenge.dayKey() }

    /// A different painting from the collection greets the player each day.
    private var hero: RoundImage? {
        let humans = ContentStore.shared.rounds.flatMap(\.images).filter { !$0.isAI }
        return humans.isEmpty ? nil : humans[todayKey % humans.count]
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 20) {
                Text(verbatim: "SPOT THE AI")
                    .font(Theme.label)
                    .tracking(2.5)
                    .foregroundStyle(Theme.muted)
                Spacer()
                Button { GameCenter.shared.showLeaderboards() } label: {
                    Image(systemName: "trophy")
                }
                .accessibilityLabel(Text("리더보드"))
                Button { showSettings = true } label: {
                    Image(systemName: "gearshape")
                }
                .accessibilityLabel(Text("설정"))
            }
            .font(.system(size: 20, weight: .light))
            .foregroundStyle(Theme.ink)
            .padding(.bottom, 20)

            if let hero, let image = ContentStore.shared.image(named: hero.file) {
                Color.clear
                    .aspectRatio(4 / 3, contentMode: .fit)
                    .overlay { Image(uiImage: image).resizable().scaledToFill() }
                    .clipped()
                    .modifier(Hung())
                    .layoutPriority(-1)
                Text(verbatim: [hero.artist, hero.title].compactMap { $0 }.joined(separator: ", "))
                    .font(.system(size: 11))
                    .italic()
                    .foregroundStyle(Theme.muted)
                    .lineLimit(1)
                    .padding(.top, 10)
            }

            Text("AI 그림 찾기")
                .font(Theme.display(46))
                .foregroundStyle(Theme.ink)
                .minimumScaleFactor(0.7)
                .lineLimit(1)
                .padding(.top, 20)
            Text("가짜를 골라라")
                .font(Theme.display(22))
                .foregroundStyle(Theme.vermilion)
                .padding(.top, 6)
            Text("그림 4장 중 AI가 만든 1장을 찾으세요")
                .font(.system(size: 15))
                .foregroundStyle(Theme.muted)
                .padding(.top, 10)

            Spacer(minLength: 16)

            Rule()
            HStack(alignment: .firstTextBaseline) {
                Text("최고 점수")
                    .font(.system(size: 14))
                    .foregroundStyle(Theme.muted)
                Spacer()
                Text(verbatim: "\(settings.bestScore)")
                    .font(Theme.numeral(30))
                    .foregroundStyle(Theme.ink)
            }
            .padding(.vertical, 12)
            Rule()

            VStack(spacing: 10) {
                Button(action: showStages) {
                    HStack(spacing: 10) {
                        Text("스테이지 \(settings.unlockedStage)")
                        Spacer()
                        HeartsBadge(unlimited: purchases.adsRemoved)
                            .padding(.horizontal, 10)
                            .padding(.vertical, 4)
                            .background(Theme.paper)
                    }
                    .padding(.horizontal, 16)
                }
                .buttonStyle(PrimaryButtonStyle())
                .accessibilityIdentifier("stages")
                HStack(spacing: 10) {
                    Button { start(.classic) } label: { Text("무한 모드") }
                        .buttonStyle(SecondaryButtonStyle())
                        .accessibilityIdentifier("start")
                    Button(action: showVersus) { Text("1:1 대전") }
                        .buttonStyle(SecondaryButtonStyle())
                        .accessibilityIdentifier("versus")
                }
                dailyButton
            }
            .padding(.top, 16)

            #if DEBUG
            if ContentStore.shared.usesPlaceholders {
                Text(verbatim: "DEBUG: placeholder AI images in use")
                    .font(.system(size: 10))
                    .foregroundStyle(Theme.vermilion)
                    .frame(maxWidth: .infinity)
                    .padding(.top, 8)
            }
            #endif
        }
        .padding(.horizontal, 24)
        .padding(.top, 12)
        .padding(.bottom, 16)
        .sheet(isPresented: $showSettings) { SettingsView() }
        .onAppear {
            if ["settings", "credits"].contains(DebugOptions.screen ?? "") { showSettings = true }
        }
    }

    @ViewBuilder private var dailyButton: some View {
        if settings.hasPlayedDaily(on: todayKey) {
            HStack {
                Text("오늘의 도전 완료")
                Spacer()
                Text("오늘 점수 \(settings.dailyScore)점 · 내일 다시 도전하세요")
                    .foregroundStyle(Theme.muted)
            }
            .font(.system(size: 13))
            .foregroundStyle(Theme.ink)
            .padding(.vertical, 15)
        } else {
            Button { start(.daily(dayKey: todayKey)) } label: {
                HStack {
                    Text("오늘의 도전")
                    Spacer()
                    Text("모두 같은 10문제 · 하루 한 번")
                        .font(.system(size: 12))
                        .foregroundStyle(Theme.muted)
                }
                .padding(.horizontal, 16)
            }
            .buttonStyle(SecondaryButtonStyle())
        }
    }
}
