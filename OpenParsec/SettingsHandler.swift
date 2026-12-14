import Foundation
import SwiftUI

final class SettingsStore: ObservableObject {
	static let shared = SettingsStore()
	private let defaults = UserDefaults.standard

	private init() {
		defaults.register(defaults: [
			"rendererChoice": RendererType.metal.rawValue,
			"resolution": ParsecResolution.client.rawValue,
			"bitrate": 0,
			"decoder": DecoderPref.h265.rawValue,
			"cursorMode": CursorMode.touchpad.rawValue,
			"cursorMomentum": true,
			"tapToDrag": false,
			"cursorScale": 0.5,
			"mouseSensitivity": 1.0,
			"optionAsCommand": false,
			"menuSwipeEdge": MenuSwipeEdge.off.rawValue,
			"noOverlay": false,
			"hideStatusBar": true,
			"rightClickPosition": RightClickPosition.firstFinger.rawValue,
			"reverseScrollDirection": false,
			"scrollSensitivity": 1.5,
			"preferredFramesPerSecond": 60,
			"showKeyboardButton": true,
			"alwaysShowStatus": false,
			"showRenderStats": false,
			"enablePiP": false,
			"startMuted": false,
			"clipboardSync": false,
			"autoReconnectEnabled": true,
			"errorPrompts": false,
			"showConnectionLog": true,
			"autoConnectOnLaunch": false,
			"savedZoomEnabled": true,
			"savedConstantFps": false,
			"appLanguage": AppLanguage.system.rawValue,
			"hostLayoutShortcut": HostLayoutShortcut.altShift.rawValue,
			"cyrillicInputMode": CyrillicInputMode.smartPaste.rawValue,
			// v7 Full App Customization + Keyboard + Magnifier + Connection Booster
			"appTheme": AppThemeStyle.dark.rawValue,
			"appAccent": AppAccentPreset.cyan.rawValue,
			"hudSide": HudSide.left.rawValue,
			"hudButtonScale": 1.0,
			"hudOpacity": 0.78,
			"showHudGamepadBtn": true,
			"showHudWorkModeBtn": true,
			"showHudZoomBtn": true,
			"hideAllStats": false,
			"threeFingerTapAction": CustomGestureAction.toggleKeyboard.rawValue,
			"doubleTwoFingerTapZoom": true,
			"quickZoomLevel": 2.5,
			"magnifierZoomLevel": 3.2,
			"magnifierSize": 168.0,
			"keyboardInputMode": KeyboardInputMode.smartUnicode.rawValue,
			"autoNetworkProfiles": true,
			"wifiBitrateMbps": 30,
			"cellularBitrateMbps": 10,
			"wifiFps": 60,
			"cellularFps": 60,
			"cellularForceH265": true,
			"adaptiveBitrateEnabled": true,
			"maxAutoReconnectAttempts": 8,
			"fastConnectTimeoutSec": 12,
			// v7.5 Network Pro
			"transportProtocol": TransportProtocolMode.autoBudToSctp.rawValue,
			"cellularResolution": CellularResolutionPreset.p720.rawValue,
			"lowLatencyFrameDrain": true,
			"smartUpnp": true,
			"customClientPort": 0,
			"networkFailReconnectSec": 1.5,
			// v8 Direct Connect Pro
			"wolMacAddress": "",
			"wolBroadcastHost": "255.255.255.255",
			"wolPort": 9,
			"directPingHost": "",
			"customParsecAddress": "",
			"customStunAddress": ""
		])
		// values saved back when saving was off would now always apply
		if defaults.object(forKey: "saveSessionSettings") as? Bool == false {
			defaults.set(false, forKey: "savedZoomEnabled")
			defaults.set(false, forKey: "savedConstantFps")
		}
		defaults.removeObject(forKey: "saveSessionSettings")
	}

	private func store(_ value: Any, _ key: String) {
		objectWillChange.send()
		defaults.set(value, forKey: key)
	}

