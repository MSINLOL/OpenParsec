import Foundation
import SwiftUI
import UIKit
import ParsecSDK

enum AppLanguage: String, CaseIterable, Hashable {
	case system
	case english
	case russian

	var displayName: String {
		switch self {
		case .system: return L("lang.system")
		case .english: return "English"
		case .russian: return "Русский"
		}
	}

	var isRussian: Bool {
		switch self {
		case .russian: return true
		case .english: return false
		case .system:
			let code = Locale.preferredLanguages.first ?? "en"
			return code.lowercased().hasPrefix("ru")
		}
	}
}

enum HostLayoutShortcut: String, CaseIterable, Hashable {
	case altShift
	case winSpace
	case ctrlShift

	var displayName: String {
		switch self {
		case .altShift: return "Alt + Shift"
		case .winSpace: return "Win + Space"
		case .ctrlShift: return "Ctrl + Shift"
		}
	}

	func sendToHost() {
		let modCode: UInt32
		let keyCode: UInt32
		switch self {
		case .altShift:
			modCode = 226 // LALT
			keyCode = 225 // LSHIFT
		case .winSpace:
			modCode = 227 // LGUI (Win)
			keyCode = 44  // SPACE
		case .ctrlShift:
			modCode = 224 // LCTRL
			keyCode = 225 // LSHIFT
		}
		CParsec.sendKeyboardMessage(keyCode: modCode, pressed: true)
		DispatchQueue.main.asyncAfter(deadline: .now() + 0.02) {
			CParsec.sendKeyboardMessage(keyCode: keyCode, pressed: true)
			DispatchQueue.main.asyncAfter(deadline: .now() + 0.04) {
				CParsec.sendKeyboardMessage(keyCode: keyCode, pressed: false)
				CParsec.sendKeyboardMessage(keyCode: modCode, pressed: false)
			}
		}
	}
}

enum CyrillicInputMode: String, CaseIterable, Hashable {
	case smartPaste
	case scancode

	var displayName: String {
		switch self {
		case .smartPaste: return L("kbd.cyrillic.paste")
		case .scancode: return L("kbd.cyrillic.scancode")
		}
	}
}

// MARK: - Smart Serial Keyboard / Unicode / Voice Dictation Dispatcher (v7)

final class SmartTextDispatcher {
	private enum Op {
		case paste(String)
		case hidKey(UInt32, Bool)
		case rawVirtual(String)
	}

	private static let shared = SmartTextDispatcher()

	private var batchBuffer: String = ""
	private var batchWorkItem: DispatchWorkItem?
	private var queue: [Op] = []
	private var isRunning: Bool = false

	private init() {}

	/// Sends text cleanly to the Windows host.
	/// - In `.smartUnicode` (default): queues ALL printable RU/EN letters & punctuation through a serial
	///   28ms-batched UTF-8 clipboard + Ctrl+V pipeline so characters never collide, drop, or mismatch Windows layout!
	/// - When a shortcut modifier (Ctrl / Alt / Win) is held on the toolbar, bypasses clipboard and fires
	///   the underlying USB HID keycode (mapping Russian ЙЦУКЕН letters to their Latin keycodes so Ctrl+с = Ctrl+C!).
	/// - In `.hidScancodes`: fires sequential raw USB HID scancodes (for games / Windows Lock Screen / terminals).
	static func sendText(_ text: String, pressEnterAfter: Bool = false, hasShortcutModifier: Bool = false) {
		guard !text.isEmpty else { return }
		DispatchQueue.main.async {
			shared.enqueueText(text, pressEnterAfter: pressEnterAfter, hasShortcutModifier: hasShortcutModifier)
		}
	}

	/// Sends Backspace serialized behind any buffered/queued typing so deletions never race ahead of text.
	static func sendBackspace() {
		DispatchQueue.main.async {
			shared.enqueueBackspace()
		}
	}

	/// Pastes the current iPhone/iPad clipboard string to the Windows host in one tap.
	@discardableResult
	static func pastePhoneClipboard() -> Bool {
		guard let text = UIPasteboard.general.string, !text.isEmpty else { return false }
		DispatchQueue.main.async {
			shared.flushBatchNow()
			shared.queue.append(.paste(text))
			shared.pumpIfNeeded()
		}
		return true
	}

	/// Clears pending buffers on disconnect or input release.
	static func reset() {
		DispatchQueue.main.async {
			shared.batchWorkItem?.cancel()
			shared.batchWorkItem = nil
			shared.batchBuffer = ""
			shared.queue.removeAll()
			shared.isRunning = false
		}
	}

	private func enqueueBackspace() {
		if !batchBuffer.isEmpty {
			batchBuffer.removeLast()
			if batchBuffer.isEmpty {
				batchWorkItem?.cancel()
				batchWorkItem = nil
			}
			return
		}
		if !isRunning && queue.isEmpty {
			CParsec.sendVirtualKeyboardInput(text: "BACKSPACE")
			return
		}
		queue.append(.hidKey(42, false)) // USB HID Backspace
		pumpIfNeeded()
	}

