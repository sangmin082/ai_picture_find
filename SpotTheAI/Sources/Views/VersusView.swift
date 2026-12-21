import GameKit
import SwiftUI

/// 1:1 match: lobby with a room code, the match itself, and the result.
struct VersusView: View {
    let goHome: () -> Void

    private enum Step: Equatable {
        case lobby
        case searching(code: Int)
        case match
    }

    @State private var step: Step = .lobby
    @State private var engine: VersusEngine?
    @State private var codeText = ""
    @State private var errorText: LocalizedStringKey?
    @State private var search: Task<Void, Never>?
    @State private var lastTick = Date.now
    @State private var confirmQuit = false
    @State private var gameCenter = GameCenter.shared

    private let timer = Timer.publish(every: 1.0 / 30, on: .main, in: .common).autoconnect()

    init(demo: Bool = false, goHome: @escaping () -> Void) {
        self.goHome = goHome
        if demo {
            let engine = VersusEngine(rounds: ContentStore.shared.rounds, roomCode: 12345,
                                      transport: BotTransport(), nonce: 11)
            _engine = State(initialValue: engine)
            _step = State(initialValue: .match)
        }
    }

    var body: some View {
        Group {
            switch step {
            case .lobby:
                lobby
            case .searching(let code):
                searching(code)
            case .match:
                if let engine {
                    VersusMatchView(engine: engine, leave: leaveMatch, rematch: { step = .lobby })
                }
            }
        }
        .padding(.horizontal, 20)
        .padding(.top, 8)
        .padding(.bottom, 12)
        .onAppear { engine?.start() }
        .onReceive(timer) { now in
            let dt = min(now.timeIntervalSince(lastTick), 30)
            lastTick = now
            engine?.tick(dt)
        }
        .onChange(of: engine?.phase) { _, phase in phaseChanged(phase) }
        .onDisappear {
            search?.cancel()
            engine?.quit()
        }
        .confirmationDialog("대전을 그만둘까요?", isPresented: $confirmQuit, titleVisibility: .visible) {
            Button("그만두기", role: .destructive) {
                engine?.quit()
                goHome()
            }
            Button("계속하기", role: .cancel) {}
        }
    }

    // MARK: Lobby

    private var lobby: some View {
        VStack(alignment: .leading, spacing: 0) {
            backButton(action: goHome)
            Text("1:1 대전")
                .font(Theme.display(34))
                .foregroundStyle(Theme.ink)
                .padding(.top, 6)
            Text("같은 방 코드를 넣은 친구와 같은 \(VersusEngine.questionCount)문제로 겨뤄요")
                .font(.system(size: 15))
                .foregroundStyle(Theme.muted)
                .padding(.top, 8)
                .padding(.bottom, 24)
            Rule()

            if gameCenter.isAuthenticated || DebugOptions.screen != nil {
                Text("방 만들기")
                    .font(Theme.label)
                    .tracking(1.5)
                    .foregroundStyle(Theme.muted)
                    .padding(.top, 20)
                Text("코드를 만들어 친구에게 알려주세요")
                    .font(.system(size: 14))
                    .foregroundStyle(Theme.ink)
                    .padding(.top, 6)
                    .padding(.bottom, 12)
                Button { begin(code: VersusMatchmaking.randomCode()) } label: { Text("방 만들기") }
                    .buttonStyle(PrimaryButtonStyle())
                    .accessibilityIdentifier("versus-create")

                Text("코드로 입장")
                    .font(Theme.label)
                    .tracking(1.5)
                    .foregroundStyle(Theme.muted)
                    .padding(.top, 28)
                HStack(spacing: 10) {
                    TextField("방 코드 5자리", text: $codeText)
                        .keyboardType(.numberPad)
                        .font(Theme.numeral(24))
                        .foregroundStyle(Theme.ink)
                        .padding(.horizontal, 14)
                        .padding(.vertical, 11)
                        .background(Theme.paper)
                        .overlay { Rectangle().strokeBorder(Theme.ink.opacity(0.35), lineWidth: 0.5) }
                        .onChange(of: codeText) { _, value in
                            codeText = String(value.filter(\.isNumber).prefix(5))
                        }
                        .accessibilityIdentifier("versus-code")
                    Button { if let code = enteredCode { begin(code: code) } } label: {
                        Text("입장").padding(.horizontal, 22)
                    }
                    .buttonStyle(SecondaryButtonStyle())
                    .fixedSize()
                    .disabled(enteredCode == nil)
                    .opacity(enteredCode == nil ? 0.4 : 1)
                }
                .padding(.top, 10)
            } else {
                Text("Game Center에 로그인해야 대전할 수 있어요")
                    .font(Theme.display(20))
                    .foregroundStyle(Theme.vermilion)
                    .padding(.top, 24)
                Text("설정 앱 > Game Center에서 로그인한 뒤 다시 들어오세요")
                    .font(.system(size: 14))
                    .foregroundStyle(Theme.muted)
                    .padding(.top, 8)
                    .padding(.bottom, 16)
                Button { gameCenter.authenticate() } label: { Text("다시 시도") }
                    .buttonStyle(SecondaryButtonStyle())
            }

            if let errorText {
                Text(errorText)
                    .font(.system(size: 13))
                    .foregroundStyle(Theme.vermilion)
                    .padding(.top, 16)
            }
            Spacer(minLength: 0)
        }
    }

