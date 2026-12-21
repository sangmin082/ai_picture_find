import SwiftUI

struct GameView: View {
    let onFinish: (GameSummary) -> Void
    let onQuit: () -> Void

    @State private var engine: GameEngine
    @State private var lastTick = Date.now
    @State private var infoImage: RoundImage?
    @State private var confirmQuit = false
    @State private var showRevive = false
    @State private var ads = AdsManager.shared
    @State private var purchases = PurchaseManager.shared
    @Environment(\.scenePhase) private var scenePhase

    private let timer = Timer.publish(every: 1.0 / 30, on: .main, in: .common).autoconnect()

    init(mode: GameMode, onFinish: @escaping (GameSummary) -> Void, onQuit: @escaping () -> Void) {
        self.onFinish = onFinish
        self.onQuit = onQuit
        let rounds = ContentStore.shared.rounds
        if case .daily(let dayKey) = mode {
            _engine = State(initialValue: GameEngine(rounds: rounds, mode: mode, seed: DailyChallenge.seed(for: dayKey)))
        } else if case .stage(let number) = mode {
            let stage = StageCatalog.definition(number, rounds: rounds)
            _engine = State(initialValue: GameEngine(rounds: stage.rounds, mode: mode,
                                                     seed: StageCatalog.seed(for: number),
                                                     timeLimits: { _ in stage.timeLimit }))
        } else {
            _engine = State(initialValue: GameEngine(rounds: rounds, mode: mode))
        }
    }

    private var isPaused: Bool {
        scenePhase != .active || infoImage != nil || confirmQuit || showRevive
    }