	private func enqueueText(_ text: String, pressEnterAfter: Bool, hasShortcutModifier: Bool) {
		// 1. Shortcut modifier active (Ctrl / Alt / Win) -> always fire raw HID keycode (map RU -> EN key)
		if hasShortcutModifier && text.count == 1, let ch = text.first {
			flushBatchNow()
			if let (code, _) = Self.russianScancode(for: ch) {
				queue.append(.hidKey(code, false))
			} else {
				queue.append(.rawVirtual(String(ch).lowercased()))
			}
			pumpIfNeeded()
			return
		}

		// 2. Single Enter / Newline or Tab -> flush buffered chars first, then press HID key in exact order
		if !pressEnterAfter && (text == "\n" || text == "\r") {
			flushBatchNow()
			if !isRunning && queue.isEmpty {
				CParsec.sendKeyboardMessage(keyCode: 40, pressed: true)
				DispatchQueue.main.asyncAfter(deadline: .now() + 0.022) {
					CParsec.sendKeyboardMessage(keyCode: 40, pressed: false)
				}
			} else {
				queue.append(.hidKey(40, false))
				pumpIfNeeded()
			}
			return
		}

		if !pressEnterAfter && text == "\t" {
			flushBatchNow()
			queue.append(.hidKey(43, false))
			pumpIfNeeded()
			return
		}

		// 3. Raw HID Scancodes mode (games / lock screen / legacy terminals)
		let useScancodes = (SettingsHandler.keyboardInputMode == .hidScancodes)
		if useScancodes && !pressEnterAfter {
			flushBatchNow()
			enqueueViaScancodes(text)
			pumpIfNeeded()
			return
		}

		// 4. Smart Unicode Mode (default & Draft Bar)
		// Single Space when idle: send instant HID Space (identical in RU & EN layouts!)
		if !pressEnterAfter && text == " " && batchBuffer.isEmpty && queue.isEmpty && !isRunning {
			CParsec.sendKeyboardMessage(keyCode: 44, pressed: true)
			DispatchQueue.main.asyncAfter(deadline: .now() + 0.020) {
				CParsec.sendKeyboardMessage(keyCode: 44, pressed: false)
			}
			return
		}

		// Multi-char input (dictation, swipe typing, Draft Bar, paste) -> send immediately without coalesce delay
		if text.count > 1 || pressEnterAfter {
			flushBatchNow()
			queue.append(.paste(text))
			if pressEnterAfter {
				queue.append(.hidKey(40, false))
			}
			pumpIfNeeded()
			return
		}

		// Single printable char (RU/EN letter, digit, or punctuation): coalesce rapid taps within 28ms
		batchBuffer.append(text)
		batchWorkItem?.cancel()
		let work = DispatchWorkItem { [weak self] in
			self?.flushBatchNow()
			self?.pumpIfNeeded()
		}
		batchWorkItem = work
		let delay: TimeInterval = isRunning ? 0.035 : 0.026
		DispatchQueue.main.asyncAfter(deadline: .now() + delay, execute: work)
	}

	private func flushBatchNow() {
		batchWorkItem?.cancel()
		batchWorkItem = nil
		guard !batchBuffer.isEmpty else { return }
		let chunk = batchBuffer
		batchBuffer = ""
		queue.append(.paste(chunk))
	}

	private func pumpIfNeeded() {
		guard !isRunning else { return }
		if queue.isEmpty {
			flushBatchNow()
		}
		guard !queue.isEmpty else { return }
		isRunning = true
		let op = queue.removeFirst()

		switch op {
		case .paste(let text):
			let data = Data(text.utf8)
			CParsec.sendUserData(type: .clipboard, message: data)
			// Allow Parsec host clipboard sync, then press Ctrl+V cleanly
			DispatchQueue.main.asyncAfter(deadline: .now() + 0.042) {
				CParsec.sendKeyboardMessage(keyCode: 224, pressed: true) // LCTRL
				DispatchQueue.main.asyncAfter(deadline: .now() + 0.014) {
					CParsec.sendKeyboardMessage(keyCode: 25, pressed: true) // V
					DispatchQueue.main.asyncAfter(deadline: .now() + 0.022) {
						CParsec.sendKeyboardMessage(keyCode: 25, pressed: false)
						CParsec.sendKeyboardMessage(keyCode: 224, pressed: false)
						DispatchQueue.main.asyncAfter(deadline: .now() + 0.020) {
							self.finishOp()
						}
					}
				}
			}

		case .hidKey(let code, let shift):
			if shift { CParsec.sendKeyboardMessage(keyCode: 225, pressed: true) }
			CParsec.sendKeyboardMessage(keyCode: code, pressed: true)
			DispatchQueue.main.asyncAfter(deadline: .now() + 0.020) {
				CParsec.sendKeyboardMessage(keyCode: code, pressed: false)
				if shift { CParsec.sendKeyboardMessage(keyCode: 225, pressed: false) }
				DispatchQueue.main.asyncAfter(deadline: .now() + 0.012) {
					self.finishOp()
				}
			}

		case .rawVirtual(let s):
			CParsec.sendVirtualKeyboardInput(text: s)
			DispatchQueue.main.asyncAfter(deadline: .now() + 0.030) {
				self.finishOp()
			}
		}
	}

	private func finishOp() {
		isRunning = false
		if queue.isEmpty && !batchBuffer.isEmpty {
			flushBatchNow()
		}
		pumpIfNeeded()
	}

	private func enqueueViaScancodes(_ text: String) {
		for ch in text {
			if let (code, shift) = Self.russianScancode(for: ch) {
				queue.append(.hidKey(code, shift))
			} else {
				queue.append(.rawVirtual(String(ch)))
			}
		}
	}