    private var enteredCode: Int? {
        guard let code = Int(codeText), VersusMatchmaking.isValid(code) else { return nil }
        return code
    }

    private func searching(_ code: Int) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            backButton(action: cancelSearch)
            Text("방 코드")
                .font(Theme.label)
                .tracking(2)
                .foregroundStyle(Theme.muted)
                .padding(.top, 20)
            Text(verbatim: String(code))
                .font(Theme.numeral(76))
                .foregroundStyle(Theme.ink)
                .minimumScaleFactor(0.5)
                .lineLimit(1)
                .accessibilityIdentifier("versus-room-code")
            Text("친구가 같은 코드로 입장하면 바로 시작해요")
                .font(Theme.display(19))
                .foregroundStyle(Theme.vermilion)
                .padding(.bottom, 24)
            Rule()
            HStack(spacing: 12) {
                ProgressView().tint(Theme.ink)
                Text("상대를 기다리는 중")
                    .font(.system(size: 15))
                    .foregroundStyle(Theme.muted)
            }
            .padding(.vertical, 18)
            Rule()
            Spacer(minLength: 16)
            VStack(spacing: 10) {
                ShareLink(item: String(code)) { Text("코드 공유") }
                    .buttonStyle(PrimaryButtonStyle())
                Button(action: cancelSearch) { Text("취소") }
                    .buttonStyle(SecondaryButtonStyle())
            }
        }
    }

    private func backButton(action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: "chevron.left")
                .font(.system(size: 18, weight: .light))
                .foregroundStyle(Theme.ink)
                .padding(.vertical, 8)
                .padding(.trailing, 6)
        }
        .accessibilityLabel(Text("뒤로"))
        .accessibilityIdentifier("versus-back")
    }

    // MARK: Behaviour

    private func begin(code: Int) {
        errorText = nil
        step = .searching(code: code)
        // Screenshots have no Game Center; they stop at the waiting screen.
        guard DebugOptions.screen == nil else { return }
        search = Task {
            do {
                let match = try await VersusMatchmaking.findMatch(code: code)
                guard !Task.isCancelled, step == .searching(code: code) else {
                    match.disconnect()
                    return
                }
                let engine = VersusEngine(rounds: ContentStore.shared.rounds, roomCode: code,
                                          transport: GameKitTransport(match: match))
                self.engine = engine
                lastTick = .now
                step = .match
                engine.start()
            } catch {
                guard !Task.isCancelled, step == .searching(code: code) else { return }
                errorText = "상대를 찾지 못했어요. 다시 시도해 주세요"
                step = .lobby
            }
        }
    }

    private func cancelSearch() {
        search?.cancel()
        search = nil
        VersusMatchmaking.cancel()
        step = .lobby
    }

    private func leaveMatch() {
        if engine?.isFinished == true {
            goHome()
        } else {
            confirmQuit = true
        }
    }

    private func phaseChanged(_ phase: VersusEngine.Phase?) {
        guard let engine, let phase else { return }
        switch phase {
        case .revealed:
            Feedback.shared.play(engine.myAnswer?.correct == true ? .correct : .wrong)
        case .finished(let result):
            Feedback.shared.play(result == .lost ? .gameOver : .correct)
        default:
            break
        }
    }
}

private struct VersusMatchView: View {
    let engine: VersusEngine
    let leave: () -> Void
    let rematch: () -> Void

