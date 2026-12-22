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
    var empty: Color = Theme.ink.opacity(0.25)

    var body: some View {
        HStack(spacing: size * 0.2) {
            ForEach(0..<3, id: \.self) { index in
                Image(systemName: index < stars ? "star.fill" : "star")
                    .font(.system(size: size))
                    .foregroundStyle(index < stars ? Theme.vermilion : empty)
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text("별 \(stars)개"))
    }
}

/// The stage mode as a walk through a museum: a winding route past one frame
/// per stage, grouped into rooms. Cleared stages have their painting hung.
/// Shows a stage's frame as drawn, whether or not it can be tapped yet.
private struct FrameButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label.opacity(configuration.isPressed ? 0.7 : 1)
    }
}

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

    /// One floor of the museum. The visit starts at the entrance below the
    /// first floor and climbs; the layout is drawn top-down, so rooms and
    /// stages are laid out in reverse.
    private struct Room {
        let first: Int
        let last: Int
        let floor: String
        let title: LocalizedStringKey
        let wall: Color
        let dark: Bool
        /// Drawings hung between the frames, bottom to top, and the one standing on the floor.
        let wallProps: [String]
        let floorProp: String

        /// Light line work on the dark wall.
        func art(_ name: String) -> String { dark ? name + "Dark" : name }

        var count: Int { last - first + 1 }
        var text: Color { dark ? Theme.paper : Theme.ink }
        var height: CGFloat { CGFloat(count) * StageMapView.rowHeight + StageMapView.plateHeight }
    }

    private static let rooms = [
        Room(first: 1, last: 10, floor: "1F", title: "제1전시실",
             wall: Theme.wall, dark: false,
             wallProps: ["MapWindow", "MapSconce", "MapClock"], floorProp: "MapPalm"),
        Room(first: 11, last: 20, floor: "2F", title: "제2전시실",
             wall: Color(red: 0.855, green: 0.875, blue: 0.812), dark: false,
             wallProps: ["MapBust", "MapSconce", "MapVase"], floorProp: "MapPlinth"),
        Room(first: 21, last: 30, floor: "3F", title: "제3전시실",
             wall: Color(red: 0.898, green: 0.812, blue: 0.769), dark: false,
             wallProps: ["MapClock", "MapWindow", "MapVase"], floorProp: "MapStanchions"),
        Room(first: 31, last: StageCatalog.count, floor: "4F", title: "특별전",
             wall: Color(red: 0.137, green: 0.125, blue: 0.114), dark: true,
             wallProps: ["MapSconce", "MapBust", "MapWindow", "MapVase", "MapClock"], floorProp: "MapBench"),
    ]
    fileprivate static let rowHeight: CGFloat = 110
    /// Floor plate at the bottom of each room: floor number, name, stairs.
    fileprivate static let plateHeight: CGFloat = 96
    private static let roofHeight: CGFloat = 214
    private static let entranceHeight: CGFloat = 186
    /// The frame drawings are this size, with a square opening for the painting.
    private static let frameSize: CGFloat = 84
    private static let openingSize: CGFloat = 56
    private static let sky = Color(red: 0.863, green: 0.902, blue: 0.894)
    private static let stone = Color(red: 0.741, green: 0.706, blue: 0.635)
    /// Frame plus the wall label under it.
    private static let labelledHeight: CGFloat = frameSize + 2 + 12

    /// Which frame a finished stage hangs in. The ebony one would vanish on the dark wall.
    private static func frameArt(_ stage: Int, dark: Bool) -> String {
        let frames = dark ? ["MapFrameGilt", "MapFrameWood"] : ["MapFrameGilt", "MapFrameWood", "MapFrameEbony"]
        return frames[(stage * 7) % frames.count]
    }

    private static func room(of stage: Int) -> Room {
        rooms.first { stage >= $0.first && stage <= $0.last } ?? rooms[0]
    }

    /// Sideways position of a stage on the route, from -1 (left) to 1 (right).
    private static func sway(_ stage: Int) -> CGFloat {
        CGFloat(sin(Double(stage - 1) * .pi / 3))
    }

    private static func swing(in width: CGFloat) -> CGFloat {
        max(0, min(width / 2 - frameSize / 2 - 34, 112))
    }

    /// Vertical centre of a stage's frame inside the scrolling map.
    private static func centerY(_ stage: Int) -> CGFloat {
        let own = room(of: stage)
        let above = rooms.filter { $0.first > own.first }.reduce(CGFloat(0)) { $0 + $1.height }
        return roofHeight + above + CGFloat(own.last - stage) * rowHeight
            + (rowHeight - labelledHeight) / 2 + frameSize / 2
    }

    private static let mapID = "map"
    private static var mapHeight: CGFloat {
        roofHeight + rooms.reduce(CGFloat(0)) { $0 + $1.height } + entranceHeight
    }

    /// Scrolls so that a stage's frame sits in the middle of the visible map.
    /// The map's size is known, so the position is computed instead of asking
    /// for a row by its identity: `scrollTo` lines up the same relative point
    /// of the content and of the viewport.
    private func center(on stage: Int, viewport: CGFloat, with proxy: ScrollViewProxy) {
        let range = Self.mapHeight - viewport
        guard range > 0 else { return }
        // The first stages are shown together with the front door below them.
        let fraction = stage <= 2 ? 1 : min(1, max(0, (Self.centerY(stage) - viewport / 2) / range))
        proxy.scrollTo(Self.mapID, anchor: UnitPoint(x: 0.5, y: fraction))
    }

    private static func point(_ stage: Int, in width: CGFloat) -> CGPoint {
        CGPoint(x: width / 2 + sway(stage) * swing(in: width), y: centerY(stage))
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Group {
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
                    Text(verbatim: Self.room(of: unlocked).floor)
                        .font(Theme.numeral(15))
                        .foregroundStyle(Theme.vermilion)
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
            }
            .padding(.horizontal, 20)

            Rectangle().fill(Theme.ink).frame(height: 1)
            GeometryReader { viewport in
                ScrollViewReader { proxy in
                    ScrollView(showsIndicators: false) {
                        map.id(Self.mapID)
                    }
                    // A new visitor starts at the entrance, at the bottom.
                    .defaultScrollAnchor(.bottom)
                    .onAppear {
                        let height = viewport.size.height
                        center(on: selected, viewport: height, with: proxy)
                        // Once more after the first layout pass, which can ignore the request.
                        DispatchQueue.main.asyncAfter(deadline: .now() + 0.05) {
                            center(on: selected, viewport: height, with: proxy)
                        }
                    }
                }
            }
            Rectangle().fill(Theme.ink).frame(height: 1)

            panel
                .padding(.top, 16)
                .padding(.horizontal, 20)
        }
        .padding(.top, 8)
        .padding(.bottom, 12)
    }

    /// Top to bottom: roof, 4F ... 1F, entrance. The visit runs the other way.
    private var map: some View {
        VStack(spacing: 0) {
            Color.clear.frame(height: Self.roofHeight)
            ForEach(Self.rooms.reversed(), id: \.first) { room in
                ForEach((room.first...room.last).reversed(), id: \.self) { stage in
                    GeometryReader { proxy in
                        node(stage, in: room)
                            .position(x: proxy.size.width / 2 + Self.sway(stage) * Self.swing(in: proxy.size.width),
                                      y: Self.rowHeight / 2)
                    }
                    .frame(height: Self.rowHeight)
                }
                Color.clear.frame(height: Self.plateHeight)
            }
            Color.clear.frame(height: Self.entranceHeight)
        }
        .background(alignment: .top) {
            ZStack(alignment: .top) {
                building
                props
                route
                signs
            }
        }
    }

    /// Walls, floors and signs: everything behind the route and the frames.
    private var building: some View {
        VStack(spacing: 0) {
            roof
            ForEach(Self.rooms.reversed(), id: \.first) { room in
                VStack(spacing: 0) {
                    Spacer(minLength: 0)
                    plate(room)
                }
                .frame(height: room.height)
                .frame(maxWidth: .infinity)
                .background(room.wall)
            }
            entrance
        }
    }

    /// The floor signs again, in front of the route.
    private var signs: some View {
        VStack(spacing: 0) {
            Color.clear.frame(height: Self.roofHeight)
            ForEach(Self.rooms.reversed(), id: \.first) { room in
                plate(room, front: true)
                    .frame(height: room.height, alignment: .bottom)
            }
        }
        .allowsHitTesting(false)
    }

    private var roof: some View {
        let done = stars(StageCatalog.count) > 0
        return VStack(spacing: 0) {
            Spacer(minLength: 0)
            Text(done ? LocalizedStringKey("전관 관람 완료") : LocalizedStringKey("관람의 끝"))
                .font(Theme.display(19))
                .foregroundStyle(done ? Theme.vermilion : Theme.ink)
            Text("별 \(StageCatalog.count * 3)개를 모두 모아 보세요")
                .font(Theme.label)
                .tracking(1.2)
                .foregroundStyle(Theme.muted)
                .padding(.top, 6)
            Spacer(minLength: 0)
            Image("MapRoof")
                .accessibilityHidden(true)
                .background(alignment: .bottom) {
                    // The parapet carries on to both edges of the screen.
                    Rectangle().fill(Self.stone)
                        .frame(width: 2000, height: 6)
                        .overlay(alignment: .top) { Rectangle().fill(Theme.ink).frame(height: 1.3) }
                        .padding(.bottom, 4)
                }
            Rectangle().fill(Theme.ink).frame(height: 2)
        }
        .frame(height: Self.roofHeight)
        .frame(maxWidth: .infinity)
        .background(Self.sky)
        .clipped()
    }

    private var entrance: some View {
        VStack(spacing: 0) {
            // Street front: the door, its steps and the bay trees.
            Image("MapEntrance")
                .accessibilityHidden(true)
            Spacer(minLength: 0)
            HStack(spacing: 10) {
                Image(systemName: "arrow.up")
                    .font(.system(size: 13, weight: .semibold))
                Text("입구")
                    .font(Theme.display(19))
            }
            .foregroundStyle(Theme.ink)
            Text("아래에서 위로 올라가며 관람하세요")
                .font(Theme.label)
                .tracking(1.2)
                .foregroundStyle(Theme.muted)
                .padding(.top, 6)
            Spacer(minLength: 0)
        }
        .frame(height: Self.entranceHeight)
        .frame(maxWidth: .infinity)
        .background(Theme.paper)
    }

    /// Windows, lamps and sculpture on the stretches of wall the route leaves free.
    private var props: some View {
        GeometryReader { proxy in
            let width = proxy.size.width
            ForEach(Self.rooms, id: \.first) { room in
                let spots = (room.first..<room.last).filter { abs(Self.sway($0) + Self.sway($0 + 1)) > 1.5 }
                ForEach(Array(spots.enumerated()), id: \.element) { index, stage in
                    let side: CGFloat = Self.sway(stage) > 0 ? -1 : 1
                    Image(room.art(room.wallProps[index % room.wallProps.count]))
                        .opacity(unlocked >= room.first ? 1 : 0.45)
                        .position(x: width / 2 + side * Self.swing(in: width),
                                  y: (Self.centerY(stage) + Self.centerY(stage + 1)) / 2)
                }
            }
        }
        .accessibilityHidden(true)
        .allowsHitTesting(false)
    }

    /// Sign and floor line at the bottom of a room.
    ///
    /// The route is drawn over the building, so the sign is laid out a second
    /// time in front of it (`front`), on a patch of wall: the line passes
    /// behind the lettering instead of through it.
    private func plate(_ room: Room, front: Bool = false) -> some View {
        let open = unlocked >= room.first
        return VStack(spacing: 0) {
            HStack(alignment: .center, spacing: 12) {
                HStack(alignment: .center, spacing: 12) {
                    Text(verbatim: room.floor)
                        .font(Theme.numeral(30))
                        .foregroundStyle(room.text.opacity(open ? 1 : 0.4))
                    VStack(alignment: .leading, spacing: 3) {
                        Text(room.title)
                            .font(Theme.display(16))
                            .foregroundStyle(room.text.opacity(open ? 1 : 0.5))
                        Text("5문제 중 \(StageCatalog.required(for: room.first))개 이상")
                            .font(Theme.label)
                            .tracking(1.2)
                            .foregroundStyle(room.text.opacity(0.5))
                    }
                }
                .background { if front { room.wall.padding(-7) } }
                Spacer(minLength: 4)
                // A closed floor is roped off; an open one shows what stands in the room.
                ViewThatFits(in: .horizontal) {
                    HStack(alignment: .bottom, spacing: 10) {
                        Image(room.art(open ? room.floorProp : "MapStanchions"))
                        if room.last < StageCatalog.count { Image(room.art("MapStairs")) }
                    }
                    if room.last < StageCatalog.count {
                        Image(room.art("MapStairs"))
                    } else {
                        Image(room.art(open ? room.floorProp : "MapStanchions"))
                    }
                }
                .opacity(front ? 0 : (open ? 1 : 0.6))
                .frame(maxHeight: .infinity, alignment: .bottom)
                .accessibilityHidden(true)
            }
            .padding(.leading, 20)
            .padding(.trailing, 12)
            .frame(maxHeight: .infinity)
            // Skirting board, then the floor slab.
            Rectangle().fill(room.text.opacity(front ? 0 : 0.1)).frame(height: 5)
            Rectangle().fill(Theme.ink.opacity(front ? 0 : 1)).frame(height: 3)
        }
        .frame(height: Self.plateHeight)
        .accessibilityHidden(front)
    }

    /// The visitor's route: solid as far as the player has come, dotted beyond.
    private var route: some View {
        GeometryReader { proxy in
            let width = proxy.size.width
            let start = CGPoint(x: width / 2, y: Self.mapHeight - Self.entranceHeight + 10)
            ForEach(1...StageCatalog.count, id: \.self) { stage in
                let from = stage == 1 ? start : Self.point(stage - 1, in: width)
                let to = Self.point(stage, in: width)
                let walked = stage <= unlocked
                let room = Self.room(of: stage)
                Path { path in
                    let middle = (from.y + to.y) / 2
                    path.move(to: from)
                    path.addCurve(to: to,
                                  control1: CGPoint(x: from.x, y: middle),
                                  control2: CGPoint(x: to.x, y: middle))
                }
                .stroke(room.text.opacity(walked ? 0.75 : 0.3),
                        style: StrokeStyle(lineWidth: 1.5, lineCap: .round, dash: walked ? [] : [1, 7]))
            }
        }
    }

    private func node(_ stage: Int, in room: Room) -> some View {
        let locked = stage > unlocked
        let cleared = stars(stage) > 0
        let isSelected = stage == selected
        let isHere = stage == unlocked
        let isNext = isHere && !cleared
        return Button {
            Feedback.shared.play(.tap)
            selected = stage
        } label: {
            VStack(spacing: 2) {
                ZStack {
                    if locked {
                        // Not on show yet: still under its dust sheet.
                        Image("MapFrameVeiled")
                    } else if cleared, let file = paintings[stage - 1],
                              let image = ContentStore.shared.thumbnail(named: file) {
                        Image(uiImage: image)
                            .resizable()
                            .scaledToFill()
                            .frame(width: Self.openingSize + 2, height: Self.openingSize + 2)
                            .clipped()
                        Image(Self.frameArt(stage, dark: room.dark))
                    } else {
                        Image("MapFrameNext")
                        Text(verbatim: "\(stage)")
                            .font(Theme.numeral(26))
                            .foregroundStyle(Theme.ink)
                    }
                }
                .frame(width: Self.frameSize, height: Self.frameSize)
                .scaleEffect(isSelected ? 1.07 : 1)
                .overlay(alignment: .topTrailing) {
                    if isNext {
                        Stamp(text: Text("도전"), size: 11)
                            .offset(x: 12, y: -4)
                    }
                }
                .overlay(alignment: .bottomLeading) {
                    // The visitor stands at the furthest stage reached.
                    if isHere {
                        Image("MapVisitor")
                            .offset(x: -33, y: 10)
                            .accessibilityHidden(true)
                    }
                }
                // Wall label under the frame.
                HStack(spacing: 5) {
                    Text(verbatim: "No. \(stage)")
                        .font(.system(size: 10, weight: isSelected ? .bold : .regular))
                        .foregroundStyle(room.text.opacity(locked ? 0.35 : (isSelected ? 1 : 0.6)))
                    if cleared { StarsRow(stars: stars(stage), size: 8, empty: room.text.opacity(0.3)) }
                }
                .frame(height: 12)
                // A patch of wall behind the label keeps the route from running through it.
                .padding(.horizontal, 5)
                .background(room.wall)
                .zIndex(-1)
            }
            .padding(.horizontal, 10)
            .contentShape(Rectangle())
        }
        // The plain style would grey out the drawing of a covered frame.
        .buttonStyle(FrameButtonStyle())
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
