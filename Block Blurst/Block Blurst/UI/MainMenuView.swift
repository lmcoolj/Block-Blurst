//
//  MainMenuView.swift
//  Block Blurst
//
//  The title screen: the logo, the game selector, your best score, and a way into the
//  selected game.
//  Shown at launch and from the home button. Covers the game scene, which
//  keeps the current game paused underneath.
//

import SwiftUI

struct MainMenuView: View {
    @Bindable var settings: AppSettings
    /// Scores of saved games that can be picked up again, for the games that have one.
    let resumableScores: [GameKind: Int]
    let onContinue: () -> Void
    let onNewGame: () -> Void
    let onSettings: () -> Void

    @Environment(\.colorScheme) private var colorScheme
    @State private var appeared = false
    @State private var leaving = false
    @State private var confirmingNewGame = false

    private var selected: GameKind { settings.selectedGame }

    private var theme: Theme { Theme.forStyle(colorScheme == .dark ? .dark : .light) }

    var body: some View {
        ZStack {
            Color(theme.background).ignoresSafeArea()

            // Short windows (iPad multitasking) scroll instead of clipping.
            ViewThatFits(in: .vertical) {
                content
                ScrollView { content.padding(.vertical, 24) }.scrollBounceBehavior(.basedOnSize)
            }

            appearanceButton
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topTrailing)
                .padding(.trailing, 16)
                .padding(.top, 4)
                .opacity(appeared ? 1 : 0)
        }
        .scaleEffect(leaving ? 1.06 : 1)
        .opacity(leaving ? 0 : 1)
        .onAppear {
            withAnimation(.spring(response: 0.55, dampingFraction: 0.8)) { appeared = true }
        }
    }

    /// Switches between light and dark. Settings can also put it back to automatic.
    private var appearanceButton: some View {
        let dark = colorScheme == .dark
        return Button {
            Haptics.tick()
            settings.appearance = dark ? .light : .dark
        } label: {
            Image(systemName: dark ? "sun.max.fill" : "moon.fill")
                .font(.system(size: 18, weight: .bold))
                .foregroundStyle(Color(theme.secondaryText))
                .frame(width: 46, height: 46)
                .background(Color(theme.boardBackground), in: .rect(cornerRadius: 14))
        }
        .buttonStyle(PressScaleStyle())
        .accessibilityLabel(dark ? "Switch to light mode" : "Switch to dark mode")
    }

    var content: some View {
            VStack(spacing: 0) {
                Spacer(minLength: 24)

                LogoMark(theme: theme, animate: appeared)
                    .frame(width: 128, height: 128)
                    .accessibilityHidden(true)

                Text("Block Blurst")
                    .font(.system(size: 40, weight: .heavy))
                    .foregroundStyle(Color(theme.primaryText))
                    .padding(.top, 18)
                    .opacity(appeared ? 1 : 0)
                    .offset(y: appeared ? 0 : 12)

                Spacer(minLength: 20)

                HStack(spacing: 10) {
                    ForEach(GameKind.allCases, id: \.self) { kind in
                        GameCard(kind: kind, selected: kind == selected, theme: theme) {
                            guard kind != selected else { return }
                            Haptics.tick()
                            withAnimation(.spring(response: 0.3, dampingFraction: 0.8)) {
                                settings.selectedGame = kind
                                confirmingNewGame = false
                            }
                        }
                    }
                }
                .opacity(appeared ? 1 : 0)
                .offset(y: appeared ? 0 : 18)

                VStack(spacing: 10) {
                    Text(selected.tagline)
                        .font(.system(size: 16, weight: .semibold))
                        .foregroundStyle(Color(theme.secondaryText))
                    if settings.best(for: selected) > 0 {
                        Text("BEST  \(settings.best(for: selected).formatted())")
                            .font(.system(size: 15, weight: .bold).monospacedDigit())
                            .kerning(1.2)
                            .foregroundStyle(Color(theme.secondaryText))
                            .padding(.horizontal, 14)
                            .padding(.vertical, 7)
                            .background(Color(theme.boardBackground), in: .rect(cornerRadius: 10))
                    }
                }
                .frame(minHeight: 58, alignment: .top)
                .padding(.top, 18)
                .opacity(appeared ? 1 : 0)

                Spacer(minLength: 18)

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
            } else if let score = resumableScores[selected] {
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

/// One game in the selector: a little picture of it and its name.
private struct GameCard: View {
    let kind: GameKind
    let selected: Bool
    let theme: Theme
    let action: () -> Void

    /// Tiny drawings, digits are palette colors.
    private static let pictures: [GameKind: [String]] = [
        .blurst: ["33....", "3..22.", "...22.", "0.....", "00.111", "55555."],
        .drop: ["..4...", ".444..", "......", "0....5", "00.3.5", "0.3355"],
    ]

    var body: some View {
        Button(action: action) {
            VStack(spacing: 9) {
                picture
                    .aspectRatio(1, contentMode: .fit)
                    .clipShape(.rect(cornerRadius: 9))
                Text(kind.title)
                    .font(.system(size: 14, weight: .bold))
                    .foregroundStyle(Color(selected ? theme.primaryText : theme.secondaryText))
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
            }
            .padding(10)
            .frame(maxWidth: .infinity)
            .background(Color(theme.boardBackground), in: .rect(cornerRadius: 18))
            .overlay {
                RoundedRectangle(cornerRadius: 18)
                    .strokeBorder(Color(theme.accent), lineWidth: selected ? 3 : 0)
            }
            .scaleEffect(selected ? 1 : 0.95)
        }
        .buttonStyle(PressScaleStyle())
        .accessibilityLabel(kind.title)
        .accessibilityIdentifier("game-\(kind.rawValue)")
        .accessibilityAddTraits(selected ? .isSelected : [])
    }

    @ViewBuilder private var picture: some View {
        if kind == .sand { sandPicture } else { blockPicture }
    }

    private var blockPicture: some View {
        Grid(horizontalSpacing: 2, verticalSpacing: 2) {
            ForEach(0..<6, id: \.self) { r in
                GridRow {
                    ForEach(0..<6, id: \.self) { c in
                        let ch = Array(Self.pictures[kind]![r])[c]
                        RoundedRectangle(cornerRadius: 2.5)
                            .fill(Color(ch == "." ? theme.emptyCell : theme.color(forGroup: Int(String(ch)) ?? 0)))
                    }
                }
            }
        }
    }

    /// Dunes of grains under a falling piece.
    private var sandPicture: some View {
        Canvas { context, size in
            context.fill(Path(CGRect(origin: .zero, size: size)), with: .color(Color(theme.emptyCell)))
            let n = 30, g = size.width / CGFloat(n)
            func fill(_ x: Int, _ y: Int, _ color: Int) {
                let shade = (x * 7 + y * 13) % 5 == 0 ? 0.82 : 1.0
                context.fill(Path(CGRect(x: CGFloat(x) * g, y: CGFloat(y) * g, width: g + 0.3, height: g + 0.3)),
                             with: .color(Color(theme.pieceColors[color]).opacity(shade)))
            }
            for x in 0..<n {
                let t = Double(x) / Double(n)
                let pink = Int(5 + 3 * sin(t * 5)), orange = Int(5 + 3 * cos(t * 6)), teal = Int(3 + 3 * sin(t * 7 + 2))
                for k in 0..<(pink + orange + teal) {
                    fill(x, n - 1 - k, k < pink ? 3 : k < pink + orange ? 2 : 0)
                }
            }
            for (sx, sy) in [(9, 3), (9, 8), (14, 8), (19, 8)] {
                for y in 0..<5 { for x in 0..<5 { fill(sx + x, sy + y, 5) } }
            }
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
