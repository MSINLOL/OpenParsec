import Foundation
import UIKit
import ParsecSDK
import Combine

// MARK: - Themes & Modes

enum VirtualGamepadTheme: String, Codable, CaseIterable, Hashable {
	case glassPro
	case classic
	case outline

	var displayName: String {
		switch self {
		case .glassPro: return "Glass Pro"
		case .classic: return "Classic"
		case .outline: return "Outline"
		}
	}
}

enum VirtualEmptyTouchMode: String, Codable, CaseIterable, Hashable {
	case passThroughMouse
	case rightStickAim
	case directMouseLook
	case block

	var displayName: String {
		switch self {
		case .passThroughMouse: return "Cursor / Touch"
		case .rightStickAim: return "Stick Pro (120Hz)"
		case .directMouseLook: return "Mouse 1:1 (FPS)"
		case .block: return "Block Empty"
		}
	}
}

enum VirtualButtonBehavior: String, Codable, CaseIterable, Hashable {
	case hold
	case toggle
	case swipeLock

	var displayName: String {
		switch self {
		case .hold: return "Hold"
		case .toggle: return "Toggle"
		case .swipeLock: return "Swipe-Lock"
		}
	}
}

enum VirtualStickCurve: String, Codable, CaseIterable, Hashable {
	case linear
	case precision
	case fast

	var displayName: String {
		switch self {
		case .linear: return "Linear"
		case .precision: return "Precision"
		case .fast: return "Fast"
		}
	}

	func apply(to magnitude: Double) -> Double {
		let m = max(0.0, min(1.0, magnitude))
		switch self {
		case .linear: return m
		case .precision: return pow(m, 1.55)
		case .fast: return pow(m, 0.72)
		}
	}
}

enum VirtualTrackpadMode: String, Codable, CaseIterable, Hashable {
	case rightStick
	case mouse

	var displayName: String {
		switch self {
		case .rightStick: return "Right Stick Camera"
		case .mouse: return "Mouse Look"
		}
	}
}

enum VirtualGyroTarget: String, Codable, CaseIterable, Hashable {
	case rightStick
	case leftStickSteer
	case mouse

	var displayName: String {
		switch self {
		case .rightStick: return "Right Stick Aim"
		case .leftStickSteer: return "Left Stick Steering"
		case .mouse: return "Mouse Look"
		}
	}
}

enum VirtualGyroActivation: String, Codable, CaseIterable, Hashable {
	case always
	case whileLT
	case whileRT
	case whileAiming

	var displayName: String {
		switch self {
		case .always: return "Always On"
		case .whileLT: return "While Holding LT"
		case .whileRT: return "While Holding RT"
		case .whileAiming: return "While Touching Aim Pad"
		}
	}
}

// MARK: - Control Actions

enum VirtualGamepadButton: String, Codable, CaseIterable, Hashable {
	case a, b, x, y
	case lb, rb
	case back, start, guide
	case l3, r3
	case dpadUp, dpadDown, dpadLeft, dpadRight

	var parsecButton: ParsecGamepadButton {
		switch self {
		case .a: return GAMEPAD_BUTTON_A
		case .b: return GAMEPAD_BUTTON_B
		case .x: return GAMEPAD_BUTTON_X
		case .y: return GAMEPAD_BUTTON_Y
		case .lb: return GAMEPAD_BUTTON_LSHOULDER
		case .rb: return GAMEPAD_BUTTON_RSHOULDER
		case .back: return GAMEPAD_BUTTON_BACK
		case .start: return GAMEPAD_BUTTON_START
		case .guide: return GAMEPAD_BUTTON_GUIDE
		case .l3: return GAMEPAD_BUTTON_LSTICK
		case .r3: return GAMEPAD_BUTTON_RSTICK
		case .dpadUp: return GAMEPAD_BUTTON_DPAD_UP
		case .dpadDown: return GAMEPAD_BUTTON_DPAD_DOWN
		case .dpadLeft: return GAMEPAD_BUTTON_DPAD_LEFT
		case .dpadRight: return GAMEPAD_BUTTON_DPAD_RIGHT
		}
	}

	var defaultLabel: String {
		switch self {
		case .a: return "A"
		case .b: return "B"
		case .x: return "X"
		case .y: return "Y"
		case .lb: return "LB"
		case .rb: return "RB"
		case .back: return "BACK"
		case .start: return "START"
		case .guide: return "HOME"
		case .l3: return "L3"
		case .r3: return "R3"
		case .dpadUp: return "▲"
		case .dpadDown: return "▼"
		case .dpadLeft: return "◀"
		case .dpadRight: return "▶"
		}
	}

	var defaultAccentHex: String? {
		switch self {
		case .a: return "#34C759"
		case .b: return "#FF453A"
		case .x: return "#0A84FF"
		case .y: return "#FFD60A"
		case .guide: return "#7D7AFF"
		default: return nil
		}
	}
}

enum VirtualTriggerSide: String, Codable, CaseIterable, Hashable {
	case lt, rt

	var parsecAxis: ParsecGamepadAxis {
		switch self {
		case .lt: return GAMEPAD_AXIS_TRIGGERL
		case .rt: return GAMEPAD_AXIS_TRIGGERR
		}
	}

	var defaultLabel: String {
		switch self {
		case .lt: return "LT"
		case .rt: return "RT"
		}
	}
}

enum VirtualMouseButton: String, Codable, CaseIterable, Hashable {
	case left, right, middle, wheelUp, wheelDown

	var defaultLabel: String {
		switch self {
		case .left: return "LMB"
		case .right: return "RMB"
		case .middle: return "MMB"
		case .wheelUp: return "WHL ▲"
		case .wheelDown: return "WHL ▼"
		}
	}

