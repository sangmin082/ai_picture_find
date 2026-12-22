import SwiftUI

struct SettingsView: View {
    @State private var settings = Settings.shared
    @Environment(\.dismiss) private var dismiss

    private var version: String {
        Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? ""
    }

    @State private var path = NavigationPath()
    @State private var purchases = PurchaseManager.shared

    var body: some View {
        @Bindable var settings = settings
        NavigationStack(path: $path) {
            Form {
                Section {
                    Toggle("효과음", isOn: $settings.soundEnabled)
                    Toggle("진동", isOn: $settings.hapticsEnabled)
                }
                Section {
                    if purchases.adsRemoved {
                        Label("광고 제거됨", systemImage: "checkmark.seal.fill")
                            .foregroundStyle(Theme.green)
                    } else {
                        Button {
                            Task { await purchases.purchase() }
                        } label: {
                            LabeledContent("광고 제거", value: purchases.product?.displayPrice ?? "—")
                        }
                        .disabled(purchases.product == nil || purchases.isWorking)
                        Button("구매 복원") {
                            Task { await purchases.restore() }
                        }
                        .disabled(purchases.isWorking)
                    }
                } footer: {
                    Text("광고 제거를 구매하면 배너와 전면 광고가 사라지고, 광고 없이 한 번 이어할 수 있어요.")
                }
                Section("정보") {
                    NavigationLink("이미지 출처 및 라이선스", value: "credits")
                    if let url = URL(string: "https://github.com/sangmin082/ai_picture_find/blob/main/docs/privacy-policy.md") {
                        Link("개인정보 처리방침", destination: url)
                    }
                    LabeledContent("버전", value: version)
                }
            }
            .scrollContentBackground(.hidden)
            .background(Theme.wall)
            .navigationDestination(for: String.self) { _ in CreditsView() }
            .onAppear {
                if DebugOptions.screen == "credits", path.isEmpty { path.append("credits") }
            }
            .alert("구매를 완료하지 못했어요", isPresented: Binding(
                get: { purchases.errorMessage != nil },
                set: { if !$0 { purchases.errorMessage = nil } })) {
                Button("확인", role: .cancel) {}
            } message: {
                Text(verbatim: purchases.errorMessage ?? "")
            }
            .navigationTitle("설정")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("완료") { dismiss() }
                }
            }
        }
    }
}

struct CreditsView: View {
    private let credits = ContentStore.shared.credits

    var body: some View {
        List {
            Section {
                Text("사람이 그린 그림은 모두 메트로폴리탄 미술관 오픈 액세스 프로그램의 퍼블릭 도메인(CC0) 작품입니다. AI 그림은 공개 데이터셋 DiffusionDB(CC0)에 실린 Stable Diffusion 생성 이미지입니다.")
                    .font(.footnote)
                if let url = URL(string: "https://www.metmuseum.org/about-the-met/policies-and-documents/open-access") {
                    Link("The Met Open Access", destination: url)
                        .font(.footnote)
                }
                Text("글꼴: Noto Serif KR (SIL Open Font License 1.1)")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            }
            Section("작품 \(credits.count)점") {
                ForEach(credits) { item in
                    if let url = item.sourceURL.flatMap(URL.init(string:)) {
                        Link(destination: url) { row(item) }
                    } else {
                        row(item)
                    }
                }
            }
        }
        .scrollContentBackground(.hidden)
        .background(Theme.wall)
        .navigationTitle("이미지 출처")
        .navigationBarTitleDisplayMode(.inline)
    }

    private func row(_ item: RoundImage) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(verbatim: item.title ?? "")
                .font(.subheadline)
                .foregroundStyle(Theme.ink)
            Text(verbatim: [item.artist, item.date].compactMap { $0 }.filter { !$0.isEmpty }.joined(separator: ", "))
                .font(.caption)
                .foregroundStyle(Theme.muted)
        }
    }
}
