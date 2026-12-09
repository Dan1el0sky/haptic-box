import SwiftUI
import UIKit

private extension UIColor {
    convenience init(hex: UInt32) {
        self.init(red: CGFloat((hex >> 16) & 255) / 255, green: CGFloat((hex >> 8) & 255) / 255,
                  blue: CGFloat(hex & 255) / 255, alpha: 1)
    }
}

/// Graphite ramp for both appearances; one amber accent from the cardboard-and-wood world.
enum Theme {
    private static func dyn(_ light: UInt32, _ dark: UInt32) -> Color {
        Color(UIColor { $0.userInterfaceStyle == .dark ? UIColor(hex: dark) : UIColor(hex: light) })
    }
    static let bg = dyn(0xfafafa, 0x141415)
    static let card = dyn(0xffffff, 0x19191b)
    static let raised = dyn(0xf4f4f5, 0x232325)
    static let text = dyn(0x171717, 0xededed)
    static let text2 = dyn(0x525252, 0xa1a1a6)
    static let muted = dyn(0x737373, 0x85858b)
    static let accent = dyn(0xa8620a, 0xe5a64f)
    static let hairline = Color(UIColor { $0.userInterfaceStyle == .dark ? UIColor(white: 1, alpha: 0.08) : UIColor(white: 0, alpha: 0.08) })

    static let ease = Animation.timingCurve(0.22, 1, 0.36, 1, duration: 0.3)
}