	var parsecMouseButton: ParsecMouseButton? {
		switch self {
		case .left: return MOUSE_L
		case .right: return MOUSE_R
		case .middle: return MOUSE_MIDDLE
		case .wheelUp, .wheelDown: return nil
		}
	}
}

enum VirtualComboAtom: Codable, Hashable {
	case gamepadButton(VirtualGamepadButton)
	case gamepadTrigger(VirtualTriggerSide)
	case keyboardKey(keyCode: UInt32, keyName: String)
	case mouseButton(VirtualMouseButton)

	var shortLabel: String {
		switch self {
		case .gamepadButton(let b): return b.defaultLabel
		case .gamepadTrigger(let t): return t.defaultLabel
		case .keyboardKey(_, let name): return name
		case .mouseButton(let m): return m.defaultLabel
		}
	}
}

enum VirtualControlAction: Codable, Hashable {
	case gamepadButton(VirtualGamepadButton)
	case gamepadTrigger(VirtualTriggerSide)
	case keyboardKey(keyCode: UInt32, keyName: String)
	case mouseButton(VirtualMouseButton)
	case combo([VirtualComboAtom])

	var displayName: String {
		switch self {
		case .gamepadButton(let b): return "Gamepad \(b.defaultLabel)"
		case .gamepadTrigger(let t): return "Trigger \(t.defaultLabel)"
		case .keyboardKey(_, let name): return "Key \(name)"
		case .mouseButton(let m): return "Mouse \(m.defaultLabel)"
		case .combo(let atoms): return "Combo (\(atoms.map { $0.shortLabel }.joined(separator: "+")))"
		}
	}

	var shortLabel: String {
		switch self {
		case .gamepadButton(let b): return b.defaultLabel
		case .gamepadTrigger(let t): return t.defaultLabel
		case .keyboardKey(_, let name): return name
		case .mouseButton(let m): return m.defaultLabel
		case .combo(let atoms): return atoms.map { $0.shortLabel }.joined(separator: "+")
		}
	}
}

struct VirtualRadialSlice: Identifiable, Codable, Equatable, Hashable {
	var id: UUID = UUID()
	var label: String
	var action: VirtualControlAction
	var accentHex: String? = nil
}

enum VirtualStickMode: String, Codable, CaseIterable, Hashable {
	case leftStick
	case rightStick
	case wasd

	var defaultLabel: String {
		switch self {
		case .leftStick: return "L"
		case .rightStick: return "R"
		case .wasd: return "WASD"
		}
	}

	var displayName: String {
		switch self {
		case .leftStick: return "Left Stick"
		case .rightStick: return "Right Stick"
		case .wasd: return "WASD Stick"
		}
	}
}

enum VirtualDPadMode: String, Codable, CaseIterable, Hashable {
	case gamepad
	case arrows
	case wasd

	var displayName: String {
		switch self {
		case .gamepad: return "Gamepad D-Pad"
		case .arrows: return "Arrow Keys"
		case .wasd: return "WASD Keys"
		}
	}
}

enum VirtualControlKind: Codable, Hashable {
	case button
	case thumbstick(VirtualStickMode)
	case dpad(VirtualDPadMode)
	case trackpad
	case radialMenu
}

enum VirtualButtonShape: String, Codable, CaseIterable, Hashable {
	case circle
	case pill
	case roundedRect
	case pedal

	var displayName: String {
		switch self {
		case .circle: return "Circle"
		case .pill: return "Pill"
		case .roundedRect: return "Box"
		case .pedal: return "Pedal"
		}
	}
}

// MARK: - Gyro & Touch Aim Config

struct VirtualGyroConfig: Codable, Equatable {
	var enabled: Bool = false
	var target: VirtualGyroTarget = .rightStick
	var activation: VirtualGyroActivation = .always
	var sensitivityX: Double = 1.8
	var sensitivityY: Double = 1.6
	var deadzone: Double = 0.04
	var invertX: Bool = false
	var invertY: Bool = false
	var maxSteerAngleDegrees: Double = 36.0
}

struct VirtualTouchAimConfig: Codable, Equatable {
	var sensitivityX: Double = 2.4
	var sensitivityY: Double = 2.0
	var smoothing: Double = 0.35
	var acceleration: Double = 0.30
	var stickDeadzoneBoost: Double = 0.18
	var invertY: Bool = false
	var tapAction: VirtualControlAction? = nil
}

// MARK: - Control Item

struct VirtualControlItem: Identifiable, Codable, Equatable {
	var id: UUID = UUID()
	var kind: VirtualControlKind
	var label: String
	var x: Double
	var y: Double
	var scale: Double = 1.0
	var widthScale: Double = 1.0
	var heightScale: Double = 1.0
	var opacity: Double = 0.80
	var action: VirtualControlAction?
	var shape: VirtualButtonShape = .circle
	var accentHex: String? = nil

	// Button precision options
	var behavior: VirtualButtonBehavior = .hold
	var analogTriggerSlide: Bool = false
	var turboEnabled: Bool = false
	var turboHz: Double = 10.0

	// Stick precision options
	var floatingStick: Bool = true
	var stickDeadzone: Double = 0.08
	var stickCurve: VirtualStickCurve = .linear
	var invertX: Bool = false
	var invertY: Bool = false
	var autoSprintEnabled: Bool = false
	var autoSprintThreshold: Double = 0.90

	// D-Pad precision options
	var dpadEightWay: Bool = true
	var dpadDeadzone: Double = 0.20

	// Trackpad / Touch Aim precision options
	var trackpadMode: VirtualTrackpadMode = .rightStick
	var trackpadSensitivityX: Double = 2.4
	var trackpadSensitivityY: Double = 2.0
	var trackpadSmoothing: Double = 0.35
	var trackpadAcceleration: Double = 0.30
	var trackpadDeadzoneBoost: Double = 0.18
	var trackpadInvertY: Bool = false
	var trackpadTapAction: VirtualControlAction? = nil