	// Standard Windows Russian ЙЦУКЕН -> USB HID scancode mapping
	static func russianScancode(for ch: Character) -> (UInt32, Bool)? {
		if ch == "№" { return (32, true) } // Shift+3 on RU layout
		let lower = Character(String(ch).lowercased())
		let isUpper = String(ch) != String(lower)
		switch lower {
		case "й": return (20, isUpper) // Q
		case "ц": return (26, isUpper) // W
		case "у": return (8, isUpper)  // E
		case "к": return (21, isUpper) // R
		case "е": return (23, isUpper) // T
		case "н": return (28, isUpper) // Y
		case "г": return (24, isUpper) // U
		case "ш": return (12, isUpper) // I
		case "щ": return (18, isUpper) // O
		case "з": return (19, isUpper) // P
		case "х": return (47, isUpper) // [
		case "ъ": return (48, isUpper) // ]
		case "ф": return (4, isUpper)  // A
		case "ы": return (22, isUpper) // S
		case "в": return (7, isUpper)  // D
		case "а": return (9, isUpper)  // F
		case "п": return (10, isUpper) // G
		case "р": return (11, isUpper) // H
		case "о": return (13, isUpper) // J
		case "л": return (14, isUpper) // K
		case "д": return (15, isUpper) // L
		case "ж": return (51, isUpper) // ;
		case "э": return (52, isUpper) // '
		case "я": return (29, isUpper) // Z
		case "ч": return (27, isUpper) // X
		case "с": return (6, isUpper)  // C
		case "м": return (25, isUpper) // V
		case "и": return (5, isUpper)  // B
		case "т": return (17, isUpper) // N
		case "ь": return (16, isUpper) // M
		case "б": return (54, isUpper) // ,
		case "ю": return (55, isUpper) // .
		case "ё": return (53, isUpper) // `
		default: return nil
		}
	}
}

// MARK: - Localization Dictionary (EN / RU)

func L(_ key: String) -> String {
	let ru = SettingsStore.shared.appLanguage.isRussian
	if ru, let v = AppStrings.ru[key] { return v }
	if let v = AppStrings.en[key] { return v }
	return key
}

