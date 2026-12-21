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

/// The stage mode as a walk through a museum: a winding route past one frame
/// per stage, grouped into rooms. Cleared stages have their painting hung.
struct StageMapView: View {
    let play: (Int) -> Void
    let goHome: () -> Void

    @State private var settings = Settings.shared
    @State private var ads = AdsManager.shared
    @State private var purchases = PurchaseManager.shared
    @State private var selected: Int
    /// Fixed progress for screenshots; nil uses the saved progress.
    private let demoStars: [Int]?
    /// One human painting per stage, hung once the stage is cleared.
    private let paintings: [String?]

    init(initial: Int? = nil, demoStars: [Int]? = nil, play: @escaping (Int) -> Void, goHome: @escaping () -> Void) {
        self.play = play
        self.goHome = goHome
        self.demoStars = demoStars
        let rounds = ContentStore.shared.rounds
        paintings = (1...StageCatalog.count).map { stage in
            StageCatalog.definition(stage, rounds: rounds).rounds.first?.images.first { !$0.isAI }?.file
        }
        let cleared = demoStars.map { $0.lastIndex { $0 > 0 }.map { $0 + 1 } ?? 0 }
        let unlocked = cleared.map { min(StageCatalog.count, $0 + 1) } ?? Settings.shared.unlockedStage
        _selected = State(initialValue: min(initial ?? unlocked, unlocked))
    }

    static func clock(_ seconds: TimeInterval) -> String {
        let total = max(0, Int(seconds.rounded(.up)))
        return String(format: "%d:%02d", total / 60, total % 60)
    }

    private var unlimited: Bool { purchases.adsRemoved }

    private func stars(_ stage: Int) -> Int {
        if let demoStars { return demoStars.indices.contains(stage - 1) ? demoStars[stage - 1] : 0 }
        return settings.stars(for: stage)
    }

    private var unlocked: Int {
        guard let demoStars else { return settings.unlockedStage }
        let cleared = demoStars.lastIndex { $0 > 0 }.map { $0 + 1 } ?? 0
        return min(StageCatalog.count, cleared + 1)
    }

    private var totalStars: Int { demoStars?.reduce(0, +) ?? settings.totalStars }

    // MARK: Map geometry

    private struct Room {
        let first: Int
        let last: Int
        let title: LocalizedStringKey
    }

    private static let rooms = [
        Room(first: 1, last: 10, title: "제1전시실"),
        Room(first: 11, last: 20, title: "제2전시실"),
        Room(first: 21, last: 30, title: "제3전시실"),
        Room(first: 31, last: StageCatalog.count, title: "특별전"),
    ]
    private static let rowHeight: CGFloat = 112
    private static let roomHeight: CGFloat = 78
    private static let frameSize: CGFloat = 70
    private static let topInset: CGFloat = 4
    /// Frame plus the wall label under it.
    private static let labelledHeight: CGFloat = frameSize + 6 + 12

    /// Sideways position of a stage on the route, from -1 (left) to 1 (right).
    private static func sway(_ stage: Int) -> CGFloat {
        CGFloat(sin(Double(stage - 1) * .pi / 3))
    }

    private static func swing(in width: CGFloat) -> CGFloat {
        max(0, min(width / 2 - frameSize / 2 - 14, 118))
    }