	// Radial Menu slices
	var radialSlices: [VirtualRadialSlice] = []

	// Backwards-compatibility shim
	var isToggle: Bool {
		get { behavior == .toggle }
		set { behavior = newValue ? .toggle : .hold }
	}

	var baseSize: CGSize {
		switch kind {
		case .button:
			switch shape {
			case .circle: return CGSize(width: 54, height: 54)
			case .pill: return CGSize(width: 76, height: 38)
			case .roundedRect: return CGSize(width: 60, height: 46)
			case .pedal: return CGSize(width: 64, height: 112)
			}
		case .thumbstick:
			return CGSize(width: 126, height: 126)
		case .dpad:
			return CGSize(width: 128, height: 128)
		case .trackpad:
			return CGSize(width: 210, height: 165)
		case .radialMenu:
			return CGSize(width: 56, height: 56)
		}
	}

	func frame(in bounds: CGRect) -> CGRect {
		let s = CGFloat(max(0.45, min(2.4, scale)))
		let ws = CGFloat(max(0.45, min(2.8, widthScale)))
		let hs = CGFloat(max(0.45, min(2.8, heightScale)))
		let w = baseSize.width * s * ws
		let h = baseSize.height * s * hs
		let cx = CGFloat(x) * bounds.width
		let cy = CGFloat(y) * bounds.height
		return CGRect(x: cx - w / 2, y: cy - h / 2, width: w, height: h)
	}
}

// MARK: - Profile

struct VirtualGamepadProfile: Identifiable, Codable, Equatable {
	var id: UUID = UUID()
	var name: String
	var theme: VirtualGamepadTheme = .glassPro
	var globalOpacity: Double = 0.82
	var hapticsEnabled: Bool = true
	var emptyTouchMode: VirtualEmptyTouchMode = .passThroughMouse
	var emptyTouchAim: VirtualTouchAimConfig = VirtualTouchAimConfig()
	var gyro: VirtualGyroConfig = VirtualGyroConfig()
	var snapToGrid: Bool = true
	var controls: [VirtualControlItem]
}

// MARK: - Global HUD & Shake Settings

struct VirtualGamepadGlobalSettings: Codable, Equatable {
	var shakeToToggleHUD: Bool = true
	var shakeSensitivity: Double = 1.0          // 0.5 (harder) ... 1.8 (easier)
	var autoHideHUDWhenGamepadOn: Bool = true
	var topEdgeSwipeForHUD: Bool = true
}

// MARK: - Common PC Keyboard Keys Catalog

struct VirtualKeyboardKeySpec: Identifiable, Hashable {
	var id: UInt32 { keyCode }
	let keyCode: UInt32
	let label: String
	let category: String

	static let catalog: [VirtualKeyboardKeySpec] = [
		VirtualKeyboardKeySpec(keyCode: 26, label: "W", category: "Action"),
		VirtualKeyboardKeySpec(keyCode: 4, label: "A", category: "Action"),
		VirtualKeyboardKeySpec(keyCode: 22, label: "S", category: "Action"),
		VirtualKeyboardKeySpec(keyCode: 7, label: "D", category: "Action"),
		VirtualKeyboardKeySpec(keyCode: 44, label: "SPACE", category: "Action"),
		VirtualKeyboardKeySpec(keyCode: 225, label: "SHIFT", category: "Action"),
		VirtualKeyboardKeySpec(keyCode: 224, label: "CTRL", category: "Action"),
		VirtualKeyboardKeySpec(keyCode: 226, label: "ALT", category: "Action"),
		VirtualKeyboardKeySpec(keyCode: 8, label: "E", category: "Action"),
		VirtualKeyboardKeySpec(keyCode: 9, label: "F", category: "Action"),
		VirtualKeyboardKeySpec(keyCode: 21, label: "R", category: "Action"),
		VirtualKeyboardKeySpec(keyCode: 20, label: "Q", category: "Action"),
		VirtualKeyboardKeySpec(keyCode: 10, label: "G", category: "Action"),
		VirtualKeyboardKeySpec(keyCode: 6, label: "C", category: "Action"),
		VirtualKeyboardKeySpec(keyCode: 25, label: "V", category: "Action"),
		VirtualKeyboardKeySpec(keyCode: 27, label: "X", category: "Action"),
		VirtualKeyboardKeySpec(keyCode: 29, label: "Z", category: "Action"),
		VirtualKeyboardKeySpec(keyCode: 41, label: "ESC", category: "Menu"),
		VirtualKeyboardKeySpec(keyCode: 43, label: "TAB", category: "Menu"),
		VirtualKeyboardKeySpec(keyCode: 40, label: "ENTER", category: "Menu"),
		VirtualKeyboardKeySpec(keyCode: 42, label: "BKSP", category: "Menu"),
		VirtualKeyboardKeySpec(keyCode: 12, label: "I", category: "Menu"),
		VirtualKeyboardKeySpec(keyCode: 16, label: "M", category: "Menu"),
		VirtualKeyboardKeySpec(keyCode: 13, label: "J", category: "Menu"),
		VirtualKeyboardKeySpec(keyCode: 14, label: "K", category: "Menu"),
		VirtualKeyboardKeySpec(keyCode: 15, label: "L", category: "Menu"),
		VirtualKeyboardKeySpec(keyCode: 5, label: "B", category: "Menu"),
		VirtualKeyboardKeySpec(keyCode: 17, label: "N", category: "Menu"),
		VirtualKeyboardKeySpec(keyCode: 18, label: "O", category: "Menu"),
		VirtualKeyboardKeySpec(keyCode: 19, label: "P", category: "Menu"),
		VirtualKeyboardKeySpec(keyCode: 23, label: "T", category: "Menu"),
		VirtualKeyboardKeySpec(keyCode: 24, label: "U", category: "Menu"),
		VirtualKeyboardKeySpec(keyCode: 28, label: "Y", category: "Menu"),
		VirtualKeyboardKeySpec(keyCode: 11, label: "H", category: "Menu"),
		VirtualKeyboardKeySpec(keyCode: 30, label: "1", category: "Numbers"),
		VirtualKeyboardKeySpec(keyCode: 31, label: "2", category: "Numbers"),
		VirtualKeyboardKeySpec(keyCode: 32, label: "3", category: "Numbers"),
		VirtualKeyboardKeySpec(keyCode: 33, label: "4", category: "Numbers"),
		VirtualKeyboardKeySpec(keyCode: 34, label: "5", category: "Numbers"),
		VirtualKeyboardKeySpec(keyCode: 35, label: "6", category: "Numbers"),
		VirtualKeyboardKeySpec(keyCode: 36, label: "7", category: "Numbers"),
		VirtualKeyboardKeySpec(keyCode: 37, label: "8", category: "Numbers"),
		VirtualKeyboardKeySpec(keyCode: 38, label: "9", category: "Numbers"),
		VirtualKeyboardKeySpec(keyCode: 39, label: "0", category: "Numbers"),
		VirtualKeyboardKeySpec(keyCode: 58, label: "F1", category: "Function"),
		VirtualKeyboardKeySpec(keyCode: 59, label: "F2", category: "Function"),
		VirtualKeyboardKeySpec(keyCode: 60, label: "F3", category: "Function"),
		VirtualKeyboardKeySpec(keyCode: 61, label: "F4", category: "Function"),
		VirtualKeyboardKeySpec(keyCode: 62, label: "F5", category: "Function"),
		VirtualKeyboardKeySpec(keyCode: 63, label: "F6", category: "Function"),
		VirtualKeyboardKeySpec(keyCode: 64, label: "F7", category: "Function"),
		VirtualKeyboardKeySpec(keyCode: 65, label: "F8", category: "Function"),
		VirtualKeyboardKeySpec(keyCode: 66, label: "F9", category: "Function"),
		VirtualKeyboardKeySpec(keyCode: 67, label: "F10", category: "Function"),
		VirtualKeyboardKeySpec(keyCode: 68, label: "F11", category: "Function"),
		VirtualKeyboardKeySpec(keyCode: 69, label: "F12", category: "Function"),
		VirtualKeyboardKeySpec(keyCode: 82, label: "UP", category: "Function"),
		VirtualKeyboardKeySpec(keyCode: 81, label: "DOWN", category: "Function"),
		VirtualKeyboardKeySpec(keyCode: 80, label: "LEFT", category: "Function"),
		VirtualKeyboardKeySpec(keyCode: 79, label: "RIGHT", category: "Function")
	]
}