    var body: some View {
        VStack(spacing: 14) {
            header
            TimerBar(fraction: engine.timeFraction, seconds: engine.timeRemaining)
            Text("AI가 그린 그림은?")
                .font(Theme.display(24))
                .foregroundStyle(Theme.ink)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.top, 6)
            // The footer is sized first, then the grid takes what is left.
            grid
                .layoutPriority(0.5)
            Spacer(minLength: 0)
            footer
                .layoutPriority(1)
        }
        .padding(.horizontal, 20)
        .padding(.bottom, 12)
        .onReceive(timer) { now in
            let dt = now.timeIntervalSince(lastTick)
            lastTick = now
            // Skip long gaps (app was suspended) so the clock never jumps.
            if !isPaused, dt < 0.5 { engine.tick(dt) }
        }
        .onChange(of: engine.phase) { _, phase in phaseChanged(phase) }
        .onAppear(perform: applyDebugState)
        .sheet(item: $infoImage) { image in
            ArtworkInfoSheet(image: image)
                .presentationDetents([.medium])
        }
        .overlay {
            if showRevive {
                RevivePrompt(free: purchases.adsRemoved, revive: revive, decline: {
                    showRevive = false
                    onFinish(engine.summary)
                })
                .transition(.opacity)
            }
        }
        .animation(.easeInOut(duration: 0.2), value: showRevive)
        .confirmationDialog("게임을 그만둘까요?", isPresented: $confirmQuit, titleVisibility: .visible) {
            Button("그만두기", role: .destructive) { quit() }
            Button("계속하기", role: .cancel) {}
        }
    }

    // MARK: Sections

    private var header: some View {
        HStack(alignment: .center, spacing: 14) {
            Button { confirmQuit = true } label: {
                Image(systemName: "xmark")
                    .font(.system(size: 17, weight: .light))
                    .foregroundStyle(Theme.ink)
                    .padding(.vertical, 8)
                    .padding(.trailing, 4)
            }
            .accessibilityLabel(Text("그만두기"))

            if let total = engine.totalQuestions {
                Text(verbatim: "\(min(max(engine.questionNumber, 1), total)) / \(total)")
                    .font(Theme.numeral(17))
                    .foregroundStyle(Theme.ink)
            } else {
                // Lives as gallery dots: filled while you still have them.
                HStack(spacing: 7) {
                    ForEach(0..<GameEngine.startingLives, id: \.self) { index in
                        Circle()
                            .strokeBorder(Theme.vermilion, lineWidth: 1.5)
                            .background(Circle().fill(index < engine.lives ? Theme.vermilion : .clear))
                            .frame(width: 11, height: 11)
                    }
                }
                .accessibilityElement()
                .accessibilityLabel(Text("목숨 \(engine.lives)개"))
            }

            Spacer()

            if engine.combo >= 2 {
                Text("\(engine.combo) 콤보")
                    .font(.system(size: 13, weight: .semibold))
                    .italic()
                    .foregroundStyle(Theme.vermilion)
                    .transition(.opacity)
            }

            Text(verbatim: "\(engine.score)")
                .accessibilityIdentifier("score")
                .font(Theme.numeral(26))
                .foregroundStyle(Theme.ink)
                .contentTransition(.numericText())
        }
        .animation(.easeOut(duration: 0.2), value: engine.combo)
        .animation(.default, value: engine.score)
    }

    /// Two rows of two. Plain stacks (not a lazy grid) so the tiles shrink to
    /// whatever height is left on small screens instead of pushing the footer out.
    private var grid: some View {
        let images = Array(engine.question.images.enumerated())
        return VStack(spacing: 12) {
            ForEach(0..<2, id: \.self) { row in
                HStack(alignment: .top, spacing: 14) {
                    ForEach(images[(row * 2)..<min(row * 2 + 2, images.count)], id: \.element.id) { index, image in
                        TileView(image: image, number: index + 1, state: tileState(index))
                            .onTapGesture { tapped(index) }
                            .onLongPressGesture(minimumDuration: 0.3) { showInfo(index) }
                            .accessibilityElement(children: .ignore)
                            .accessibilityAddTraits(.isButton)
                            .accessibilityLabel(Text("그림 \(index + 1)"))
                            .accessibilityIdentifier(tileIdentifier(index, image))
                    }
                }
            }
        }
        .frame(maxWidth: .infinity)
        .id(engine.questionsStarted)
        .transition(.opacity)
        .animation(.easeInOut(duration: 0.2), value: engine.phase)
    }

    @ViewBuilder private var footer: some View {
        if case .revealed(let outcome) = engine.phase {
            VStack(alignment: .leading, spacing: 0) {
                OutcomeBanner(outcome: outcome)
                    .padding(.bottom, 12)
                // Wall label with the tell.
                VStack(alignment: .leading, spacing: 6) {
                    Text("감정 포인트")
                        .font(Theme.label)
                        .tracking(1.5)
                        .foregroundStyle(Theme.muted)
                    Text(verbatim: engine.question.round.hint.localized)
                        .font(.system(size: 15))
                        .foregroundStyle(Theme.ink)
                        .fixedSize(horizontal: false, vertical: true)
                }
                .padding(14)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(Theme.paper)
                .overlay(alignment: .leading) { Rectangle().fill(Theme.ink).frame(width: 2) }
                Text("그림을 길게 누르면 제목과 작가를 볼 수 있어요")
                    .font(.system(size: 12))
                    .foregroundStyle(Theme.muted)
                    .padding(.top, 10)
                    .padding(.bottom, 14)
                Button { engine.next() } label: {
                    Text(engine.isLastReveal ? LocalizedStringKey("결과 보기") : LocalizedStringKey("다음"))
                }
                .buttonStyle(PrimaryButtonStyle())
                .accessibilityIdentifier("next")
            }
            .transition(.opacity)
        } else {
            Text(verbatim: ContentStore.shared.categoryName(engine.question.round.category))
                .font(Theme.label)
                .tracking(1.5)
                .foregroundStyle(Theme.muted)
                .frame(maxWidth: .infinity)
                .padding(.bottom, 8)
        }
    }

    // MARK: Behaviour

    private func tileState(_ index: Int) -> TileView.Mark {
        guard case .revealed(let outcome) = engine.phase else { return .idle }
        if index == engine.question.aiIndex { return .ai }
        if case .wrong(let selected) = outcome, selected == index { return .wrongPick }
        return .human
    }

    private func tileIdentifier(_ index: Int, _ image: RoundImage) -> String {
        guard DebugOptions.uiTest else { return "tile-\(index)" }
        return image.isAI ? "tile-ai" : "tile-human-\(index)"
    }

    private func tapped(_ index: Int) {
        if engine.phase == .playing {
            engine.select(index)
        } else {
            showInfo(index)
        }
    }

    /// Artwork details are only available after the answer, otherwise they would give the AI image away.
    private func showInfo(_ index: Int) {
        guard case .revealed = engine.phase else { return }
        let image = engine.question.images[index]
        guard !image.isAI else { return }
        Feedback.shared.play(.tap)
        infoImage = image
    }

    private func phaseChanged(_ phase: GamePhase) {
        switch phase {
        case .playing:
            lastTick = .now
        case .revealed(.correct):
            Feedback.shared.play(.correct)
        case .revealed(.wrong):
            Feedback.shared.play(.wrong)
        case .revealed(.timeout):
            Feedback.shared.play(.timeout)
        case .gameOver:
            Feedback.shared.play(.gameOver)
            // One revive per game: free for Remove Ads owners, otherwise a rewarded ad.
            if engine.canRevive, purchases.adsRemoved || ads.rewardedReady {
                showRevive = true
            } else {
                onFinish(engine.summary)
            }
        }
    }

    private func revive() {
        if purchases.adsRemoved {
            showRevive = false
            engine.revive()
            return
        }
        ads.showRewarded { earned in
            showRevive = false
            if earned {
                engine.revive()
            } else {
                onFinish(engine.summary)
            }
        }
    }

    private func quit() {
        // A daily challenge counts even when abandoned.
        if engine.mode.isDaily {
            onFinish(engine.summary)
        } else {
            onQuit()
        }
    }

    private func applyDebugState() {
        if DebugOptions.screen == "reveal" {
            engine.select(engine.question.aiIndex)
        }
    }
}

