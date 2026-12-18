//
//  SettingsView.swift
//  Block Blurst
//

import SwiftUI

struct SettingsView: View {
    @Bindable var settings: AppSettings
    /// True while a game with at least one move is in progress (starting over would lose it).
    let gameInProgress: Bool
    let onNewGame: () -> Void
    let onResetBest: () -> Void
    let onDone: () -> Void

    @State private var confirmNewGame = false
    @State private var confirmReset = false

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    Picker("Starting board", selection: $settings.startMode) {
                        Text("Empty").tag(StartMode.empty)
                        Text("Partly filled").tag(StartMode.partlyFilled)
                    }
                } footer: {
                    Text("Partly filled starts with a quarter of the board already scattered with blocks. Changes apply to your next game.")
                }

                Section {
                    Toggle("Haptics", isOn: $settings.hapticsEnabled)
                }

                Section {
                    Button("New game") {
                        if gameInProgress { confirmNewGame = true } else { onNewGame() }
                    }
                    .confirmationDialog("End this game and start a new one?", isPresented: $confirmNewGame,
                                        titleVisibility: .visible) {
                        Button("Start new game", role: .destructive, action: onNewGame)
                    }

                    Button("Reset best score", role: .destructive) { confirmReset = true }
                        .disabled(settings.bestScore == 0)
                        .confirmationDialog("Reset your best score of \(settings.bestScore.formatted()) to zero?",
                                            isPresented: $confirmReset, titleVisibility: .visible) {
                            Button("Reset best score", role: .destructive, action: onResetBest)
                        }
                } footer: {
                    Text("Block Blurst has no ads, no accounts and no tracking. Your games stay on this iPhone.")
                }
            }
            .navigationTitle("Settings")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done", action: onDone)
                }
            }
        }
        .tint(Color(Theme.current.accent))
    }
}
