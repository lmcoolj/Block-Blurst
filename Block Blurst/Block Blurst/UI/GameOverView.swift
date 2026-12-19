//
//  GameOverView.swift
//  Block Blurst
//
//  The end-of-game card: final score, best score, and a way to play again.
//  No continues, no rewards, no prompts.
//

import SwiftUI

struct GameOverView: View {
    var title = "Out of room"
    let score: Int
    let best: Int
    let isNewBest: Bool
    let onPlayAgain: () -> Void
    let onMenu: () -> Void

    @Environment(\.colorScheme) private var colorScheme
    @State private var appeared = false
    private var theme: Theme { Theme.forStyle(colorScheme == .dark ? .dark : .light) }

    var body: some View {
        ZStack {
            Color.black.opacity(appeared ? 0.35 : 0)
                .ignoresSafeArea()

            VStack(spacing: 18) {
                HStack(spacing: 5) {
                    ForEach(0..<5, id: \.self) { i in
                        RoundedRectangle(cornerRadius: 3.5)
                            .fill(Color(theme.pieceColors[i]))
                            .frame(width: 18, height: 18)
                            .rotationEffect(.degrees(Double(i - 2) * 6))
                    }
                }
                .accessibilityHidden(true)

                Text(title)
                    .font(.system(size: 26, weight: .heavy))
                    .foregroundStyle(Color(theme.primaryText))

                Text(score, format: .number)
                    .font(.system(size: 64, weight: .heavy).monospacedDigit())
                    .foregroundStyle(Color(theme.primaryText))
                    .minimumScaleFactor(0.5)
                    .lineLimit(1)
                    .contentTransition(.numericText())

                Text(isNewBest ? "New best score!" : "Best \(best.formatted())")
                    .font(.system(size: 15, weight: .bold))
                    .foregroundStyle(isNewBest ? .white : Color(theme.secondaryText))
                    .padding(.horizontal, 14)
                    .padding(.vertical, 7)
                    .background(Color(isNewBest ? theme.accent : theme.boardBackground), in: .rect(cornerRadius: 10))

                GameButton(title: "Play again", style: .filled(theme.accent), action: onPlayAgain)
                    .padding(.top, 6)
                .accessibilityIdentifier("playAgain")

                Button(action: onMenu) {
                    Text("Main menu")
                        .frame(maxWidth: .infinity, minHeight: 44)
                        .contentShape(Rectangle())
                }
                    .font(.system(size: 15, weight: .bold))
                    .foregroundStyle(Color(theme.secondaryText))
                    .padding(.top, -4)
            }
            .padding(28)
            .frame(maxWidth: 320)
            .background(Color(theme.card), in: .rect(cornerRadius: 30))
            .padding(32)
            .scaleEffect(appeared ? 1 : 0.92)
            .opacity(appeared ? 1 : 0)
        }
        .onAppear {
            withAnimation(.easeOut(duration: 0.22)) { appeared = true }
        }
    }
}
