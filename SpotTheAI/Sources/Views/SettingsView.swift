import SwiftUI

struct SettingsView: View {
    @State private var settings = Settings.shared
    @Environment(\.dismiss) private var dismiss

    private var version: String {
        Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? ""
    }

    @State private var path = NavigationPath()

    var body: some View {
        @Bindable var settings = settings
        NavigationStack(path: $path) {
            Form {
                Section {
                    Toggle("효과음", isOn: $settings.soundEnabled)
                    Toggle("진동", isOn: $settings.hapticsEnabled)
                }
                Section("정보") {
                    NavigationLink("이미지 출처 및 라이선스", value: "credits")
                    LabeledContent("버전", value: version)
                }
            }
            .navigationDestination(for: String.self) { _ in CreditsView() }
            .onAppear {
                if DebugOptions.screen == "credits", path.isEmpty { path.append("credits") }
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
                Text("사람이 그린 그림은 모두 메트로폴리탄 미술관 오픈 액세스 프로그램의 퍼블릭 도메인(CC0) 작품입니다. AI 그림은 이 게임을 위해 생성형 AI로 만들었습니다.")
                    .font(.footnote)
                if let url = URL(string: "https://www.metmuseum.org/about-the-met/policies-and-documents/open-access") {
                    Link("The Met Open Access", destination: url)
                        .font(.footnote)
                }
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
        .navigationTitle("이미지 출처")
        .navigationBarTitleDisplayMode(.inline)
    }

    private func row(_ item: RoundImage) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(verbatim: item.title ?? "")
                .font(.subheadline)
                .foregroundStyle(.primary)
            Text(verbatim: [item.artist, item.date].compactMap { $0 }.filter { !$0.isEmpty }.joined(separator: ", "))
                .font(.caption)
                .foregroundStyle(.secondary)
        }
    }
}
