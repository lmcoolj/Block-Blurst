//
//  SettingsView.swift
//  Block Blurst
//
//  Settings as a panel in the game's own style: Dusk colors, block-shaped
//  controls and in-panel confirmations instead of the stock iOS form.
//

import SwiftUI

struct SettingsView: View {
    @Bindable var settings: AppSettings
    /// The game the panel was opened for: its own options show, and New game / Reset best act on it.
    var game: GameKind = .blurst
    /// True while a game with at least one move is in progress (starting over would lose it).
    let gameInProgress: Bool
    let onNewGame: () -> Void
    let onResetBest: () -> Void
    /// Called after the panel has animated away.
    let onClose: () -> Void

    private enum Confirmation { case newGame, resetBest }

    @Environment(\.colorScheme) private var colorScheme
    @State private var appeared = false
    /// How far the panel is being dragged down (swipe down to close).
    @State private var dragDown: CGFloat = 0
    @State private var confirming: Confirmation?

    private var theme: Theme { Theme.forStyle(colorScheme == .dark ? .dark : .light) }

    var body: some View {
        ZStack(alignment: .bottom) {
            Color.black.opacity(appeared ? 0.35 * max(0, 1 - dragDown / 500) : 0)
                .ignoresSafeArea()
                .onTapGesture { close() }
                .accessibilityHidden(true)

            // On very small screens the options scroll, but the title bar stays put, so
            // swiping it down always closes the panel.
            ViewThatFits(in: .vertical) {
                panel
                VStack(spacing: 0) {
                    titleBar
                    ScrollView { options.padding(.top, 16) }.scrollBounceBehavior(.basedOnSize)
                }
                .frame(maxWidth: 520)
                .background(panelBackground)
                .padding(.top, 8)
            }
            .offset(y: appeared ? dragDown : 1200)
            .gesture(swipeDownToClose)
        }
        .onAppear {
            withAnimation(.spring(response: 0.35, dampingFraction: 0.86)) { appeared = true }
        }
    }

    /// Drag the panel down to close it; let go early and it springs back. Controls inside
    /// the panel (like the sensitivity slider) keep their own drags.
    private var swipeDownToClose: some Gesture {
        DragGesture(minimumDistance: 12, coordinateSpace: .global)
            .onChanged(pull)
            .onEnded(endPull)
    }

    private func pull(_ value: DragGesture.Value) {
        let y = value.translation.height
        // Follows the finger downwards; resists being pulled up.
        dragDown = y > 0 ? y : -sqrt(-y) * 2
    }

    private func endPull(_ value: DragGesture.Value) {
        if value.translation.height > 110 || value.predictedEndTranslation.height > 260 {
            Haptics.tick()
            close()
        } else {
            withAnimation(.spring(response: 0.3, dampingFraction: 0.8)) { dragDown = 0 }
        }
    }

    var panel: some View {
        VStack(spacing: 16) {
            titleBar
            options
        }
        .frame(maxWidth: 520)
        .background(panelBackground)
    }

    private var panelBackground: some View {
        UnevenRoundedRectangle(topLeadingRadius: 30, topTrailingRadius: 30)
            .fill(Color(theme.card))
            .ignoresSafeArea(edges: .bottom)
    }

    private var titleBar: some View {
        VStack(spacing: 8) {
            Capsule()
                .fill(Color(theme.emptyCell))
                .frame(width: 40, height: 5)
                .accessibilityHidden(true)
            header
        }
        .padding(.horizontal, 22)
        .padding(.top, 10)
        .contentShape(Rectangle())
    }

