//
//  Haptics.swift
//  Block Blurst
//
//  Light tap on placement, stronger feedback for line clears (more lines,
//  more taps), and a distinct pattern on game over. Can be switched off.
//

import UIKit

final class Haptics {
    /// Global switch, driven by the Haptics setting.
    static var isEnabled = true

    private let light = UIImpactFeedbackGenerator(style: .light)
    private let medium = UIImpactFeedbackGenerator(style: .medium)
    private let heavy = UIImpactFeedbackGenerator(style: .heavy)
    private let notification = UINotificationFeedbackGenerator()

    /// Call when a drag starts so the first tap fires without delay.
    func prepare() {
        guard Haptics.isEnabled else { return }
        light.prepare()
        medium.prepare()
        heavy.prepare()
    }

    func placed() {
        guard Haptics.isEnabled else { return }
        light.impactOccurred(intensity: 0.7)
    }

    /// 1 line: one firm tap. 2 lines: one heavy tap. 3+: a heavy tap followed by
    /// a quick rolling series, one extra tap per extra line.
    func cleared(lines: Int) {
        guard Haptics.isEnabled, lines > 0 else { return }
        switch lines {
        case 1:
            medium.impactOccurred(intensity: 0.85)
        case 2:
            heavy.impactOccurred(intensity: 0.9)
        default:
            heavy.impactOccurred(intensity: 1)
            for i in 1..<min(lines, 5) {
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.07 * Double(i)) { [weak self] in
                    self?.medium.impactOccurred(intensity: max(0.5, 0.9 - 0.1 * Double(i)))
                }
            }
        }
    }

    /// The whole board was emptied: a bright, celebratory pattern.
    func boardCleared() {
        guard Haptics.isEnabled else { return }
        notification.notificationOccurred(.success)
    }

    func gameOver() {
        guard Haptics.isEnabled else { return }
        notification.notificationOccurred(.error)
    }
}
