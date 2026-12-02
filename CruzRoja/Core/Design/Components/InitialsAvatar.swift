import SwiftUI

/// A person's initials in a circle.
struct InitialsAvatar: View {
    enum Style {
        // Gray, the default for a person
        case muted
        // Red text on a light red circle, for someone who needs help
        case alert
        // White on the brand red
        case filled
    }

    let initials: String
    var size: CGFloat = 36
    var style: Style = .muted

    var body: some View {
        Text(initials)
            .font(.system(size: size * 0.38, weight: .semibold))
            .foregroundStyle(foreground)
            .frame(width: size, height: size)
            .background(background, in: Circle())
            .accessibilityHidden(true)
    }

    private var foreground: Color {
        switch style {
        case .muted: .secondary
        case .alert: .brandRed
        case .filled: .white
        }
    }

    private var background: Color {
        switch style {
        case .muted: Color(.systemGray5)
        case .alert: Color.brandRed.opacity(0.12)
        case .filled: Color.brandRed
        }
    }
}