// MARK: - Curated Presets

enum VirtualGamepadPresets {
	static func makeAllDefaults() -> [VirtualGamepadProfile] {
		return [
			xboxProGlassProfile(),
			xboxClassicProfile(),
			openWorldTouchAimProfile(),
			racingGyroPedalsProfile(),
			shooterWASDProfile(),
			rpgStrategyWheelProfile()
		]
	}

	// Preset 1: Modern Steam Deck / Glass Pro Xbox layout with safe Dynamic Island margins
	static func xboxProGlassProfile() -> VirtualGamepadProfile {
		VirtualGamepadProfile(
			name: "Xbox Pro (Glass)",
			theme: .glassPro,
			globalOpacity: 0.82,
			hapticsEnabled: true,
			emptyTouchMode: .rightStickAim,
			emptyTouchAim: VirtualTouchAimConfig(sensitivityX: 2.4, sensitivityY: 2.0, smoothing: 0.35, acceleration: 0.30, stickDeadzoneBoost: 0.18),
			gyro: VirtualGyroConfig(enabled: false, target: .rightStick, activation: .always, sensitivityX: 1.8, sensitivityY: 1.6),
			snapToGrid: true,
			controls: [
				VirtualControlItem(kind: .button, label: "LT", x: 0.12, y: 0.16, scale: 1.05, action: .gamepadTrigger(.lt), shape: .pill, accentHex: "#FF9F0A", behavior: .swipeLock, analogTriggerSlide: true),
				VirtualControlItem(kind: .button, label: "LB", x: 0.23, y: 0.16, scale: 0.95, action: .gamepadButton(.lb), shape: .pill),
				VirtualControlItem(kind: .button, label: "RB", x: 0.77, y: 0.16, scale: 0.95, action: .gamepadButton(.rb), shape: .pill),
				VirtualControlItem(kind: .button, label: "RT", x: 0.88, y: 0.16, scale: 1.05, action: .gamepadTrigger(.rt), shape: .pill, accentHex: "#FF9F0A", behavior: .swipeLock, analogTriggerSlide: true),

				VirtualControlItem(kind: .button, label: "BACK", x: 0.41, y: 0.12, scale: 0.78, action: .gamepadButton(.back), shape: .pill),
				VirtualControlItem(kind: .button, label: "HOME", x: 0.50, y: 0.12, scale: 0.74, action: .gamepadButton(.guide), shape: .circle, accentHex: "#7D7AFF"),
				VirtualControlItem(kind: .button, label: "START", x: 0.59, y: 0.12, scale: 0.78, action: .gamepadButton(.start), shape: .pill),

				VirtualControlItem(kind: .thumbstick(.leftStick), label: "L", x: 0.15, y: 0.72, scale: 1.02, floatingStick: true, autoSprintEnabled: true, autoSprintThreshold: 0.92),
				VirtualControlItem(kind: .dpad(.gamepad), label: "DPAD", x: 0.14, y: 0.41, scale: 0.84),
				VirtualControlItem(kind: .button, label: "L3", x: 0.27, y: 0.86, scale: 0.78, action: .gamepadButton(.l3), shape: .circle),

				VirtualControlItem(kind: .button, label: "Y", x: 0.84, y: 0.36, scale: 0.96, action: .gamepadButton(.y), shape: .circle, accentHex: "#FFD60A"),
				VirtualControlItem(kind: .button, label: "X", x: 0.77, y: 0.48, scale: 0.96, action: .gamepadButton(.x), shape: .circle, accentHex: "#0A84FF"),
				VirtualControlItem(kind: .button, label: "B", x: 0.91, y: 0.48, scale: 0.96, action: .gamepadButton(.b), shape: .circle, accentHex: "#FF453A"),
				VirtualControlItem(kind: .button, label: "A", x: 0.84, y: 0.60, scale: 0.96, action: .gamepadButton(.a), shape: .circle, accentHex: "#34C759"),
				VirtualControlItem(kind: .thumbstick(.rightStick), label: "R", x: 0.75, y: 0.79, scale: 0.92, floatingStick: true, stickCurve: .precision),
				VirtualControlItem(kind: .button, label: "R3", x: 0.63, y: 0.86, scale: 0.78, action: .gamepadButton(.r3), shape: .circle)
			]
		)
	}

