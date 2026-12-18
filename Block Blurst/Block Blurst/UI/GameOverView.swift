//
//  GameOverView.swift
//  Block Blurst
//
//  The end-of-game card: final score, best score, and a way to play again.
//  No continues, no rewards, no prompts.
//

import SwiftUI

struct GameOverView: View {
    let score: Int
    let best: Int
    let isNewBest: Bool
    let onPlayAgain: () -> Void

    @State private var appeared = false
    private var theme: Theme { Theme.current }

    var body: some View {
        ZStack {
            Color.black.opacity(appeared ? 0.35 : 0)
                .ignoresSafeArea()

            VStack(spacing: 18) {
                Text("Out of room")
                    .font(.system(size: 17, weight: .semibold))
                    .foregroundStyle(Color(theme.secondaryText))
                    .textCase(.uppercase)
                    .kerning(1.5)

                Text(score, format: .number)
                    .font(.system(size: 64, weight: .bold).monospacedDigit())
                    .foregroundStyle(Color(theme.primaryText))
                    .contentTransition(.numericText())

                Text(isNewBest ? "New best score" : "Best \(best.formatted())")
                    .font(.system(size: 17, weight: .medium))
                    .foregroundStyle(Color(isNewBest ? theme.accent : theme.secondaryText))

                Button(action: onPlayAgain) {
                    Text("Play again")
                        .font(.system(size: 19, weight: .semibold))
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 14)
                        .background(Color(theme.accent), in: .rect(cornerRadius: 14))
                        .foregroundStyle(.white)
                }
                .padding(.top, 6)
                .accessibilityIdentifier("playAgain")
            }
            .padding(28)
            .frame(maxWidth: 320)
            .background(Color(theme.card), in: .rect(cornerRadius: 24))
            .padding(32)
            .scaleEffect(appeared ? 1 : 0.92)
            .opacity(appeared ? 1 : 0)
        }
        .onAppear {
            withAnimation(.easeOut(duration: 0.22)) { appeared = true }
        }
    }
}