	var renderer: RendererType {
		get { RendererType(rawValue: defaults.integer(forKey: "rendererChoice")) ?? .metal }
		set { store(newValue.rawValue, "rendererChoice") }
	}

	var resolution: ParsecResolution {
		get { ParsecResolution(rawValue: defaults.string(forKey: "resolution") ?? "") ?? .client }
		set { store(newValue.rawValue, "resolution") }
	}

	var bitrate: Int {
		get { defaults.integer(forKey: "bitrate") }
		set { store(newValue, "bitrate") }
	}

	var decoder: DecoderPref {
		get { DecoderPref(rawValue: defaults.integer(forKey: "decoder")) ?? .h264 }
		set { store(newValue.rawValue, "decoder") }
	}

	var cursorMode: CursorMode {
		get { CursorMode(rawValue: defaults.integer(forKey: "cursorMode")) ?? .touchpad }
		set { store(newValue.rawValue, "cursorMode") }
	}

	var cursorMomentum: Bool {
		get { defaults.bool(forKey: "cursorMomentum") }
		set { store(newValue, "cursorMomentum") }
	}

	var tapToDrag: Bool {
		get { defaults.bool(forKey: "tapToDrag") }
		set { store(newValue, "tapToDrag") }
	}

	var cursorScale: Double {
		get { defaults.double(forKey: "cursorScale") }
		set { store(newValue, "cursorScale") }
	}

	var mouseSensitivity: Double {
		get { defaults.double(forKey: "mouseSensitivity") }
		set { store(newValue, "mouseSensitivity") }
	}

	var optionAsCommand: Bool {
		get { defaults.bool(forKey: "optionAsCommand") }
		set { store(newValue, "optionAsCommand") }
	}

	var menuSwipeEdge: MenuSwipeEdge {
		get { MenuSwipeEdge(rawValue: defaults.integer(forKey: "menuSwipeEdge")) ?? .off }
		set { store(newValue.rawValue, "menuSwipeEdge") }
	}

	var noOverlay: Bool {
		get { defaults.bool(forKey: "noOverlay") }
		set { store(newValue, "noOverlay") }
	}

	var hideStatusBar: Bool {
		get { defaults.bool(forKey: "hideStatusBar") }
		set { store(newValue, "hideStatusBar") }
	}

	var rightClickPosition: RightClickPosition {
		get { RightClickPosition(rawValue: defaults.integer(forKey: "rightClickPosition")) ?? .firstFinger }
		set { store(newValue.rawValue, "rightClickPosition") }
	}

	var reverseScrollDirection: Bool {
		get { defaults.bool(forKey: "reverseScrollDirection") }
		set { store(newValue, "reverseScrollDirection") }
	}

	var scrollSensitivity: Double {
		get { defaults.double(forKey: "scrollSensitivity") }
		set { store(newValue, "scrollSensitivity") }
	}

	var preferredFramesPerSecond: Int { // 0 = use device max (ProMotion)
		get { defaults.integer(forKey: "preferredFramesPerSecond") }
		set { store(newValue, "preferredFramesPerSecond") }
	}

	var showKeyboardButton: Bool {
		get { defaults.bool(forKey: "showKeyboardButton") }
		set { store(newValue, "showKeyboardButton") }
	}

	var alwaysShowStatus: Bool {
		get { defaults.bool(forKey: "alwaysShowStatus") }
		set { store(newValue, "alwaysShowStatus") }
	}

	var showRenderStats: Bool {
		get { defaults.bool(forKey: "showRenderStats") }
		set { store(newValue, "showRenderStats") }
	}

	var enablePiP: Bool {
		get { defaults.bool(forKey: "enablePiP") }
		set { store(newValue, "enablePiP") }
	}

	var startMuted: Bool {
		get { defaults.bool(forKey: "startMuted") }
		set { store(newValue, "startMuted") }
	}

	var clipboardSync: Bool {
		get { defaults.bool(forKey: "clipboardSync") }
		set { store(newValue, "clipboardSync") }
	}

