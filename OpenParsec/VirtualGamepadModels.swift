import Foundation
import UIKit
import ParsecSDK
import Combine

// MARK: - Live Stream Telemetry (shared for Mini Gaming Stats Badge)

final class StreamTelemetry: ObservableObject {
	static let shared = StreamTelemetry()
	@Published var networkMs: Double = 0
	@Published var drawFps: Int = 0
	@Published var bitrateMbps: Double = 0
	@Published var isConnected: Bool = false

	private init() {}
}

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
	case autoHoldLock

	var displayName: String {
		switch self {
		case .hold: return "Hold"
		case .toggle: return "Toggle"
		case .swipeLock: return "Swipe-Lock"
		case .autoHoldLock: return "Auto-Lock"
		}
	}
}

enum VirtualTriggerTravelMode: String, Codable, CaseIterable, Hashable {
	case slider
	case smoothRamp
	case dualGasBrake

	var displayName: String {
		switch self {
		case .slider: return "Slider 0–100%"
		case .smoothRamp: return "Smooth Ramp"
		case .dualGasBrake: return "Gas / Brake"
		}
	}
}

enum VirtualTriggerCurve: String, Codable, CaseIterable, Hashable {
	case linear
	case softDrift
	case sport

	var displayName: String {
		switch self {
		case .linear: return "Linear"
		case .softDrift: return "Soft / Drift"
		case .sport: return "Sport"
		}
	}

