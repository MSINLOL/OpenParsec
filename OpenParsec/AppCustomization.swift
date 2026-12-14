import Foundation
import SwiftUI
import UIKit

// MARK: - App Appearance Themes & Accent Palette (v7 Full Customization)

enum AppThemeStyle: String, CaseIterable, Hashable {
	case system
	case dark
	case amoled
	case midnight
	case light

	var displayName: String {
		switch self {
		case .system: return L("theme.system")
		case .dark: return L("theme.dark")
		case .amoled: return "AMOLED Black"
		case .midnight: return "Midnight Glass"
		case .light: return L("theme.light")
		}
	}

	var colorScheme: ColorScheme? {
		switch self {
		case .system: return nil
		case .light: return .light
		case .dark, .amoled, .midnight: return .dark
		}
	}

	var pageBackground: Color {
		switch self {
		case .system, .dark, .light: return Color("BackgroundGray")
		case .amoled: return Color.black
		case .midnight: return Color(red: 0.04, green: 0.06, blue: 0.11)
		}
	}

	var tabBackground: Color {
		switch self {
		case .system, .dark, .light: return Color("BackgroundTab")
		case .amoled: return Color(red: 0.05, green: 0.05, blue: 0.06)
		case .midnight: return Color(red: 0.06, green: 0.09, blue: 0.16)
		}
	}

	var cardBackground: Color {
		switch self {
		case .system, .dark, .light: return Color("BackgroundCard")
		case .amoled: return Color(red: 0.08, green: 0.08, blue: 0.10)
		case .midnight: return Color(red: 0.09, green: 0.13, blue: 0.22)
		}
	}

	var promptBackground: Color {
		switch self {
		case .system, .dark, .light: return Color("BackgroundPrompt")
		case .amoled: return Color(red: 0.06, green: 0.06, blue: 0.08)
		case .midnight: return Color(red: 0.07, green: 0.10, blue: 0.19)
		}
	}

	var foreground: Color {
		switch self {
		case .system, .dark, .light: return Color("Foreground")
		case .amoled, .midnight: return .white
		}
	}
}

enum AppAccentPreset: String, CaseIterable, Hashable {
	case cyan
	case blue
	case indigo
	case emerald
	case orange
	case rose
	case gold
	case purple

	var displayName: String {
		switch self {
		case .cyan: return "Cyan"
		case .blue: return "Blue"
		case .indigo: return "Indigo"
		case .emerald: return "Emerald"
		case .orange: return "Orange"
		case .rose: return "Rose"
		case .gold: return "Gold"
		case .purple: return "Purple"
		}
	}

	var hex: String {
		switch self {
		case .cyan: return "#33C7FF"
		case .blue: return "#0A84FF"
		case .indigo: return "#7D7AFF"
		case .emerald: return "#34C759"
		case .orange: return "#FF9F0A"
		case .rose: return "#FF375F"
		case .gold: return "#FFD60A"
		case .purple: return "#BF5AF2"
		}
	}

	var uiColor: UIColor {
		switch self {
		case .cyan: return UIColor(red: 0.20, green: 0.78, blue: 1.0, alpha: 1.0)
		case .blue: return UIColor(red: 0.04, green: 0.52, blue: 1.0, alpha: 1.0)
		case .indigo: return UIColor(red: 0.49, green: 0.48, blue: 1.0, alpha: 1.0)
		case .emerald: return UIColor(red: 0.20, green: 0.78, blue: 0.35, alpha: 1.0)
		case .orange: return UIColor(red: 1.0, green: 0.62, blue: 0.04, alpha: 1.0)
		case .rose: return UIColor(red: 1.0, green: 0.22, blue: 0.37, alpha: 1.0)
		case .gold: return UIColor(red: 1.0, green: 0.84, blue: 0.04, alpha: 1.0)
		case .purple: return UIColor(red: 0.75, green: 0.35, blue: 0.95, alpha: 1.0)
		}
	}

	var color: Color {
		Color(uiColor)
	}
}

// MARK: - HUD Side & Customizable Gesture Actions

enum HudSide: String, CaseIterable, Hashable {
	case left
	case right

	var displayName: String {
		switch self {
		case .left: return L("hud.left")
		case .right: return L("hud.right")
		}
	}
}

