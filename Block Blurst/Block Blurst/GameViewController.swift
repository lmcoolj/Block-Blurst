//
//  GameViewController.swift
//  Block Blurst
//
//  Hosts the SpriteKit game scene and the SwiftUI overlays (game over,
//  settings), and keeps the game saved: after every move, and again when the
//  app goes to the background.
//

import UIKit
import SpriteKit
import SwiftUI

final class GameViewController: UIViewController {
    private var scene: GameScene?
    private var gameOverHost: UIViewController?
    private var settingsHost: UIViewController?
    private let settingsButton = UIButton(type: .system)

    private let settings = AppSettings()
    private let store = SaveStore.standard
    /// Writes happen off the main thread, one at a time, in order.
    private let saveQueue = DispatchQueue(label: "BlockBlurst.save", qos: .utility)
    /// Best score before the current game began (for "New best score").
    private var bestBeforeGame = 0

    override func viewDidLoad() {
        super.viewDidLoad()
        guard let skView = view as? SKView else { return }
        skView.ignoresSiblingOrder = true
        skView.isMultipleTouchEnabled = false
        #if DEBUG
        skView.showsFPS = true
        #endif

        Theme.current = Theme.forStyle(traitCollection.userInterfaceStyle)
        registerForTraitChanges([UITraitUserInterfaceStyle.self]) { (self: Self, _: UITraitCollection) in
            self.appearanceDidChange()
        }

        setUpSettingsButton()

        let center = NotificationCenter.default
        center.addObserver(self, selector: #selector(saveImmediately),
                           name: UIApplication.didEnterBackgroundNotification, object: nil)
        center.addObserver(self, selector: #selector(saveImmediately),
                           name: UIApplication.willResignActiveNotification, object: nil)
        center.addObserver(self, selector: #selector(saveImmediately),
                           name: UIApplication.willTerminateNotification, object: nil)
    }

    override func viewDidLayoutSubviews() {
        super.viewDidLayoutSubviews()
        guard let skView = view as? SKView, view.bounds.width > 0 else { return }
        if scene == nil {
            let scene = GameScene(size: view.bounds.size, game: initialGame())
            scene.bestScore = settings.bestScore
            scene.onGameChanged = { [weak self] game in self?.gameDidChange(game) }
            scene.onGameOver = { [weak self] game in self?.showGameOver(for: game, animated: true) }
            self.scene = scene
            #if DEBUG
            if ProcessInfo.processInfo.arguments.contains("-slowmo") { scene.speed = 0.1 }
            #endif
            skView.presentScene(scene)
            if scene.game.isOver { showGameOver(for: scene.game, animated: false) }
        }
        scene?.safeInsets = view.safeAreaInsets
    }

    // MARK: Games

    /// The saved game if there is one, otherwise a fresh game.
    private func initialGame() -> Game {
        #if DEBUG
        if let scenario = DebugScenario.fromLaunchArguments() {
            DebugScenario.consumed = true
            bestBeforeGame = settings.bestScore
            return scenario.game
        }
        #endif
        if let saved = store.load() {
            bestBeforeGame = saved.bestBeforeGame
            return saved.game
        }
        return freshGame()
    }

    private func freshGame() -> Game {
        bestBeforeGame = settings.bestScore
        return Game(seed: SeededRNG.randomSeed(), startMode: settings.startMode)
    }

    private func startNewGame() {
        dismissGameOver()
        scene?.show(freshGame())   // triggers gameDidChange → saved
    }

    private func gameDidChange(_ game: Game) {
        settings.record(score: game.score)
        scene?.bestScore = settings.bestScore
        save(game)
    }

    // MARK: Saving

    private func save(_ game: Game) {
        let saved = SavedGame(game: game, bestBeforeGame: bestBeforeGame)
        let store = store
        saveQueue.async {
            do { try store.save(saved) } catch {
                #if DEBUG
                print("Save failed: \(error)")
                #endif
            }
        }
    }