    private var options: some View {
        VStack(alignment: .leading, spacing: 16) {
            if game == .blurst {
                VStack(alignment: .leading, spacing: 10) {
                    sectionLabel("Starting board")
                    HStack(spacing: 12) {
                        StartTile(mode: .empty, title: "Empty", selected: settings.startMode == .empty, theme: theme) {
                            settings.startMode = .empty
                        }
                        StartTile(mode: .partlyFilled, title: "Partly filled",
                                  selected: settings.startMode == .partlyFilled, theme: theme) {
                            settings.startMode = .partlyFilled
                        }
                    }
                    Text("Applies to your next game.")
                        .font(.system(size: 13, weight: .medium))
                        .foregroundStyle(Color(theme.secondaryText))
                }
            }

            if game == .blurst, UIDevice.current.userInterfaceIdiom == .pad {
                VStack(alignment: .leading, spacing: 10) {
                    sectionLabel("Layout")
                    HStack(spacing: 12) {
                        ForEach(BoardLayout.allCases, id: \.self) { layout in
                            LayoutTile(layout: layout, selected: settings.boardLayout == layout, theme: theme) {
                                withAnimation(.spring(response: 0.3, dampingFraction: 0.8)) {
                                    settings.boardLayout = layout
                                }
                            }
                        }
                    }
                }
            }

            SensitivityRow(step: $settings.dragSensitivity, maxStep: AppSettings.maxDragSensitivity,
                           multiplier: settings.dragMultiplier, theme: theme,
                           onPull: pull, onPullEnded: endPull)

            AppearanceRow(appearance: $settings.appearance, theme: theme)

            VStack(spacing: 12) {
                switchRow("Sound", "Chimes, thuds and whooshes", $settings.soundEnabled)
                if game == .drop {
                    switchRow("Music", "Plays in silent mode too", $settings.musicEnabled)
                }
                switchRow("Haptics", "Taps when you place and clear", $settings.hapticsEnabled)
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 13)
            .background(Color(theme.boardBackground), in: .rect(cornerRadius: 18))

            if let confirming {
                confirmStrip(confirming)
                    .transition(.scale(scale: 0.95).combined(with: .opacity))
            } else {
                HStack(spacing: 12) {
                    GameButton(title: "New game", style: .filled(theme.accent)) {
                        if gameInProgress { setConfirming(.newGame) } else { onNewGame() }
                    }
                    GameButton(title: "Reset best", style: .outlined(theme.pieceColors[3])) {
                        setConfirming(.resetBest)
                    }
                    .opacity(settings.best(for: game) == 0 ? 0.4 : 1)
                    .disabled(settings.best(for: game) == 0)
                }
                .transition(.opacity)
            }

            Text("No ads, no accounts, no tracking. Your games stay on this iPhone.")
                .font(.system(size: 12, weight: .medium))
                .foregroundStyle(Color(theme.secondaryText))
                .frame(maxWidth: .infinity)
                .multilineTextAlignment(.center)
        }
        .padding(.horizontal, 22)
        .padding(.bottom, 12)
    }

    private func switchRow(_ title: String, _ detail: String, _ isOn: Binding<Bool>) -> some View {
        Toggle(isOn: isOn) {
            VStack(alignment: .leading, spacing: 1) {
                Text(title)
                    .font(.system(size: 17, weight: .bold))
                    .foregroundStyle(Color(theme.primaryText))
                Text(detail)
                    .font(.system(size: 13, weight: .medium))
                    .foregroundStyle(Color(theme.secondaryText))
            }
        }
        .toggleStyle(BlockToggleStyle(theme: theme))
    }

    private var header: some View {
        HStack {
            Text("Settings")
                .font(.system(size: 28, weight: .heavy))
                .foregroundStyle(Color(theme.primaryText))
            Spacer()
            Button(action: close) {
                Image(systemName: "xmark")
                    .font(.system(size: 15, weight: .bold))
                    .foregroundStyle(Color(theme.secondaryText))
                    .frame(width: 36, height: 36)
                    .background(Color(theme.boardBackground), in: .rect(cornerRadius: 11))
            }
            .accessibilityLabel("Close")
        }
    }

    private func sectionLabel(_ text: String) -> some View {
        Text(text)
            .font(.system(size: 13, weight: .bold))
            .textCase(.uppercase)
            .kerning(1.2)
            .foregroundStyle(Color(theme.secondaryText))
    }

    private func confirmStrip(_ kind: Confirmation) -> some View {
        let isReset = kind == .resetBest
        let tint = isReset ? theme.pieceColors[3] : theme.accent
        return VStack(spacing: 12) {
            Text(isReset ? "Reset your \(game.title) best of \(settings.best(for: game).formatted()) to zero?"
                         : "End this game and start a new one?")
                .font(.system(size: 16, weight: .semibold))
                .foregroundStyle(Color(theme.primaryText))
                .multilineTextAlignment(.center)
            HStack(spacing: 12) {
                GameButton(title: isReset ? "Keep it" : "Keep playing", style: .outlined(theme.secondaryText)) {
                    setConfirming(nil)
                }
                GameButton(title: isReset ? "Reset" : "Start over", style: .filled(tint)) {
                    if isReset {
                        onResetBest()
                        setConfirming(nil)
                    } else {
                        onNewGame()
                    }
                }
            }
        }
        .padding(16)
        .frame(maxWidth: .infinity)
        .background(Color(tint).opacity(0.12), in: .rect(cornerRadius: 18))
    }

