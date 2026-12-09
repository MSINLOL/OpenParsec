import Foundation
import UIKit
import ParsecSDK
import Combine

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
		case .b: return "#FF3B30"
		case .x: return "#0A84FF"
		case .y: return "#FFCC00"
		case .guide: return "#5E5CE6"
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

enum VirtualControlAction: Codable, Hashable {
	case gamepadButton(VirtualGamepadButton)
	case gamepadTrigger(VirtualTriggerSide)
	case keyboardKey(keyCode: UInt32, keyName: String)
	case mouseButton(VirtualMouseButton)

	var displayName: String {
		switch self {
		case .gamepadButton(let b): return "Gamepad \(b.defaultLabel)"
		case .gamepadTrigger(let t): return "Trigger \(t.defaultLabel)"
		case .keyboardKey(_, let name): return "Key \(name)"
		case .mouseButton(let m): return "Mouse \(m.defaultLabel)"
		}
	}

	var shortLabel: String {
		switch self {
		case .gamepadButton(let b): return b.defaultLabel
		case .gamepadTrigger(let t): return t.defaultLabel
		case .keyboardKey(_, let name): return name
		case .mouseButton(let m): return m.defaultLabel
		}
	}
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
}

enum VirtualButtonShape: String, Codable, CaseIterable, Hashable {
	case circle
	case pill
	case roundedRect

	var displayName: String {
		switch self {
		case .circle: return "Circle"
		case .pill: return "Pill"
		case .roundedRect: return "Box"
		}
	}
}

// MARK: - Control Item

struct VirtualControlItem: Identifiable, Codable, Equatable {
	var id: UUID = UUID()
	var kind: VirtualControlKind
	var label: String
	var x: Double        // 0.0 ... 1.0 of overlay width
	var y: Double        // 0.0 ... 1.0 of overlay height
	var scale: Double = 1.0      // 0.55 ... 2.0
	var opacity: Double = 0.78   // 0.15 ... 1.0
	var action: VirtualControlAction?
	var shape: VirtualButtonShape = .circle
	var accentHex: String? = nil
	var isToggle: Bool = false
	var floatingStick: Bool = true
	var trackpadSensitivity: Double = 1.4

	var baseSize: CGSize {
		switch kind {
		case .button:
			switch shape {
			case .circle: return CGSize(width: 56, height: 56)
			case .pill: return CGSize(width: 78, height: 40)
			case .roundedRect: return CGSize(width: 62, height: 48)
			}
		case .thumbstick:
			return CGSize(width: 132, height: 132)
		case .dpad:
			return CGSize(width: 134, height: 134)
		case .trackpad:
			return CGSize(width: 190, height: 150)
		}
	}

	func frame(in bounds: CGRect) -> CGRect {
		let s = CGFloat(max(0.55, min(2.0, scale)))
		let w = baseSize.width * s
		let h = baseSize.height * s
		let cx = CGFloat(x) * bounds.width
		let cy = CGFloat(y) * bounds.height
		return CGRect(x: cx - w / 2, y: cy - h / 2, width: w, height: h)
	}
}

// MARK: - Profile

struct VirtualGamepadProfile: Identifiable, Codable, Equatable {
	var id: UUID = UUID()
	var name: String
	var globalOpacity: Double = 0.80
	var hapticsEnabled: Bool = true
	var passThroughEmptyTouches: Bool = true
	var snapToGrid: Bool = true
	var controls: [VirtualControlItem]
}

// MARK: - Common PC Keyboard Keys Catalog

struct VirtualKeyboardKeySpec: Identifiable, Hashable {
	var id: UInt32 { keyCode }
	let keyCode: UInt32
	let label: String
	let category: String

