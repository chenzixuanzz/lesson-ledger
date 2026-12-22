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
    static let accentDeep = Color(hex: "#A84B22")
    static let accentSoft = Color(hex: "#FBE9DF")
    static let accentWarmSurface = Color(hex: "#FFFAF6")
    static let accentWarmLine = Color(hex: "#F0D5C5")
    static let blue = Color(hex: "#4E6797")
    static let blueSoft = Color(hex: "#E9EEF8")
    static let gridLine = Color(hex: "#EDF0EA")
    static let gridColumnLine = Color(hex: "#F0F2ED")
    static let gridHeader = Color(hex: "#FBFCF9")
    static let gridAxis = Color(hex: "#FCFDFB")
    static let axisText = Color(hex: "#98A29C")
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

    struct InstitutionTint {
        let fill: Color
        let text: Color
        let stroke: Color
    }

    /// 课表浅色课程格：浅底 + 深色字 + 左侧色条，截图发给家长也清晰。
    static let institutionTintPalette: [InstitutionTint] = [
        InstitutionTint(fill: Color(hex: "#FBE9DF"), text: Color(hex: "#A84B22"), stroke: Color(hex: "#DE6B3B")),
        InstitutionTint(fill: Color(hex: "#E5F3EC"), text: Color(hex: "#1F5C44"), stroke: Color(hex: "#2D7A5B")),
        InstitutionTint(fill: Color(hex: "#E9EEF8"), text: Color(hex: "#344B76"), stroke: Color(hex: "#4E6797")),
        InstitutionTint(fill: Color(hex: "#F3E9F1"), text: Color(hex: "#6A3B62"), stroke: Color(hex: "#78466E")),
        InstitutionTint(fill: Color(hex: "#EEF1E2"), text: Color(hex: "#4F5D2B"), stroke: Color(hex: "#627137")),
        InstitutionTint(fill: Color(hex: "#FBE7EB"), text: Color(hex: "#8A3446"), stroke: Color(hex: "#AA4258")),
        InstitutionTint(fill: Color(hex: "#FBF0DD"), text: Color(hex: "#755016"), stroke: Color(hex: "#8F6420"))
    ]

    static func institutionTint(_ index: Int) -> InstitutionTint {
        let safeIndex = abs(index) % institutionTintPalette.count
        return institutionTintPalette[safeIndex]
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