private enum AppStrings {
	static let en: [String: String] = [
		"lang.system": "System",
		"settings.title": "Settings",
		"settings.cat.general": "Language & General",
		"settings.language": "App Language",
		"settings.cat.touch": "Touch & Mouse",
		"settings.touchMode": "Touch Mode",
		"settings.rightClick": "Right Click",
		"settings.cursorMomentum": "Cursor Momentum",
		"settings.tapToDrag": "Tap to Drag",
		"settings.pointerSpeed": "Pointer Speed",
		"settings.cursorSize": "Cursor Size",
		"settings.scrollSpeed": "Scroll Speed",
		"settings.reverseScroll": "Reverse Scrolling",
		"settings.pinchZoom": "Pinch to Zoom",
		"settings.cat.keyboard": "Keyboard & Voice",
		"settings.showKeyboardBtn": "Show Keyboard Button",
		"settings.optionAsCmd": "Option Key as Command",
		"settings.hostLayoutKey": "PC Language Switch",
		"settings.cyrillicMode": "Cyrillic / Dictation",
		"kbd.cyrillic.paste": "Smart UTF-8 Paste",
		"kbd.cyrillic.scancode": "Scancodes (ЙЦУКЕН)",
		"settings.cat.video": "Video",
		"settings.renderer": "Renderer",
		"settings.resolution": "Resolution",
		"settings.bitrate": "Bitrate",
		"settings.frameRate": "Frame Rate",
		"settings.constantFps": "Constant Frame Rate",
		"settings.codec": "Codec",
		"settings.cat.stream": "During a Stream",
		"settings.showStats": "Show Stream Stats",
		"settings.showRenderStats": "Show Render Stats",
		"settings.showMenuBtn": "Show Menu Button",
		"settings.menuEdgeSwipe": "Menu Edge Swipe",
		"settings.enablePiP": "Picture in Picture",
		"settings.startMuted": "Start Muted",
		"settings.syncClipboard": "Sync Clipboard",
		"settings.cat.dev": "Developer",
		"settings.autoReconnect": "Auto Reconnect",
		"settings.reconnectErrors": "Show Reconnect Errors",
		"settings.connLog": "Show Connection Log",
		"settings.shareLog": "Share",
		// Stream Menu
		"menu.hideButtons": "Hide Buttons",
		"menu.sound": "Sound",
		"menu.resolution": "Resolution",
		"menu.bitrate": "Bitrate",
		"menu.switchDisplay": "Switch Display",
		"menu.constantFps": "Constant Frame Rate",
		"menu.pinchZoom": "Pinch to Zoom",
		"menu.touchMode": "Touch Mode",
		"menu.virtualGamepad": "Virtual Gamepad",
		"menu.gamepadHub": "Gamepad & Quick Tune",
		"menu.workMode": "Work Mode (Pro Dock)",
		"menu.quickTune": "Quick Tune (Aim / Gyro)",
		"menu.editLayout": "Edit Gamepad Layout",
		"menu.gyroscope": "Gyroscope",
		"menu.screenTouch": "Screen Aim",
		"menu.profile": "Profile",
		"menu.dictate": "Voice / Text Input",
		"menu.settings": "Settings",
		"menu.disconnect": "Disconnect",
		// Gamepad / Editor / Quick Tune
		"gp.add": "Add",
		"gp.done": "Done",
		"gp.tune": "Tune",
		"gp.size": "Size",
		"gp.alpha": "Alpha",
		"gp.width": "Width",
		"gp.height": "Height",
		"gp.gyroOn": "Gyro ON",
		"gp.gyro": "Gyro",
		"gp.recenter": "Recenter",
		"gp.editHint": "Drag controls to move • Tap any control to tune, rebind or resize",
		"gp.quickTuneTitle": "Live Quick Tune",
		"gp.aimMode": "Touch Aim",
		"gp.aimSens": "Aim Sens",
		"gp.aimSmooth": "Smoothing",
		"gp.gyroSens": "Gyro Sens",
		"gp.opacity": "Opacity",
		"gp.editLayoutBtn": "Edit Layout",
		"gp.optionsBtn": "All Options",
		"gp.optionsTitle": "Gamepad Options",
		"gp.addTitle": "Add Control",
		"gp.tuneTitle": "Tune Control",
		"gp.close": "Close",
		"gp.rebindAction": "Change Action (Rebind)",
		"gp.turbo": "Turbo / Rapid Fire",
		"gp.turboRate": "Clicks / sec",
		"gp.undo": "Undo",
		"gp.redo": "Redo",
		"gp.copyStyle": "Copy Style",
		"gp.pasteStyle": "Paste Style",
		"gp.flipX": "Mirror X",
		"gp.centerX": "Center X",
		"gp.centerY": "Center Y",
		"gp.icon": "SF Icon",
		"gp.fillColor": "Fill Color",
		"gp.borderColor": "Border Color",
		"gp.textColor": "Text / Icon Color",
		"gp.borderWidth": "Border Width",
		"gp.cornerRadius": "Corner Radius",
		"gp.fontSize": "Font / Icon Size",
		"gp.multiAction": "Multi-Action (Steam Input)",
		"gp.longPressAction": "Long-Press Action",
		"gp.longPressDelay": "Long-Press Delay",
		"gp.doubleTapAction": "Double-Tap Action",
		"gp.ghostMode": "Ghost Mode (Auto-Fade)",
		"gp.ghostDelay": "Fade After Idle",
		"gp.ghostOpacity": "Faded Opacity",
		"gp.miniStats": "Mini Gaming Stats Badge (Ping • FPS • Battery)",
		"gp.macroBuilder": "Sequential Timed Macro",
		"gp.profileSwitch": "Profile Switch / Action Set",
		"gp.sniperSlow": "Sniper Slow-Aim",
		"gp.rotation": "Rotation",
		"gp.lockPosition": "Lock Position in Editor",
		"gp.autoLockTime": "Auto-Lock Hold Time",
		"gp.ringAlwaysOpen": "Always-Open Circular Ring",
		"gp.ringRadius": "Ring Radius",
		"gp.tabStyle": "Style",
		"gp.tabAction": "Action",
		"gp.tabPhysics": "Physics",
		"gp.tabAimGyro": "Aim & Gyro",
		"gp.tabHudQol": "HUD & QoL",
		"gp.tabProfiles": "Profiles",
		"gp.searchAction": "Search action (e.g. RT, SPACE, GTA)...",
		"gp.pedalAnalog": "Analog Pedal / Trigger Travel (0–100%)",
		"gp.scopeZoom": "Optical Scope Zoom",
		"gp.masterScale": "Master Scale",
		"gp.panicDone": "All stuck keys & inputs reset",
		"gp.shortcut.title": "Custom Key Shortcut",
		"gp.shortcut.btn": "Custom Key Combo (Ctrl / Shift / Alt + Keys)",
		"gp.shortcut.addBtn": "New Custom Key Shortcut Button...",
		"gp.shortcut.tabList": "All Actions",
		"gp.shortcut.tabBuilder": "⌨️ Key Combo",
		"gp.shortcut.mods": "Modifiers (Tap to toggle)",
		"gp.shortcut.presets": "Quick Presets",
		"gp.shortcut.selected": "Current Shortcut",
		"gp.shortcut.keys": "Add Keys or Mouse Click",
		"gp.shortcut.label": "Button Label (optional)",
		"gp.shortcut.apply": "Apply Shortcut",
		"gp.shortcut.add": "Add Shortcut Button",
		"gp.shortcut.emptyHint": "Select modifiers (Ctrl/Shift/Alt/Win) and/or keys below",
		"gp.shortcut.clear": "Clear",
		// Work Mode (v5 Pro Work Studio)
		"work.pillTitle": "Work",
		"work.addTile": "Add Tile",
		"work.options": "Work Options",
		"work.exitMode": "Exit Work Mode",
		"work.deck": "Deck",
		"work.deckTitle": "Stream Deck",
		"work.nav": "Nav",
		"work.navTitle": "Mini Keyboard & Arrows",
		"work.jog": "Jog",
		"work.snip": "Snip",
		"work.snipTitle": "Quick Snippets & Clipboard",
		"work.pastePhone": "Paste iPhone Clipboard to PC",
		// Voice Dictation Bar
		"dictate.title": "Voice Dictation & Text",
		"dictate.placeholder": "Tap mic on keyboard to dictate or type RU/EN...",
		"dictate.send": "Send",
		"dictate.sendEnter": "Send + Enter",
		"dictate.switchLang": "Switch PC Lang",
		// Toasts
		"toast.hudHidden": "HUD hidden • Shake phone or swipe top edge for menu",
		"toast.hudShown": "Controls shown • Shake again to hide",
		"toast.gpActive": "Gamepad active • Shake phone or swipe top edge for menu",
		"toast.gyroRecentered": "Gyro center calibrated",
		// v7 Themes, HUD, Gestures, Keyboard, Magnifier, Connection Booster, Full Localization
		"theme.system": "System",
		"theme.dark": "Dark",
		"theme.light": "Light",
		"hud.left": "Left",
		"hud.right": "Right",
		"gest.keyboard": "Toggle Keyboard",
		"gest.zoom": "Quick Zoom",
		"gest.magnifier": "Magnifier Lens",
		"gest.workMode": "Work Mode",
		"gest.gamepad": "Virtual Gamepad",
		"gest.hideHud": "Hide / Show HUD",
		"gest.dictation": "Voice / Text Input",
		"gest.none": "Disabled",
		"kbd.mode.unicode": "Smart Unicode (RU/EN Fix)",
		"kbd.mode.hid": "Raw HID (Games / Lock)",
		"kbd.mode.draft": "Draft & Voice Bar",
		"kbd.toolbar.done": "Done",
		"kbd.toolbar.pasted": "Pasted from iPhone",
		"net.antiLagDown": "Anti-Lag: Bitrate",
		"net.antiLagUp": "Restored Bitrate",
		"net.antiLagRes": "Anti-Lag: Resolution",
		"net.proto": "Transport Protocol",
		"net.proto.auto": "Auto (BUD → SCTP)",
		"net.cellRes": "4G/5G Resolution",
		"net.cellRes.same": "Same as Wi-Fi",
		"net.frameDrain": "Low-Latency Frame Drain",
		"net.smartUpnp": "Smart UPnP (Off on 4G/5G)",
		"net.clientPort": "Client UDP Port",
		"net.failSec": "Freeze Auto-Reconnect",
		"net.switchProto": "Switch Protocol",
		"net.diag.loss": "Loss",
		"net.diag.jitter": "Jitter",
		"net.diag.good": "Stable",
		"net.diag.fair": "Jittery",
		"net.diag.bad": "Packet Loss",
		// v8 Direct Connect Pro
		"direct.title": "Direct Connect Pro",
		"direct.openTools": "Wake-on-LAN & Ping Test",
		"direct.vpnHint": "VPN tunnel active (WireGuard/Tailscale) — Parsec will stream directly through your virtual LAN.",
		"direct.routeHint": "Use Wake-on-LAN to wake your PC, or test your network latency & jitter before connecting.",
		"direct.wol.title": "Wake-on-LAN (Wake PC)",
		"direct.wol.mac": "PC MAC Address (Ethernet)",
		"direct.wol.target": "Broadcast / PC IP",
		"direct.wol.port": "Port",
		"direct.wol.btn": "Wake PC Now",
		"direct.wol.short": "Wake PC",
		"direct.wol.sent": "Magic Packet sent to",
		"direct.wol.invalidMac": "Enter a valid MAC (e.g. 30:56:0F:3A:1A:F7)",
		"direct.wol.failed": "Failed to send UDP packet",
		"direct.ping.title": "Direct Route & Ping Test",
		"direct.ping.customHost": "Optional Home IP:Port / Router",
		"direct.ping.run": "Run Ping & Jitter Test",
		"direct.ping.running": "Testing 5 probes...",
		"direct.ping.short": "Ping & Direct",
		"direct.verdict.great": "Excellent stability — ready for 60 FPS!",
		"direct.verdict.fair": "Moderate jitter — 720p + H.265 recommended on 4G/5G.",
		"direct.verdict.bad": "High lag/loss — switch to SCTP or use a WireGuard/VPN tunnel.",
		"direct.verdict.offline": "Target unreachable — check internet or IP:Port.",
		"direct.adv.title": "Advanced ParsecSDK Routing",
		"direct.adv.hint": "Leave empty for automatic Parsec defaults. Only set if routing through a custom STUN or fixed address.",
		"net.autoProfiles": "Auto Wi-Fi / 4G-5G Profiles",
		"net.wifiBitrate": "Wi-Fi Bitrate",
		"net.cellBitrate": "4G/5G Bitrate",
		"net.wifiFps": "Wi-Fi Target FPS",
		"net.cellFps": "4G/5G Target FPS",
		"net.cellH265": "Force H.265 on 4G/5G",
		"net.antiLag": "Anti-Lag Adaptive Bitrate",
		"net.fastTimeout": "Fast Connect Timeout",
		"net.maxReconnect": "Auto Reconnect Retries",
		"zoom.doubleTwoFinger": "2-Finger Double-Tap Zoom",
		"zoom.quickLevel": "Quick Zoom Level",
		"zoom.magLevel": "Magnifier Lens Zoom",
		"zoom.magSize": "Magnifier Lens Size",
		"zoom.magHint": "Drag lens • Tap LMB/RMB to click",
		"settings.cat.appearance": "Appearance & Theme",
		"settings.theme": "App Theme",
		"settings.accent": "Accent Color",
		"settings.cat.hud": "Stream HUD & Stats",
		"settings.hudSide": "HUD Buttons Side",
		"settings.hudSize": "HUD Button Size",
		"settings.hudOpacity": "HUD Opacity",
		"settings.showHudGamepad": "Show Gamepad Button",
		"settings.showHudWork": "Show Work Mode Button",
		"settings.showHudZoom": "Show Zoom / Magnifier Button",
		"settings.hideAllStats": "Hide All Stream Stats",
		"settings.cat.zoom": "Quick Zoom & Magnifier",
		"settings.threeFingerAction": "3-Finger Tap Action",
		"settings.cat.network": "Connection Booster",
		"settings.kbdMode": "Keyboard Input Mode",
		"settings.cursor.touchpad": "Touchpad",
		"settings.cursor.direct": "Direct Touch",
		"settings.rc.first": "First Finger",
		"settings.rc.middle": "Midpoint",
		"settings.rc.second": "Second Finger",
		"settings.edge.off": "Off",
		"settings.edge.left": "Left Edge",
		"settings.edge.right": "Right Edge",
		"settings.auto": "Auto",
		"settings.deviceMax": "Max (ProMotion)",
		"settings.hostDefault": "Host Default",
		"settings.autoConnect": "Auto-Connect on Launch",
		"settings.cat.account": "Account",
		"settings.signOut": "Sign Out",
		"settings.cat.about": "About",
		"settings.version": "Version",
		"menu.stats": "Stream Stats",
		"menu.statsOn": "ON",
		"menu.statsHidden": "Hidden",
		"menu.magnifier": "Magnifier Lens",
		"menu.reconnect": "Quick Reconnect",
		"menu.quickZoom": "Quick Zoom",
		"dictate.paste": "Paste",
		"dictate.pin": "Keep Open",
		"main.hosts": "Computers",
		"main.refresh": "Refresh",
		"main.connect": "Connect",
		"main.connecting": "Connecting...",
		"main.cancel": "Cancel",
		"main.retry": "Retry",
		"main.noHosts": "No computers available",
		"main.noHostsHint": "Make sure Parsec is running on your PC and signed in to the same account.",
		"main.settings": "Settings",
		"main.signOut": "Log Out",
		"main.attempt": "Attempt"
	]