	// Preset 2: Classic clean Xbox style
	static func xboxClassicProfile() -> VirtualGamepadProfile {
		var p = xboxProGlassProfile()
		p.id = UUID()
		p.name = "Xbox Classic"
		p.theme = .classic
		p.emptyTouchMode = .passThroughMouse
		return p
	}

	// Preset 3: GTA / Open World with Touch-to-Right-Stick Camera Aim + Radial Wheel + Swipe-Lock Gas
	static func openWorldTouchAimProfile() -> VirtualGamepadProfile {
		VirtualGamepadProfile(
			name: "Open World (Touch Aim)",
			theme: .glassPro,
			globalOpacity: 0.80,
			hapticsEnabled: true,
			emptyTouchMode: .rightStickAim,
			emptyTouchAim: VirtualTouchAimConfig(sensitivityX: 2.6, sensitivityY: 2.1, smoothing: 0.32, acceleration: 0.32, stickDeadzoneBoost: 0.18),
			gyro: VirtualGyroConfig(enabled: false, target: .rightStick, activation: .always, sensitivityX: 1.9, sensitivityY: 1.6),
			snapToGrid: true,
			controls: [
				VirtualControlItem(kind: .button, label: "LT", x: 0.12, y: 0.17, scale: 1.10, action: .gamepadTrigger(.lt), shape: .pill, accentHex: "#FF9F0A", behavior: .swipeLock, analogTriggerSlide: true),
				VirtualControlItem(kind: .button, label: "LB", x: 0.24, y: 0.17, scale: 0.92, action: .gamepadButton(.lb), shape: .pill),
				VirtualControlItem(kind: .button, label: "RB", x: 0.76, y: 0.17, scale: 0.92, action: .gamepadButton(.rb), shape: .pill),
				VirtualControlItem(kind: .button, label: "RT", x: 0.88, y: 0.17, scale: 1.10, action: .gamepadTrigger(.rt), shape: .pill, accentHex: "#FF9F0A", behavior: .swipeLock, analogTriggerSlide: true),

				VirtualControlItem(kind: .thumbstick(.leftStick), label: "L", x: 0.15, y: 0.72, scale: 1.06, floatingStick: true, autoSprintEnabled: true, autoSprintThreshold: 0.90),
				VirtualControlItem(kind: .dpad(.gamepad), label: "DPAD", x: 0.14, y: 0.42, scale: 0.80),

				// Dedicated Touch-to-Right-Stick Aim Pad
				VirtualControlItem(kind: .trackpad, label: "TOUCH AIM", x: 0.64, y: 0.62, scale: 1.15, opacity: 0.42, trackpadMode: .rightStick, trackpadSensitivityX: 2.6, trackpadSensitivityY: 2.1, trackpadSmoothing: 0.32, trackpadAcceleration: 0.32, trackpadDeadzoneBoost: 0.18, trackpadTapAction: .gamepadButton(.r3)),

				VirtualControlItem(kind: .button, label: "Y", x: 0.85, y: 0.37, scale: 0.94, action: .gamepadButton(.y), shape: .circle, accentHex: "#FFD60A"),
				VirtualControlItem(kind: .button, label: "X", x: 0.78, y: 0.49, scale: 0.94, action: .gamepadButton(.x), shape: .circle, accentHex: "#0A84FF"),
				VirtualControlItem(kind: .button, label: "B", x: 0.92, y: 0.49, scale: 0.94, action: .gamepadButton(.b), shape: .circle, accentHex: "#FF453A"),
				VirtualControlItem(kind: .button, label: "A", x: 0.85, y: 0.61, scale: 0.98, action: .gamepadButton(.a), shape: .circle, accentHex: "#34C759"),

				// Quick Radial Wheel (Back, Start, L3, R3, LB+RB)
				VirtualControlItem(
					kind: .radialMenu,
					label: "WHEEL",
					x: 0.88,
					y: 0.83,
					scale: 1.0,
					accentHex: "#5AC8FA",
					radialSlices: [
						VirtualRadialSlice(label: "PAUSE", action: .gamepadButton(.start)),
						VirtualRadialSlice(label: "CAM", action: .gamepadButton(.back)),
						VirtualRadialSlice(label: "HORN", action: .gamepadButton(.l3)),
						VirtualRadialSlice(label: "LOOK", action: .gamepadButton(.r3)),
						VirtualRadialSlice(label: "SPECIAL", action: .combo([.gamepadButton(.l3), .gamepadButton(.r3)]), accentHex: "#FF9F0A"),
						VirtualRadialSlice(label: "HOME", action: .gamepadButton(.guide), accentHex: "#7D7AFF")
					]
				)
			]
		)
	}