enum CustomGestureAction: String, CaseIterable, Hashable {
	case toggleKeyboard
	case toggleQuickZoom
	case toggleMagnifier
	case toggleWorkMode
	case toggleGamepad
	case toggleHUD
	case openDictation
	case none

	var displayName: String {
		switch self {
		case .toggleKeyboard: return L("gest.keyboard")
		case .toggleQuickZoom: return L("gest.zoom")
		case .toggleMagnifier: return L("gest.magnifier")
		case .toggleWorkMode: return L("gest.workMode")
		case .toggleGamepad: return L("gest.gamepad")
		case .toggleHUD: return L("gest.hideHud")
		case .openDictation: return L("gest.dictation")
		case .none: return L("gest.none")
		}
	}
}

// MARK: - Smart Keyboard Input Mode (v7)

enum KeyboardInputMode: String, CaseIterable, Hashable {
	case smartUnicode   // Queued UTF-8 paste for ALL printable RU/EN chars & punctuation (never wrong letters!)
	case hidScancodes   // Raw USB HID scancodes (games / Windows Lock Screen / terminals)
	case draftBar       // Steam Link style top input bar with autocorrect, swipe & dictation

	var displayName: String {
		switch self {
		case .smartUnicode: return L("kbd.mode.unicode")
		case .hidScancodes: return L("kbd.mode.hid")
		case .draftBar: return L("kbd.mode.draft")
		}
	}

	var shortBadge: String {
		switch self {
		case .smartUnicode: return "UNI"
		case .hidScancodes: return "HID"
		case .draftBar: return "TXT"
		}
	}
}

// MARK: - Smart Connection Optimizer (Auto Wi-Fi / 4G-5G Profiles + Anti-Lag Adaptive Bitrate)

final class ConnectionOptimizer: ObservableObject {
	static let shared = ConnectionOptimizer()

	@Published var activeProfileTag: String = "Wi-Fi"
	@Published var adaptiveOverrideMbps: Int? = nil
	@Published var statusNotice: String? = nil

	private var badTicks: Int = 0
	private var goodTicks: Int = 0
	private var lastAdjustTime: CFTimeInterval = 0
	private var lastKnownCellular: Bool? = nil
	private var baseTargetBitrate: Int = 0
	private var noticeWorkItem: DispatchWorkItem?

	private init() {}

	var isOnCellular: Bool {
		NetworkWatcher.shared.interfaceDescription.lowercased().contains("cellular")
	}

	/// Recommended decoder preference taking Wi-Fi vs 4G/5G H.265 optimization into account.
	var effectiveUseH265: Bool {
		if SettingsHandler.autoNetworkProfiles && isOnCellular && SettingsHandler.cellularForceH265 {
			return true
		}
		return SettingsHandler.decoder == .h265
	}

	/// Recommended target bitrate based on current network interface (Wi-Fi vs Cellular).
	func recommendedBitrateMbps() -> Int {
		if SettingsHandler.autoNetworkProfiles {
			return isOnCellular ? SettingsHandler.cellularBitrateMbps : SettingsHandler.wifiBitrateMbps
		}
		return SettingsHandler.bitrate
	}

	/// Recommended target FPS based on current network interface.
	func recommendedFPS() -> Int {
		if SettingsHandler.autoNetworkProfiles {
			let f = isOnCellular ? SettingsHandler.cellularFps : SettingsHandler.wifiFps
			return f == 0 ? UIScreen.main.maximumFramesPerSecond : f
		}
		return SettingsHandler.frameRate
	}

	/// Called when a stream connects or changes network interface to apply Wi-Fi / 4G-5G preset cleanly.
	func applyNetworkProfileIfNeeded(force: Bool = false) {
		let cellular = isOnCellular
		activeProfileTag = cellular ? "4G/5G" : "Wi-Fi"

		guard SettingsHandler.autoNetworkProfiles else {
			baseTargetBitrate = SettingsHandler.bitrate
			return
		}
		if !force && lastKnownCellular == cellular { return }
		lastKnownCellular = cellular
		adaptiveOverrideMbps = nil
		badTicks = 0
		goodTicks = 0

		let targetMbps = recommendedBitrateMbps()
		baseTargetBitrate = targetMbps

		DispatchQueue.main.async {
			let effectiveBitrate = targetMbps > 0 ? targetMbps : DataManager.model.hostDefaultBitrate
			if effectiveBitrate > 0 {
				DataManager.model.bitrate = effectiveBitrate
				WorkModeStore.shared.currentBitrateMbps = targetMbps
			}
			CParsec.updateHostVideoConfig()
			let label = cellular ? "4G/5G" : "Wi-Fi"
			let mbpsText = targetMbps > 0 ? "\(targetMbps) Mbps" : "Auto"
			self.showNotice("📶 \(label): \(mbpsText)")
		}
	}