    /// Saves now and waits for the write to finish (the app may be suspended next).
    @objc private func saveImmediately() {
        guard let game = scene?.game else { return }
        save(game)
        saveQueue.sync {}
    }

    // MARK: Game over

    private func showGameOver(for game: Game, animated: Bool) {
        guard gameOverHost == nil else { return }
        settings.record(score: game.score)
        scene?.bestScore = settings.bestScore

        let card = GameOverView(score: game.score, best: settings.bestScore,
                                isNewBest: game.score > bestBeforeGame && game.score > 0,
                                onPlayAgain: { [weak self] in self?.startNewGame() })
        let host = UIHostingController(rootView: card)
        host.view.backgroundColor = .clear
        addChild(host)
        host.view.frame = view.bounds
        host.view.autoresizingMask = [.flexibleWidth, .flexibleHeight]
        view.addSubview(host.view)
        host.didMove(toParent: self)
        gameOverHost = host
    }

    private func dismissGameOver() {
        guard let host = gameOverHost else { return }
        gameOverHost = nil
        host.view.isUserInteractionEnabled = false   // don't swallow taps while fading out
        UIView.animate(withDuration: 0.15, animations: { host.view.alpha = 0 }) { _ in
            host.willMove(toParent: nil)
            host.view.removeFromSuperview()
            host.removeFromParent()
        }
    }

    // MARK: Settings

    private func setUpSettingsButton() {
        var config = UIButton.Configuration.plain()
        config.image = UIImage(systemName: "gearshape",
                               withConfiguration: UIImage.SymbolConfiguration(pointSize: 20, weight: .medium))
        config.contentInsets = NSDirectionalEdgeInsets(top: 10, leading: 10, bottom: 10, trailing: 10)
        settingsButton.configuration = config
        settingsButton.tintColor = Theme.current.secondaryText
        settingsButton.accessibilityLabel = "Settings"
        settingsButton.addTarget(self, action: #selector(openSettings), for: .touchUpInside)
        settingsButton.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(settingsButton)
        NSLayoutConstraint.activate([
            settingsButton.topAnchor.constraint(equalTo: view.safeAreaLayoutGuide.topAnchor, constant: 2),
            settingsButton.trailingAnchor.constraint(equalTo: view.safeAreaLayoutGuide.trailingAnchor, constant: -8),
        ])
    }

    @objc private func openSettings() {
        guard settingsHost == nil else { return }
        scene?.isUserInteractionEnabled = false
        let inProgress = (scene?.game).map { !$0.isOver && $0.stats.piecesPlaced > 0 } ?? false
        let panel = SettingsView(
            settings: settings,
            gameInProgress: inProgress,
            onNewGame: { [weak self] in
                self?.closeSettings()
                self?.startNewGame()
            },
            onResetBest: { [weak self] in
                guard let self else { return }
                self.settings.resetBestScore()
                self.bestBeforeGame = 0
                self.scene?.bestScore = 0
            },
            onClose: { [weak self] in self?.closeSettings() })
        let host = UIHostingController(rootView: panel)
        host.view.backgroundColor = .clear
        addChild(host)
        host.view.frame = view.bounds
        host.view.autoresizingMask = [.flexibleWidth, .flexibleHeight]
        view.addSubview(host.view)
        host.didMove(toParent: self)
        settingsHost = host
    }

    private func closeSettings() {
        guard let host = settingsHost else { return }
        settingsHost = nil
        scene?.isUserInteractionEnabled = true
        host.willMove(toParent: nil)
        host.view.removeFromSuperview()
        host.removeFromParent()
    }

    // MARK: Appearance

    /// Light/dark mode follows the system setting.
    private func appearanceDidChange() {
        Theme.current = Theme.forStyle(traitCollection.userInterfaceStyle)
        view.backgroundColor = Theme.current.background
        settingsButton.tintColor = Theme.current.secondaryText
        scene?.themeDidChange()
    }

    override var supportedInterfaceOrientations: UIInterfaceOrientationMask { .portrait }
    override var prefersStatusBarHidden: Bool { true }
}
