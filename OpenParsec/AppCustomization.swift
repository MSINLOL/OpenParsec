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

// MARK: - Network Pro Transport & Cellular Resolution Presets (v7.5)

enum TransportProtocolMode: String, CaseIterable, Hashable {
	case autoBudToSctp  // Try low-latency BUD first, auto-fallback to SCTP WebRTC on NAT/DPI failure
	case bud            // Force Parsec BUD (lowest latency on clean networks)
	case sctp           // Force SCTP (WebRTC data channels - better on strict CGNAT / mobile DPI)

	var displayName: String {
		switch self {
		case .autoBudToSctp: return L("net.proto.auto")
		case .bud: return "BUD (Low Latency)"
		case .sctp: return "SCTP (WebRTC / NAT)"
		}
	}

	var shortLabel: String {
		switch self {
		case .autoBudToSctp: return "Auto"
		case .bud: return "BUD"
		case .sctp: return "SCTP"
		}
	}
}

enum CellularResolutionPreset: String, CaseIterable, Hashable {
	case sameAsWifi
	case p720
	case p900
	case p1080

	var displayName: String {
		switch self {
		case .sameAsWifi: return L("net.cellRes.same")
		case .p720: return "720p (1280×720 • 4G Eco)"
		case .p900: return "900p (1600×900)"
		case .p1080: return "1080p (1920×1080)"
		}
	}

	var shortBadge: String? {
		switch self {
		case .sameAsWifi: return nil
		case .p720: return "720p"
		case .p900: return "900p"
		case .p1080: return "1080p"
		}
	}

	var dimensions: (width: Int, height: Int)? {
		switch self {
		case .sameAsWifi: return nil
		case .p720: return (1280, 720)
		case .p900: return (1600, 900)
		case .p1080: return (1920, 1080)
		}
	}
}

// MARK: - Smart Connection Optimizer v2 (Network Pro: Packet Loss Anti-Lag, BUD/SCTP, 4G 720p, Frame Drain)

final class ConnectionOptimizer: ObservableObject {
	static let shared = ConnectionOptimizer()

	@Published var activeProfileTag: String = "Wi-Fi"
	@Published var adaptiveOverrideMbps: Int? = nil
	@Published var statusNotice: String? = nil
	@Published var fallbackToSctpActive: Bool = false

	// Live diagnostics metrics (updated every 0.5s)
	@Published var packetLossPercent: Double = 0.0
	@Published var jitterMs: Double = 0.0
	@Published var currentPingMs: Double = 0.0
	@Published var currentQueuedFrames: UInt32 = 0
	@Published var currentBitrateMbps: Double = 0.0
	@Published var currentCodecTag: String = "H.265"
	@Published var connectionQuality: Int = 2 // 2 = Good (Green), 1 = Fair (Yellow), 0 = Lagging (Red)
	@Published var droppedStaleFrames: Int = 0

	private let renderLock = NSLock()
	private var _drainStaleFrames: Bool = false
	private var _droppedCounter: Int = 0

	private var badTicks: Int = 0
	private var severeTicks: Int = 0
	private var goodTicks: Int = 0
	private var lastAdjustTime: CFTimeInterval = 0
	private var lastKnownCellular: Bool? = nil
	private var baseTargetBitrate: Int = 0
	private var emergency720pActive: Bool = false
	private var noticeWorkItem: DispatchWorkItem?

	// Packet loss & jitter delta state
	private var hasPrevMetrics: Bool = false
	private var prevPacketsSent: UInt32 = 0
	private var prevFastRTs: UInt32 = 0
	private var prevSlowRTs: UInt32 = 0
	private var prevPingMs: Double = 0

	private init() {}

	var isOnCellular: Bool {
		NetworkWatcher.shared.interfaceDescription.lowercased().contains("cellular")
	}

	/// Thread-safe flag read directly by ParsecMetalRenderer render thread to skip queued stale frames.
	var shouldDrainStaleFrames: Bool {
		renderLock.lock()
		let v = _drainStaleFrames
		renderLock.unlock()
		return v
	}

	func recordDroppedStaleFrame() {
		renderLock.lock()
		_droppedCounter += 1
		let c = _droppedCounter
		renderLock.unlock()
		if c % 3 == 1 {
			DispatchQueue.main.async { [weak self] in
				self?.droppedStaleFrames = c
			}
		}
	}

	/// Effective ParsecProtocol raw value (1 = BUD, 2 = SCTP) respecting manual choice & auto-fallback.
	var effectiveProtocol: Int32 {
		switch SettingsHandler.transportProtocol {
		case .bud: return 1
		case .sctp: return 2
		case .autoBudToSctp: return fallbackToSctpActive ? 2 : 1
		}
	}

	var activeProtocolName: String {
		effectiveProtocol == 2 ? "SCTP" : "BUD"
	}

	func engageSctpFallback() {
		guard SettingsHandler.transportProtocol == .autoBudToSctp, !fallbackToSctpActive else { return }
		fallbackToSctpActive = true
		appNote("[network-pro] switching transport to SCTP (WebRTC) fallback")
	}