	// Preset 4: Racing with Gyro Steering + Analog Gas/Brake Pedals + Swipe-Lock Cruise
	static func racingGyroPedalsProfile() -> VirtualGamepadProfile {
		VirtualGamepadProfile(
			name: "Racing (Gyro + Pedals)",
			theme: .glassPro,
			globalOpacity: 0.80,
			hapticsEnabled: true,
			emptyTouchMode: .rightStickAim,
			gyro: VirtualGyroConfig(enabled: true, target: .leftStickSteer, activation: .always, sensitivityX: 1.0, sensitivityY: 1.0, deadzone: 0.04, maxSteerAngleDegrees: 36.0),
			snapToGrid: true,
			controls: [
				VirtualControlItem(kind: .thumbstick(.leftStick), label: "STEER", x: 0.16, y: 0.72, scale: 1.05, floatingStick: true),
				VirtualControlItem(kind: .button, label: "BRAKE", x: 0.78, y: 0.72, scale: 1.05, action: .gamepadTrigger(.lt), shape: .pedal, accentHex: "#FF453A", behavior: .hold, analogTriggerSlide: true),
				VirtualControlItem(kind: .button, label: "GAS", x: 0.90, y: 0.70, scale: 1.12, action: .gamepadTrigger(.rt), shape: .pedal, accentHex: "#34C759", behavior: .swipeLock, analogTriggerSlide: true),
				VirtualControlItem(kind: .button, label: "DRIFT", x: 0.77, y: 0.36, scale: 0.98, action: .gamepadButton(.a), shape: .circle, accentHex: "#FF9F0A"),
				VirtualControlItem(kind: .button, label: "NITRO", x: 0.89, y: 0.36, scale: 0.98, action: .gamepadButton(.b), shape: .circle, accentHex: "#0A84FF"),
				VirtualControlItem(kind: .button, label: "GEAR -", x: 0.12, y: 0.22, scale: 0.90, action: .gamepadButton(.lb), shape: .pill),
				VirtualControlItem(kind: .button, label: "GEAR +", x: 0.24, y: 0.22, scale: 0.90, action: .gamepadButton(.rb), shape: .pill),
				VirtualControlItem(kind: .button, label: "CAM", x: 0.44, y: 0.13, scale: 0.80, action: .gamepadButton(.back), shape: .pill),
				VirtualControlItem(kind: .button, label: "PAUSE", x: 0.56, y: 0.13, scale: 0.80, action: .gamepadButton(.start), shape: .pill),
				VirtualControlItem(kind: .button, label: "REAR", x: 0.34, y: 0.85, scale: 0.82, action: .gamepadButton(.r3), shape: .circle)
			]
		)
	}

	// Preset 5: Shooter (WASD + Mouse Aim Pad + Auto-Sprint + Radial Weapon Wheel)
	static func shooterWASDProfile() -> VirtualGamepadProfile {
		VirtualGamepadProfile(
			name: "Shooter (WASD + Mouse)",
			theme: .glassPro,
			globalOpacity: 0.78,
			hapticsEnabled: true,
			emptyTouchMode: .passThroughMouse,
			gyro: VirtualGyroConfig(enabled: false, target: .mouse, activation: .always, sensitivityX: 1.8, sensitivityY: 1.6),
			snapToGrid: true,
			controls: [
				VirtualControlItem(kind: .thumbstick(.wasd), label: "WASD", x: 0.15, y: 0.70, scale: 1.05, floatingStick: true, autoSprintEnabled: true, autoSprintThreshold: 0.88),
				VirtualControlItem(kind: .button, label: "SPRINT", x: 0.11, y: 0.35, scale: 0.88, action: .combo([.keyboardKey(keyCode: 225, keyName: "SHIFT"), .keyboardKey(keyCode: 26, keyName: "W")]), shape: .pill, accentHex: "#34C759", behavior: .toggle),
				VirtualControlItem(kind: .button, label: "CROUCH", x: 0.23, y: 0.35, scale: 0.84, action: .keyboardKey(keyCode: 224, keyName: "CTRL"), shape: .pill, behavior: .toggle),

				VirtualControlItem(kind: .trackpad, label: "AIM PAD", x: 0.66, y: 0.60, scale: 1.20, opacity: 0.40, trackpadMode: .mouse, trackpadSensitivityX: 1.5, trackpadSensitivityY: 1.35, trackpadTapAction: .mouseButton(.left)),

				VirtualControlItem(kind: .button, label: "FIRE", x: 0.89, y: 0.54, scale: 1.12, action: .mouseButton(.left), shape: .circle, accentHex: "#FF453A", behavior: .swipeLock),
				VirtualControlItem(kind: .button, label: "AIM", x: 0.89, y: 0.30, scale: 0.96, action: .mouseButton(.right), shape: .circle, accentHex: "#FF9F0A", behavior: .toggle),
				VirtualControlItem(kind: .button, label: "JUMP", x: 0.87, y: 0.80, scale: 0.95, action: .keyboardKey(keyCode: 44, keyName: "SPACE"), shape: .pill, accentHex: "#34C759"),
				VirtualControlItem(kind: .button, label: "R", x: 0.77, y: 0.24, scale: 0.84, action: .keyboardKey(keyCode: 21, keyName: "R"), shape: .circle, accentHex: "#0A84FF"),
				VirtualControlItem(kind: .button, label: "E", x: 0.67, y: 0.24, scale: 0.84, action: .keyboardKey(keyCode: 8, keyName: "E"), shape: .circle),

				VirtualControlItem(
					kind: .radialMenu,
					label: "KEYS",
					x: 0.47,
					y: 0.85,
					scale: 0.96,
					accentHex: "#5AC8FA",
					radialSlices: [
						VirtualRadialSlice(label: "1", action: .keyboardKey(keyCode: 30, keyName: "1")),
						VirtualRadialSlice(label: "2", action: .keyboardKey(keyCode: 31, keyName: "2")),
						VirtualRadialSlice(label: "3", action: .keyboardKey(keyCode: 32, keyName: "3")),
						VirtualRadialSlice(label: "G", action: .keyboardKey(keyCode: 10, keyName: "G"), accentHex: "#FF9F0A"),
						VirtualRadialSlice(label: "TAB", action: .keyboardKey(keyCode: 43, keyName: "TAB")),
						VirtualRadialSlice(label: "ESC", action: .keyboardKey(keyCode: 41, keyName: "ESC"), accentHex: "#FF453A")
					]
				)
			]
		)
	}

