//
//  MainMenuView.swift
//  Block Blurst
//
//  The title screen: the logo, your best score, and a way into the game.
//  Shown at launch and from the home button. Covers the game scene, which
//  keeps the current game paused underneath.
//

import SwiftUI

struct MainMenuView: View {
    @Bindable var settings: AppSettings
    /// Score of a saved game that can be picked up again, or nil if there is none.
    let resumableScore: Int?
    let onContinue: () -> Void
    let onNewGame: () -> Void
    let onSettings: () -> Void

    @Environment(\.colorScheme) private var colorScheme
    @State private var appeared = false
    @State private var leaving = false
    @State private var confirmingNewGame = false

    private var theme: Theme { Theme.forStyle(colorScheme == .dark ? .dark : .light) }

    var body: some View {
        ZStack {
            Color(theme.background).ignoresSafeArea()

            // Short windows (iPad multitasking) scroll instead of clipping.
            ViewThatFits(in: .vertical) {
                content
                ScrollView { content.padding(.vertical, 24) }.scrollBounceBehavior(.basedOnSize)
            }
        }
        .scaleEffect(leaving ? 1.06 : 1)
        .opacity(leaving ? 0 : 1)
        .onAppear {
            withAnimation(.spring(response: 0.55, dampingFraction: 0.8)) { appeared = true }
        }
    }

    private var content: some View {
            VStack(spacing: 0) {
                Spacer(minLength: 24)

                LogoMark(theme: theme, animate: appeared)
                    .frame(width: 190, height: 190)
                    .accessibilityHidden(true)

                Text("Block Blurst")
                    .font(.system(size: 44, weight: .heavy))
                    .foregroundStyle(Color(theme.primaryText))
                    .padding(.top, 28)
                    .opacity(appeared ? 1 : 0)
                    .offset(y: appeared ? 0 : 12)

                Group {
                    if settings.bestScore > 0 {
                        Text("BEST  \(settings.bestScore.formatted())")
                            .font(.system(size: 15, weight: .bold).monospacedDigit())
                            .kerning(1.2)
                            .foregroundStyle(Color(theme.secondaryText))
                            .padding(.horizontal, 14)
                            .padding(.vertical, 7)
                            .background(Color(theme.boardBackground), in: .rect(cornerRadius: 10))
                    } else {
                        Text("Fit the blocks. Fill the lines.")
                            .font(.system(size: 16, weight: .semibold))
                            .foregroundStyle(Color(theme.secondaryText))
                    }
                }
                .padding(.top, 12)
                .opacity(appeared ? 1 : 0)

                Spacer(minLength: 32)

                buttons
                    .opacity(appeared ? 1 : 0)
                    .offset(y: appeared ? 0 : 24)

                Text("No ads. No tracking. Just blocks.")
                    .font(.system(size: 12, weight: .medium))
                    .foregroundStyle(Color(theme.secondaryText).opacity(0.8))
                    .padding(.top, 22)
                    .padding(.bottom, 8)
            }
            .padding(.horizontal, 28)
            .frame(maxWidth: 460)
            .frame(maxWidth: .infinity)
    }

