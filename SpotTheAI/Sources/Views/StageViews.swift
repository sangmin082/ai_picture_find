import SwiftUI

/// Hearts left, with the time until the next one.
struct HeartsBadge: View {
    let unlimited: Bool
    @State private var settings = Settings.shared

    var body: some View {
        TimelineView(.periodic(from: .now, by: 1)) { context in
            HStack(spacing: 6) {
                Image(systemName: "heart.fill")
                    .font(.system(size: 13))
                    .foregroundStyle(Theme.vermilion)
                if unlimited {
                    Text(verbatim: "∞")
                        .font(Theme.numeral(18))
                        .foregroundStyle(Theme.ink)
                } else {
                    Text(verbatim: "\(settings.hearts.count(at: context.date))")
                        .font(Theme.numeral(18))
                        .foregroundStyle(Theme.ink)
                    if let wait = settings.hearts.nextHeart(at: context.date) {
                        Text(verbatim: StageMapView.clock(wait))
                            .font(.system(size: 12).monospacedDigit())
                            .foregroundStyle(Theme.muted)
                    }
                }
            }
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(unlimited ? Text("하트 무제한") : Text("하트 \(settings.hearts.count(at: context.date))개"))
        }
    }
}

struct StarsRow: View {
    let stars: Int
    var size: CGFloat = 9

    var body: some View {
        HStack(spacing: size * 0.2) {
            ForEach(0..<3, id: \.self) { index in
                Image(systemName: index < stars ? "star.fill" : "star")
                    .font(.system(size: size))
                    .foregroundStyle(index < stars ? Theme.vermilion : Theme.ink.opacity(0.25))
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text("별 \(stars)개"))
    }
}

struct StageMapView: View {
    let play: (Int) -> Void
    let goHome: () -> Void

    @State private var settings = Settings.shared
    @State private var ads = AdsManager.shared
    @State private var purchases = PurchaseManager.shared
    @State private var selected: Int

    init(initial: Int? = nil, play: @escaping (Int) -> Void, goHome: @escaping () -> Void) {
        self.play = play
        self.goHome = goHome
        let unlocked = Settings.shared.unlockedStage
        _selected = State(initialValue: min(initial ?? unlocked, unlocked))
    }

    static func clock(_ seconds: TimeInterval) -> String {
        let total = max(0, Int(seconds.rounded(.up)))
        return String(format: "%d:%02d", total / 60, total % 60)
    }

    private var unlimited: Bool { purchases.adsRemoved }
    private let columns = Array(repeating: GridItem(.flexible(), spacing: 10), count: 5)

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 14) {
                Button(action: goHome) {
                    Image(systemName: "chevron.left")
                        .font(.system(size: 18, weight: .light))
                        .foregroundStyle(Theme.ink)
                        .padding(.vertical, 8)
                        .padding(.trailing, 6)
                }
                .accessibilityLabel(Text("홈으로"))
                .accessibilityIdentifier("stages-back")
                Spacer()
                HeartsBadge(unlimited: unlimited)
            }
            HStack(alignment: .firstTextBaseline) {
                Text("스테이지")
                    .font(Theme.display(34))
                    .foregroundStyle(Theme.ink)
                Spacer()
                HStack(spacing: 5) {
                    Image(systemName: "star.fill")
                        .font(.system(size: 11))
                        .foregroundStyle(Theme.vermilion)
                    Text(verbatim: "\(settings.totalStars) / \(StageCatalog.count * 3)")
                        .font(Theme.numeral(15))
                        .foregroundStyle(Theme.muted)
                }
            }
            .padding(.top, 6)
            .padding(.bottom, 14)
            Rule()

            ScrollViewReader { proxy in
                ScrollView {
                    LazyVGrid(columns: columns, spacing: 10) {
                        ForEach(1...StageCatalog.count, id: \.self) { stage in
                            cell(stage).id(stage)
                        }
                    }
                    .padding(.vertical, 16)
                }
                .onAppear { proxy.scrollTo(selected, anchor: .center) }
            }