	var autoReconnect: Bool {
		get { defaults.bool(forKey: "autoReconnectEnabled") }
		set { store(newValue, "autoReconnectEnabled") }
	}

	var errorPrompts: Bool {
		get { defaults.bool(forKey: "errorPrompts") }
		set { store(newValue, "errorPrompts") }
	}

	var showConnectionLog: Bool {
		get { defaults.bool(forKey: "showConnectionLog") }
		set { store(newValue, "showConnectionLog") }
	}

	var autoConnectOnLaunch: Bool {
		get { defaults.bool(forKey: "autoConnectOnLaunch") }
		set { store(newValue, "autoConnectOnLaunch") }
	}

	var zoomEnabled: Bool {
		get { defaults.bool(forKey: "savedZoomEnabled") }
		set { store(newValue, "savedZoomEnabled") }
	}

	var constantFps: Bool {
		get { defaults.bool(forKey: "savedConstantFps") }
		set { store(newValue, "savedConstantFps") }
	}

	var appLanguage: AppLanguage {
		get { AppLanguage(rawValue: defaults.string(forKey: "appLanguage") ?? "") ?? .system }
		set { store(newValue.rawValue, "appLanguage") }
	}

	var hostLayoutShortcut: HostLayoutShortcut {
		get { HostLayoutShortcut(rawValue: defaults.string(forKey: "hostLayoutShortcut") ?? "") ?? .altShift }
		set { store(newValue.rawValue, "hostLayoutShortcut") }
	}

	var cyrillicInputMode: CyrillicInputMode {
		get { CyrillicInputMode(rawValue: defaults.string(forKey: "cyrillicInputMode") ?? "") ?? .smartPaste }
		set { store(newValue.rawValue, "cyrillicInputMode") }
	}

	// MARK: - v7 Customization, Keyboard, Magnifier & Network Booster

	var appTheme: AppThemeStyle {
		get { AppThemeStyle(rawValue: defaults.string(forKey: "appTheme") ?? "") ?? .dark }
		set { store(newValue.rawValue, "appTheme") }
	}

	var appAccent: AppAccentPreset {
		get { AppAccentPreset(rawValue: defaults.string(forKey: "appAccent") ?? "") ?? .cyan }
		set { store(newValue.rawValue, "appAccent") }
	}

	var hudSide: HudSide {
		get { HudSide(rawValue: defaults.string(forKey: "hudSide") ?? "") ?? .left }
		set { store(newValue.rawValue, "hudSide") }
	}

	var hudButtonScale: Double {
		get { let v = defaults.double(forKey: "hudButtonScale"); return v >= 0.7 ? v : 1.0 }
		set { store(newValue, "hudButtonScale") }
	}

	var hudOpacity: Double {
		get { let v = defaults.double(forKey: "hudOpacity"); return v >= 0.2 ? v : 0.78 }
		set { store(newValue, "hudOpacity") }
	}

	var showHudGamepadBtn: Bool {
		get { defaults.bool(forKey: "showHudGamepadBtn") }
		set { store(newValue, "showHudGamepadBtn") }
	}

	var showHudWorkModeBtn: Bool {
		get { defaults.bool(forKey: "showHudWorkModeBtn") }
		set { store(newValue, "showHudWorkModeBtn") }
	}

	var showHudZoomBtn: Bool {
		get { defaults.bool(forKey: "showHudZoomBtn") }
		set { store(newValue, "showHudZoomBtn") }
	}

	var hideAllStats: Bool {
		get { defaults.bool(forKey: "hideAllStats") }
		set { store(newValue, "hideAllStats") }
	}

	var threeFingerTapAction: CustomGestureAction {
		get { CustomGestureAction(rawValue: defaults.string(forKey: "threeFingerTapAction") ?? "") ?? .toggleKeyboard }
		set { store(newValue.rawValue, "threeFingerTapAction") }
	}

	var doubleTwoFingerTapZoom: Bool {
		get { defaults.bool(forKey: "doubleTwoFingerTapZoom") }
		set { store(newValue, "doubleTwoFingerTapZoom") }
	}