// MARK: - Pieces

struct TimerBar: View {
    let fraction: Double
    let seconds: TimeInterval

    var body: some View {
        GeometryReader { proxy in
            ZStack(alignment: .leading) {
                Rectangle().fill(Theme.rule)
                Rectangle().fill(fraction > 0.25 ? Theme.ink : Theme.vermilion)
                    .frame(width: max(0, proxy.size.width * fraction))
            }
        }
        .frame(height: 3)
        .accessibilityElement()
        .accessibilityLabel(Text("남은 시간 \(Int(seconds.rounded(.up)))초"))
    }
}

struct TileView: View {
    enum Mark { case idle, ai, wrongPick, human }

    let image: RoundImage
    let number: Int
    let state: Mark

    var body: some View {
        Color.black.opacity(0.08)
            .aspectRatio(1, contentMode: .fit)
            .overlay {
                if let uiImage = ContentStore.shared.image(named: image.file) {
                    Image(uiImage: uiImage)
                        .resizable()
                        .scaledToFill()
                }
            }
            .clipped()
            .modifier(Hung(border: state == .ai ? Theme.vermilion : Theme.ink.opacity(0.35),
                           width: state == .ai ? 3 : 0.5))
            .overlay(alignment: .topTrailing) {
                if state == .ai {
                    Stamp(text: Text(verbatim: "AI"), size: 22)
                        .padding(10)
                        .transition(.scale(scale: 1.6).combined(with: .opacity))
                }
            }
            .overlay(alignment: .topLeading) {
                if state == .wrongPick {
                    Text("내 선택")
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundStyle(Theme.paper)
                        .padding(.horizontal, 7)
                        .padding(.vertical, 4)
                        .background(Theme.ink)
                }
            }
            .contentShape(Rectangle())
            // The caption hangs in a fixed band under the frame and never widens the tile.
            .padding(.bottom, 21)
            .overlay(alignment: .bottomLeading) {
                caption
                    .font(.system(size: 11))
                    .lineLimit(1)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
    }

    /// Wall-label line under the frame: a number while playing, the artist once revealed.
    @ViewBuilder private var caption: some View {
        switch state {
        case .idle:
            Text(verbatim: "No. \(number)")
                .foregroundStyle(Theme.muted)
        case .ai:
            Text("생성형 AI")
                .fontWeight(.semibold)
                .foregroundStyle(Theme.vermilion)
        case .human, .wrongPick:
            Text(verbatim: image.artist ?? "")
                .italic()
                .foregroundStyle(Theme.muted)
        }
    }
}

struct OutcomeBanner: View {
    let outcome: Outcome

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 10) {
            switch outcome {
            case .correct(let points):
                Text("정답!")
                    .font(Theme.display(26))
                    .foregroundStyle(Theme.green)
                Spacer()
                Text(verbatim: "+\(points)")
                    .font(Theme.numeral(22))
                    .foregroundStyle(Theme.green)
            case .wrong:
                Text("사람이 그린 그림이에요")
                    .font(Theme.display(22))
                    .foregroundStyle(Theme.vermilion)
            case .timeout:
                Text("시간 초과!")
                    .font(Theme.display(26))
                    .foregroundStyle(Theme.vermilion)
            }
        }
    }
}