    private func setConfirming(_ value: Confirmation?) {
        withAnimation(.spring(response: 0.3, dampingFraction: 0.85)) { confirming = value }
    }

    private func close() {
        withAnimation(.easeIn(duration: 0.2)) {
            appeared = false
        } completion: {
            onClose()
        }
    }
}

// MARK: - Pieces of the panel

/// A tappable mini board showing what the starting board looks like.
private struct StartTile: View {
    let mode: StartMode
    let title: String
    let selected: Bool
    let theme: Theme
    let action: () -> Void

    /// A fixed, hand-drawn preview (digits are piece color groups).
    private static let partlyFilledPreview = [
        "33......", "3....11.", "........", "..44....",
        "..4...2.", ".....22.", "0.......", "00...5..",
    ]

    var body: some View {
        Button(action: action) {
            VStack(spacing: 8) {
                preview.frame(height: 84)
                Text(title)
                    .font(.system(size: 15, weight: .bold))
                    .foregroundStyle(Color(selected ? theme.primaryText : theme.secondaryText))
            }
            .padding(12)
            .frame(maxWidth: .infinity)
            .background(Color(theme.boardBackground), in: .rect(cornerRadius: 18))
            .overlay {
                RoundedRectangle(cornerRadius: 18)
                    .strokeBorder(Color(theme.accent), lineWidth: selected ? 3 : 0)
            }
            .overlay(alignment: .topTrailing) {
                if selected {
                    Image(systemName: "checkmark")
                        .font(.system(size: 11, weight: .heavy))
                        .foregroundStyle(.white)
                        .frame(width: 22, height: 22)
                        .background(Color(theme.accent), in: .rect(cornerRadius: 7))
                        .offset(x: 6, y: -6)
                }
            }
        }
        .buttonStyle(PressScaleStyle())
        .accessibilityLabel("\(title) starting board")
        .accessibilityAddTraits(selected ? .isSelected : [])
    }

    private var preview: some View {
        let rows = mode == .partlyFilled ? Self.partlyFilledPreview : Array(repeating: "........", count: 8)
        return Grid(horizontalSpacing: 2, verticalSpacing: 2) {
            ForEach(0..<8, id: \.self) { r in
                GridRow {
                    ForEach(0..<8, id: \.self) { c in
                        let ch = Array(rows[r])[c]
                        RoundedRectangle(cornerRadius: 2.5)
                            .fill(Color(ch == "." ? theme.emptyCell
                                                  : theme.color(forGroup: Int(String(ch)) ?? 0)))
                            .aspectRatio(1, contentMode: .fit)
                    }
                }
            }
        }
        .padding(2)
    }
}

/// A tappable sketch of a board layout (iPad only).
private struct LayoutTile: View {
    let layout: BoardLayout
    let selected: Bool
    let theme: Theme
    let action: () -> Void

    private var title: String {
        switch layout {
        case .automatic: "Automatic"
        case .stacked: "Stacked"
        case .sideBySide: "Side by side"
        }
    }

    var body: some View {
        Button(action: action) {
            VStack(spacing: 8) {
                sketch.frame(height: 58)
                Text(title)
                    .font(.system(size: 14, weight: .bold))
                    .foregroundStyle(Color(selected ? theme.primaryText : theme.secondaryText))
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
            }
            .padding(12)
            .frame(maxWidth: .infinity)
            .background(Color(theme.boardBackground), in: .rect(cornerRadius: 18))
            .overlay {
                RoundedRectangle(cornerRadius: 18)
                    .strokeBorder(Color(theme.accent), lineWidth: selected ? 3 : 0)
            }
        }
        .buttonStyle(PressScaleStyle())
        .accessibilityLabel("\(title) layout")
        .accessibilityAddTraits(selected ? .isSelected : [])
    }