	static let ru: [String: String] = [
		"lang.system": "Системный",
		"settings.title": "Настройки",
		"settings.cat.general": "Язык и основные",
		"settings.language": "Язык приложения",
		"settings.cat.touch": "Сенсор и мышь",
		"settings.touchMode": "Режим касаний",
		"settings.rightClick": "Правый клик",
		"settings.cursorMomentum": "Инерция курсора",
		"settings.tapToDrag": "Перетаскивание тапом",
		"settings.pointerSpeed": "Скорость курсора",
		"settings.cursorSize": "Размер курсора",
		"settings.scrollSpeed": "Скорость прокрутки",
		"settings.reverseScroll": "Инверсия прокрутки",
		"settings.pinchZoom": "Зум щипком",
		"settings.cat.keyboard": "Клавиатура и голос",
		"settings.showKeyboardBtn": "Кнопка клавиатуры",
		"settings.optionAsCmd": "Option как Command",
		"settings.hostLayoutKey": "Смена языка на ПК",
		"settings.cyrillicMode": "Кириллица и диктовка",
		"kbd.cyrillic.paste": "Умная вставка UTF-8",
		"kbd.cyrillic.scancode": "Скан-коды (ЙЦУКЕН)",
		"settings.cat.video": "Видео",
		"settings.renderer": "Рендерер",
		"settings.resolution": "Разрешение",
		"settings.bitrate": "Битрейт",
		"settings.frameRate": "Частота кадров",
		"settings.constantFps": "Постоянный FPS",
		"settings.codec": "Кодек",
		"settings.cat.stream": "Во время стрима",
		"settings.showStats": "Показывать статистику",
		"settings.showRenderStats": "Статистика рендера",
		"settings.showMenuBtn": "Кнопка меню",
		"settings.menuEdgeSwipe": "Свайп от края для меню",
		"settings.enablePiP": "Картинка в картинке",
		"settings.startMuted": "Запуск без звука",
		"settings.syncClipboard": "Синхр. буфера обмена",
		"settings.cat.dev": "Разработчик",
		"settings.autoReconnect": "Автопереподключение",
		"settings.reconnectErrors": "Ошибки переподключения",
		"settings.connLog": "Лог подключения",
		"settings.shareLog": "Поделиться",
		// Stream Menu
		"menu.hideButtons": "Скрыть кнопки",
		"menu.sound": "Звук",
		"menu.resolution": "Разрешение",
		"menu.bitrate": "Битрейт",
		"menu.switchDisplay": "Сменить монитор",
		"menu.constantFps": "Постоянный FPS",
		"menu.pinchZoom": "Зум щипком",
		"menu.touchMode": "Режим касаний",
		"menu.virtualGamepad": "Виртуальный геймпад",
		"menu.gamepadHub": "Геймпад и тюнинг",
		"menu.workMode": "Рабочий режим (Pro Dock)",
		"menu.quickTune": "Быстрый тюнинг (Сенса / Гиро)",
		"menu.editLayout": "Редактор раскладки",
		"menu.gyroscope": "Гироскоп",
		"menu.screenTouch": "Прицел экраном",
		"menu.profile": "Профиль",
		"menu.dictate": "Голосовой ввод / Текст",
		"menu.settings": "Настройки",
		"menu.disconnect": "Отключиться",
		// Gamepad / Editor / Quick Tune
		"gp.add": "Добавить",
		"gp.done": "Готово",
		"gp.tune": "Настроить",
		"gp.size": "Размер",
		"gp.alpha": "Прозр.",
		"gp.width": "Ширина",
		"gp.height": "Высота",
		"gp.gyroOn": "Гиро ВКЛ",
		"gp.gyro": "Гиро",
		"gp.recenter": "Центр",
		"gp.editHint": "Тяни кнопки для переноса • Тапни по кнопке для настройки и смены действия",
		"gp.quickTuneTitle": "Быстрый тюнинг в игре",
		"gp.aimMode": "Прицел",
		"gp.aimSens": "Сенса",
		"gp.aimSmooth": "Плавность",
		"gp.gyroSens": "Сенса гиро",
		"gp.opacity": "Прозрачность",
		"gp.editLayoutBtn": "Редактор",
		"gp.optionsBtn": "Все опции",
		"gp.optionsTitle": "Опции геймпада",
		"gp.addTitle": "Добавить элемент",
		"gp.tuneTitle": "Настройка элемента",
		"gp.close": "Закрыть",
		"gp.rebindAction": "Сменить действие",
		"gp.turbo": "Турбо / Авто-кликер",
		"gp.turboRate": "Нажатий / сек",
		"gp.undo": "Отменить",
		"gp.redo": "Повторить",
		"gp.copyStyle": "Копир. стиль",
		"gp.pasteStyle": "Встав. стиль",
		"gp.flipX": "Зеркало X",
		"gp.centerX": "Центр X",
		"gp.centerY": "Центр Y",
		"gp.icon": "SF-иконка",
		"gp.fillColor": "Цвет заливки",
		"gp.borderColor": "Цвет обводки",
		"gp.textColor": "Цвет текста / иконки",
		"gp.borderWidth": "Толщина обводки",
		"gp.cornerRadius": "Скругление углов",
		"gp.fontSize": "Размер шрифта / иконки",
		"gp.multiAction": "Мульти-действия (Steam Input)",
		"gp.longPressAction": "Долгое нажатие",
		"gp.longPressDelay": "Задержка долгого нажатия",
		"gp.doubleTapAction": "Двойной тап",
		"gp.ghostMode": "Режим «Призрак» (Auto-Fade)",
		"gp.ghostDelay": "Затухание через",
		"gp.ghostOpacity": "Прозрачность в покое",
		"gp.miniStats": "Мини-бейдж (Пинг • FPS • Заряд)",
		"gp.macroBuilder": "Последовательный макрос",
		"gp.profileSwitch": "Смена пресета (Action Set)",
		"gp.sniperSlow": "Снайпер-режим (медл. прицел)",
		"gp.rotation": "Поворот",
		"gp.lockPosition": "Замок позиции в редакторе",
		"gp.autoLockTime": "Время удержания для авто-замка",
		"gp.ringAlwaysOpen": "Постоянно открытое кольцо (Ring Pad)",
		"gp.ringRadius": "Радиус кольца",
		"gp.tabStyle": "Стиль",
		"gp.tabAction": "Действие",
		"gp.tabPhysics": "Физика",
		"gp.tabAimGyro": "Прицел и Гиро",
		"gp.tabHudQol": "HUD и QoL",
		"gp.tabProfiles": "Профили",
		"gp.searchAction": "Поиск действия (RT, SPACE, GTA)...",
		"gp.pedalAnalog": "Аналоговый ход педали / триггера (0–100%)",
		"gp.scopeZoom": "Оптический прицел (Scope Zoom)",
		"gp.masterScale": "Общий масштаб",
		"gp.panicDone": "Все залипшие клавиши сброшены",
		"gp.shortcut.title": "Своё сочетание клавиш",
		"gp.shortcut.btn": "Сочетание клавиш (Ctrl / Shift / Alt + клавиши)",
		"gp.shortcut.addBtn": "Новая кнопка: своё сочетание клавиш...",
		"gp.shortcut.tabList": "Все действия",
		"gp.shortcut.tabBuilder": "⌨️ Сочетание",
		"gp.shortcut.mods": "Модификаторы (нажми для выбора)",
		"gp.shortcut.presets": "Быстрые пресеты",
		"gp.shortcut.selected": "Текущее сочетание",
		"gp.shortcut.keys": "Добавить клавиши или клик мыши",
		"gp.shortcut.label": "Подпись на кнопке (необязательно)",
		"gp.shortcut.apply": "Применить сочетание",
		"gp.shortcut.add": "Добавить кнопку",
		"gp.shortcut.emptyHint": "Выбери модификаторы (Ctrl/Shift/Alt/Win) и/или клавиши ниже",
		"gp.shortcut.clear": "Очистить",
		// Work Mode (v5 Pro Work Studio)
		"work.pillTitle": "Работа",
		"work.addTile": "Кнопка",
		"work.options": "Настройки Work",
		"work.exitMode": "Выйти из Work Mode",
		"work.deck": "Пульт",
		"work.deckTitle": "Stream Deck",
		"work.nav": "Клавиши",
		"work.navTitle": "Мини-клавиатура и стрелки",
		"work.jog": "Колесо",
		"work.snip": "Буфер",
		"work.snipTitle": "Сниппеты и буфер iPhone",
		"work.pastePhone": "Вставить буфер iPhone на ПК",
		// Voice Dictation Bar
		"dictate.title": "Голосовой ввод и текст",
		"dictate.placeholder": "Нажми микрофон на клавиатуре или пиши RU/EN...",
		"dictate.send": "Отправить",
		"dictate.sendEnter": "Отправить + Enter",
		"dictate.switchLang": "Язык ПК",
		// Toasts
		"toast.hudHidden": "Кнопки скрыты • Встряхни iPhone или свайп сверху",
		"toast.hudShown": "Кнопки показаны • Встряхни снова, чтобы скрыть",
		"toast.gpActive": "Геймпад активен • Встряхни iPhone или свайп сверху для меню",
		"toast.gyroRecentered": "Центр гироскопа откалиброван",
		// v7 Themes, HUD, Gestures, Keyboard, Magnifier, Connection Booster, Full Localization
		"theme.system": "Системная",
		"theme.dark": "Тёмная",
		"theme.light": "Светлая",
		"hud.left": "Слева",
		"hud.right": "Справа",
		"gest.keyboard": "Клавиатура",
		"gest.zoom": "Быстрый зум",
		"gest.magnifier": "Лупа (Magnifier)",
		"gest.workMode": "Рабочий режим",
		"gest.gamepad": "Виртуальный геймпад",
		"gest.hideHud": "Скрыть / Показать HUD",
		"gest.dictation": "Голос / Строка ввода",
		"gest.none": "Выключено",
		"kbd.mode.unicode": "Умный Unicode (фикс RU/EN)",
		"kbd.mode.hid": "Прямой HID (игры / пароль)",
		"kbd.mode.draft": "Строка ввода и голос",
		"kbd.toolbar.done": "Готово",
		"kbd.toolbar.pasted": "Вставлено с iPhone",
		"net.antiLagDown": "Анти-лаг: битрейт",
		"net.antiLagUp": "Битрейт восстановлен",
		"net.antiLagRes": "Анти-лаг: разрешение",
		"net.proto": "Протокол передачи",
		"net.proto.auto": "Авто (BUD → SCTP)",
		"net.cellRes": "Разрешение на 4G/5G",
		"net.cellRes.same": "Как на Wi-Fi",
		"net.frameDrain": "Сброс очереди кадров (Metal)",
		"net.smartUpnp": "Умный UPnP (выкл на 4G/5G)",
		"net.clientPort": "UDP-порт клиента",
		"net.failSec": "Авто-реконнект при фризе",
		"net.switchProto": "Сменить протокол",
		"net.diag.loss": "Потери",
		"net.diag.jitter": "Джиттер",
		"net.diag.good": "Стабильно",
		"net.diag.fair": "Скачки",
		"net.diag.bad": "Потери пакетов",
		// v8 Direct Connect Pro
		"direct.title": "Direct Connect Pro",
		"direct.openTools": "Wake-on-LAN и тест канала",
		"direct.vpnHint": "Активен VPN-туннель (WireGuard/Tailscale) — Parsec пойдёт напрямую через виртуальную локальную сеть.",
		"direct.routeHint": "Разбуди ПК через Wake-on-LAN или проверь реальный пинг и джиттер канала перед запуском стрима.",
		"direct.wol.title": "Wake-on-LAN (Разбудить ПК)",
		"direct.wol.mac": "MAC-адрес ПК (Ethernet)",
		"direct.wol.target": "Broadcast / IP адрес",
		"direct.wol.port": "Порт",
		"direct.wol.btn": "Разбудить ПК",
		"direct.wol.short": "Разбудить ПК",
		"direct.wol.sent": "Magic Packet отправлен на",
		"direct.wol.invalidMac": "Введи корректный MAC (напр. 30:56:0F:3A:1A:F7)",
		"direct.wol.failed": "Не удалось отправить UDP-пакет",
		"direct.ping.title": "Тест канала и прямого маршрута",
		"direct.ping.customHost": "Доп. IP:Порт дома или роутера (необязательно)",
		"direct.ping.run": "Запустить тест пинга",
		"direct.ping.running": "Замер 5 пакетов...",
		"direct.ping.short": "Тест / Direct",
		"direct.verdict.great": "Отличный канал — потянет стабильные 60 FPS!",
		"direct.verdict.fair": "Есть скачки — на 4G/5G держи 720p + H.265.",
		"direct.verdict.bad": "Сильные потери/пинг — переключи на SCTP или WireGuard-туннель.",
		"direct.verdict.offline": "Узел недоступен — проверь сеть или IP:Порт.",
		"direct.adv.title": "Расширенный маршрут ParsecSDK",
		"direct.adv.hint": "Оставь пустым для авто-режима. Заполняй только если используешь свой STUN-сервер или фиксированный адрес.",
		"net.autoProfiles": "Авто-профили Wi-Fi / 4G-5G",
		"net.wifiBitrate": "Битрейт Wi-Fi",
		"net.cellBitrate": "Битрейт 4G/5G",
		"net.wifiFps": "FPS на Wi-Fi",
		"net.cellFps": "FPS на 4G/5G",
		"net.cellH265": "Всегда H.265 на 4G/5G",
		"net.antiLag": "Анти-лаг (адаптивный битрейт)",
		"net.fastTimeout": "Таймаут быстрого коннекта",
		"net.maxReconnect": "Попыток авто-переподключения",
		"zoom.doubleTwoFinger": "Двойной тап 2 пальцами (зум)",
		"zoom.quickLevel": "Уровень быстрого зума",
		"zoom.magLevel": "Приближение лупы",
		"zoom.magSize": "Размер лупы",
		"zoom.magHint": "Тяни лупу • ЛКМ/ПКМ — клик в центр",
		"settings.cat.appearance": "Оформление и тема",
		"settings.theme": "Тема приложения",
		"settings.accent": "Акцентный цвет",
		"settings.cat.hud": "Кнопки HUD и статистика",
		"settings.hudSide": "Сторона кнопок HUD",
		"settings.hudSize": "Размер кнопок HUD",
		"settings.hudOpacity": "Прозрачность HUD",
		"settings.showHudGamepad": "Кнопка геймпада",
		"settings.showHudWork": "Кнопка рабочего режима",
		"settings.showHudZoom": "Кнопка зума и лупы",
		"settings.hideAllStats": "Скрыть всю статистику",
		"settings.cat.zoom": "Быстрый зум и лупа",
		"settings.threeFingerAction": "Тап 3 пальцами",
		"settings.cat.network": "Ускоритель соединения",
		"settings.kbdMode": "Режим клавиатуры",
		"settings.cursor.touchpad": "Тачпад",
		"settings.cursor.direct": "Прямое касание",
		"settings.rc.first": "Первый палец",
		"settings.rc.middle": "Середина",
		"settings.rc.second": "Второй палец",
		"settings.edge.off": "Выкл",
		"settings.edge.left": "Левый край",
		"settings.edge.right": "Правый край",
		"settings.auto": "Авто",
		"settings.deviceMax": "Макс (ProMotion)",
		"settings.hostDefault": "Как на ПК",
		"settings.autoConnect": "Автоподключение при запуске",
		"settings.cat.account": "Аккаунт",
		"settings.signOut": "Выйти из аккаунта",
		"settings.cat.about": "О приложении",
		"settings.version": "Версия",
		"menu.stats": "Статистика",
		"menu.statsOn": "ВКЛ",
		"menu.statsHidden": "Скрыта",
		"menu.magnifier": "Лупа (приближение)",
		"menu.reconnect": "Быстрый реконнект",
		"menu.quickZoom": "Быстрый зум",
		"dictate.paste": "Вставить",
		"dictate.pin": "Не закрывать",
		"main.hosts": "Компьютеры",
		"main.refresh": "Обновить",
		"main.connect": "Подключиться",
		"main.connecting": "Подключение...",
		"main.cancel": "Отмена",
		"main.retry": "Повторить",
		"main.noHosts": "Нет доступных компьютеров",
		"main.noHostsHint": "Убедись, что Parsec запущен на ПК и выполнен вход в тот же аккаунт.",
		"main.settings": "Настройки",
		"main.signOut": "Выйти",
		"main.attempt": "Попытка"
	]
}
