//
//  GameViewController.swift
//  Block Blurst
//
//  Hosts the SpriteKit game scene and the SwiftUI overlays (game over).
//

import UIKit
import SpriteKit
import SwiftUI

final class GameViewController: UIViewController {
    private var scene: GameScene?
    private var gameOverHost: UIViewController?

    /// Best score. Kept in memory for now; saved to disk in Phase 5.
    private var bestScore = 0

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
    }

    /// Light/dark mode follows the system setting.
    private func appearanceDidChange() {
        Theme.current = Theme.forStyle(traitCollection.userInterfaceStyle)
        view.backgroundColor = Theme.current.background
        scene?.themeDidChange()
    }

    override func viewDidLayoutSubviews() {
        super.viewDidLayoutSubviews()
        guard let skView = view as? SKView, view.bounds.width > 0 else { return }
        if scene == nil {
            let scene = GameScene(size: view.bounds.size, game: newGame())
            scene.bestScore = bestScore
            scene.onGameOver = { [weak self] game in self?.showGameOver(for: game) }
            self.scene = scene
            #if DEBUG
            if ProcessInfo.processInfo.arguments.contains("-slowmo") { scene.speed = 0.1 }
            #endif
            skView.presentScene(scene)
        }
        scene?.safeInsets = view.safeAreaInsets
    }

    private func newGame() -> Game {
        #if DEBUG
        if let scenario = DebugScenario.fromLaunchArguments() {
            DebugScenario.consumed = true
            return scenario.game
        }
        #endif
        return Game(seed: SeededRNG.randomSeed(), startMode: .empty)
    }

    // MARK: Game over

    private func showGameOver(for game: Game) {
        let previousBest = bestScore
        bestScore = max(bestScore, game.score)
        scene?.bestScore = bestScore

        let card = GameOverView(score: game.score, best: bestScore,
                                isNewBest: game.score > previousBest && game.score > 0,
                                onPlayAgain: { [weak self] in self?.restart() })
        let host = UIHostingController(rootView: card)
        host.view.backgroundColor = .clear
        addChild(host)
        host.view.frame = view.bounds
        host.view.autoresizingMask = [.flexibleWidth, .flexibleHeight]
        view.addSubview(host.view)
        host.didMove(toParent: self)
        gameOverHost = host
    }

    private func restart() {
        if let host = gameOverHost {
            UIView.animate(withDuration: 0.15, animations: { host.view.alpha = 0 }) { _ in
                host.willMove(toParent: nil)
                host.view.removeFromSuperview()
                host.removeFromParent()
            }
            gameOverHost = nil
        }
        scene?.show(newGame())
    }

    override var supportedInterfaceOrientations: UIInterfaceOrientationMask { .portrait }
    override var prefersStatusBarHidden: Bool { true }
}