    var body: some View {
        if case .finished(let result) = engine.phase {
            finished(result)
        } else if let question = engine.question {
            playing(question)
        } else {
            VStack(spacing: 14) {
                ProgressView().tint(Theme.ink)
                Text("상대와 연결하는 중")
                    .font(.system(size: 15))
                    .foregroundStyle(Theme.muted)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
    }

    private func playing(_ question: Question) -> some View {
        VStack(spacing: 14) {
            HStack(alignment: .center, spacing: 14) {
                Button(action: leave) {
                    Image(systemName: "xmark")
                        .font(.system(size: 17, weight: .light))
                        .foregroundStyle(Theme.ink)
                        .padding(.vertical, 8)
                        .padding(.trailing, 4)
                }
                .accessibilityLabel(Text("그만두기"))
                Text(verbatim: "\(engine.index + 1) / \(engine.questions.count)")
                    .font(Theme.numeral(17))
                    .foregroundStyle(Theme.ink)
                    .accessibilityIdentifier("versus-progress")
                Spacer()
                scoreboard
            }
            TimerBar(fraction: engine.phase == .playing ? engine.timeFraction : 0, seconds: engine.timeRemaining)
            Text("AI가 그린 그림은?")
                .font(Theme.display(24))
                .foregroundStyle(Theme.ink)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.top, 6)
            QuestionGrid(images: question.images, mark: { mark($0, question) }, tap: { engine.select($0) })
                .id(engine.index)
                .layoutPriority(0.5)
            Spacer(minLength: 0)
            footer(question)
                .layoutPriority(1)
        }
    }

    private var scoreboard: some View {
        HStack(alignment: .firstTextBaseline, spacing: 8) {
            Text("나")
                .font(.system(size: 12, weight: .semibold))
                .foregroundStyle(Theme.muted)
            Text(verbatim: "\(engine.myScore)")
                .font(Theme.numeral(24))
                .foregroundStyle(Theme.ink)
                .accessibilityIdentifier("versus-my-score")
            Text(verbatim: ":")
                .font(Theme.numeral(20))
                .foregroundStyle(Theme.muted)
            Text(verbatim: "\(engine.theirScore)")
                .font(Theme.numeral(24))
                .foregroundStyle(Theme.vermilion)
            Text("상대")
                .font(.system(size: 12, weight: .semibold))
                .foregroundStyle(Theme.muted)
        }
    }

    private func mark(_ index: Int, _ question: Question) -> TileView.Mark {
        switch engine.phase {
        case .revealed:
            if index == question.aiIndex { return .ai }
            if engine.myAnswer?.selected == index { return .wrongPick }
            return .human
        case .waiting:
            return engine.myAnswer?.selected == index ? .wrongPick : .idle
        default:
            return .idle
        }
    }

    @ViewBuilder private func footer(_ question: Question) -> some View {
        switch engine.phase {
        case .revealed:
            VStack(alignment: .leading, spacing: 0) {
                Rule()
                answerRow(title: Text("나"), answer: engine.myAnswer)
                Rule()
                answerRow(title: Text("상대"), answer: engine.theirAnswer)
                Rule()
                Text(verbatim: question.round.hint.localized)
                    .font(.system(size: 13))
                    .foregroundStyle(Theme.muted)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.top, 10)
                    .padding(.bottom, 4)
            }
        case .waiting:
            HStack(spacing: 10) {
                ProgressView().tint(Theme.ink)
                Text("상대의 답을 기다리는 중")
                    .font(.system(size: 14))
                    .foregroundStyle(Theme.muted)
            }
            .frame(maxWidth: .infinity)
            .padding(.bottom, 8)
        default:
            Text(engine.opponentAnswered ? LocalizedStringKey("상대가 먼저 답했어요") : LocalizedStringKey("먼저, 정확하게"))
                .font(Theme.label)
                .tracking(1.5)
                .foregroundStyle(engine.opponentAnswered ? Theme.vermilion : Theme.muted)
                .frame(maxWidth: .infinity)
                .padding(.bottom, 8)
        }
    }

    private func answerRow(title: Text, answer: VersusEngine.Answer?) -> some View {
        HStack(alignment: .firstTextBaseline) {
            title
                .font(.system(size: 14))
                .foregroundStyle(Theme.muted)
            Spacer()
            if let answer, answer.correct {
                Text(verbatim: "+\(answer.points)")
                    .font(Theme.numeral(20))
                    .foregroundStyle(Theme.green)
            } else {
                Text("오답")
                    .font(.system(size: 15, weight: .semibold))
                    .foregroundStyle(Theme.vermilion)
            }
        }
        .padding(.vertical, 9)
    }

    private func finished(_ result: VersusResult) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            Text("1:1 대전 결과")
                .font(Theme.label)
                .tracking(2)
                .foregroundStyle(Theme.muted)
                .padding(.top, 28)
            Text(title(result))
                .font(Theme.display(64))
                .foregroundStyle(result == .lost ? Theme.vermilion : Theme.ink)
                .minimumScaleFactor(0.5)
                .lineLimit(1)
                .accessibilityIdentifier("versus-result")
            if result == .opponentLeft {
                Text("상대가 나갔어요")
                    .font(Theme.display(20))
                    .foregroundStyle(Theme.vermilion)
            }
            Rule().padding(.top, 24)
            StatRow(title: Text("내 점수"), value: "\(engine.myScore)")
            Rule()
            StatRow(title: Text("상대 점수"), value: "\(engine.theirScore)")
            Rule()
            StatRow(title: Text("정답"), value: "\(engine.myCorrect) : \(engine.theirCorrect)")
            Rule()
            Spacer(minLength: 16)
            VStack(spacing: 10) {
                Button(action: rematch) { Text("다시 대전") }
                    .buttonStyle(PrimaryButtonStyle())
                Button(action: leave) { Text("홈으로") }
                    .buttonStyle(SecondaryButtonStyle())
            }
        }
    }

    private func title(_ result: VersusResult) -> LocalizedStringKey {
        switch result {
        case .won, .opponentLeft: return "승리!"
        case .lost: return "패배"
        case .draw: return "무승부"
        }
    }
}