    private func board(_ side: CGFloat) -> some View {
        RoundedRectangle(cornerRadius: 5).fill(Color(theme.emptyCell)).frame(width: side, height: side)
    }

    private func pieces(vertical: Bool) -> some View {
        let dot = RoundedRectangle(cornerRadius: 2.5)
        let colors = [theme.pieceColors[0], theme.pieceColors[2], theme.pieceColors[4]]
        return Group {
            if vertical {
                VStack(spacing: 4) { ForEach(0..<3) { dot.fill(Color(colors[$0])).frame(width: 9, height: 9) } }
            } else {
                HStack(spacing: 5) { ForEach(0..<3) { dot.fill(Color(colors[$0])).frame(width: 9, height: 9) } }
            }
        }
    }

    @ViewBuilder private var sketch: some View {
        switch layout {
        case .stacked:
            VStack(spacing: 5) { board(38); pieces(vertical: false) }
        case .sideBySide:
            HStack(spacing: 6) { board(44); pieces(vertical: true) }
        case .automatic:
            HStack(spacing: 8) {
                VStack(spacing: 3) { board(26); pieces(vertical: false).scaleEffect(0.7) }
                Image(systemName: "arrow.left.arrow.right")
                    .font(.system(size: 11, weight: .bold))
                    .foregroundStyle(Color(theme.secondaryText))
                HStack(spacing: 3) { board(30); pieces(vertical: true).scaleEffect(0.7) }
            }
        }
    }
}

/// Drag sensitivity as a row of blocks that grow from left to right; tap one to pick it.
private struct SensitivityRow: View {
    @Binding var step: Int
    @State private var scrubbing = false
    let maxStep: Int
    let multiplier: Double
    let theme: Theme
    /// A vertical drag that starts here moves the whole panel instead.
    let onPull: (DragGesture.Value) -> Void
    let onPullEnded: (DragGesture.Value) -> Void

    private enum Direction { case sideways, vertical }
    /// Nil until the finger has moved far enough to tell.
    @State private var direction: Direction?

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .firstTextBaseline) {
                VStack(alignment: .leading, spacing: 2) {
                    Text("Drag sensitivity")
                        .font(.system(size: 17, weight: .bold))
                        .foregroundStyle(Color(theme.primaryText))
                    Text(step == 0 ? "Pieces follow your finger" : "Pieces travel further than your finger")
                        .font(.system(size: 13, weight: .medium))
                        .foregroundStyle(Color(theme.secondaryText))
                        .contentTransition(.opacity)
                }
                Spacer()
                Text(multiplier.formatted(.number.precision(.fractionLength(0...2))) + "×")
                    .font(.system(size: 17, weight: .heavy).monospacedDigit())
                    .foregroundStyle(Color(theme.accent))
                    .contentTransition(.numericText())
            }
            // Tap a block, or slide a finger along the row to scrub through the steps.
            GeometryReader { geo in
                HStack(alignment: .bottom, spacing: 8) {
                    ForEach(0...maxStep, id: \.self) { i in
                        RoundedRectangle(cornerRadius: 7)
                            .fill(Color(i <= step ? theme.accent : theme.emptyCell))
                            .frame(height: 18 + CGFloat(i) * 7)
                            .frame(maxWidth: .infinity, minHeight: 46, alignment: .bottom)
                            .scaleEffect(i == step && scrubbing ? 1.08 : 1, anchor: .bottom)
                    }
                }
                .contentShape(Rectangle())
                .gesture(
                    DragGesture(minimumDistance: 0, coordinateSpace: .global)
                        .onChanged { value in
                            let move = value.translation
                            if move == .zero { direction = nil }
                            if direction == nil, hypot(move.width, move.height) > 8 {
                                direction = abs(move.width) > abs(move.height) ? .sideways : .vertical
                            }
                            switch direction {
                            case .sideways:
                                scrubbing = true
                                pick(value.location.x, in: geo.frame(in: .global))
                            case .vertical: onPull(value)
                            case nil: break
                            }
                        }
                        .onEnded { value in
                            if direction == .vertical {
                                onPullEnded(value)
                            } else {
                                pick(value.location.x, in: geo.frame(in: .global))
                            }
                            direction = nil
                            withAnimation(.spring(response: 0.25, dampingFraction: 0.75)) { scrubbing = false }
                        }
                )
            }
            .frame(height: 46)
            .accessibilityElement()
            .accessibilityLabel("Drag sensitivity")
            .accessibilityValue(multiplier.formatted(.number.precision(.fractionLength(0...2))) + " times")
            .accessibilityAdjustableAction { direction in
                switch direction {
                case .increment: step = min(maxStep, step + 1)
                case .decrement: step = max(0, step - 1)
                @unknown default: break
                }
            }
        }
        .padding(16)
        .background(Color(theme.boardBackground), in: .rect(cornerRadius: 18))
    }
}

