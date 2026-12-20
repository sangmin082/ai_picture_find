import SwiftUI

enum Theme {
    static let background = LinearGradient(
        colors: [Color(red: 0.09, green: 0.08, blue: 0.19), Color(red: 0.04, green: 0.04, blue: 0.09)],
        startPoint: .top, endPoint: .bottom)
    static let card = Color.white.opacity(0.08)
    static let correct = Color(red: 0.30, green: 0.85, blue: 0.55)
    static let wrong = Color(red: 0.98, green: 0.38, blue: 0.40)
    static let gold = Color(red: 1.0, green: 0.80, blue: 0.30)
}

struct PrimaryButtonStyle: ButtonStyle {
    var color: Color = .accentColor
    @Environment(\.isEnabled) private var isEnabled

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.title3.weight(.bold))
            .foregroundStyle(.white)
            .frame(maxWidth: .infinity)
            .padding(.vertical, 16)
            .background(color.opacity(isEnabled ? 1 : 0.35), in: RoundedRectangle(cornerRadius: 16))
            .scaleEffect(configuration.isPressed ? 0.97 : 1)
            .animation(.easeOut(duration: 0.12), value: configuration.isPressed)
    }
}

struct SecondaryButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.headline)
            .foregroundStyle(.white)
            .frame(maxWidth: .infinity)
            .padding(.vertical, 14)
            .background(Theme.card, in: RoundedRectangle(cornerRadius: 16))
            .scaleEffect(configuration.isPressed ? 0.97 : 1)
    }
}