	static let catalog: [VirtualKeyboardKeySpec] = [
		// Movement & Action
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
		// System & Menus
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
		// Numbers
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
		// Function & Arrows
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

// MARK: - Presets

enum VirtualGamepadPresets {
	static func makeAllDefaults() -> [VirtualGamepadProfile] {
		return [
			fullXboxProfile(),
			shooterWASDProfile(),
			compactGamepadProfile(),
			rpgStrategyProfile()
		]
	}

	static func fullXboxProfile() -> VirtualGamepadProfile {
		VirtualGamepadProfile(
			name: "Xbox Gamepad",
			globalOpacity: 0.78,
			hapticsEnabled: true,
			passThroughEmptyTouches: true,
			snapToGrid: true,
			controls: [
				// Shoulders & Triggers
				VirtualControlItem(kind: .button, label: "LT", x: 0.10, y: 0.17, scale: 1.0, action: .gamepadTrigger(.lt), shape: .pill, accentHex: "#FF9F0A"),
				VirtualControlItem(kind: .button, label: "LB", x: 0.21, y: 0.17, scale: 0.95, action: .gamepadButton(.lb), shape: .pill),
				VirtualControlItem(kind: .button, label: "RB", x: 0.79, y: 0.17, scale: 0.95, action: .gamepadButton(.rb), shape: .pill),
				VirtualControlItem(kind: .button, label: "RT", x: 0.90, y: 0.17, scale: 1.0, action: .gamepadTrigger(.rt), shape: .pill, accentHex: "#FF9F0A"),

				// Center menu buttons
				VirtualControlItem(kind: .button, label: "BACK", x: 0.41, y: 0.14, scale: 0.82, action: .gamepadButton(.back), shape: .pill),
				VirtualControlItem(kind: .button, label: "HOME", x: 0.50, y: 0.14, scale: 0.76, action: .gamepadButton(.guide), shape: .circle, accentHex: "#5E5CE6"),
				VirtualControlItem(kind: .button, label: "START", x: 0.59, y: 0.14, scale: 0.82, action: .gamepadButton(.start), shape: .pill),

				// Left side: Left Stick + D-Pad
				VirtualControlItem(kind: .thumbstick(.leftStick), label: "L", x: 0.13, y: 0.55, scale: 1.0, floatingStick: true),
				VirtualControlItem(kind: .dpad(.gamepad), label: "DPAD", x: 0.28, y: 0.78, scale: 0.88),
				VirtualControlItem(kind: .button, label: "L3", x: 0.13, y: 0.86, scale: 0.78, action: .gamepadButton(.l3), shape: .circle),

				// Right side: Face Buttons + Right Stick
				VirtualControlItem(kind: .button, label: "Y", x: 0.86, y: 0.42, scale: 0.95, action: .gamepadButton(.y), shape: .circle, accentHex: "#FFCC00"),
				VirtualControlItem(kind: .button, label: "X", x: 0.79, y: 0.53, scale: 0.95, action: .gamepadButton(.x), shape: .circle, accentHex: "#0A84FF"),
				VirtualControlItem(kind: .button, label: "B", x: 0.93, y: 0.53, scale: 0.95, action: .gamepadButton(.b), shape: .circle, accentHex: "#FF3B30"),
				VirtualControlItem(kind: .button, label: "A", x: 0.86, y: 0.64, scale: 0.95, action: .gamepadButton(.a), shape: .circle, accentHex: "#34C759"),
				VirtualControlItem(kind: .thumbstick(.rightStick), label: "R", x: 0.71, y: 0.77, scale: 0.92, floatingStick: true),
				VirtualControlItem(kind: .button, label: "R3", x: 0.86, y: 0.86, scale: 0.78, action: .gamepadButton(.r3), shape: .circle)
			]
		)
	}

	static func shooterWASDProfile() -> VirtualGamepadProfile {
		VirtualGamepadProfile(
			name: "Shooter (WASD + Mouse)",
			globalOpacity: 0.76,
			hapticsEnabled: true,
			passThroughEmptyTouches: true,
			snapToGrid: true,
			controls: [
				// Left WASD Stick + Sprint / Crouch
				VirtualControlItem(kind: .thumbstick(.wasd), label: "WASD", x: 0.14, y: 0.68, scale: 1.05, floatingStick: true),
				VirtualControlItem(kind: .button, label: "SHIFT", x: 0.10, y: 0.34, scale: 0.90, action: .keyboardKey(keyCode: 225, keyName: "SHIFT"), shape: .pill, isToggle: true),
				VirtualControlItem(kind: .button, label: "CTRL", x: 0.22, y: 0.34, scale: 0.85, action: .keyboardKey(keyCode: 224, keyName: "CTRL"), shape: .pill, isToggle: true),
				VirtualControlItem(kind: .button, label: "ESC", x: 0.43, y: 0.13, scale: 0.78, action: .keyboardKey(keyCode: 41, keyName: "ESC"), shape: .pill),
				VirtualControlItem(kind: .button, label: "TAB", x: 0.55, y: 0.13, scale: 0.78, action: .keyboardKey(keyCode: 43, keyName: "TAB"), shape: .pill),

				// Right Trackpad for Camera Aim
				VirtualControlItem(kind: .trackpad, label: "AIM PAD", x: 0.70, y: 0.58, scale: 1.15, opacity: 0.45),

				// Fire / Aim / Jump / Reload / Use
				VirtualControlItem(kind: .button, label: "FIRE", x: 0.90, y: 0.52, scale: 1.12, action: .mouseButton(.left), shape: .circle, accentHex: "#FF3B30"),
				VirtualControlItem(kind: .button, label: "AIM", x: 0.90, y: 0.30, scale: 0.95, action: .mouseButton(.right), shape: .circle, accentHex: "#FF9F0A", isToggle: true),
				VirtualControlItem(kind: .button, label: "SPACE", x: 0.88, y: 0.77, scale: 0.96, action: .keyboardKey(keyCode: 44, keyName: "SPACE"), shape: .pill, accentHex: "#34C759"),
				VirtualControlItem(kind: .button, label: "R", x: 0.78, y: 0.25, scale: 0.85, action: .keyboardKey(keyCode: 21, keyName: "R"), shape: .circle, accentHex: "#0A84FF"),
				VirtualControlItem(kind: .button, label: "E", x: 0.68, y: 0.25, scale: 0.85, action: .keyboardKey(keyCode: 8, keyName: "E"), shape: .circle),
				VirtualControlItem(kind: .button, label: "F", x: 0.58, y: 0.25, scale: 0.82, action: .keyboardKey(keyCode: 9, keyName: "F"), shape: .circle),
				VirtualControlItem(kind: .button, label: "1", x: 0.36, y: 0.87, scale: 0.76, action: .keyboardKey(keyCode: 30, keyName: "1"), shape: .roundedRect),
				VirtualControlItem(kind: .button, label: "2", x: 0.45, y: 0.87, scale: 0.76, action: .keyboardKey(keyCode: 31, keyName: "2"), shape: .roundedRect),
				VirtualControlItem(kind: .button, label: "3", x: 0.54, y: 0.87, scale: 0.76, action: .keyboardKey(keyCode: 32, keyName: "3"), shape: .roundedRect)
			]
		)
	}

	static func compactGamepadProfile() -> VirtualGamepadProfile {
		VirtualGamepadProfile(
			name: "Minimal (2D / Indie)",
			globalOpacity: 0.75,
			hapticsEnabled: true,
			passThroughEmptyTouches: true,
			snapToGrid: true,
			controls: [
				VirtualControlItem(kind: .dpad(.gamepad), label: "DPAD", x: 0.14, y: 0.70, scale: 1.05),
				VirtualControlItem(kind: .button, label: "LB", x: 0.11, y: 0.22, scale: 0.92, action: .gamepadButton(.lb), shape: .pill),
				VirtualControlItem(kind: .button, label: "RB", x: 0.89, y: 0.22, scale: 0.92, action: .gamepadButton(.rb), shape: .pill),
				VirtualControlItem(kind: .button, label: "START", x: 0.50, y: 0.14, scale: 0.82, action: .gamepadButton(.start), shape: .pill),
				VirtualControlItem(kind: .button, label: "Y", x: 0.85, y: 0.50, scale: 0.96, action: .gamepadButton(.y), shape: .circle, accentHex: "#FFCC00"),
				VirtualControlItem(kind: .button, label: "X", x: 0.78, y: 0.64, scale: 0.96, action: .gamepadButton(.x), shape: .circle, accentHex: "#0A84FF"),
				VirtualControlItem(kind: .button, label: "B", x: 0.92, y: 0.64, scale: 0.96, action: .gamepadButton(.b), shape: .circle, accentHex: "#FF3B30"),
				VirtualControlItem(kind: .button, label: "A", x: 0.85, y: 0.78, scale: 0.96, action: .gamepadButton(.a), shape: .circle, accentHex: "#34C759")
			]
		)
	}

	static func rpgStrategyProfile() -> VirtualGamepadProfile {
		VirtualGamepadProfile(
			name: "RPG / Strategy",
			globalOpacity: 0.75,
			hapticsEnabled: true,
			passThroughEmptyTouches: true,
			snapToGrid: true,
			controls: [
				VirtualControlItem(kind: .button, label: "ESC", x: 0.08, y: 0.28, scale: 0.82, action: .keyboardKey(keyCode: 41, keyName: "ESC"), shape: .pill),
				VirtualControlItem(kind: .button, label: "SPACE", x: 0.09, y: 0.84, scale: 0.95, action: .keyboardKey(keyCode: 44, keyName: "SPACE"), shape: .pill, accentHex: "#34C759"),
				VirtualControlItem(kind: .button, label: "SHIFT", x: 0.09, y: 0.68, scale: 0.85, action: .keyboardKey(keyCode: 225, keyName: "SHIFT"), shape: .pill, isToggle: true),
				VirtualControlItem(kind: .button, label: "TAB", x: 0.09, y: 0.52, scale: 0.85, action: .keyboardKey(keyCode: 43, keyName: "TAB"), shape: .pill),
				VirtualControlItem(kind: .button, label: "LMB", x: 0.91, y: 0.72, scale: 0.96, action: .mouseButton(.left), shape: .circle, accentHex: "#0A84FF"),
				VirtualControlItem(kind: .button, label: "RMB", x: 0.91, y: 0.52, scale: 0.96, action: .mouseButton(.right), shape: .circle, accentHex: "#FF9F0A"),
				VirtualControlItem(kind: .button, label: "I", x: 0.80, y: 0.86, scale: 0.82, action: .keyboardKey(keyCode: 12, keyName: "I"), shape: .roundedRect),
				VirtualControlItem(kind: .button, label: "M", x: 0.90, y: 0.86, scale: 0.82, action: .keyboardKey(keyCode: 16, keyName: "M"), shape: .roundedRect)
			]
		)
	}
}

// MARK: - Store

final class VirtualGamepadStore: ObservableObject {
	static let shared = VirtualGamepadStore()

	private let profilesKey = "virtualGamepad.profiles.v1"
	private let activeIdKey = "virtualGamepad.activeProfileId.v1"
	private let enabledKey = "virtualGamepad.enabled.v1"

	@Published var profiles: [VirtualGamepadProfile] = []
	@Published var activeProfileId: UUID = UUID()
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
			profile.controls[idx].x = max(0.03, min(0.97, x))
			profile.controls[idx].y = max(0.05, min(0.95, y))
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
			globalOpacity: activeProfile.globalOpacity,
			hapticsEnabled: activeProfile.hapticsEnabled,
			passThroughEmptyTouches: activeProfile.passThroughEmptyTouches,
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
		updated.controls = match.controls
		updated.globalOpacity = match.globalOpacity
		updated.hapticsEnabled = match.hapticsEnabled
		updated.passThroughEmptyTouches = match.passThroughEmptyTouches
		activeProfile = updated
		selectedControlId = nil
	}

	func save() {
		if let data = try? JSONEncoder().encode(profiles) {
			UserDefaults.standard.set(data, forKey: profilesKey)
		}
		UserDefaults.standard.set(activeProfileId.uuidString, forKey: activeIdKey)
	}

	private func load() {
		if let data = UserDefaults.standard.data(forKey: profilesKey),
		   let decoded = try? JSONDecoder().decode([VirtualGamepadProfile].self, from: data),
		   !decoded.isEmpty {
			profiles = decoded
		} else {
			profiles = VirtualGamepadPresets.makeAllDefaults()
		}

		if let idStr = UserDefaults.standard.string(forKey: activeIdKey),
		   let uuid = UUID(uuidString: idStr),
		   profiles.contains(where: { $0.id == uuid }) {
			activeProfileId = uuid
		} else {
			activeProfileId = profiles[0].id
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
