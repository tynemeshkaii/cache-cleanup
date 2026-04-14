import SwiftUI

enum StitchTheme {
    static let primary = Color(hex: 0x137FEC)
    static let background = Color(hex: 0xF6F7F8)
    static let darkBackground = Color(hex: 0x101922)

    static let textPrimary = Color(hex: 0x0F172A)
    static let textSecondary = Color(hex: 0x64748B)
    static let border = Color(hex: 0xD1D9E6)

    static let textTertiary = Color(hex: 0x94A3B8)   // disabled / captions
    static let textMuted    = Color(hex: 0x475569)    // byte counts, secondary values
    static let iconColor    = Color(hex: 0x334155)    // header icon buttons

    static let cardTop = Color.white
    static let cardBottom = Color(hex: 0xF0F4F8)

    static let dangerTop = Color(hex: 0xFF5F57)
    static let dangerBottom = Color(hex: 0xEB3B30)

    static let cardGradient = LinearGradient(
        colors: [cardTop, cardBottom],
        startPoint: .topLeading,
        endPoint: .bottomTrailing
    )

    static let matteGradient = LinearGradient(
        colors: [Color.white.opacity(0.9), Color(hex: 0xF0F2F5).opacity(0.9)],
        startPoint: .topLeading,
        endPoint: .bottomTrailing
    )

    static let dangerGradient = LinearGradient(
        colors: [dangerTop, dangerBottom],
        startPoint: .top,
        endPoint: .bottom
    )
}

struct StitchPrimaryButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.system(size: 14, weight: .bold))
            .foregroundStyle(.white)
            .padding(.horizontal, 24)
            .padding(.vertical, 12)
            .background {
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .fill(StitchTheme.primary)
                    .overlay(
                        RoundedRectangle(cornerRadius: 12, style: .continuous)
                            .stroke(Color.white.opacity(0.2), lineWidth: 1)
                    )
                    .shadow(color: StitchTheme.primary.opacity(0.3), radius: 8, x: 0, y: 4)
            }
            .brightness(configuration.isPressed ? -0.06 : 0)
            .scaleEffect(configuration.isPressed ? 0.98 : 1)
    }
}

struct StitchSecondaryButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.system(size: 14, weight: .bold))
            .foregroundStyle(StitchTheme.textSecondary)
            .padding(.horizontal, 18)
            .padding(.vertical, 12)
            .background {
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .fill(Color(hex: 0xE2E8F0))
            }
            .opacity(configuration.isPressed ? 0.8 : 1)
    }
}

struct StitchDestructiveButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.system(size: 14, weight: .bold))
            .foregroundStyle(.white)
            .padding(.vertical, 13)
            .frame(maxWidth: .infinity)
            .background {
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .fill(StitchTheme.dangerGradient)
                    .overlay(
                        RoundedRectangle(cornerRadius: 12, style: .continuous)
                            .stroke(Color.white.opacity(0.2), lineWidth: 1)
                    )
                    .shadow(color: StitchTheme.dangerBottom.opacity(0.3), radius: 6, x: 0, y: 3)
            }
            .scaleEffect(configuration.isPressed ? 0.985 : 1)
            .brightness(configuration.isPressed ? -0.05 : 0)
    }
}

extension View {
    func stitchCard(cornerRadius: CGFloat = 16) -> some View {
        background {
            RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                .fill(StitchTheme.cardGradient)
                .overlay(
                    RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                        .stroke(StitchTheme.border, lineWidth: 1)
                )
                .shadow(color: .black.opacity(0.05), radius: 8, x: 0, y: 2)
        }
    }

    func matteCard(cornerRadius: CGFloat = 12) -> some View {
        background {
            RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                .fill(StitchTheme.matteGradient)
                .overlay(
                    RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                        .stroke(Color.white.opacity(0.5), lineWidth: 1)
                )
                .shadow(color: .black.opacity(0.18), radius: 20, x: 0, y: 12)
        }
    }
}

extension Color {
    init(hex: UInt, alpha: Double = 1.0) {
        self.init(
            .sRGB,
            red: Double((hex >> 16) & 0xFF) / 255,
            green: Double((hex >> 8) & 0xFF) / 255,
            blue: Double(hex & 0xFF) / 255,
            opacity: alpha
        )
    }
}