            Rule()
            panel
                .padding(.top, 16)
        }
        .padding(.horizontal, 20)
        .padding(.top, 8)
        .padding(.bottom, 12)
    }

    private func cell(_ stage: Int) -> some View {
        let locked = stage > settings.unlockedStage
        let isSelected = stage == selected
        return Button {
            Feedback.shared.play(.tap)
            selected = stage
        } label: {
            VStack(spacing: 5) {
                if locked {
                    Image(systemName: "lock")
                        .font(.system(size: 15, weight: .light))
                        .foregroundStyle(Theme.ink.opacity(0.3))
                        .frame(height: 24)
                } else {
                    Text(verbatim: "\(stage)")
                        .font(Theme.numeral(20))
                        .foregroundStyle(isSelected ? Theme.paper : Theme.ink)
                        .frame(height: 24)
                }
                StarsRow(stars: settings.stars(for: stage), size: 8)
                    .opacity(locked ? 0 : 1)
            }
            .frame(maxWidth: .infinity)
            .padding(.vertical, 10)
            .background(isSelected && !locked ? Theme.ink : Theme.paper.opacity(locked ? 0.4 : 1))
            .overlay { Rectangle().strokeBorder(Theme.ink.opacity(locked ? 0.12 : 0.35), lineWidth: 0.5) }
        }
        .buttonStyle(.plain)
        .disabled(locked)
        .accessibilityLabel(Text("스테이지 \(stage)"))
        .accessibilityIdentifier("stage-\(stage)")
    }

    @ViewBuilder private var panel: some View {
        let stage = StageCatalog.definition(selected, rounds: ContentStore.shared.rounds)
        let theme = stage.category.map { ContentStore.shared.categoryName($0) }
        VStack(alignment: .leading, spacing: 0) {
            HStack(alignment: .firstTextBaseline) {
                Text("스테이지 \(selected)")
                    .font(Theme.display(22))
                    .foregroundStyle(Theme.ink)
                if let theme {
                    Text(verbatim: theme)
                        .font(.system(size: 13))
                        .foregroundStyle(Theme.muted)
                } else {
                    Text("종합")
                        .font(.system(size: 13))
                        .foregroundStyle(Theme.muted)
                }
                Spacer()
                StarsRow(stars: settings.stars(for: selected), size: 13)
            }
            Text("\(stage.questionCount)문제 중 \(stage.required)개 이상 맞히면 통과 · 문제당 \(String(format: "%.1f", stage.timeLimit))초")
                .font(.system(size: 13))
                .foregroundStyle(Theme.muted)
                .padding(.top, 6)
                .padding(.bottom, 14)

            TimelineView(.periodic(from: .now, by: 1)) { context in
                let hearts = settings.hearts.count(at: context.date)
                if unlimited || hearts > 0 {
                    Button { play(selected) } label: {
                        HStack(spacing: 8) {
                            Text("도전")
                            if !unlimited {
                                Image(systemName: "heart.fill").font(.system(size: 12))
                                Text(verbatim: "1")
                            }
                        }
                    }
                    .buttonStyle(PrimaryButtonStyle())
                    .accessibilityIdentifier("stage-play")
                } else {
                    VStack(spacing: 10) {
                        Text("하트가 없어요. \(Self.clock(settings.hearts.nextHeart(at: context.date) ?? 0)) 뒤에 1개가 채워져요")
                            .font(.system(size: 13))
                            .foregroundStyle(Theme.vermilion)
                            .frame(maxWidth: .infinity, alignment: .leading)
                        Button(action: watchAd) { Text("광고 보고 하트 1개 받기") }
                            .buttonStyle(PrimaryButtonStyle())
                            .disabled(!ads.rewardedReady)
                    }
                }
            }
            Text(unlimited ? LocalizedStringKey("광고 제거 구매자는 하트가 줄지 않아요")
                           : LocalizedStringKey("통과하면 하트를 돌려받아요 · 20분마다 1개 충전"))
                .font(.system(size: 12))
                .foregroundStyle(Theme.muted)
                .frame(maxWidth: .infinity)
                .padding(.top, 10)
        }
    }

    private func watchAd() {
        ads.showRewarded { earned in
            if earned { settings.addHearts(1) }
        }
    }
}

struct StageResultView: View {
    let summary: GameSummary
    let stage: Int
    let stars: Int
    let firstClear: Bool
    let playStage: (Int) -> Void
    let showStages: () -> Void

    private var passed: Bool { stars > 0 }
    private var hasNext: Bool { stage < StageCatalog.count }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text("스테이지 \(stage)")
                .font(Theme.label)
                .tracking(2)
                .foregroundStyle(Theme.muted)
                .padding(.top, 28)

            HStack(alignment: .top) {
                Text(passed ? LocalizedStringKey("통과!") : LocalizedStringKey("실패"))
                    .font(Theme.display(64))
                    .foregroundStyle(passed ? Theme.ink : Theme.vermilion)
                    .minimumScaleFactor(0.5)
                    .lineLimit(1)
                    .accessibilityIdentifier("stage-result")
                Spacer()
                if firstClear {
                    Stamp(text: Text("첫 통과"), size: 17)
                        .padding(.top, 22)
                }
            }
            StarsRow(stars: stars, size: 30)
                .padding(.top, 4)
                .padding(.bottom, 16)
            Text(passed ? LocalizedStringKey("하트를 돌려받았어요")
                        : LocalizedStringKey("\(StageCatalog.required(for: stage))개 이상 맞혀야 통과해요"))
                .font(Theme.display(20))
                .foregroundStyle(Theme.vermilion)
                .padding(.bottom, 28)

            Rule()
            StatRow(title: Text("정답"), value: "\(summary.correct) / \(summary.answered)")
            Rule()
            StatRow(title: Text("점수"), value: "\(summary.score)")
            Rule()
            StatRow(title: Text("최고 콤보"), value: "\(summary.bestCombo)")
            Rule()

            Spacer(minLength: 16)

            VStack(spacing: 10) {
                if passed, hasNext {
                    Button { playStage(stage + 1) } label: { Text("다음 스테이지") }
                        .buttonStyle(PrimaryButtonStyle())
                        .accessibilityIdentifier("stage-next")
                } else if !passed {
                    Button { playStage(stage) } label: { Text("다시 도전") }
                        .buttonStyle(PrimaryButtonStyle())
                }
                Button(action: showStages) { Text("스테이지 목록") }
                    .buttonStyle(SecondaryButtonStyle())
                    .accessibilityIdentifier("stage-list")
            }
        }
        .padding(.horizontal, 24)
        .padding(.bottom, 16)
    }
}
