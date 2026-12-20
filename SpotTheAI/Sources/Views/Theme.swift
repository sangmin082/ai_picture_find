import SwiftUI

/// Gallery look: ivory wall, ink type, one vermilion accent. No gradients, no glow.
enum Theme {
    static let wall = Color(red: 0.953, green: 0.933, blue: 0.894)
    static let paper = Color(red: 0.985, green: 0.975, blue: 0.955)
    static let ink = Color(red: 0.110, green: 0.102, blue: 0.090)
    static let muted = ink.opacity(0.55)
    static let rule = ink.opacity(0.16)
    static let vermilion = Color(red: 0.784, green: 0.212, blue: 0.114)
    static let green = Color(red: 0.184, green: 0.420, blue: 0.310)

    static let isKorean = (Bundle.main.preferredLocalizations.first ?? "ko").hasPrefix("ko")

    /// Headline face: bundled Noto Serif KR for Korean (iOS ships no Korean serif),
    /// New York for everything else.
    static func display(_ size: CGFloat) -> Font {
        isKorean ? .custom("NotoSerifKR-SemiBold", fixedSize: size) : .system(size: size, weight: .semibold, design: .serif)
    }

    static func numeral(_ size: CGFloat) -> Font {
        .system(size: size, weight: .medium, design: .serif).monospacedDigit()
    }

    /// Small tracked label, like the text on a museum wall card.
    static let label = Font.system(size: 11, weight: .semibold)
}

struct Rule: View {
    var body: some View {
        Rectangle().fill(Theme.rule).frame(height: 1)
    }
}

/// Painting hung on the wall: square corners, hairline edge, soft drop shadow.
struct Hung: ViewModifier {
    var border: Color = Theme.ink.opacity(0.35)
    var width: CGFloat = 0.5

    func body(content: Content) -> some View {
        content
            .overlay { Rectangle().strokeBorder(border, lineWidth: width) }
            .shadow(color: .black.opacity(0.22), radius: 5, x: 0, y: 4)
    }
}

/// Rubber-stamp mark.
struct Stamp: View {
    let text: Text
    var size: CGFloat = 20

    var body: some View {
        text
            .font(.system(size: size, weight: .black))
            .tracking(1)
            .foregroundStyle(Theme.vermilion)
            .padding(.horizontal, size * 0.4)
            .padding(.vertical, size * 0.15)
            .overlay { RoundedRectangle(cornerRadius: 3).strokeBorder(Theme.vermilion, lineWidth: max(2, size / 9)) }
            .background(Theme.paper.opacity(0.85), in: RoundedRectangle(cornerRadius: 3))
            .rotationEffect(.degrees(-9))
    }
}

struct PrimaryButtonStyle: ButtonStyle {
    @Environment(\.isEnabled) private var isEnabled

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.system(size: 17, weight: .semibold))
            .foregroundStyle(Theme.paper)
            .frame(maxWidth: .infinity)
            .padding(.vertical, 17)
            .background(Theme.ink.opacity(isEnabled ? (configuration.isPressed ? 0.8 : 1) : 0.3))
    }
}

struct SecondaryButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.system(size: 16, weight: .medium))
            .foregroundStyle(Theme.ink)
            .frame(maxWidth: .infinity)
            .padding(.vertical, 15)
            .background(configuration.isPressed ? Theme.ink.opacity(0.06) : .clear)
            .overlay { Rectangle().strokeBorder(Theme.ink, lineWidth: 1) }
    }
}
