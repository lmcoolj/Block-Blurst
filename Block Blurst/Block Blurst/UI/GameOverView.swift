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

    var body: some View {
        ZStack {
            Color.black.opacity(appeared ? 0.28 : 0)
                .ignoresSafeArea()

            VStack(spacing: 18) {
                Text("Out of room")
                    .font(.system(size: 17, weight: .semibold))
                    .foregroundStyle(.secondary)
                    .textCase(.uppercase)
                    .kerning(1.5)

                Text(score, format: .number)
                    .font(.system(size: 64, weight: .bold).monospacedDigit())
                    .foregroundStyle(Color(Theme.current.primaryText))
                    .contentTransition(.numericText())

                Text(isNewBest ? "New best score" : "Best \(best.formatted())")
                    .font(.system(size: 17, weight: .medium))
                    .foregroundStyle(isNewBest ? Color(Theme.current.pieceColors[0]) : .secondary)

                Button(action: onPlayAgain) {
                    Text("Play again")
                        .font(.system(size: 19, weight: .semibold))
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 14)
                        .background(Color(Theme.current.primaryText), in: .rect(cornerRadius: 14))
                        .foregroundStyle(Color(Theme.current.background))
                }
                .padding(.top, 6)
                .accessibilityIdentifier("playAgain")
            }
            .padding(28)
            .frame(maxWidth: 320)
            .background(Color(Theme.current.background), in: .rect(cornerRadius: 24))
            .padding(32)
            .scaleEffect(appeared ? 1 : 0.92)
            .opacity(appeared ? 1 : 0)
        }
        .onAppear {
            withAnimation(.easeOut(duration: 0.22)) { appeared = true }
        }
    }
}