	var quickZoomLevel: Double {
		get { let v = defaults.double(forKey: "quickZoomLevel"); return v >= 1.5 ? v : 2.5 }
		set { store(newValue, "quickZoomLevel") }
	}

	var magnifierZoomLevel: Double {
		get { let v = defaults.double(forKey: "magnifierZoomLevel"); return v >= 1.8 ? v : 3.2 }
		set { store(newValue, "magnifierZoomLevel") }
	}

	var magnifierSize: Double {
		get { let v = defaults.double(forKey: "magnifierSize"); return v >= 120 ? v : 168.0 }
		set { store(newValue, "magnifierSize") }
	}

	var keyboardInputMode: KeyboardInputMode {
		get { KeyboardInputMode(rawValue: defaults.string(forKey: "keyboardInputMode") ?? "") ?? .smartUnicode }
		set { store(newValue.rawValue, "keyboardInputMode") }
	}

	var autoNetworkProfiles: Bool {
		get { defaults.bool(forKey: "autoNetworkProfiles") }
		set { store(newValue, "autoNetworkProfiles") }
	}

	var wifiBitrateMbps: Int {
		get { defaults.integer(forKey: "wifiBitrateMbps") }
		set { store(newValue, "wifiBitrateMbps") }
	}

	var cellularBitrateMbps: Int {
		get { defaults.integer(forKey: "cellularBitrateMbps") }
		set { store(newValue, "cellularBitrateMbps") }
	}

	var wifiFps: Int {
		get { defaults.integer(forKey: "wifiFps") }
		set { store(newValue, "wifiFps") }
	}

	var cellularFps: Int {
		get { defaults.integer(forKey: "cellularFps") }
		set { store(newValue, "cellularFps") }
	}

	var cellularForceH265: Bool {
		get { defaults.bool(forKey: "cellularForceH265") }
		set { store(newValue, "cellularForceH265") }
	}

	var adaptiveBitrateEnabled: Bool {
		get { defaults.bool(forKey: "adaptiveBitrateEnabled") }
		set { store(newValue, "adaptiveBitrateEnabled") }
	}

	var maxAutoReconnectAttempts: Int {
		get { let v = defaults.integer(forKey: "maxAutoReconnectAttempts"); return v >= 1 ? v : 8 }
		set { store(newValue, "maxAutoReconnectAttempts") }
	}

	var fastConnectTimeoutSec: Int {
		get { let v = defaults.integer(forKey: "fastConnectTimeoutSec"); return v >= 6 ? v : 12 }
		set { store(newValue, "fastConnectTimeoutSec") }
	}

	// MARK: - v7.5 Network Pro

	var transportProtocol: TransportProtocolMode {
		get { TransportProtocolMode(rawValue: defaults.string(forKey: "transportProtocol") ?? "") ?? .autoBudToSctp }
		set { store(newValue.rawValue, "transportProtocol") }
	}

	var cellularResolution: CellularResolutionPreset {
		get { CellularResolutionPreset(rawValue: defaults.string(forKey: "cellularResolution") ?? "") ?? .p720 }
		set { store(newValue.rawValue, "cellularResolution") }
	}

	var lowLatencyFrameDrain: Bool {
		get { defaults.bool(forKey: "lowLatencyFrameDrain") }
		set { store(newValue, "lowLatencyFrameDrain") }
	}

	var smartUpnp: Bool {
		get { defaults.bool(forKey: "smartUpnp") }
		set { store(newValue, "smartUpnp") }
	}

	var customClientPort: Int {
		get { defaults.integer(forKey: "customClientPort") }
		set { store(newValue, "customClientPort") }
	}

	var networkFailReconnectSec: Double {
		get { let v = defaults.double(forKey: "networkFailReconnectSec"); return v >= 0.8 ? v : 1.5 }
		set { store(newValue, "networkFailReconnectSec") }
	}

	// MARK: - v8 Direct Connect Pro