	func apply(to value: Double) -> Double {
		let v = max(0.0, min(1.0, value))
		switch self {
		case .linear: return v
		case .softDrift: return pow(v, 1.72)
		case .sport: return pow(v, 0.68)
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

struct VirtualMacroStep: Identifiable, Codable, Hashable {
	var id: UUID = UUID()
	var atom: VirtualComboAtom
	var holdMs: Int = 55
	var delayAfterMs: Int = 60
}

enum VirtualControlAction: Codable, Hashable {
	case gamepadButton(VirtualGamepadButton)
	case gamepadTrigger(VirtualTriggerSide)
	case keyboardKey(keyCode: UInt32, keyName: String)
	case mouseButton(VirtualMouseButton)
	case combo([VirtualComboAtom])
	case macro([VirtualMacroStep])
	case switchProfile(profileName: String)
	case cycleNextProfile
	case holdProfileLayer(profileName: String)
	case sniperSens(multiplier: Double)
	case scopeZoom(zoom: Double, sensMultiplier: Double)
	case toggleGyro
	case recenterGyro

	var displayName: String {
		switch self {
		case .gamepadButton(let b): return "Gamepad \(b.defaultLabel)"
		case .gamepadTrigger(let t): return "Trigger \(t.defaultLabel)"
		case .keyboardKey(_, let name): return "Key \(name)"
		case .mouseButton(let m): return "Mouse \(m.defaultLabel)"
		case .combo(let atoms): return "Combo (\(atoms.map { $0.shortLabel }.joined(separator: "+")))"
		case .macro(let steps): return "Macro (\(steps.map { $0.atom.shortLabel }.joined(separator: " → ")))"
		case .switchProfile(let name): return "Switch → \(name)"
		case .cycleNextProfile: return "Cycle Next Profile"
		case .holdProfileLayer(let name): return "Hold Layer → \(name)"
		case .sniperSens(let mult): return String(format: "Sniper Aim (%.0f%%)", mult * 100)
		case .scopeZoom(let zoom, _): return String(format: "Scope Zoom (%.1fx)", zoom)
		case .toggleGyro: return "Toggle Gyroscope"
		case .recenterGyro: return "Recenter Gyro"
		}
	}

	var shortLabel: String {
		switch self {
		case .gamepadButton(let b): return b.defaultLabel
		case .gamepadTrigger(let t): return t.defaultLabel
		case .keyboardKey(_, let name): return name
		case .mouseButton(let m): return m.defaultLabel
		case .combo(let atoms): return atoms.map { $0.shortLabel }.joined(separator: "+")
		case .macro(let steps): return steps.first?.atom.shortLabel ?? "MACRO"
		case .switchProfile(let name): return String(name.prefix(8))
		case .cycleNextProfile: return "NEXT"
		case .holdProfileLayer(let name): return String(name.prefix(8))
		case .sniperSens: return "FOCUS"
		case .scopeZoom: return "SCOPE"
		case .toggleGyro: return "GYRO"
		case .recenterGyro: return "ZERO"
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
	case diamond
	case hexagon
	case arcSector
	case ring

	var displayName: String {
		switch self {
		case .circle: return "Circle"
		case .pill: return "Pill"
		case .roundedRect: return "Box"
		case .pedal: return "Pedal"
		case .diamond: return "Diamond"
		case .hexagon: return "Hexagon"
		case .arcSector: return "Arc"
		case .ring: return "Ring"
		}
	}
}

// MARK: - Style Snapshot (Copy / Paste Button Style)

struct VirtualControlStyle: Equatable {
	var shape: VirtualButtonShape
	var opacity: Double
	var accentHex: String?
	var fillHex: String?
	var borderHex: String?
	var textHex: String?
	var borderWidth: Double
	var cornerRadiusOverride: Double?
	var fontSizeScale: Double
	var rotationDegrees: Double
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

	// Deep per-button visual customization (v4 / v4.5)
	var sfSymbol: String? = nil
	var fillHex: String? = nil
	var borderHex: String? = nil
	var textHex: String? = nil
	var borderWidth: Double = 1.9
	var cornerRadiusOverride: Double? = nil
	var fontSizeScale: Double = 1.0
	var rotationDegrees: Double = 0.0
	var isPositionLocked: Bool = false

	// Multi-action Steam Input bindings (v4)
	var longPressAction: VirtualControlAction? = nil
	var longPressDelay: Double = 0.40
	var doubleTapAction: VirtualControlAction? = nil

	// Button behavior options
	var behavior: VirtualButtonBehavior = .hold
	var autoLockSeconds: Double = 1.2
	var analogTriggerSlide: Bool = false
	var triggerTravelMode: VirtualTriggerTravelMode = .slider
	var triggerCurve: VirtualTriggerCurve = .linear
	var triggerRampSeconds: Double = 0.85
	var triggerHapticDetents: Bool = true
	var turboEnabled: Bool = false
	var turboHz: Double = 10.0

	// Optical Scope Zoom on Hold (v6)
	var scopeZoomOnHold: Bool = false
	var scopeZoomScale: Double = 2.0
	var scopeSensMultiplier: Double = 0.45
	var scopeShowReticle: Bool = true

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

	// Radial Menu / Circular Ring Pad options
	var radialSlices: [VirtualRadialSlice] = []
	var radialAlwaysOpen: Bool = false
	var radialRadiusScale: Double = 1.0
	var radialCenterAction: VirtualControlAction? = nil

	var isToggle: Bool {
		get { behavior == .toggle }
		set { behavior = newValue ? .toggle : .hold }
	}

	var hasSecondaryActions: Bool {
		longPressAction != nil || doubleTapAction != nil
	}

	var styleSnapshot: VirtualControlStyle {
		VirtualControlStyle(
			shape: shape,
			opacity: opacity,
			accentHex: accentHex,
			fillHex: fillHex,
			borderHex: borderHex,
			textHex: textHex,
			borderWidth: borderWidth,
			cornerRadiusOverride: cornerRadiusOverride,
			fontSizeScale: fontSizeScale,
			rotationDegrees: rotationDegrees
		)
	}

	mutating func applyStyle(_ s: VirtualControlStyle) {
		shape = s.shape
		opacity = s.opacity
		accentHex = s.accentHex
		fillHex = s.fillHex
		borderHex = s.borderHex
		textHex = s.textHex
		borderWidth = s.borderWidth
		cornerRadiusOverride = s.cornerRadiusOverride
		fontSizeScale = s.fontSizeScale
		rotationDegrees = s.rotationDegrees
	}

	var baseSize: CGSize {
		switch kind {
		case .button:
			switch shape {
			case .circle: return CGSize(width: 54, height: 54)
			case .pill: return CGSize(width: 76, height: 38)
			case .roundedRect: return CGSize(width: 60, height: 46)
			case .pedal: return CGSize(width: 64, height: 112)
			case .diamond: return CGSize(width: 58, height: 58)
			case .hexagon: return CGSize(width: 58, height: 54)
			case .arcSector: return CGSize(width: 82, height: 48)
			case .ring: return CGSize(width: 62, height: 62)
			}
		case .thumbstick:
			return CGSize(width: 126, height: 126)
		case .dpad:
			return CGSize(width: 128, height: 128)
		case .trackpad:
			return CGSize(width: 210, height: 165)
		case .radialMenu:
			if radialAlwaysOpen {
				let d = CGFloat(156.0 * max(0.6, min(1.8, radialRadiusScale)))
				return CGSize(width: d, height: d)
			}
			return CGSize(width: 56, height: 56)
		}
	}

	func frame(in bounds: CGRect, masterScale: Double = 1.0) -> CGRect {
		let ms = CGFloat(max(0.65, min(1.40, masterScale)))
		let s = CGFloat(max(0.45, min(2.4, scale))) * ms
		let ws = CGFloat(max(0.45, min(2.8, widthScale)))
		let hs = CGFloat(max(0.45, min(2.8, heightScale)))
		let w = baseSize.width * s * ws
		let h = baseSize.height * s * hs
		let cx = CGFloat(x) * bounds.width
		let cy = CGFloat(y) * bounds.height
		return CGRect(x: cx - w / 2, y: cy - h / 2, width: w, height: h)
	}

	enum CodingKeys: String, CodingKey {
		case id, kind, label, x, y, scale, widthScale, heightScale, opacity, action, shape, accentHex
		case sfSymbol, fillHex, borderHex, textHex, borderWidth, cornerRadiusOverride, fontSizeScale, rotationDegrees, isPositionLocked
		case longPressAction, longPressDelay, doubleTapAction
		case behavior, autoLockSeconds, analogTriggerSlide, triggerTravelMode, triggerCurve, triggerRampSeconds, triggerHapticDetents, turboEnabled, turboHz
		case scopeZoomOnHold, scopeZoomScale, scopeSensMultiplier, scopeShowReticle
		case floatingStick, stickDeadzone, stickCurve, invertX, invertY, autoSprintEnabled, autoSprintThreshold
		case dpadEightWay, dpadDeadzone
		case trackpadMode, trackpadSensitivityX, trackpadSensitivityY, trackpadSmoothing, trackpadAcceleration, trackpadDeadzoneBoost, trackpadInvertY, trackpadTapAction
		case radialSlices, radialAlwaysOpen, radialRadiusScale, radialCenterAction
	}
}

extension VirtualControlItem {
	init(from decoder: Decoder) throws {
		let c = try decoder.container(keyedBy: CodingKeys.self)
		id = try c.decodeIfPresent(UUID.self, forKey: .id) ?? UUID()
		kind = try c.decode(VirtualControlKind.self, forKey: .kind)
		label = try c.decodeIfPresent(String.self, forKey: .label) ?? ""
		x = try c.decode(Double.self, forKey: .x)
		y = try c.decode(Double.self, forKey: .y)
		scale = try c.decodeIfPresent(Double.self, forKey: .scale) ?? 1.0
		widthScale = try c.decodeIfPresent(Double.self, forKey: .widthScale) ?? 1.0
		heightScale = try c.decodeIfPresent(Double.self, forKey: .heightScale) ?? 1.0
		opacity = try c.decodeIfPresent(Double.self, forKey: .opacity) ?? 0.80
		action = try c.decodeIfPresent(VirtualControlAction.self, forKey: .action)
		shape = try c.decodeIfPresent(VirtualButtonShape.self, forKey: .shape) ?? .circle
		accentHex = try c.decodeIfPresent(String.self, forKey: .accentHex)

		sfSymbol = try c.decodeIfPresent(String.self, forKey: .sfSymbol)
		fillHex = try c.decodeIfPresent(String.self, forKey: .fillHex)
		borderHex = try c.decodeIfPresent(String.self, forKey: .borderHex)
		textHex = try c.decodeIfPresent(String.self, forKey: .textHex)
		borderWidth = try c.decodeIfPresent(Double.self, forKey: .borderWidth) ?? 1.9
		cornerRadiusOverride = try c.decodeIfPresent(Double.self, forKey: .cornerRadiusOverride)
		fontSizeScale = try c.decodeIfPresent(Double.self, forKey: .fontSizeScale) ?? 1.0
		rotationDegrees = try c.decodeIfPresent(Double.self, forKey: .rotationDegrees) ?? 0.0
		isPositionLocked = try c.decodeIfPresent(Bool.self, forKey: .isPositionLocked) ?? false

		longPressAction = try c.decodeIfPresent(VirtualControlAction.self, forKey: .longPressAction)
		longPressDelay = try c.decodeIfPresent(Double.self, forKey: .longPressDelay) ?? 0.40
		doubleTapAction = try c.decodeIfPresent(VirtualControlAction.self, forKey: .doubleTapAction)

		behavior = try c.decodeIfPresent(VirtualButtonBehavior.self, forKey: .behavior) ?? .hold
		autoLockSeconds = try c.decodeIfPresent(Double.self, forKey: .autoLockSeconds) ?? 1.2
		analogTriggerSlide = try c.decodeIfPresent(Bool.self, forKey: .analogTriggerSlide) ?? false
		triggerTravelMode = try c.decodeIfPresent(VirtualTriggerTravelMode.self, forKey: .triggerTravelMode) ?? .slider
		triggerCurve = try c.decodeIfPresent(VirtualTriggerCurve.self, forKey: .triggerCurve) ?? .linear
		triggerRampSeconds = try c.decodeIfPresent(Double.self, forKey: .triggerRampSeconds) ?? 0.85
		triggerHapticDetents = try c.decodeIfPresent(Bool.self, forKey: .triggerHapticDetents) ?? true
		turboEnabled = try c.decodeIfPresent(Bool.self, forKey: .turboEnabled) ?? false
		turboHz = try c.decodeIfPresent(Double.self, forKey: .turboHz) ?? 10.0

		scopeZoomOnHold = try c.decodeIfPresent(Bool.self, forKey: .scopeZoomOnHold) ?? false
		scopeZoomScale = try c.decodeIfPresent(Double.self, forKey: .scopeZoomScale) ?? 2.0
		scopeSensMultiplier = try c.decodeIfPresent(Double.self, forKey: .scopeSensMultiplier) ?? 0.45
		scopeShowReticle = try c.decodeIfPresent(Bool.self, forKey: .scopeShowReticle) ?? true

		floatingStick = try c.decodeIfPresent(Bool.self, forKey: .floatingStick) ?? true
		stickDeadzone = try c.decodeIfPresent(Double.self, forKey: .stickDeadzone) ?? 0.08
		stickCurve = try c.decodeIfPresent(VirtualStickCurve.self, forKey: .stickCurve) ?? .linear
		invertX = try c.decodeIfPresent(Bool.self, forKey: .invertX) ?? false
		invertY = try c.decodeIfPresent(Bool.self, forKey: .invertY) ?? false
		autoSprintEnabled = try c.decodeIfPresent(Bool.self, forKey: .autoSprintEnabled) ?? false
		autoSprintThreshold = try c.decodeIfPresent(Double.self, forKey: .autoSprintThreshold) ?? 0.90

		dpadEightWay = try c.decodeIfPresent(Bool.self, forKey: .dpadEightWay) ?? true
		dpadDeadzone = try c.decodeIfPresent(Double.self, forKey: .dpadDeadzone) ?? 0.20

		trackpadMode = try c.decodeIfPresent(VirtualTrackpadMode.self, forKey: .trackpadMode) ?? .rightStick
		trackpadSensitivityX = try c.decodeIfPresent(Double.self, forKey: .trackpadSensitivityX) ?? 2.4
		trackpadSensitivityY = try c.decodeIfPresent(Double.self, forKey: .trackpadSensitivityY) ?? 2.0
		trackpadSmoothing = try c.decodeIfPresent(Double.self, forKey: .trackpadSmoothing) ?? 0.35
		trackpadAcceleration = try c.decodeIfPresent(Double.self, forKey: .trackpadAcceleration) ?? 0.30
		trackpadDeadzoneBoost = try c.decodeIfPresent(Double.self, forKey: .trackpadDeadzoneBoost) ?? 0.18
		trackpadInvertY = try c.decodeIfPresent(Bool.self, forKey: .trackpadInvertY) ?? false
		trackpadTapAction = try c.decodeIfPresent(VirtualControlAction.self, forKey: .trackpadTapAction)

		radialSlices = try c.decodeIfPresent([VirtualRadialSlice].self, forKey: .radialSlices) ?? []
		radialAlwaysOpen = try c.decodeIfPresent(Bool.self, forKey: .radialAlwaysOpen) ?? false
		radialRadiusScale = try c.decodeIfPresent(Double.self, forKey: .radialRadiusScale) ?? 1.0
		radialCenterAction = try c.decodeIfPresent(VirtualControlAction.self, forKey: .radialCenterAction)
	}
}

// MARK: - Profile

struct VirtualGamepadProfile: Identifiable, Codable, Equatable {
	var id: UUID = UUID()
	var name: String
	var theme: VirtualGamepadTheme = .glassPro
	var globalOpacity: Double = 0.82
	var masterScale: Double = 1.0
	var hapticsEnabled: Bool = true
	var emptyTouchMode: VirtualEmptyTouchMode = .passThroughMouse
	var emptyTouchAim: VirtualTouchAimConfig = VirtualTouchAimConfig()
	var gyro: VirtualGyroConfig = VirtualGyroConfig()
	var snapToGrid: Bool = true

	// Ghost Mode (Auto-Fade when idle)
	var autoFadeEnabled: Bool = false
	var autoFadeDelay: Double = 3.0
	var autoFadeOpacity: Double = 0.22

	var controls: [VirtualControlItem]

	enum CodingKeys: String, CodingKey {
		case id, name, theme, globalOpacity, masterScale, hapticsEnabled
		case emptyTouchMode, emptyTouchAim, gyro, snapToGrid
		case autoFadeEnabled, autoFadeDelay, autoFadeOpacity, controls
	}
}

extension VirtualGamepadProfile {
	init(from decoder: Decoder) throws {
		let c = try decoder.container(keyedBy: CodingKeys.self)
		id = try c.decodeIfPresent(UUID.self, forKey: .id) ?? UUID()
		name = try c.decode(String.self, forKey: .name)
		theme = try c.decodeIfPresent(VirtualGamepadTheme.self, forKey: .theme) ?? .glassPro
		globalOpacity = try c.decodeIfPresent(Double.self, forKey: .globalOpacity) ?? 0.82
		masterScale = try c.decodeIfPresent(Double.self, forKey: .masterScale) ?? 1.0
		hapticsEnabled = try c.decodeIfPresent(Bool.self, forKey: .hapticsEnabled) ?? true
		emptyTouchMode = try c.decodeIfPresent(VirtualEmptyTouchMode.self, forKey: .emptyTouchMode) ?? .passThroughMouse
		emptyTouchAim = try c.decodeIfPresent(VirtualTouchAimConfig.self, forKey: .emptyTouchAim) ?? VirtualTouchAimConfig()
		gyro = try c.decodeIfPresent(VirtualGyroConfig.self, forKey: .gyro) ?? VirtualGyroConfig()
		snapToGrid = try c.decodeIfPresent(Bool.self, forKey: .snapToGrid) ?? true
		autoFadeEnabled = try c.decodeIfPresent(Bool.self, forKey: .autoFadeEnabled) ?? false
		autoFadeDelay = try c.decodeIfPresent(Double.self, forKey: .autoFadeDelay) ?? 3.0
		autoFadeOpacity = try c.decodeIfPresent(Double.self, forKey: .autoFadeOpacity) ?? 0.22
		controls = try c.decodeIfPresent([VirtualControlItem].self, forKey: .controls) ?? []
	}
}

// MARK: - Global HUD & Shake Settings

struct VirtualGamepadGlobalSettings: Codable, Equatable {
	var shakeToToggleHUD: Bool = true
	var shakeSensitivity: Double = 1.0
	var autoHideHUDWhenGamepadOn: Bool = true
	var topEdgeSwipeForHUD: Bool = true

	// Mini Gaming Stats Badge (Ping • FPS • Battery)
	var showMiniStatsBadge: Bool = true
	var miniStatsX: Double = 0.50
	var miniStatsY: Double = 0.045
}

// MARK: - Curated SF Symbol Icons for Deep Button Customization

enum VirtualButtonIcons {
	static let catalog: [(symbol: String, name: String)] = [
		("car.fill", "Car / Drive"),
		("figure.walk", "On-Foot"),
		("scope", "Aim / Sniper"),
		("flame.fill", "Fire / Nitro"),
		("bolt.fill", "Sprint / Turbo"),
		("shield.fill", "Cover / Shield"),
		("gyroscope", "Gyro"),
		("gamecontroller.fill", "Gamepad"),
		("eye.fill", "Camera / Look"),
		("camera.fill", "Photo / View"),
		("map.fill", "Map"),
		("phone.fill", "Phone"),
		("music.note", "Radio / Music"),
		("speaker.wave.2.fill", "Horn / Audio"),
		("lightbulb.fill", "Lights"),
		("hand.raised.fill", "Handbrake / Stop"),
		("arrow.clockwise", "Reload"),
		("arrow.up.circle.fill", "Jump"),
		("arrow.down.circle.fill", "Crouch"),
		("arrow.left.arrow.right", "Switch"),
		("square.stack.3d.up.fill", "Layer / Preset"),
		("gearshape.fill", "Menu / Pause"),
		("bag.fill", "Inventory"),
		("wrench.fill", "Repair / Use"),
		("star.fill", "Special / Ult"),
		("house.fill", "Home"),
		("mic.fill", "Mic / Push-to-Talk"),
		("pause.fill", "Pause"),
		("play.fill", "Play"),
		("xmark", "Cancel / Esc")
	]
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
		VirtualKeyboardKeySpec(keyCode: 227, label: "WIN", category: "Action"),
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
		VirtualKeyboardKeySpec(keyCode: 79, label: "RIGHT", category: "Function"),
		VirtualKeyboardKeySpec(keyCode: 76, label: "DEL", category: "Navigation"),
		VirtualKeyboardKeySpec(keyCode: 73, label: "INS", category: "Navigation"),
		VirtualKeyboardKeySpec(keyCode: 74, label: "HOME", category: "Navigation"),
		VirtualKeyboardKeySpec(keyCode: 77, label: "END", category: "Navigation"),
		VirtualKeyboardKeySpec(keyCode: 75, label: "PGUP", category: "Navigation"),
		VirtualKeyboardKeySpec(keyCode: 78, label: "PGDN", category: "Navigation"),
		VirtualKeyboardKeySpec(keyCode: 70, label: "PRTSC", category: "Navigation"),
		VirtualKeyboardKeySpec(keyCode: 57, label: "CAPS", category: "Navigation"),
		VirtualKeyboardKeySpec(keyCode: 53, label: "` ~", category: "Symbols"),
		VirtualKeyboardKeySpec(keyCode: 45, label: "-", category: "Symbols"),
		VirtualKeyboardKeySpec(keyCode: 46, label: "=", category: "Symbols"),
		VirtualKeyboardKeySpec(keyCode: 47, label: "[", category: "Symbols"),
		VirtualKeyboardKeySpec(keyCode: 48, label: "]", category: "Symbols"),
		VirtualKeyboardKeySpec(keyCode: 49, label: "\\", category: "Symbols"),
		VirtualKeyboardKeySpec(keyCode: 51, label: ";", category: "Symbols"),
		VirtualKeyboardKeySpec(keyCode: 52, label: "'", category: "Symbols"),
		VirtualKeyboardKeySpec(keyCode: 54, label: ",", category: "Symbols"),
		VirtualKeyboardKeySpec(keyCode: 55, label: ".", category: "Symbols"),
		VirtualKeyboardKeySpec(keyCode: 56, label: "/", category: "Symbols"),
		VirtualKeyboardKeySpec(keyCode: 98, label: "NUM0", category: "Numpad"),
		VirtualKeyboardKeySpec(keyCode: 89, label: "NUM1", category: "Numpad"),
		VirtualKeyboardKeySpec(keyCode: 90, label: "NUM2", category: "Numpad"),
		VirtualKeyboardKeySpec(keyCode: 91, label: "NUM3", category: "Numpad"),
		VirtualKeyboardKeySpec(keyCode: 92, label: "NUM4", category: "Numpad"),
		VirtualKeyboardKeySpec(keyCode: 93, label: "NUM5", category: "Numpad"),
		VirtualKeyboardKeySpec(keyCode: 94, label: "NUM6", category: "Numpad"),
		VirtualKeyboardKeySpec(keyCode: 95, label: "NUM7", category: "Numpad"),
		VirtualKeyboardKeySpec(keyCode: 96, label: "NUM8", category: "Numpad"),
		VirtualKeyboardKeySpec(keyCode: 97, label: "NUM9", category: "Numpad"),
		VirtualKeyboardKeySpec(keyCode: 87, label: "NUM+", category: "Numpad"),
		VirtualKeyboardKeySpec(keyCode: 86, label: "NUM-", category: "Numpad"),
		VirtualKeyboardKeySpec(keyCode: 85, label: "NUM*", category: "Numpad"),
		VirtualKeyboardKeySpec(keyCode: 84, label: "NUM/", category: "Numpad"),
		VirtualKeyboardKeySpec(keyCode: 128, label: "VOL+", category: "Media"),
		VirtualKeyboardKeySpec(keyCode: 129, label: "VOL-", category: "Media"),
		VirtualKeyboardKeySpec(keyCode: 127, label: "MUTE", category: "Media")
	]
}

// MARK: - Curated Presets (Including Linked GTA 6 On-Foot <-> Driving Pair!)

enum VirtualGamepadPresets {
	static func makeAllDefaults() -> [VirtualGamepadProfile] {
		return [
			gtaCompleteAllButtonsProfile(),
			gta6OnFootProfile(),
			gta6DrivingProfile(),
			xboxProGlassProfile(),
			xboxClassicProfile(),
			racingGyroPedalsProfile(),
			shooterWASDProfile(),
			rpgStrategyWheelProfile()
		]
	}

	// Preset 1: GTA Complete — EVERY single controller button directly on screen + Touch Aim + Action Sets + Focus + Gyro!
	static func gtaCompleteAllButtonsProfile() -> VirtualGamepadProfile {
		VirtualGamepadProfile(
			name: "GTA Complete (All Buttons)",
			theme: .glassPro,
			globalOpacity: 0.80,
			hapticsEnabled: true,
			emptyTouchMode: .rightStickAim,
			emptyTouchAim: VirtualTouchAimConfig(sensitivityX: 2.5, sensitivityY: 2.0, smoothing: 0.34, acceleration: 0.32, stickDeadzoneBoost: 0.18),
			gyro: VirtualGyroConfig(enabled: false, target: .rightStick, activation: .always, sensitivityX: 1.8, sensitivityY: 1.5),
			snapToGrid: true,
			controls: [
				// Top Row (all inside Safe Area): LT, LB, BACK, HOME, START, DRIVE, RB, RT
				VirtualControlItem(kind: .button, label: "LT", x: 0.11, y: 0.15, scale: 1.04, action: .gamepadTrigger(.lt), shape: .pill, accentHex: "#FF9F0A", behavior: .swipeLock, analogTriggerSlide: true),
				VirtualControlItem(kind: .button, label: "LB", x: 0.22, y: 0.15, scale: 0.94, action: .gamepadButton(.lb), shape: .pill),
				VirtualControlItem(kind: .button, label: "BACK", x: 0.36, y: 0.13, scale: 0.76, action: .gamepadButton(.back), shape: .pill),
				VirtualControlItem(kind: .button, label: "HOME", x: 0.44, y: 0.13, scale: 0.72, action: .gamepadButton(.guide), shape: .circle, accentHex: "#7D7AFF"),
				VirtualControlItem(kind: .button, label: "START", x: 0.52, y: 0.13, scale: 0.76, action: .gamepadButton(.start), shape: .pill),
				VirtualControlItem(kind: .button, label: "DRIVE", x: 0.62, y: 0.13, scale: 0.80, action: .switchProfile(profileName: "GTA 6: Driving"), shape: .pill, accentHex: "#34C759", sfSymbol: "car.fill"),
				VirtualControlItem(kind: .button, label: "RB", x: 0.78, y: 0.15, scale: 0.94, action: .gamepadButton(.rb), shape: .pill),
				VirtualControlItem(kind: .button, label: "RT", x: 0.89, y: 0.15, scale: 1.04, action: .gamepadTrigger(.rt), shape: .pill, accentHex: "#FF453A", behavior: .swipeLock, analogTriggerSlide: true),

				// Left Side: D-Pad (Phone/Radio/Switch), Left Stick (no auto-sprint so driving nitro/horn isn't ruined!), L3, Gyro Toggle
				VirtualControlItem(kind: .dpad(.gamepad), label: "DPAD", x: 0.13, y: 0.41, scale: 0.82),
				VirtualControlItem(kind: .thumbstick(.leftStick), label: "L", x: 0.15, y: 0.74, scale: 1.04, floatingStick: true, autoSprintEnabled: false),
				VirtualControlItem(kind: .button, label: "L3", x: 0.27, y: 0.86, scale: 0.78, action: .gamepadButton(.l3), shape: .circle),
				VirtualControlItem(kind: .button, label: "GYRO", x: 0.26, y: 0.34, scale: 0.78, action: .toggleGyro, shape: .pill, accentHex: "#5AC8FA", sfSymbol: "gyroscope", longPressAction: .recenterGyro, longPressDelay: 0.35),

				// Right Side: Full Face Buttons (Y/X/B/A), Right Stick, R3, Optical Scope Zoom
				VirtualControlItem(kind: .button, label: "Y", x: 0.85, y: 0.35, scale: 0.94, action: .gamepadButton(.y), shape: .circle, accentHex: "#FFD60A", longPressAction: .switchProfile(profileName: "GTA 6: Driving"), longPressDelay: 0.40),
				VirtualControlItem(kind: .button, label: "X", x: 0.78, y: 0.47, scale: 0.94, action: .gamepadButton(.x), shape: .circle, accentHex: "#0A84FF"),
				VirtualControlItem(kind: .button, label: "B", x: 0.92, y: 0.47, scale: 0.94, action: .gamepadButton(.b), shape: .circle, accentHex: "#FF453A"),
				VirtualControlItem(kind: .button, label: "A", x: 0.85, y: 0.59, scale: 0.98, action: .gamepadButton(.a), shape: .circle, accentHex: "#34C759"),
				VirtualControlItem(kind: .thumbstick(.rightStick), label: "R", x: 0.76, y: 0.79, scale: 0.92, floatingStick: true, stickCurve: .precision),
				VirtualControlItem(kind: .button, label: "R3", x: 0.64, y: 0.86, scale: 0.78, action: .gamepadButton(.r3), shape: .circle),
				VirtualControlItem(kind: .button, label: "SCOPE", x: 0.69, y: 0.35, scale: 0.78, action: .scopeZoom(zoom: 2.0, sensMultiplier: 0.45), shape: .ring, accentHex: "#5AC8FA", sfSymbol: "scope")
			]
		)
	}

	// Preset 1: GTA 6 On-Foot (clean Glass Pro layout, linked 1-tap switch to GTA 6: Driving!)
	static func gta6OnFootProfile() -> VirtualGamepadProfile {
		VirtualGamepadProfile(
			name: "GTA 6: On-Foot",
			theme: .glassPro,
			globalOpacity: 0.80,
			hapticsEnabled: true,
			emptyTouchMode: .rightStickAim,
			emptyTouchAim: VirtualTouchAimConfig(sensitivityX: 2.5, sensitivityY: 2.0, smoothing: 0.34, acceleration: 0.32, stickDeadzoneBoost: 0.18),
			gyro: VirtualGyroConfig(enabled: false, target: .rightStick, activation: .whileLT, sensitivityX: 1.8, sensitivityY: 1.5),
			snapToGrid: true,
			autoFadeEnabled: false,
			controls: [
				// Top Action Set Switcher -> Instant switch to Driving layout
				VirtualControlItem(kind: .button, label: "DRIVE", x: 0.43, y: 0.14, scale: 0.90, action: .switchProfile(profileName: "GTA 6: Driving"), shape: .pill, accentHex: "#34C759", sfSymbol: "car.fill"),
				VirtualControlItem(kind: .button, label: "GYRO", x: 0.56, y: 0.14, scale: 0.84, action: .toggleGyro, shape: .pill, accentHex: "#5AC8FA", sfSymbol: "gyroscope"),

				// Left Side: Aim + Weapon Wheel + D-Pad + Movement Stick (w/ Auto-Sprint)
				VirtualControlItem(kind: .button, label: "AIM", x: 0.11, y: 0.18, scale: 1.08, action: .gamepadTrigger(.lt), shape: .pill, accentHex: "#FF9F0A", behavior: .swipeLock, analogTriggerSlide: false),
				VirtualControlItem(kind: .button, label: "WEAP", x: 0.23, y: 0.18, scale: 0.94, action: .gamepadButton(.lb), shape: .pill),
				VirtualControlItem(kind: .dpad(.gamepad), label: "DPAD", x: 0.13, y: 0.43, scale: 0.78),
				VirtualControlItem(kind: .thumbstick(.leftStick), label: "MOVE", x: 0.16, y: 0.75, scale: 1.08, floatingStick: true, autoSprintEnabled: true, autoSprintThreshold: 0.90),

				// Right Side: Shoot + Cover + Focus Sniper + Face Buttons (Enter Car Y, Jump X, Reload B, Sprint A w/ Double-Tap) + Utility Wheel
				VirtualControlItem(kind: .button, label: "FIRE", x: 0.89, y: 0.18, scale: 1.12, action: .gamepadTrigger(.rt), shape: .pill, accentHex: "#FF453A", behavior: .swipeLock, analogTriggerSlide: false),
				VirtualControlItem(kind: .button, label: "COVER", x: 0.77, y: 0.18, scale: 0.94, action: .gamepadButton(.rb), shape: .pill, sfSymbol: "shield.fill"),
				VirtualControlItem(kind: .button, label: "FOCUS", x: 0.68, y: 0.34, scale: 0.82, action: .sniperSens(multiplier: 0.45), shape: .circle, accentHex: "#5AC8FA", sfSymbol: "scope"),

				VirtualControlItem(kind: .button, label: "CAR", x: 0.85, y: 0.41, scale: 0.96, action: .gamepadButton(.y), shape: .circle, accentHex: "#FFD60A", sfSymbol: "car.fill", longPressAction: .switchProfile(profileName: "GTA 6: Driving"), longPressDelay: 0.38),
				VirtualControlItem(kind: .button, label: "JUMP", x: 0.77, y: 0.54, scale: 0.96, action: .gamepadButton(.x), shape: .circle, accentHex: "#0A84FF"),
				VirtualControlItem(kind: .button, label: "RLD", x: 0.93, y: 0.54, scale: 0.96, action: .gamepadButton(.b), shape: .circle, accentHex: "#FF453A", sfSymbol: "arrow.clockwise"),
				VirtualControlItem(kind: .button, label: "RUN", x: 0.85, y: 0.67, scale: 1.02, action: .gamepadButton(.a), shape: .circle, accentHex: "#34C759", turboEnabled: false),

				// Bottom-Right Quick Radial Wheel (Pause, Phone, Camera, Stealth, Special, Rear)
				VirtualControlItem(
					kind: .radialMenu,
					label: "MENU",
					x: 0.89,
					y: 0.86,
					scale: 0.96,
					accentHex: "#5AC8FA",
					radialSlices: [
						VirtualRadialSlice(label: "PAUSE", action: .gamepadButton(.start)),
						VirtualRadialSlice(label: "PHONE", action: .gamepadButton(.dpadUp), accentHex: "#34C759"),
						VirtualRadialSlice(label: "CAM", action: .gamepadButton(.back)),
						VirtualRadialSlice(label: "STEALTH", action: .gamepadButton(.l3)),
						VirtualRadialSlice(label: "REAR", action: .gamepadButton(.r3)),
						VirtualRadialSlice(label: "SPECIAL", action: .combo([.gamepadButton(.l3), .gamepadButton(.r3)]), accentHex: "#FF9F0A"),
						VirtualRadialSlice(label: "DRIVE", action: .switchProfile(profileName: "GTA 6: Driving"), accentHex: "#34C759")
					]
				)
			]
		)
	}

	// Preset 2: GTA 6 Driving (clean Glass Pro layout, linked 1-tap switch back to GTA 6: On-Foot!)
	static func gta6DrivingProfile() -> VirtualGamepadProfile {
		VirtualGamepadProfile(
			name: "GTA 6: Driving",
			theme: .glassPro,
			globalOpacity: 0.80,
			hapticsEnabled: true,
			emptyTouchMode: .rightStickAim,
			emptyTouchAim: VirtualTouchAimConfig(sensitivityX: 2.3, sensitivityY: 1.8, smoothing: 0.36, acceleration: 0.25, stickDeadzoneBoost: 0.16),
			gyro: VirtualGyroConfig(enabled: false, target: .leftStickSteer, activation: .always, sensitivityX: 1.0, sensitivityY: 1.0, deadzone: 0.04, maxSteerAngleDegrees: 36.0),
			snapToGrid: true,
			autoFadeEnabled: false,
			controls: [
				// Top Action Set Switcher -> Instant return to On-Foot + Gyro Steering toggle
				VirtualControlItem(kind: .button, label: "FOOT", x: 0.43, y: 0.14, scale: 0.90, action: .switchProfile(profileName: "GTA 6: On-Foot"), shape: .pill, accentHex: "#0A84FF", sfSymbol: "figure.walk"),
				VirtualControlItem(kind: .button, label: "GYRO", x: 0.56, y: 0.14, scale: 0.84, action: .toggleGyro, shape: .pill, accentHex: "#5AC8FA", sfSymbol: "gyroscope", longPressAction: .recenterGyro, longPressDelay: 0.35),

				// Left Side: Drive-By Shoot + Steering Stick + Horn + Radio/Lights
				VirtualControlItem(kind: .button, label: "SHOOT", x: 0.12, y: 0.20, scale: 1.04, action: .gamepadButton(.lb), shape: .pill, accentHex: "#FF453A", behavior: .swipeLock),
				VirtualControlItem(kind: .button, label: "RADIO", x: 0.24, y: 0.20, scale: 0.88, action: .gamepadButton(.dpadLeft), shape: .pill, sfSymbol: "music.note"),
				VirtualControlItem(kind: .button, label: "HORN", x: 0.11, y: 0.43, scale: 0.84, action: .gamepadButton(.l3), shape: .circle, sfSymbol: "speaker.wave.2.fill"),
				VirtualControlItem(kind: .button, label: "LIGHT", x: 0.22, y: 0.43, scale: 0.84, action: .gamepadButton(.dpadRight), shape: .circle, sfSymbol: "lightbulb.fill"),
				VirtualControlItem(kind: .thumbstick(.leftStick), label: "STEER", x: 0.16, y: 0.74, scale: 1.12, floatingStick: true),

				// Right Side: Tall Analog Gas & Brake Pedals (Soft/Drift Curve + Cruise Control + Haptic Detents!) + Handbrake + Exit Car
				VirtualControlItem(kind: .button, label: "BRAKE", x: 0.79, y: 0.72, scale: 1.05, action: .gamepadTrigger(.lt), shape: .pedal, accentHex: "#FF453A", behavior: .hold, analogTriggerSlide: true, triggerTravelMode: .slider, triggerCurve: .softDrift, triggerHapticDetents: true),
				VirtualControlItem(kind: .button, label: "GAS", x: 0.90, y: 0.70, scale: 1.12, action: .gamepadTrigger(.rt), shape: .pedal, accentHex: "#34C759", behavior: .swipeLock, analogTriggerSlide: true, triggerTravelMode: .slider, triggerCurve: .softDrift, triggerHapticDetents: true),
				VirtualControlItem(kind: .button, label: "DRIFT", x: 0.76, y: 0.36, scale: 0.96, action: .gamepadButton(.rb), shape: .circle, accentHex: "#FF9F0A", sfSymbol: "hand.raised.fill"),
				VirtualControlItem(kind: .button, label: "EXIT", x: 0.89, y: 0.36, scale: 0.96, action: .gamepadButton(.y), shape: .circle, accentHex: "#FFD60A", sfSymbol: "figure.walk", longPressAction: .switchProfile(profileName: "GTA 6: On-Foot"), longPressDelay: 0.38),
				VirtualControlItem(kind: .button, label: "CAM", x: 0.76, y: 0.18, scale: 0.84, action: .gamepadButton(.back), shape: .pill, sfSymbol: "camera.fill"),
				VirtualControlItem(kind: .button, label: "REAR", x: 0.89, y: 0.18, scale: 0.84, action: .gamepadButton(.r3), shape: .pill, sfSymbol: "eye.fill"),
				VirtualControlItem(kind: .button, label: "PAUSE", x: 0.33, y: 0.86, scale: 0.80, action: .gamepadButton(.start), shape: .pill)
			]
		)
	}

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

				VirtualControlItem(kind: .thumbstick(.leftStick), label: "L", x: 0.15, y: 0.72, scale: 1.02, floatingStick: true, autoSprintEnabled: false),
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

	static func xboxClassicProfile() -> VirtualGamepadProfile {
		var p = xboxProGlassProfile()
		p.id = UUID()
		p.name = "Xbox Classic"
		p.theme = .classic
		p.emptyTouchMode = .passThroughMouse
		return p
	}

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
				VirtualControlItem(kind: .thumbstick(.leftStick), label: "STEER", x: 0.16, y: 0.72, scale: 1.05, floatingStick: true, autoSprintEnabled: false),
				VirtualControlItem(kind: .button, label: "BRAKE", x: 0.78, y: 0.72, scale: 1.05, action: .gamepadTrigger(.lt), shape: .pedal, accentHex: "#FF453A", behavior: .hold, analogTriggerSlide: true, triggerTravelMode: .slider, triggerCurve: .softDrift, triggerHapticDetents: true),
				VirtualControlItem(kind: .button, label: "GAS", x: 0.90, y: 0.70, scale: 1.12, action: .gamepadTrigger(.rt), shape: .pedal, accentHex: "#34C759", behavior: .swipeLock, analogTriggerSlide: true, triggerTravelMode: .slider, triggerCurve: .softDrift, triggerHapticDetents: true),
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

	static func shooterWASDProfile() -> VirtualGamepadProfile {
		VirtualGamepadProfile(
			name: "Shooter (WASD + Mouse)",
			theme: .glassPro,
			globalOpacity: 0.78,
			hapticsEnabled: true,
			emptyTouchMode: .directMouseLook,
			gyro: VirtualGyroConfig(enabled: false, target: .mouse, activation: .always, sensitivityX: 1.8, sensitivityY: 1.6),
			snapToGrid: true,
			controls: [
				VirtualControlItem(kind: .thumbstick(.wasd), label: "WASD", x: 0.15, y: 0.70, scale: 1.05, floatingStick: true, autoSprintEnabled: true, autoSprintThreshold: 0.88),
				VirtualControlItem(kind: .button, label: "SPRINT", x: 0.11, y: 0.35, scale: 0.88, action: .combo([.keyboardKey(keyCode: 225, keyName: "SHIFT"), .keyboardKey(keyCode: 26, keyName: "W")]), shape: .pill, accentHex: "#34C759", behavior: .toggle),
				VirtualControlItem(kind: .button, label: "CROUCH", x: 0.23, y: 0.35, scale: 0.84, action: .keyboardKey(keyCode: 224, keyName: "CTRL"), shape: .pill, behavior: .toggle),
				VirtualControlItem(kind: .button, label: "FOCUS", x: 0.66, y: 0.32, scale: 0.84, action: .sniperSens(multiplier: 0.45), shape: .circle, accentHex: "#5AC8FA", sfSymbol: "scope"),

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
					x: 0.85,
					y: 0.30,
					scale: 0.92,
					accentHex: "#5AC8FA",
					radialSlices: [
						VirtualRadialSlice(label: "SAVE", action: .keyboardKey(keyCode: 62, keyName: "F5"), accentHex: "#34C759"),
						VirtualRadialSlice(label: "LOAD", action: .keyboardKey(keyCode: 66, keyName: "F9"), accentHex: "#FF9F0A"),
						VirtualRadialSlice(label: "INV", action: .keyboardKey(keyCode: 12, keyName: "I")),
						VirtualRadialSlice(label: "MAP", action: .keyboardKey(keyCode: 16, keyName: "M")),
						VirtualRadialSlice(label: "TAB", action: .keyboardKey(keyCode: 43, keyName: "TAB")),
						VirtualRadialSlice(label: "ESC", action: .keyboardKey(keyCode: 41, keyName: "ESC"), accentHex: "#FF453A")
					],
					radialAlwaysOpen: true,
					radialRadiusScale: 0.95
				)
			]
		)
	}
}

// MARK: - Store (with Undo/Redo, Style Clipboard, Action Sets & Hold-Layer!)

final class VirtualGamepadStore: ObservableObject {
	static let shared = VirtualGamepadStore()

	private let profilesKey = "virtualGamepad.profiles.v4_5"
	private let activeIdKey = "virtualGamepad.activeProfileId.v4_5"
	private let enabledKey = "virtualGamepad.enabled.v1"
	private let globalSettingsKey = "virtualGamepad.globalSettings.v4"

	@Published var profiles: [VirtualGamepadProfile] = []
	@Published var activeProfileId: UUID = UUID()
	@Published var globalSettings: VirtualGamepadGlobalSettings = VirtualGamepadGlobalSettings() {
		didSet { saveGlobalSettings() }
	}
	@Published var isVisible: Bool = false {
		didSet {
			UserDefaults.standard.set(isVisible, forKey: enabledKey)
			if isVisible && WorkModeStore.shared.isActive {
				WorkModeStore.shared.isActive = false
			}
			if !isVisible && isEditing { isEditing = false }
		}
	}
	@Published var isEditing: Bool = false {
		didSet {
			if !isEditing {
				selectedControlId = nil
				undoStack.removeAll()
				redoStack.removeAll()
			}
		}
	}
	@Published var selectedControlId: UUID? = nil

	// Live Gameplay Modifiers & Switch Banner (v4 / v6)
	@Published var activeSwitchBanner: String? = nil
	@Published var activeSensitivityMultiplier: Double = 1.0
	@Published var activeScopeZoom: Double = 1.0
	@Published var activeScopeReticle: Bool = false
	@Published var copiedStyle: VirtualControlStyle? = nil

	// Callbacks hooked by ParsecView / ParsecViewController
	var onScopeZoomChanged: ((Double) -> Void)?
	var onRequestPanicRelease: (() -> Void)?

	// Temporary Hold-Layer (Steam Input Mode Shift)
	private var holdLayerReturnProfileId: UUID? = nil
	private var bannerWorkItem: DispatchWorkItem?

	// Editor Undo/Redo Stack
	private var undoStack: [[VirtualControlItem]] = []
	private var redoStack: [[VirtualControlItem]] = []

	var canUndo: Bool { !undoStack.isEmpty }
	var canRedo: Bool { !redoStack.isEmpty }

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

	// MARK: - Action Sets / Profile Switching

	func showBanner(_ text: String, duration: Double = 1.15) {
		bannerWorkItem?.cancel()
		activeSwitchBanner = text
		let work = DispatchWorkItem { [weak self] in
			self?.activeSwitchBanner = nil
		}
		bannerWorkItem = work
		DispatchQueue.main.asyncAfter(deadline: .now() + duration, execute: work)
	}

	func selectProfile(_ id: UUID, showToast: Bool = false) {
		guard let p = profiles.first(where: { $0.id == id }) else { return }
		holdLayerReturnProfileId = nil
		activeProfileId = id
		selectedControlId = nil
		save()
		if showToast {
			showBanner(p.name)
		}
	}

	func switchToProfile(named name: String, showToast: Bool = true) {
		guard let p = profiles.first(where: { $0.name.caseInsensitiveCompare(name) == .orderedSame }) else { return }
		guard p.id != activeProfileId else { return }
		selectProfile(p.id, showToast: showToast)
	}

	func cycleNextProfile(showToast: Bool = true) {
		guard profiles.count > 1 else { return }
		let nextIdx = (activeProfileIndex + 1) % profiles.count
		selectProfile(profiles[nextIdx].id, showToast: showToast)
	}

	func beginHoldLayer(named name: String) {
		guard let target = profiles.first(where: { $0.name.caseInsensitiveCompare(name) == .orderedSame }),
			  target.id != activeProfileId else { return }
		if holdLayerReturnProfileId == nil {
			holdLayerReturnProfileId = activeProfileId
		}
		activeProfileId = target.id
		showBanner("Layer: \(target.name)", duration: 0.9)
	}

	func endHoldLayer() {
		guard let returnId = holdLayerReturnProfileId else { return }
		holdLayerReturnProfileId = nil
		if profiles.contains(where: { $0.id == returnId }) {
			activeProfileId = returnId
		}
	}

	// MARK: - Undo / Redo

	func pushUndoSnapshot() {
		undoStack.append(activeProfile.controls)
		if undoStack.count > 30 { undoStack.removeFirst() }
		redoStack.removeAll()
		objectWillChange.send()
	}

	func undo() {
		guard let prev = undoStack.popLast() else { return }
		redoStack.append(activeProfile.controls)
		var p = activeProfile
		p.controls = prev
		activeProfile = p
	}

	func redo() {
		guard let next = redoStack.popLast() else { return }
		undoStack.append(activeProfile.controls)
		var p = activeProfile
		p.controls = next
		activeProfile = p
	}

	// MARK: - Style Copy/Paste & Alignment Helpers

	func copyStyle(from id: UUID) {
		guard let item = activeProfile.controls.first(where: { $0.id == id }) else { return }
		copiedStyle = item.styleSnapshot
	}

	func pasteStyle(to id: UUID) {
		guard let style = copiedStyle else { return }
		pushUndoSnapshot()
		var p = activeProfile
		if let idx = p.controls.firstIndex(where: { $0.id == id }) {
			p.controls[idx].applyStyle(style)
			activeProfile = p
		}
	}

	func mirrorControlX(id: UUID) {
		var p = activeProfile
		if let idx = p.controls.firstIndex(where: { $0.id == id }) {
			guard !p.controls[idx].isPositionLocked else { return }
			pushUndoSnapshot()
			p.controls[idx].x = max(0.04, min(0.96, 1.0 - p.controls[idx].x))
			activeProfile = p
		}
	}

	func alignControlCenterX(id: UUID) {
		pushUndoSnapshot()
		moveControl(id: id, x: 0.50, y: activeProfile.controls.first(where: { $0.id == id })?.y ?? 0.50)
	}

	func alignControlCenterY(id: UUID) {
		pushUndoSnapshot()
		moveControl(id: id, x: activeProfile.controls.first(where: { $0.id == id })?.x ?? 0.50, y: 0.50)
	}

	// MARK: - Control CRUD

	func addControl(_ item: VirtualControlItem) {
		pushUndoSnapshot()
		var profile = activeProfile
		profile.controls.append(item)
		activeProfile = profile
		selectedControlId = item.id
	}

	func duplicateControl(id: UUID) {
		var profile = activeProfile
		guard let item = profile.controls.first(where: { $0.id == id }) else { return }
		pushUndoSnapshot()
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
			guard !profile.controls[idx].isPositionLocked else { return }
			profile.controls[idx].x = max(0.04, min(0.96, x))
			profile.controls[idx].y = max(0.06, min(0.94, y))
			activeProfile = profile
		}
	}

	func nudgeControl(id: UUID, dx: Double, dy: Double) {
		var profile = activeProfile
		if let idx = profile.controls.firstIndex(where: { $0.id == id }) {
			guard !profile.controls[idx].isPositionLocked else { return }
			pushUndoSnapshot()
			profile.controls[idx].x = max(0.04, min(0.96, profile.controls[idx].x + dx))
			profile.controls[idx].y = max(0.06, min(0.94, profile.controls[idx].y + dy))
			activeProfile = profile
		}
	}

	func togglePositionLock(id: UUID) {
		var profile = activeProfile
		if let idx = profile.controls.firstIndex(where: { $0.id == id }) {
			profile.controls[idx].isPositionLocked.toggle()
			activeProfile = profile
		}
	}

	func resizeControl(id: UUID, widthScale: Double, heightScale: Double) {
		var profile = activeProfile
		if let idx = profile.controls.firstIndex(where: { $0.id == id }) {
			guard !profile.controls[idx].isPositionLocked else { return }
			profile.controls[idx].widthScale = max(0.45, min(2.8, widthScale))
			profile.controls[idx].heightScale = max(0.45, min(2.8, heightScale))
			activeProfile = profile
		}
	}

	func deleteControl(id: UUID) {
		guard let item = activeProfile.controls.first(where: { $0.id == id }), !item.isPositionLocked else { return }
		pushUndoSnapshot()
		var profile = activeProfile
		profile.controls.removeAll { $0.id == id }
		activeProfile = profile
		if selectedControlId == id {
			selectedControlId = nil
		}
	}

	// MARK: - Profile CRUD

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
			autoFadeEnabled: activeProfile.autoFadeEnabled,
			autoFadeDelay: activeProfile.autoFadeDelay,
			autoFadeOpacity: activeProfile.autoFadeOpacity,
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
		pushUndoSnapshot()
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
		updated.autoFadeEnabled = match.autoFadeEnabled
		updated.autoFadeDelay = match.autoFadeDelay
		updated.autoFadeOpacity = match.autoFadeOpacity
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
		   var decoded = try? JSONDecoder().decode([VirtualGamepadProfile].self, from: data),
		   !decoded.isEmpty {
			// v6 Migration: ensure Driving / Racing presets never have auto-sprint enabled (avoids ruining nitro/horn!)
			var didMigrate = false
			for pi in decoded.indices {
				let lower = decoded[pi].name.lowercased()
				if lower.contains("driving") || lower.contains("racing") {
					for ci in decoded[pi].controls.indices {
						if case .thumbstick = decoded[pi].controls[ci].kind, decoded[pi].controls[ci].autoSprintEnabled {
							decoded[pi].controls[ci].autoSprintEnabled = false
							didMigrate = true
						}
					}
				}
			}
			profiles = decoded
			if didMigrate { save() }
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
