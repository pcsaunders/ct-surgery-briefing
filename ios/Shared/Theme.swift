import SwiftUI
import UIKit

/// The site's "Bold print" look: white or near-black page, heavy uppercase headings, red ranks, square corners.
enum Ink {
    static let paper = dynamic(0xFFFFFF, 0x0C0C0E)
    static let ink = dynamic(0x0B0B0C, 0xF4F4F5)
    static let soft = dynamic(0x333338, 0xCFCFD6)
    static let muted = dynamic(0x6E6E76, 0x9A9AA4)
    static let line = dynamic(0xD4D4D8, 0x34343B)
    static let topic = dynamic(0x1D4ED8, 0x8AB0FF)
    static let red = dynamic(0xD92D20, 0xFF6B5E)
    static let redBack = dynamic(0xFFF1EF, 0x261514)

    private static func dynamic(_ light: UInt32, _ dark: UInt32) -> Color {
        Color(uiColor: UIColor { $0.userInterfaceStyle == .dark ? color(dark) : color(light) })
    }
    private static func color(_ hex: UInt32) -> UIColor {
        UIColor(red: CGFloat(hex >> 16 & 255) / 255, green: CGFloat(hex >> 8 & 255) / 255, blue: CGFloat(hex & 255) / 255, alpha: 1)
    }
}

extension Font {
    static func heading(_ size: CGFloat, _ style: Font.TextStyle = .title) -> Font { .custom("Archivo-ExtraBold", size: size, relativeTo: style) }
    static func label(_ size: CGFloat, _ style: Font.TextStyle = .caption) -> Font { .custom("Archivo-Bold", size: size, relativeTo: style) }
    static func text(_ size: CGFloat, _ style: Font.TextStyle = .body) -> Font { .custom("InstrumentSans-Regular", size: size, relativeTo: style) }
    static func semi(_ size: CGFloat, _ style: Font.TextStyle = .body) -> Font { .custom("InstrumentSans-SemiBold", size: size, relativeTo: style) }
    static func strong(_ size: CGFloat, _ style: Font.TextStyle = .headline) -> Font { .custom("InstrumentSans-Bold", size: size, relativeTo: style) }
}