    @ViewBuilder private var buttons: some View {
        VStack(spacing: 12) {
            if confirmingNewGame {
                VStack(spacing: 12) {
                    Text("Your game in progress will end.")
                        .font(.system(size: 16, weight: .semibold))
                        .foregroundStyle(Color(theme.primaryText))
                    HStack(spacing: 12) {
                        GameButton(title: "Keep it", style: .outlined(theme.secondaryText)) {
                            withAnimation(.spring(response: 0.3, dampingFraction: 0.85)) { confirmingNewGame = false }
                        }
                        GameButton(title: "Start over", style: .filled(theme.accent)) { leave(then: onNewGame) }
                    }
                }
                .padding(16)
                .background(Color(theme.accent).opacity(0.12), in: .rect(cornerRadius: 18))
                .transition(.scale(scale: 0.95).combined(with: .opacity))
            } else if let score = resumableScore {
                GameButton(title: "Continue  ·  \(score.formatted())", style: .filled(theme.accent)) {
                    leave(then: onContinue)
                }
                .accessibilityIdentifier("continue")
                GameButton(title: "New game", style: .outlined(theme.accent)) {
                    withAnimation(.spring(response: 0.3, dampingFraction: 0.85)) { confirmingNewGame = true }
                }
                .transition(.opacity)
            } else {
                GameButton(title: "Play", style: .filled(theme.accent)) { leave(then: onNewGame) }
                    .accessibilityIdentifier("play")
            }

            GameButton(title: "Settings", style: .outlined(theme.secondaryText), action: onSettings)
        }
    }

    /// Zooms the menu away, then hands over to the game.
    private func leave(then action: @escaping () -> Void) {
        withAnimation(.easeIn(duration: 0.22)) {
            leaving = true
        } completion: {
            action()
        }
    }
}

/// The logo mark, matching the app icon: a staircase of blocks with the top-right
/// one bursting off. The blocks drop in, then the loose block bobs gently.
struct LogoMark: View {
    let theme: Theme
    let animate: Bool

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var bob = false

    /// Positions in the icon's 1024-point space (centre x, centre y, side, angle, color group).
    private struct Piece { let x, y, side, angle: CGFloat; let group: Int; let loose: Bool }
    private static let pieces: [Piece] = {
        let cell: CGFloat = 232, gap: CGFloat = 28
        let origin = (1024 - (3 * cell + 2 * gap)) / 2
        func c(_ r: Int, _ col: Int) -> (CGFloat, CGFloat) {
            (origin + CGFloat(col) * (cell + gap) + cell / 2, origin + CGFloat(r) * (cell + gap) + cell / 2)
        }
        func grid(_ r: Int, _ col: Int, _ g: Int) -> Piece {
            let p = c(r, col); return Piece(x: p.0, y: p.1, side: cell, angle: 0, group: g, loose: false)
        }
        let burst = c(0, 2), a = c(0, 1), b = c(1, 2)
        return [
            grid(2, 0, 5), grid(2, 1, 2), grid(2, 2, 0), grid(1, 0, 1), grid(1, 1, 4), grid(0, 0, 0),
            Piece(x: a.0 + 18, y: a.1 - 6, side: 70, angle: -22, group: 3, loose: true),
            Piece(x: b.0 + 30, y: b.1 + 4, side: 54, angle: 28, group: 3, loose: true),
            Piece(x: burst.0 + 40, y: burst.1 - 40, side: cell * 0.9, angle: 14, group: 3, loose: true),
        ]
    }()

    var body: some View {
        GeometryReader { geo in
            let s = min(geo.size.width, geo.size.height) / 1024
            ZStack(alignment: .topLeading) {
                ForEach(Array(Self.pieces.enumerated()), id: \.offset) { i, p in
                    RoundedRectangle(cornerRadius: p.side * 0.18 * s, style: .continuous)
                        .fill(Color(theme.color(forGroup: p.group)))
                        .frame(width: p.side * s, height: p.side * s)
                        .rotationEffect(.degrees(p.angle + (p.loose && bob ? 6 : 0)))
                        .scaleEffect(animate ? 1 : 0.4)
                        .opacity(animate ? 1 : 0)
                        .position(x: p.x * s, y: (p.y + (p.loose && bob ? -18 : 0)) * s)
                        .animation(.spring(response: 0.5, dampingFraction: 0.62).delay(Double(i) * 0.05),
                                   value: animate)
                }
            }
        }
        .onChange(of: animate) { _, on in
            guard on, !reduceMotion else { return }
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.6) {
                withAnimation(.easeInOut(duration: 1.6).repeatForever(autoreverses: true)) { bob = true }
            }
        }
    }
}
