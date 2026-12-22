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
    static let gridLine = Color(hex: "#E7EAE6")
    static let gridColumnLine = Color(hex: "#E0E4E0")
    static let gridRowLine = Color(hex: "#EEF0ED")
    static let gridHeader = Color(hex: "#FFFFFF")
    static let gridAxis = Color(hex: "#FFFFFF")
    static let axisText = Color(hex: "#8B9590")
    static let today = Color(hex: "#0E9C84")
    static let tileTimeHeader = Color(hex: "#319BF0")
    static let success = Color(hex: "#2D7A5B")
    static let successSoft = Color(hex: "#E5F3EC")
    static let danger = Color(hex: "#C64545")
    static let dangerSoft = Color(hex: "#FBE8E6")
    static let shadow = Color.black.opacity(0.05)

    /// 课程与机构配色：多种高饱和明显色，白字在课表格中清晰可读。
    static let institutionPalette: [Color] = [
        Color(hex: "#E15D70"),
        Color(hex: "#EF7A21"),
        Color(hex: "#2F8F7B"),
        Color(hex: "#2F3542"),
        Color(hex: "#8878B8"),
        Color(hex: "#2F8EDB"),
        Color(hex: "#C9557F"),
        Color(hex: "#D79A1E"),
        Color(hex: "#269A88"),
        Color(hex: "#4A67C7"),
        Color(hex: "#A4599E"),
        Color(hex: "#E2694F"),
        Color(hex: "#5D7D3A"),
        Color(hex: "#1B8FA3"),
        Color(hex: "#9A6642"),
        Color(hex: "#B93E56"),
        Color(hex: "#4C5D75"),
        Color(hex: "#7C5CC4")
    ]

    static func institutionColor(_ index: Int) -> Color {
        let safeIndex = abs(index) % institutionPalette.count
        return institutionPalette[safeIndex]
    }

    static func stableColorIndex(for key: String) -> Int {
        guard !key.isEmpty else { return 0 }
        let sum = key.unicodeScalars.reduce(0) { partial, scalar in
            (partial &* 31 &+ Int(scalar.value)) & 0x7fffffff
        }
        return sum % institutionPalette.count
    }

    struct InstitutionTint {
        let fill: Color
        let text: Color
        let stroke: Color
    }

    /// 课表高饱和课程格：彩色主体 + 顶部蓝色时间条 + 白字，接近截图中的分层样式。
    static let institutionTintPalette: [InstitutionTint] = institutionPalette.map { color in
        InstitutionTint(fill: color, text: Color.white, stroke: color)
    }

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