	/// Called every 0.5s from ParsecStatusBar.poll() with real-time Parsec SDK metrics.
	func ingestMetrics(networkMs: Double, queuedFrames: UInt32, currentBitrateMbps: Double, networkFailure: Bool) {
		let cellular = isOnCellular
		if lastKnownCellular != nil && lastKnownCellular != cellular && SettingsHandler.autoNetworkProfiles {
			applyNetworkProfileIfNeeded(force: true)
			return
		}

		guard SettingsHandler.adaptiveBitrateEnabled else { return }
		let now = CACurrentMediaTime()
		guard now - lastAdjustTime >= 4.0 else { return }

		let currentConfigured = adaptiveOverrideMbps ?? (baseTargetBitrate > 0 ? baseTargetBitrate : max(5, Int(round(currentBitrateMbps))))
		let ceiling = baseTargetBitrate > 0 ? baseTargetBitrate : max(10, SettingsHandler.bitrate > 0 ? SettingsHandler.bitrate : 25)

		let congested = networkFailure || queuedFrames >= 4 || networkMs >= 115.0
		let healthy = !networkFailure && queuedFrames <= 1 && networkMs > 0 && networkMs < 65.0

		if congested {
			badTicks += 1
			goodTicks = 0
			if badTicks >= 4 { // ~2 seconds of sustained congestion
				badTicks = 0
				let stepped = stepDownBitrate(from: currentConfigured)
				if stepped < currentConfigured {
					adaptiveOverrideMbps = stepped
					lastAdjustTime = now
					applyHostBitrate(stepped, notice: "⚡ \(L("net.antiLagDown")) \(stepped) Mbps")
				}
			}
		} else if healthy && adaptiveOverrideMbps != nil {
			goodTicks += 1
			badTicks = 0
			if goodTicks >= 24 { // ~12 seconds of clean connection -> step back up smoothly
				goodTicks = 0
				let stepped = min(ceiling, stepUpBitrate(from: currentConfigured))
				if stepped >= ceiling {
					adaptiveOverrideMbps = nil
				} else {
					adaptiveOverrideMbps = stepped
				}
				lastAdjustTime = now
				applyHostBitrate(stepped, notice: "⚡ \(L("net.antiLagUp")) \(stepped) Mbps")
			}
		} else {
			badTicks = max(0, badTicks - 1)
		}
	}

	func resetSession() {
		badTicks = 0
		goodTicks = 0
		adaptiveOverrideMbps = nil
		lastKnownCellular = nil
		lastAdjustTime = 0
	}

	private func stepDownBitrate(from current: Int) -> Int {
		let ladder = [50, 40, 30, 20, 15, 10, 7, 5, 3]
		for v in ladder where v < current {
			return v
		}
		return 3
	}

	private func stepUpBitrate(from current: Int) -> Int {
		let ladder = [3, 5, 7, 10, 15, 20, 30, 40, 50]
		for v in ladder where v > current {
			return v
		}
		return current
	}

	private func applyHostBitrate(_ mbps: Int, notice: String) {
		DispatchQueue.main.async {
			DataManager.model.bitrate = mbps
			WorkModeStore.shared.currentBitrateMbps = mbps
			CParsec.updateHostVideoConfig()
			self.showNotice(notice)
		}
	}

	private func showNotice(_ text: String) {
		noticeWorkItem?.cancel()
		statusNotice = text
		let work = DispatchWorkItem { [weak self] in
			self?.statusNotice = nil
		}
		noticeWorkItem = work
		DispatchQueue.main.asyncAfter(deadline: .now() + 2.4, execute: work)
	}
}