    /// Vertical centre of a stage's frame inside the scrolling map.
    private static func centerY(_ stage: Int) -> CGFloat {
        let roomsBefore = CGFloat(rooms.filter { $0.first <= stage }.count)
        return topInset + roomsBefore * roomHeight + CGFloat(stage - 1) * rowHeight + (rowHeight - labelledHeight) / 2 + frameSize / 2
    }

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
                    Text(verbatim: "\(totalStars) / \(StageCatalog.count * 3)")
                        .font(Theme.numeral(15))
                        .foregroundStyle(Theme.muted)
                }
            }
            .padding(.top, 6)
            .padding(.bottom, 14)
            Rule()

            ScrollViewReader { proxy in
                ScrollView(showsIndicators: false) {
                    map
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

    private var map: some View {
        VStack(spacing: 0) {
            ForEach(Self.rooms, id: \.first) { room in
                roomHeader(room)
                ForEach(room.first...room.last, id: \.self) { stage in
                    GeometryReader { proxy in
                        node(stage)
                            .position(x: proxy.size.width / 2 + Self.sway(stage) * Self.swing(in: proxy.size.width),
                                      y: Self.rowHeight / 2)
                    }
                    .frame(height: Self.rowHeight)
                    .id(stage)
                }
            }
        }
        .padding(.top, Self.topInset)
        .padding(.bottom, 20)
        .background(alignment: .top) { route }
    }

    /// The walking route behind the frames: solid as far as the player has come, dotted beyond.
    private var route: some View {
        GeometryReader { proxy in
            let width = proxy.size.width
            let point: (Int) -> CGPoint = { stage in
                CGPoint(x: width / 2 + Self.sway(stage) * Self.swing(in: width), y: Self.centerY(stage))
            }
            let line: (Int, Int) -> Path = { from, to in
                var path = Path()
                guard from < to else { return path }
                path.move(to: point(from))
                for stage in (from + 1)...to {
                    let previous = point(stage - 1)
                    let next = point(stage)
                    let middle = (previous.y + next.y) / 2
                    path.addCurve(to: next,
                                  control1: CGPoint(x: previous.x, y: middle),
                                  control2: CGPoint(x: next.x, y: middle))
                }
                return path
            }
            line(unlocked, StageCatalog.count)
                .stroke(Theme.ink.opacity(0.28), style: StrokeStyle(lineWidth: 1.5, lineCap: .round, dash: [1, 7]))
            line(1, unlocked)
                .stroke(Theme.ink.opacity(0.75), style: StrokeStyle(lineWidth: 1.5, lineCap: .round))
        }
    }

    private func roomHeader(_ room: Room) -> some View {
        let open = unlocked >= room.first
        return VStack(spacing: 5) {
            HStack(spacing: 12) {
                Rectangle().fill(Theme.rule).frame(height: 1)
                Text(room.title)
                    .font(Theme.display(17))
                    .foregroundStyle(open ? Theme.ink : Theme.muted)
                    .fixedSize()
                    .padding(.horizontal, 6)
                    .background(Theme.wall)
                Rectangle().fill(Theme.rule).frame(height: 1)
            }
            Text("5문제 중 \(StageCatalog.required(for: room.first))개 이상")
                .font(Theme.label)
                .tracking(1.2)
                .foregroundStyle(Theme.muted)
                .padding(.horizontal, 8)
                .padding(.vertical, 2)
                .background(Theme.wall)
        }
        .frame(height: Self.roomHeight)
        .frame(maxWidth: .infinity)
    }

    private func node(_ stage: Int) -> some View {
        let locked = stage > unlocked
        let cleared = stars(stage) > 0
        let isSelected = stage == selected
        let isNext = stage == unlocked && !cleared
        return Button {
            Feedback.shared.play(.tap)
            selected = stage
        } label: {
            VStack(spacing: 6) {
                ZStack {
                    if cleared, let file = paintings[stage - 1], let image = ContentStore.shared.thumbnail(named: file) {
                        Image(uiImage: image)
                            .resizable()
                            .scaledToFill()
                            .frame(width: Self.frameSize, height: Self.frameSize)
                            .clipped()
                    } else {
                        (locked ? Theme.wall : Theme.paper)
                        if locked {
                            Image(systemName: "lock")
                                .font(.system(size: 15, weight: .light))
                                .foregroundStyle(Theme.ink.opacity(0.28))
                        } else {
                            Text(verbatim: "\(stage)")
                                .font(Theme.numeral(28))
                                .foregroundStyle(Theme.ink)
                        }
                    }
                }
                .frame(width: Self.frameSize, height: Self.frameSize)
                .overlay {
                    Rectangle().strokeBorder(
                        isNext ? Theme.vermilion : Theme.ink.opacity(locked ? 0.18 : (isSelected ? 1 : 0.4)),
                        style: StrokeStyle(lineWidth: isNext || isSelected ? 2.5 : 0.5, dash: locked ? [3, 3] : []))
                }
                .shadow(color: .black.opacity(locked ? 0 : 0.2), radius: 4, x: 0, y: 3)
                .overlay(alignment: .topTrailing) {
                    if isNext {
                        Stamp(text: Text("도전"), size: 11)
                            .offset(x: 16, y: -9)
                    }
                }
                // Wall label under the frame.
                HStack(spacing: 5) {
                    Text(verbatim: "No. \(stage)")
                        .font(.system(size: 10, weight: isSelected ? .bold : .regular))
                        .foregroundStyle(locked ? Theme.ink.opacity(0.3) : (isSelected ? Theme.ink : Theme.muted))
                    if cleared { StarsRow(stars: stars(stage), size: 8) }
                }
                .frame(height: 12)
            }
            .padding(.horizontal, 10)
            .background(Theme.wall.opacity(0.001))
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
                StarsRow(stars: stars(selected), size: 13)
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
