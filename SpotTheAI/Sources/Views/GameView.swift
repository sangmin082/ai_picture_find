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
                .font(.title3.weight(.bold))
                .foregroundStyle(.white)
            grid
            Spacer(minLength: 0)
            footer
        }
        .padding(.horizontal, 16)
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
        HStack(spacing: 12) {
            Button { confirmQuit = true } label: {
                Image(systemName: "xmark")
                    .font(.headline)
                    .foregroundStyle(.white.opacity(0.7))
                    .padding(8)
                    .background(Theme.card, in: Circle())
            }
            .accessibilityLabel(Text("그만두기"))

            if let total = engine.totalQuestions {
                Text(verbatim: "\(min(max(engine.questionNumber, 1), total)) / \(total)")
                    .font(.headline.monospacedDigit())
                    .foregroundStyle(.white.opacity(0.8))
            } else {
                HStack(spacing: 4) {
                    ForEach(0..<GameEngine.startingLives, id: \.self) { index in
                        Image(systemName: index < engine.lives ? "heart.fill" : "heart")
                            .foregroundStyle(index < engine.lives ? Theme.wrong : .white.opacity(0.3))
                    }
                }
                .font(.title3)
                .accessibilityElement()
                .accessibilityLabel(Text("목숨 \(engine.lives)개"))
            }

            Spacer()

            if engine.combo >= 2 {
                Text("\(engine.combo) 콤보")
                    .font(.subheadline.weight(.heavy))
                    .foregroundStyle(Theme.gold)
                    .padding(.horizontal, 10)
                    .padding(.vertical, 4)
                    .background(Theme.gold.opacity(0.15), in: Capsule())
                    .transition(.scale.combined(with: .opacity))
            }

            Text(verbatim: "\(engine.score)")
                .font(.system(size: 28, weight: .bold, design: .rounded).monospacedDigit())
                .foregroundStyle(.white)
                .contentTransition(.numericText())
        }
        .animation(.spring(duration: 0.3), value: engine.combo)
        .animation(.default, value: engine.score)
    }

    private var grid: some View {
        let columns = [GridItem(.flexible(), spacing: 10), GridItem(.flexible(), spacing: 10)]
        return LazyVGrid(columns: columns, spacing: 10) {
            ForEach(Array(engine.question.images.enumerated()), id: \.element.id) { index, image in
                TileView(image: image, state: tileState(index))
                    .onTapGesture { tapped(index) }
                    .onLongPressGesture(minimumDuration: 0.3) { showInfo(index) }
                    .accessibilityAddTraits(.isButton)
                    .accessibilityLabel(Text("그림 \(index + 1)"))
            }
        }
        .id(engine.questionsStarted)
        .transition(.opacity)
        .animation(.easeInOut(duration: 0.2), value: engine.phase)
    }

    @ViewBuilder private var footer: some View {
        if case .revealed(let outcome) = engine.phase {
            VStack(spacing: 10) {
                OutcomeBanner(outcome: outcome)
                HStack(alignment: .top, spacing: 8) {
                    Image(systemName: "lightbulb.fill").foregroundStyle(Theme.gold)
                    Text(verbatim: engine.question.round.hint.localized)
                        .font(.subheadline)
                        .foregroundStyle(.white.opacity(0.9))
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
                .padding(12)
                .background(Theme.card, in: RoundedRectangle(cornerRadius: 12))
                Text("그림을 길게 누르면 제목과 작가를 볼 수 있어요")
                    .font(.caption)
                    .foregroundStyle(.white.opacity(0.5))
                Button { engine.next() } label: {
                    Text(engine.isLastReveal ? LocalizedStringKey("결과 보기") : LocalizedStringKey("다음"))
                }
                .buttonStyle(PrimaryButtonStyle())
            }
            .transition(.move(edge: .bottom).combined(with: .opacity))
        } else {
            Text(verbatim: ContentStore.shared.categoryName(engine.question.round.category))
                .font(.footnote.weight(.semibold))
                .foregroundStyle(.white.opacity(0.5))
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

    private var color: Color {
        fraction > 0.5 ? Theme.correct : (fraction > 0.25 ? Theme.gold : Theme.wrong)
    }

    var body: some View {
        GeometryReader { proxy in
            ZStack(alignment: .leading) {
                Capsule().fill(Theme.card)
                Capsule().fill(color)
                    .frame(width: max(0, proxy.size.width * fraction))
            }
        }
        .frame(height: 10)
        .accessibilityElement()
        .accessibilityLabel(Text("남은 시간 \(Int(seconds.rounded(.up)))초"))
    }
}

struct TileView: View {
    enum Mark { case idle, ai, wrongPick, human }

    let image: RoundImage
    let state: Mark

    private var borderColor: Color {
        switch state {
        case .ai: return Theme.correct
        case .wrongPick: return Theme.wrong
        case .idle, .human: return .clear
        }
    }

    var body: some View {
        Color.black.opacity(0.3)
            .aspectRatio(1, contentMode: .fit)
            .overlay {
                if let uiImage = ContentStore.shared.image(named: image.file) {
                    Image(uiImage: uiImage)
                        .resizable()
                        .scaledToFill()
                }
            }
            .clipShape(RoundedRectangle(cornerRadius: 14))
            .overlay {
                RoundedRectangle(cornerRadius: 14)
                    .strokeBorder(borderColor, lineWidth: 5)
            }
            .overlay(alignment: .topLeading) {
                if state == .ai {
                    badge(text: Text(verbatim: "AI"), color: Theme.correct)
                } else if state == .wrongPick {
                    badge(text: Text("사람"), color: Theme.wrong)
                }
            }
            .opacity(state == .human ? 0.55 : 1)
            .contentShape(RoundedRectangle(cornerRadius: 14))
    }

    private func badge(text: Text, color: Color) -> some View {
        text
            .font(.caption.weight(.heavy))
            .foregroundStyle(.black)
            .padding(.horizontal, 8)
            .padding(.vertical, 4)
            .background(color, in: Capsule())
            .padding(8)
    }
}

struct OutcomeBanner: View {
    let outcome: Outcome

    var body: some View {
        HStack(spacing: 8) {
            switch outcome {
            case .correct(let points):
                Image(systemName: "checkmark.circle.fill")
                Text("정답!")
                Text(verbatim: "+\(points)")
                    .monospacedDigit()
            case .wrong:
                Image(systemName: "xmark.circle.fill")
                Text("사람이 그린 그림이에요")
            case .timeout:
                Image(systemName: "clock.badge.xmark.fill")
                Text("시간 초과!")
            }
        }
        .font(.title3.weight(.heavy))
        .foregroundStyle(isCorrect ? Theme.correct : Theme.wrong)
    }

    private var isCorrect: Bool {
        if case .correct = outcome { return true }
        return false
    }
}

struct RevivePrompt: View {
    let free: Bool
    let revive: () -> Void
    let decline: () -> Void

    var body: some View {
        ZStack {
            Color.black.opacity(0.75).ignoresSafeArea()
            VStack(spacing: 16) {
                Image(systemName: "heart.fill")
                    .font(.system(size: 48))
                    .foregroundStyle(Theme.wrong)
                Text("한 번 더 기회!")
                    .font(.title2.weight(.heavy))
                    .foregroundStyle(.white)
                Text(free ? LocalizedStringKey("목숨 1개로 이어서 할 수 있어요")
                          : LocalizedStringKey("광고를 보면 목숨 1개로 이어서 할 수 있어요"))
                    .font(.subheadline)
                    .foregroundStyle(.white.opacity(0.7))
                    .multilineTextAlignment(.center)
                Button(action: revive) {
                    if free {
                        Label("이어하기", systemImage: "play.fill")
                    } else {
                        Label("광고 보고 이어하기", systemImage: "play.rectangle.fill")
                    }
                }
                .buttonStyle(PrimaryButtonStyle())
                Button("결과 보기", action: decline)
                    .buttonStyle(SecondaryButtonStyle())
            }
            .padding(24)
            .background(Color(red: 0.12, green: 0.11, blue: 0.22), in: RoundedRectangle(cornerRadius: 24))
            .padding(32)
        }
    }
}

struct ArtworkInfoSheet: View {
    let image: RoundImage

    var body: some View {
        ScrollView {
            VStack(spacing: 14) {
                if let uiImage = ContentStore.shared.image(named: image.file) {
                    Image(uiImage: uiImage)
                        .resizable()
                        .scaledToFit()
                        .frame(maxHeight: 220)
                        .clipShape(RoundedRectangle(cornerRadius: 10))
                }
                VStack(spacing: 4) {
                    Text(verbatim: image.title ?? "")
                        .font(.headline)
                        .multilineTextAlignment(.center)
                    Text(verbatim: [image.artist, image.date].compactMap { $0 }.filter { !$0.isEmpty }.joined(separator: ", "))
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                        .multilineTextAlignment(.center)
                }
                if let link = image.sourceURL.flatMap(URL.init(string:)) {
                    Link(destination: link) {
                        Label("메트로폴리탄 미술관에서 보기", systemImage: "arrow.up.right.square")
                            .font(.subheadline)
                    }
                }
            }
            .padding(20)
            .frame(maxWidth: .infinity)
        }
    }
}