struct RevivePrompt: View {
    let free: Bool
    let revive: () -> Void
    let decline: () -> Void

    var body: some View {
        ZStack {
            Theme.ink.opacity(0.6).ignoresSafeArea()
            VStack(alignment: .leading, spacing: 0) {
                Text("한 번 더 기회!")
                    .font(Theme.display(28))
                    .foregroundStyle(Theme.ink)
                Text(free ? LocalizedStringKey("목숨 1개로 이어서 할 수 있어요")
                          : LocalizedStringKey("광고를 보면 목숨 1개로 이어서 할 수 있어요"))
                    .font(.system(size: 15))
                    .foregroundStyle(Theme.muted)
                    .padding(.top, 8)
                    .padding(.bottom, 22)
                Button(action: revive) {
                    Text(free ? LocalizedStringKey("이어하기") : LocalizedStringKey("광고 보고 이어하기"))
                }
                .buttonStyle(PrimaryButtonStyle())
                Button("결과 보기", action: decline)
                    .buttonStyle(SecondaryButtonStyle())
                    .padding(.top, 10)
            }
            .padding(24)
            .background(Theme.wall)
            .padding(28)
        }
    }
}

struct ArtworkInfoSheet: View {
    let image: RoundImage

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                if let uiImage = ContentStore.shared.image(named: image.file) {
                    Image(uiImage: uiImage)
                        .resizable()
                        .scaledToFit()
                        .frame(maxHeight: 240)
                        .modifier(Hung())
                        .frame(maxWidth: .infinity)
                        .padding(.bottom, 22)
                }
                Text(verbatim: image.artist ?? "")
                    .font(.system(size: 15, weight: .semibold))
                    .foregroundStyle(Theme.ink)
                Text(verbatim: [image.title, image.date].compactMap { $0 }.filter { !$0.isEmpty }.joined(separator: ", "))
                    .font(.system(size: 15, design: .serif))
                    .italic()
                    .foregroundStyle(Theme.ink)
                    .padding(.top, 2)
                if let link = image.sourceURL.flatMap(URL.init(string:)) {
                    Link(destination: link) {
                        Text("메트로폴리탄 미술관에서 보기")
                            .font(.system(size: 13))
                            .underline()
                            .foregroundStyle(Theme.muted)
                    }
                    .padding(.top, 14)
                }
            }
            .padding(24)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .background(Theme.wall)
        .accessibilityIdentifier("artwork-info")
    }
}