extension SensitivityRow {
    private func pick(_ x: CGFloat, in frame: CGRect) {
        let i = min(maxStep, max(0, Int((x - frame.minX) / max(1, frame.width) * CGFloat(maxStep + 1))))
        guard i != step else { return }
        Haptics.tick()
        withAnimation(.spring(response: 0.25, dampingFraction: 0.75)) { step = i }
    }
}

/// Light, dark, or matching the device.
private struct AppearanceRow: View {
    @Binding var appearance: Appearance
    let theme: Theme

    private static let options: [(Appearance, String, String)] = [
        (.automatic, "Auto", "circle.lefthalf.filled"), (.light, "Light", "sun.max.fill"), (.dark, "Dark", "moon.fill"),
    ]

    var body: some View {
        HStack(spacing: 6) {
            ForEach(Self.options, id: \.0) { option, title, symbol in
                let selected = appearance == option
                Button {
                    Haptics.tick()
                    appearance = option
                } label: {
                    Label(title, systemImage: symbol)
                        .font(.system(size: 15, weight: .bold))
                        .foregroundStyle(selected ? .white : Color(theme.secondaryText))
                        .frame(maxWidth: .infinity, minHeight: 44)
                        .background(Color(selected ? theme.accent : theme.boardBackground), in: .rect(cornerRadius: 13))
                        .contentShape(Rectangle())
                }
                .buttonStyle(PressScaleStyle())
                .accessibilityLabel("\(title) appearance")
                .accessibilityAddTraits(selected ? .isSelected : [])
            }
        }
        .padding(5)
        .background(Color(theme.boardBackground), in: .rect(cornerRadius: 18))
    }
}

/// On/off switch with a block for a knob.
private struct BlockToggleStyle: ToggleStyle {
    let theme: Theme

    func makeBody(configuration: Configuration) -> some View {
        Button {
            withAnimation(.spring(response: 0.25, dampingFraction: 0.75)) { configuration.isOn.toggle() }
        } label: {
            HStack {
                configuration.label
                Spacer()
                RoundedRectangle(cornerRadius: 12)
                    .fill(Color(configuration.isOn ? theme.accent : theme.emptyCell))
                    .frame(width: 58, height: 34)
                    .overlay(alignment: configuration.isOn ? .trailing : .leading) {
                        RoundedRectangle(cornerRadius: 8)
                            .fill(.white)
                            .frame(width: 26, height: 26)
                            .padding(4)
                    }
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityValue(configuration.isOn ? "On" : "Off")
        .accessibilityAddTraits(.isToggle)
    }
}

/// Chunky rounded button matching the game-over card.
struct GameButton: View {
    enum Style {
        case filled(UIColor)
        case outlined(UIColor)
    }

    let title: String
    let style: Style
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Text(title)
                .font(.system(size: 17, weight: .bold))
                .frame(maxWidth: .infinity)
                .padding(.vertical, 14)
                .foregroundStyle(foreground)
                .background(background)
        }
        .buttonStyle(PressScaleStyle())
    }

    private var foreground: Color {
        switch style {
        case .filled: .white
        case .outlined(let c): Color(c)
        }
    }

    @ViewBuilder private var background: some View {
        switch style {
        case .filled(let c):
            RoundedRectangle(cornerRadius: 14).fill(Color(c))
        case .outlined(let c):
            RoundedRectangle(cornerRadius: 14).strokeBorder(Color(c), lineWidth: 2.5)
        }
    }
}

/// Buttons squash slightly when pressed, like a block being placed.
struct PressScaleStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .contentShape(Rectangle())   // outlined buttons react across their whole area
            .scaleEffect(configuration.isPressed ? 0.95 : 1)
            .animation(.spring(response: 0.2, dampingFraction: 0.7), value: configuration.isPressed)
    }
}
