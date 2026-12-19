//
//  LayoutTests.swift
//  Block BlurstTests
//
//  The menu and Settings must fit a regular iPhone without scrolling: a scrolling panel
//  would swallow the swipe that closes it.
//

import SwiftUI
import Testing
import UIKit
@testable import Block_Blurst

struct LayoutTests {
    /// iPhone 12, 13, 14 and 16e: 390 × 844 points, less the safe areas (47 top, 34 bottom).
    private static let phone = CGSize(width: 390, height: 844 - 47 - 34)

    private func settings() -> AppSettings {
        AppSettings(defaults: UserDefaults(suiteName: "layout-\(UUID().uuidString)")!)
    }

    private func height(_ view: some View) -> CGFloat {
        UIHostingController(rootView: view.fixedSize(horizontal: false, vertical: true))
            .sizeThatFits(in: CGSize(width: Self.phone.width, height: 5000)).height
    }

    @Test(arguments: GameKind.allCases) func settingsFitAPhone(kind: GameKind) {
        let view = SettingsView(settings: settings(), game: kind, gameInProgress: true,
                                onNewGame: {}, onResetBest: {}, onClose: {})
        let height = height(view.panel)
        #expect(height <= Self.phone.height, "\(kind) settings are \(height) points tall")
    }

    @Test func menuFitsAPhone() {
        let settings = settings()
        settings.record(score: 123_456, for: .blurst)
        let menu = MainMenuView(settings: settings, resumableScores: [.blurst: 5000],
                                onContinue: {}, onNewGame: {}, onSettings: {})
        let height = height(menu.content)
        #expect(height <= Self.phone.height, "the menu is \(height) points tall")
    }
}