	func clearSctpFallback() {
		fallbackToSctpActive = false
	}

	/// Recommended decoder preference taking Wi-Fi vs 4G/5G H.265 optimization into account.
	var effectiveUseH265: Bool {
		if SettingsHandler.autoNetworkProfiles && isOnCellular && SettingsHandler.cellularForceH265 {
			return true
		}
		return SettingsHandler.decoder == .h265
	}

	/// Recommended stream resolution (auto 720p/900p on 4G/5G when enabled to slash jitter & traffic).
	func recommendedResolution() -> (width: Int, height: Int) {
		if emergency720pActive {
			return (1280, 720)
		}
		if SettingsHandler.autoNetworkProfiles && isOnCellular,
		   let dims = SettingsHandler.cellularResolution.dimensions {
			return dims
		}
		return (SettingsHandler.resolution.width, SettingsHandler.resolution.height)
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

	/// Recommended UPnP flag for ParsecInit (disabled on 4G/5G when Smart UPnP is on to speed up handshake).
	var effectiveUpnpFlag: Int32 {
		if SettingsHandler.smartUpnp {
			return isOnCellular ? 0 : 1
		}
		return 1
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
		emergency720pActive = false
		badTicks = 0
		severeTicks = 0
		goodTicks = 0

		let targetMbps = recommendedBitrateMbps()
		let targetRes = recommendedResolution()
		baseTargetBitrate = targetMbps

		DispatchQueue.main.async {
			let effectiveBitrate = targetMbps > 0 ? targetMbps : DataManager.model.hostDefaultBitrate
			if effectiveBitrate > 0 {
				DataManager.model.bitrate = effectiveBitrate
				WorkModeStore.shared.currentBitrateMbps = targetMbps
			}
			DataManager.model.resolutionX = targetRes.width
			DataManager.model.resolutionY = targetRes.height
			CParsec.updateHostVideoConfig()
			let label = cellular ? "4G/5G" : "Wi-Fi"
			let mbpsText = targetMbps > 0 ? "\(targetMbps) Mbps" : "Auto"
			let resSuffix = (cellular ? SettingsHandler.cellularResolution.shortBadge.map { " • \($0)" } : nil) ?? ""
			self.showNotice("📶 \(label)\(resSuffix): \(mbpsText) • \(self.activeProtocolName)")
		}
	}

	/// Called every 0.5s from ParsecStatusBar.poll() with full Parsec SDK metrics including packet retransmissions.
	func ingestMetrics(
		networkMs: Double,
		queuedFrames: UInt32,
		currentBitrateMbps: Double,
		packetsSent: UInt32 = 0,
		fastRTs: UInt32 = 0,
		slowRTs: UInt32 = 0,
		codecH265: Bool = true,
		networkFailure: Bool
	) {
		let cellular = isOnCellular
		activeProfileTag = cellular ? "4G/5G" : "Wi-Fi"
		currentPingMs = networkMs
		currentQueuedFrames = queuedFrames
		self.currentBitrateMbps = currentBitrateMbps
		currentCodecTag = codecH265 ? "H.265" : "H.264"

		// Compute per-tick packet loss & jitter deltas
		var dSlow: UInt32 = 0
		var dFast: UInt32 = 0
		var dPkts: UInt32 = 0
		if hasPrevMetrics && packetsSent >= prevPacketsSent && slowRTs >= prevSlowRTs && fastRTs >= prevFastRTs {
			dPkts = packetsSent - prevPacketsSent
			dSlow = slowRTs - prevSlowRTs
			dFast = fastRTs - prevFastRTs
			let instantLoss: Double
			if dPkts > 0 {
				instantLoss = min(100.0, (Double(dSlow) + Double(dFast) * 0.35) / Double(dPkts) * 100.0)
			} else {
				instantLoss = networkFailure ? 15.0 : 0.0
			}
			packetLossPercent = packetLossPercent * 0.55 + instantLoss * 0.45

			let instantJitter = abs(networkMs - prevPingMs)
			jitterMs = jitterMs * 0.65 + instantJitter * 0.35
		} else {
			hasPrevMetrics = true
		}
		prevPacketsSent = packetsSent
		prevFastRTs = fastRTs
		prevSlowRTs = slowRTs
		prevPingMs = networkMs

		// Update connection health score (2 = Green, 1 = Yellow, 0 = Red)
		if networkFailure || queuedFrames >= 4 || packetLossPercent >= 4.0 || networkMs >= 130.0 {
			connectionQuality = 0
		} else if queuedFrames >= 2 || packetLossPercent >= 1.5 || jitterMs >= 25.0 || networkMs >= 75.0 {
			connectionQuality = 1
		} else {
			connectionQuality = 2
		}

		// Update thread-safe Low-Latency Metal frame drain flag
		let drain = SettingsHandler.lowLatencyFrameDrain && (queuedFrames >= 2 || (cellular && (packetLossPercent >= 1.2 || jitterMs >= 20.0)))
		renderLock.lock()
		_drainStaleFrames = drain
		renderLock.unlock()

		if lastKnownCellular != nil && lastKnownCellular != cellular && SettingsHandler.autoNetworkProfiles {
			applyNetworkProfileIfNeeded(force: true)
			return
		}

		guard SettingsHandler.adaptiveBitrateEnabled else { return }
		let now = CACurrentMediaTime()
		guard now - lastAdjustTime >= 3.0 else { return }

		let currentConfigured = adaptiveOverrideMbps ?? (baseTargetBitrate > 0 ? baseTargetBitrate : max(5, Int(round(currentBitrateMbps))))
		let ceiling = baseTargetBitrate > 0 ? baseTargetBitrate : max(10, SettingsHandler.bitrate > 0 ? SettingsHandler.bitrate : 25)

		let severe = networkFailure || queuedFrames >= 5 || dSlow >= 6 || packetLossPercent >= 5.0 || networkMs >= 155.0
		let moderate = queuedFrames >= 3 || dSlow >= 2 || packetLossPercent >= 2.0 || jitterMs >= 32.0 || networkMs >= 105.0
		let healthy = !networkFailure && queuedFrames <= 1 && dSlow == 0 && packetLossPercent < 0.8 && jitterMs < 18.0 && networkMs > 0 && networkMs < 65.0

		if severe {
			severeTicks += 1
			badTicks += 1
			goodTicks = 0
			if severeTicks >= 2 { // ~1.0s of severe packet loss / bufferbloat -> fast step-down!
				severeTicks = 0
				badTicks = 0
				var stepped = stepDownBitrate(from: currentConfigured)
				if currentConfigured >= 20 {
					stepped = stepDownBitrate(from: stepped) // Drop 2 steps on severe spike for instant recovery
				}
				if stepped < currentConfigured {
					adaptiveOverrideMbps = stepped
					lastAdjustTime = now
					applyHostBitrate(stepped, notice: "⚡ \(L("net.antiLagDown")) \(stepped) Mbps")
				} else if !emergency720pActive && DataManager.model.resolutionX > 1280 {
					// Already at minimum bitrate and still lagging -> emergency 720p rescue
					emergency720pActive = true
					lastAdjustTime = now
					DispatchQueue.main.async {
						DataManager.model.resolutionX = 1280
						DataManager.model.resolutionY = 720
						CParsec.updateHostVideoConfig()
						self.showNotice("⚡ \(L("net.antiLagRes")) 720p")
					}
				}
			}
		} else if moderate {
			severeTicks = 0
			badTicks += 1
			goodTicks = 0
			if badTicks >= 3 { // ~1.5s of moderate loss/jitter/ping
				badTicks = 0
				let stepped = stepDownBitrate(from: currentConfigured)
				if stepped < currentConfigured {
					adaptiveOverrideMbps = stepped
					lastAdjustTime = now
					applyHostBitrate(stepped, notice: "⚡ \(L("net.antiLagDown")) \(stepped) Mbps")
				}
			}
		} else if healthy && (adaptiveOverrideMbps != nil || emergency720pActive) {
			severeTicks = 0
			badTicks = 0
			goodTicks += 1
			if goodTicks >= 22 { // ~11s of clean low-loss stream -> smoothly step back up
				goodTicks = 0
				lastAdjustTime = now
				if emergency720pActive {
					emergency720pActive = false
					let targetRes = recommendedResolution()
					DispatchQueue.main.async {
						DataManager.model.resolutionX = targetRes.width
						DataManager.model.resolutionY = targetRes.height
						CParsec.updateHostVideoConfig()
						self.showNotice("⚡ \(L("net.antiLagUp")) HD")
					}
				} else {
					let stepped = min(ceiling, stepUpBitrate(from: currentConfigured))
					if stepped >= ceiling {
						adaptiveOverrideMbps = nil
					} else {
						adaptiveOverrideMbps = stepped
					}
					applyHostBitrate(stepped, notice: "⚡ \(L("net.antiLagUp")) \(stepped) Mbps")
				}
			}
		} else {
			severeTicks = 0
			badTicks = max(0, badTicks - 1)
		}
	}

	func resetSession(keepProtocolFallback: Bool = false) {
		badTicks = 0
		severeTicks = 0
		goodTicks = 0
		adaptiveOverrideMbps = nil
		emergency720pActive = false
		lastKnownCellular = nil
		lastAdjustTime = 0
		hasPrevMetrics = false
		prevPacketsSent = 0
		prevFastRTs = 0
		prevSlowRTs = 0
		prevPingMs = 0
		packetLossPercent = 0
		jitterMs = 0
		currentPingMs = 0
		currentQueuedFrames = 0
		connectionQuality = 2
		if !keepProtocolFallback {
			fallbackToSctpActive = false
		}
		renderLock.lock()
		_drainStaleFrames = false
		_droppedCounter = 0
		renderLock.unlock()
		droppedStaleFrames = 0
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
