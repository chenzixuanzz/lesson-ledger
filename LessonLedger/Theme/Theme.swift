import Foundation
import SwiftUI

enum Theme {
    static let ink = Color(hex: "#17332D")
    static let inkSoft = Color(hex: "#2C4B43")
    static let onInkMuted = Color.white.opacity(0.68)
    static let paper = Color(hex: "#F4F5F0")
    static let surface = Color(hex: "#FFFFFF")
    static let surfaceMuted = Color(hex: "#EEF0EA")
    static let textPrimary = Color(hex: "#18211E")
    static let textSecondary = Color(hex: "#69736E")
    static let line = Color(hex: "#E1E5DD")
    static let accent = Color(hex: "#DE6B3B")
    static let accentSoft = Color(hex: "#FBE9DF")
    static let success = Color(hex: "#2D7A5B")
    static let successSoft = Color(hex: "#E5F3EC")
    static let danger = Color(hex: "#C64545")
    static let dangerSoft = Color(hex: "#FBE8E6")
    static let shadow = Color.black.opacity(0.05)

    /// 机构配色：全部使用足够深的色值，保证白色文字可读。
    static let institutionPalette: [Color] = [
        Color(hex: "#1F6B63"),
        Color(hex: "#B95732"),
        Color(hex: "#3E579E"),
        Color(hex: "#78466E"),
        Color(hex: "#627137"),
        Color(hex: "#AA4258"),
        Color(hex: "#8F6420")
    ]

    static func institutionColor(_ index: Int) -> Color {
        let safeIndex = abs(index) % institutionPalette.count
        return institutionPalette[safeIndex]
    }
}

extension Color {
    init(hex: String) {
        let cleaned = hex.trimmingCharacters(in: CharacterSet.alphanumerics.inverted)
        var value: UInt64 = 0
        Scanner(string: cleaned).scanHexInt64(&value)
        let red, green, blue: Double
        if cleaned.count == 6 {
            red = Double((value >> 16) & 0xFF) / 255.0
            green = Double((value >> 8) & 0xFF) / 255.0
            blue = Double(value & 0xFF) / 255.0
        } else {
            red = 0
            green = 0
            blue = 0
        }
        self.init(.sRGB, red: red, green: green, blue: blue, opacity: 1)
    }
}

struct CardSurface: ViewModifier {
    var cornerRadius: CGFloat = 22
    var fill: Color = Theme.surface
    var bordered: Bool = true

    func body(content: Content) -> some View {
        content
            .background(
                RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                    .fill(fill)
            )
            .overlay(
                RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                    .stroke(bordered ? Theme.line : Color.clear, lineWidth: 1)
            )
            .shadow(color: Theme.shadow, radius: 12, x: 0, y: 5)
    }
}

extension View {
    func cardSurface(cornerRadius: CGFloat = 22, fill: Color = Theme.surface, bordered: Bool = true) -> some View {
        modifier(CardSurface(cornerRadius: cornerRadius, fill: fill, bordered: bordered))
    }
}