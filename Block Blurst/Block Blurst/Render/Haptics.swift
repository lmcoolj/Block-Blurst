//
//  Haptics.swift
//  Block Blurst
//
//  Feedback while dragging (pick up, snap, would-clear), a light tap on
//  placement, combo clears that build with the number of lines, a drum roll
//  for a BLOCK BLURST, and a distinct pattern on game over. Can be switched off.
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
        soft.prepare()
        rigid.prepare()
    }

    /// Shared generator for menu and settings controls (and other one-off ticks).
    private static let uiSelection = UISelectionFeedbackGenerator()

    /// A crisp tick for UI: scrubbing the sensitivity slider, closing a panel by swiping.
    static func tick() {
        guard isEnabled else { return }
        uiSelection.selectionChanged()
    }

    private let selection = UISelectionFeedbackGenerator()
    private let soft = UIImpactFeedbackGenerator(style: .soft)
    private let rigid = UIImpactFeedbackGenerator(style: .rigid)

    // MARK: Dragging

    /// A piece is lifted out of the tray.
    func pickedUp() {
        guard Haptics.isEnabled else { return }
        soft.impactOccurred(intensity: 0.6)
        selection.prepare()
    }

    /// The piece's shadow moved to a new spot on the board.
    func snapped() {
        guard Haptics.isEnabled else { return }
        selection.selectionChanged()
        selection.prepare()
    }

    /// Dropping here would clear lines: a firmer nudge, stronger for bigger combos.
    func wouldClear(lines: Int) {
        guard Haptics.isEnabled, lines > 0 else { return }
        rigid.impactOccurred(intensity: min(1, 0.45 + 0.1 * Double(lines)))
    }

    /// The piece was let go off the board and slides home.
    func returned() {
        guard Haptics.isEnabled else { return }
        soft.impactOccurred(intensity: 0.4)
    }

    // MARK: Moves

    func placed() {
        guard Haptics.isEnabled else { return }
        light.impactOccurred(intensity: 0.7)
    }

    /// Line clears, scaled by the combo: 1 line is one firm tap; every extra line adds a
    /// beat to a rolling series that gets stronger as it goes, ending on a heavy hit.
    func cleared(lines: Int) {
        guard Haptics.isEnabled, lines > 0 else { return }
        guard lines > 1 else {
            medium.impactOccurred(intensity: 0.85)
            return
        }
        heavy.impactOccurred(intensity: 0.9)
        for i in 1..<lines {
            let isLast = i == lines - 1
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.075 * Double(i)) { [weak self] in
                guard let self else { return }
                if isLast {
                    self.heavy.impactOccurred(intensity: 1)
                } else {
                    self.rigid.impactOccurred(intensity: min(1, 0.55 + 0.1 * Double(i)))
                }
            }
        }
    }

    /// BLOCK BLURST: a quick drum roll that swells, then a big finish.
    func blurst() {
        guard Haptics.isEnabled else { return }
        heavy.impactOccurred(intensity: 1)
        for i in 1...14 {
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.05 * Double(i)) { [weak self] in
                self?.rigid.impactOccurred(intensity: min(1, 0.35 + 0.05 * Double(i)))
            }
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.8) { [weak self] in
            self?.heavy.impactOccurred(intensity: 1)
            self?.notification.notificationOccurred(.success)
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