	// Preset 6: RPG / Strategy with Radial Wheel + clean viewport
	static func rpgStrategyWheelProfile() -> VirtualGamepadProfile {
		VirtualGamepadProfile(
			name: "RPG / Strategy",
			theme: .outline,
			globalOpacity: 0.78,
			hapticsEnabled: true,
			emptyTouchMode: .passThroughMouse,
			snapToGrid: true,
			controls: [
				VirtualControlItem(kind: .button, label: "SPACE", x: 0.11, y: 0.84, scale: 0.96, action: .keyboardKey(keyCode: 44, keyName: "SPACE"), shape: .pill, accentHex: "#34C759"),
				VirtualControlItem(kind: .button, label: "SHIFT", x: 0.11, y: 0.68, scale: 0.84, action: .keyboardKey(keyCode: 225, keyName: "SHIFT"), shape: .pill, behavior: .toggle),
				VirtualControlItem(kind: .button, label: "ALT", x: 0.11, y: 0.52, scale: 0.84, action: .keyboardKey(keyCode: 226, keyName: "ALT"), shape: .pill, behavior: .toggle),
				VirtualControlItem(kind: .button, label: "LMB", x: 0.89, y: 0.72, scale: 0.96, action: .mouseButton(.left), shape: .circle, accentHex: "#0A84FF"),
				VirtualControlItem(kind: .button, label: "RMB", x: 0.89, y: 0.50, scale: 0.96, action: .mouseButton(.right), shape: .circle, accentHex: "#FF9F0A"),
				VirtualControlItem(
					kind: .radialMenu,
					label: "MENU",
					x: 0.89,
					y: 0.25,
					scale: 0.96,
					accentHex: "#5AC8FA",
					radialSlices: [
						VirtualRadialSlice(label: "SAVE", action: .keyboardKey(keyCode: 62, keyName: "F5"), accentHex: "#34C759"),
						VirtualRadialSlice(label: "LOAD", action: .keyboardKey(keyCode: 66, keyName: "F9"), accentHex: "#FF9F0A"),
						VirtualRadialSlice(label: "INV", action: .keyboardKey(keyCode: 12, keyName: "I")),
						VirtualRadialSlice(label: "MAP", action: .keyboardKey(keyCode: 16, keyName: "M")),
						VirtualRadialSlice(label: "TAB", action: .keyboardKey(keyCode: 43, keyName: "TAB")),
						VirtualRadialSlice(label: "ESC", action: .keyboardKey(keyCode: 41, keyName: "ESC"), accentHex: "#FF453A")
					]
				)
			]
		)
	}
}

// MARK: - Store

final class VirtualGamepadStore: ObservableObject {
	static let shared = VirtualGamepadStore()

	private let profilesKey = "virtualGamepad.profiles.v3"
	private let activeIdKey = "virtualGamepad.activeProfileId.v3"
	private let enabledKey = "virtualGamepad.enabled.v1"
	private let globalSettingsKey = "virtualGamepad.globalSettings.v2"

	@Published var profiles: [VirtualGamepadProfile] = []
	@Published var activeProfileId: UUID = UUID()
	@Published var globalSettings: VirtualGamepadGlobalSettings = VirtualGamepadGlobalSettings() {
		didSet {
			saveGlobalSettings()
		}
	}
	@Published var isVisible: Bool = false {
		didSet {
			UserDefaults.standard.set(isVisible, forKey: enabledKey)
			if !isVisible && isEditing {
				isEditing = false
			}
		}
	}
	@Published var isEditing: Bool = false {
		didSet {
			if !isEditing {
				selectedControlId = nil
			}
		}
	}
	@Published var selectedControlId: UUID? = nil

	private init() {
		load()
	}

	var activeProfileIndex: Int {
		if let idx = profiles.firstIndex(where: { $0.id == activeProfileId }) {
			return idx
		}
		return 0
	}

	var activeProfile: VirtualGamepadProfile {
		get {
			guard !profiles.isEmpty else {
				let defaults = VirtualGamepadPresets.makeAllDefaults()
				profiles = defaults
				activeProfileId = defaults[0].id
				return defaults[0]
			}
			return profiles[activeProfileIndex]
		}
		set {
			guard !profiles.isEmpty else { return }
			profiles[activeProfileIndex] = newValue
			save()
		}
	}

	var selectedControl: VirtualControlItem? {
		guard let id = selectedControlId else { return nil }
		return activeProfile.controls.first(where: { $0.id == id })
	}

	func selectProfile(_ id: UUID) {
		guard profiles.contains(where: { $0.id == id }) else { return }
		activeProfileId = id
		selectedControlId = nil
		save()
	}

	func addControl(_ item: VirtualControlItem) {
		var profile = activeProfile
		profile.controls.append(item)
		activeProfile = profile
		selectedControlId = item.id
	}

	func duplicateControl(id: UUID) {
		var profile = activeProfile
		guard let item = profile.controls.first(where: { $0.id == id }) else { return }
		var copy = item
		copy.id = UUID()
		copy.x = min(0.94, item.x + 0.06)
		copy.y = min(0.92, item.y + 0.06)
		profile.controls.append(copy)
		activeProfile = profile
		selectedControlId = copy.id
	}