	var wolMacAddress: String {
		get { defaults.string(forKey: "wolMacAddress") ?? "" }
		set { store(newValue, "wolMacAddress") }
	}

	var wolBroadcastHost: String {
		get { let v = defaults.string(forKey: "wolBroadcastHost") ?? ""; return v.isEmpty ? "255.255.255.255" : v }
		set { store(newValue, "wolBroadcastHost") }
	}

	var wolPort: Int {
		get { let v = defaults.integer(forKey: "wolPort"); return v > 0 ? v : 9 }
		set { store(newValue, "wolPort") }
	}

	var directPingHost: String {
		get { defaults.string(forKey: "directPingHost") ?? "" }
		set { store(newValue, "directPingHost") }
	}

	var customParsecAddress: String {
		get { defaults.string(forKey: "customParsecAddress") ?? "" }
		set { store(newValue, "customParsecAddress") }
	}

	var customStunAddress: String {
		get { defaults.string(forKey: "customStunAddress") ?? "" }
		set { store(newValue, "customStunAddress") }
	}
}

struct SettingsHandler {
	static var renderer: RendererType { get { SettingsStore.shared.renderer } set { SettingsStore.shared.renderer = newValue } }
	static var resolution: ParsecResolution { get { SettingsStore.shared.resolution } set { SettingsStore.shared.resolution = newValue } }
	static var bitrate: Int { get { SettingsStore.shared.bitrate } set { SettingsStore.shared.bitrate = newValue } }
	static var decoder: DecoderPref { get { SettingsStore.shared.decoder } set { SettingsStore.shared.decoder = newValue } }
	static var cursorMode: CursorMode { get { SettingsStore.shared.cursorMode } set { SettingsStore.shared.cursorMode = newValue } }
	static var cursorMomentum: Bool { get { SettingsStore.shared.cursorMomentum } set { SettingsStore.shared.cursorMomentum = newValue } }
	static var tapToDrag: Bool { get { SettingsStore.shared.tapToDrag } set { SettingsStore.shared.tapToDrag = newValue } }
	static var cursorScale: Double { get { SettingsStore.shared.cursorScale } set { SettingsStore.shared.cursorScale = newValue } }
	static var mouseSensitivity: Double { get { SettingsStore.shared.mouseSensitivity } set { SettingsStore.shared.mouseSensitivity = newValue } }
	static var optionAsCommand: Bool { get { SettingsStore.shared.optionAsCommand } set { SettingsStore.shared.optionAsCommand = newValue } }
	static var menuSwipeEdge: MenuSwipeEdge { get { SettingsStore.shared.menuSwipeEdge } set { SettingsStore.shared.menuSwipeEdge = newValue } }
	static var noOverlay: Bool { get { SettingsStore.shared.noOverlay } set { SettingsStore.shared.noOverlay = newValue } }
	static var hideStatusBar: Bool { get { SettingsStore.shared.hideStatusBar } set { SettingsStore.shared.hideStatusBar = newValue } }
	static var rightClickPosition: RightClickPosition { get { SettingsStore.shared.rightClickPosition } set { SettingsStore.shared.rightClickPosition = newValue } }
	static var reverseScrollDirection: Bool { get { SettingsStore.shared.reverseScrollDirection } set { SettingsStore.shared.reverseScrollDirection = newValue } }
	static var scrollSensitivity: Double { get { SettingsStore.shared.scrollSensitivity } set { SettingsStore.shared.scrollSensitivity = newValue } }
	static var preferredFramesPerSecond: Int { get { SettingsStore.shared.preferredFramesPerSecond } set { SettingsStore.shared.preferredFramesPerSecond = newValue } }
	static var frameRate: Int { preferredFramesPerSecond == 0 ? UIScreen.main.maximumFramesPerSecond : preferredFramesPerSecond }
	static var showKeyboardButton: Bool { get { SettingsStore.shared.showKeyboardButton } set { SettingsStore.shared.showKeyboardButton = newValue } }
	static var alwaysShowStatus: Bool { get { SettingsStore.shared.alwaysShowStatus } set { SettingsStore.shared.alwaysShowStatus = newValue } }
	static var showRenderStats: Bool { get { SettingsStore.shared.showRenderStats } set { SettingsStore.shared.showRenderStats = newValue } }
	static var enablePiP: Bool { get { SettingsStore.shared.enablePiP } set { SettingsStore.shared.enablePiP = newValue } }
	static var startMuted: Bool { get { SettingsStore.shared.startMuted } set { SettingsStore.shared.startMuted = newValue } }
	static var clipboardSync: Bool { get { SettingsStore.shared.clipboardSync } set { SettingsStore.shared.clipboardSync = newValue } }
	static var autoReconnect: Bool { get { SettingsStore.shared.autoReconnect } set { SettingsStore.shared.autoReconnect = newValue } }
	static var errorPrompts: Bool { get { SettingsStore.shared.errorPrompts } set { SettingsStore.shared.errorPrompts = newValue } }
	static var showConnectionLog: Bool { get { SettingsStore.shared.showConnectionLog } set { SettingsStore.shared.showConnectionLog = newValue } }
	static var autoConnectOnLaunch: Bool { get { SettingsStore.shared.autoConnectOnLaunch } set { SettingsStore.shared.autoConnectOnLaunch = newValue } }
	static var zoomEnabled: Bool { get { SettingsStore.shared.zoomEnabled } set { SettingsStore.shared.zoomEnabled = newValue } }
	static var constantFps: Bool { get { SettingsStore.shared.constantFps } set { SettingsStore.shared.constantFps = newValue } }
	static var appLanguage: AppLanguage { get { SettingsStore.shared.appLanguage } set { SettingsStore.shared.appLanguage = newValue } }
	static var hostLayoutShortcut: HostLayoutShortcut { get { SettingsStore.shared.hostLayoutShortcut } set { SettingsStore.shared.hostLayoutShortcut = newValue } }
	static var cyrillicInputMode: CyrillicInputMode { get { SettingsStore.shared.cyrillicInputMode } set { SettingsStore.shared.cyrillicInputMode = newValue } }
	static var appTheme: AppThemeStyle { get { SettingsStore.shared.appTheme } set { SettingsStore.shared.appTheme = newValue } }
	static var appAccent: AppAccentPreset { get { SettingsStore.shared.appAccent } set { SettingsStore.shared.appAccent = newValue } }
	static var hudSide: HudSide { get { SettingsStore.shared.hudSide } set { SettingsStore.shared.hudSide = newValue } }
	static var hudButtonScale: Double { get { SettingsStore.shared.hudButtonScale } set { SettingsStore.shared.hudButtonScale = newValue } }
	static var hudOpacity: Double { get { SettingsStore.shared.hudOpacity } set { SettingsStore.shared.hudOpacity = newValue } }
	static var showHudGamepadBtn: Bool { get { SettingsStore.shared.showHudGamepadBtn } set { SettingsStore.shared.showHudGamepadBtn = newValue } }
	static var showHudWorkModeBtn: Bool { get { SettingsStore.shared.showHudWorkModeBtn } set { SettingsStore.shared.showHudWorkModeBtn = newValue } }
	static var showHudZoomBtn: Bool { get { SettingsStore.shared.showHudZoomBtn } set { SettingsStore.shared.showHudZoomBtn = newValue } }
	static var hideAllStats: Bool { get { SettingsStore.shared.hideAllStats } set { SettingsStore.shared.hideAllStats = newValue } }
	static var threeFingerTapAction: CustomGestureAction { get { SettingsStore.shared.threeFingerTapAction } set { SettingsStore.shared.threeFingerTapAction = newValue } }
	static var doubleTwoFingerTapZoom: Bool { get { SettingsStore.shared.doubleTwoFingerTapZoom } set { SettingsStore.shared.doubleTwoFingerTapZoom = newValue } }
	static var quickZoomLevel: Double { get { SettingsStore.shared.quickZoomLevel } set { SettingsStore.shared.quickZoomLevel = newValue } }
	static var magnifierZoomLevel: Double { get { SettingsStore.shared.magnifierZoomLevel } set { SettingsStore.shared.magnifierZoomLevel = newValue } }
	static var magnifierSize: Double { get { SettingsStore.shared.magnifierSize } set { SettingsStore.shared.magnifierSize = newValue } }
	static var keyboardInputMode: KeyboardInputMode { get { SettingsStore.shared.keyboardInputMode } set { SettingsStore.shared.keyboardInputMode = newValue } }
	static var autoNetworkProfiles: Bool { get { SettingsStore.shared.autoNetworkProfiles } set { SettingsStore.shared.autoNetworkProfiles = newValue } }
	static var wifiBitrateMbps: Int { get { SettingsStore.shared.wifiBitrateMbps } set { SettingsStore.shared.wifiBitrateMbps = newValue } }
	static var cellularBitrateMbps: Int { get { SettingsStore.shared.cellularBitrateMbps } set { SettingsStore.shared.cellularBitrateMbps = newValue } }
	static var wifiFps: Int { get { SettingsStore.shared.wifiFps } set { SettingsStore.shared.wifiFps = newValue } }
	static var cellularFps: Int { get { SettingsStore.shared.cellularFps } set { SettingsStore.shared.cellularFps = newValue } }
	static var cellularForceH265: Bool { get { SettingsStore.shared.cellularForceH265 } set { SettingsStore.shared.cellularForceH265 = newValue } }
	static var adaptiveBitrateEnabled: Bool { get { SettingsStore.shared.adaptiveBitrateEnabled } set { SettingsStore.shared.adaptiveBitrateEnabled = newValue } }
	static var maxAutoReconnectAttempts: Int { get { SettingsStore.shared.maxAutoReconnectAttempts } set { SettingsStore.shared.maxAutoReconnectAttempts = newValue } }
	static var fastConnectTimeoutSec: Int { get { SettingsStore.shared.fastConnectTimeoutSec } set { SettingsStore.shared.fastConnectTimeoutSec = newValue } }
	static var transportProtocol: TransportProtocolMode { get { SettingsStore.shared.transportProtocol } set { SettingsStore.shared.transportProtocol = newValue } }
	static var cellularResolution: CellularResolutionPreset { get { SettingsStore.shared.cellularResolution } set { SettingsStore.shared.cellularResolution = newValue } }
	static var lowLatencyFrameDrain: Bool { get { SettingsStore.shared.lowLatencyFrameDrain } set { SettingsStore.shared.lowLatencyFrameDrain = newValue } }
	static var smartUpnp: Bool { get { SettingsStore.shared.smartUpnp } set { SettingsStore.shared.smartUpnp = newValue } }
	static var customClientPort: Int { get { SettingsStore.shared.customClientPort } set { SettingsStore.shared.customClientPort = newValue } }
	static var networkFailReconnectSec: Double { get { SettingsStore.shared.networkFailReconnectSec } set { SettingsStore.shared.networkFailReconnectSec = newValue } }
	static var wolMacAddress: String { get { SettingsStore.shared.wolMacAddress } set { SettingsStore.shared.wolMacAddress = newValue } }
	static var wolBroadcastHost: String { get { SettingsStore.shared.wolBroadcastHost } set { SettingsStore.shared.wolBroadcastHost = newValue } }
	static var wolPort: Int { get { SettingsStore.shared.wolPort } set { SettingsStore.shared.wolPort = newValue } }
	static var directPingHost: String { get { SettingsStore.shared.directPingHost } set { SettingsStore.shared.directPingHost = newValue } }
	static var customParsecAddress: String { get { SettingsStore.shared.customParsecAddress } set { SettingsStore.shared.customParsecAddress = newValue } }
	static var customStunAddress: String { get { SettingsStore.shared.customStunAddress } set { SettingsStore.shared.customStunAddress = newValue } }
}