	func updateControl(_ item: VirtualControlItem) {
		var profile = activeProfile
		if let idx = profile.controls.firstIndex(where: { $0.id == item.id }) {
			profile.controls[idx] = item
			activeProfile = profile
		}
	}

	func moveControl(id: UUID, x: Double, y: Double) {
		var profile = activeProfile
		if let idx = profile.controls.firstIndex(where: { $0.id == id }) {
			profile.controls[idx].x = max(0.04, min(0.96, x))
			profile.controls[idx].y = max(0.06, min(0.94, y))
			activeProfile = profile
		}
	}

	func deleteControl(id: UUID) {
		var profile = activeProfile
		profile.controls.removeAll { $0.id == id }
		activeProfile = profile
		if selectedControlId == id {
			selectedControlId = nil
		}
	}

	func createNewProfile(name: String, copyCurrent: Bool) {
		let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
		let finalName = trimmed.isEmpty ? "Custom \(profiles.count + 1)" : trimmed
		let controls = copyCurrent ? activeProfile.controls.map { item -> VirtualControlItem in
			var copy = item
			copy.id = UUID()
			return copy
		} : []
		let newProfile = VirtualGamepadProfile(
			name: finalName,
			theme: activeProfile.theme,
			globalOpacity: activeProfile.globalOpacity,
			hapticsEnabled: activeProfile.hapticsEnabled,
			emptyTouchMode: activeProfile.emptyTouchMode,
			emptyTouchAim: activeProfile.emptyTouchAim,
			gyro: activeProfile.gyro,
			snapToGrid: activeProfile.snapToGrid,
			controls: controls
		)
		profiles.append(newProfile)
		activeProfileId = newProfile.id
		selectedControlId = nil
		save()
	}

	func renameProfile(id: UUID, newName: String) {
		let trimmed = newName.trimmingCharacters(in: .whitespacesAndNewlines)
		guard !trimmed.isEmpty, let idx = profiles.firstIndex(where: { $0.id == id }) else { return }
		profiles[idx].name = trimmed
		save()
	}

	func deleteProfile(id: UUID) {
		guard profiles.count > 1 else { return }
		profiles.removeAll { $0.id == id }
		if activeProfileId == id {
			activeProfileId = profiles[0].id
		}
		selectedControlId = nil
		save()
	}

	func resetCurrentProfileToDefault() {
		let currentName = activeProfile.name
		let defaults = VirtualGamepadPresets.makeAllDefaults()
		let match = defaults.first(where: { $0.name == currentName }) ?? defaults[0]
		var updated = activeProfile
		updated.theme = match.theme
		updated.controls = match.controls
		updated.globalOpacity = match.globalOpacity
		updated.hapticsEnabled = match.hapticsEnabled
		updated.emptyTouchMode = match.emptyTouchMode
		updated.emptyTouchAim = match.emptyTouchAim
		updated.gyro = match.gyro
		activeProfile = updated
		selectedControlId = nil
	}

	func exportActiveProfileJSON() -> String? {
		let encoder = JSONEncoder()
		encoder.outputFormatting = [.prettyPrinted]
		guard let data = try? encoder.encode(activeProfile) else { return nil }
		return String(data: data, encoding: .utf8)
	}

	@discardableResult
	func importProfileJSON(_ json: String) -> Bool {
		guard let data = json.data(using: .utf8),
			  var decoded = try? JSONDecoder().decode(VirtualGamepadProfile.self, from: data) else {
			return false
		}
		decoded.id = UUID()
		decoded.controls = decoded.controls.map { item in
			var c = item
			c.id = UUID()
			return c
		}
		profiles.append(decoded)
		activeProfileId = decoded.id
		selectedControlId = nil
		save()
		return true
	}

	func save() {
		if let data = try? JSONEncoder().encode(profiles) {
			UserDefaults.standard.set(data, forKey: profilesKey)
		}
		UserDefaults.standard.set(activeProfileId.uuidString, forKey: activeIdKey)
	}

	private func saveGlobalSettings() {
		if let data = try? JSONEncoder().encode(globalSettings) {
			UserDefaults.standard.set(data, forKey: globalSettingsKey)
		}
	}

	private func load() {
		if let data = UserDefaults.standard.data(forKey: profilesKey),
		   let decoded = try? JSONDecoder().decode([VirtualGamepadProfile].self, from: data),
		   !decoded.isEmpty {
			profiles = decoded
		} else {
			profiles = VirtualGamepadPresets.makeAllDefaults()
			save()
		}

		if let idStr = UserDefaults.standard.string(forKey: activeIdKey),
		   let uuid = UUID(uuidString: idStr),
		   profiles.contains(where: { $0.id == uuid }) {
			activeProfileId = uuid
		} else {
			activeProfileId = profiles[0].id
		}

		if let gData = UserDefaults.standard.data(forKey: globalSettingsKey),
		   let gDecoded = try? JSONDecoder().decode(VirtualGamepadGlobalSettings.self, from: gData) {
			globalSettings = gDecoded
		}

		isVisible = UserDefaults.standard.bool(forKey: enabledKey)
	}
}

// MARK: - Color Hex Helper

extension UIColor {
	static func fromHex(_ hex: String?) -> UIColor? {
		guard let hex = hex else { return nil }
		let cleaned = hex.trimmingCharacters(in: CharacterSet.alphanumerics.inverted)
		guard cleaned.count == 6, let val = UInt64(cleaned, radix: 16) else { return nil }
		let r = CGFloat((val & 0xFF0000) >> 16) / 255.0
		let g = CGFloat((val & 0x00FF00) >> 8) / 255.0
		let b = CGFloat(val & 0x0000FF) / 255.0
		return UIColor(red: r, green: g, blue: b, alpha: 1.0)
	}
}
