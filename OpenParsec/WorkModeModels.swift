import Foundation
import UIKit
import ParsecSDK
import Combine

// MARK: - Work Mode Enums

enum WorkModifier: String, Codable, CaseIterable, Hashable {
	case ctrl
	case shift
	case alt
	case win

	var keyCode: UInt32 {
		switch self {
		case .ctrl: return 224  // LCTRL
		case .shift: return 225 // LSHIFT
		case .alt: return 226   // LALT
		case .win: return 227   // LGUI / Win / Cmd
		}
	}

	var shortLabel: String {
		switch self {
		case .ctrl: return "CTRL"
		case .shift: return "SHIFT"
		case .alt: return "ALT"
		case .win: return "WIN"
		}
	}
}

enum WorkModifierState: Int, Equatable {
	case off = 0
	case oneShot = 1
	case locked = 2
}

enum WorkDockEdge: String, Codable, CaseIterable, Hashable {
	case bottom
	case top

	var displayName: String {
		switch self {
		case .bottom: return "Bottom"
		case .top: return "Top"
		}
	}
}

enum WorkDrawerMode: Equatable {
	case none
	case streamDeck
	case miniKeyboard
	case jogWheel
	case snippets
}

struct WorkSnippet: Identifiable, Codable, Equatable, Hashable {
	var id: UUID = UUID()
	var title: String
	var text: String
	var pressEnter: Bool = false
}

enum WorkJogMode: String, Codable, CaseIterable, Hashable {
	case scrollVertical
	case scrollHorizontal
	case timelineFrames
	case brushSize
	case appZoom
	case undoRedo

	var shortLabel: String {
		switch self {
		case .scrollVertical: return "Scroll"
		case .scrollHorizontal: return "H-Scroll"
		case .timelineFrames: return "Frames"
		case .brushSize: return "Brush [ ]"
		case .appZoom: return "App Zoom"
		case .undoRedo: return "Undo/Redo"
		}
	}

	var sfSymbol: String {
		switch self {
		case .scrollVertical: return "arrow.up.arrow.down"
		case .scrollHorizontal: return "arrow.left.arrow.right"
		case .timelineFrames: return "film"
		case .brushSize: return "paintbrush.pointed.fill"
		case .appZoom: return "magnifyingglass"
		case .undoRedo: return "arrow.uturn.backward"
		}
	}

	var centerActionLabel: String {
		switch self {
		case .scrollVertical: return "MMB"
		case .scrollHorizontal: return "SPACE"
		case .timelineFrames: return "PLAY"
		case .brushSize: return "PAN"
		case .appZoom: return "100%"
		case .undoRedo: return "SAVE"
		}
	}
}

// MARK: - Work Shortcut Action & Tiles

enum WorkShortcutAction: Codable, Hashable {
	case keyCombo(modifiers: [WorkModifier], keyCode: UInt32, keyLabel: String)
	case keySequence(keyCodes: [UInt32], display: String)
	case holdKey(keyCode: UInt32, keyLabel: String)
	case holdMouse(VirtualMouseButton)
	case holdModifiedMouse(modifiers: [WorkModifier], button: VirtualMouseButton)
	case mouseClick(VirtualMouseButton)
	case textPaste(String)
	case switchHostLanguage
	case openDictation
	case toggleZoom

	var badgeText: String {
		switch self {
		case .keyCombo(let mods, _, let label):
			if mods.isEmpty { return label }
			return mods.map { $0.shortLabel }.joined(separator: "+") + "+" + label
		case .keySequence(_, let display):
			return display
		case .holdKey(_, let label):
			return "HOLD \(label)"
		case .holdMouse(let mb):
			return "HOLD \(mb.defaultLabel)"
		case .holdModifiedMouse(let mods, let mb):
			let prefix = mods.map { $0.shortLabel }.joined(separator: "+")
			return prefix.isEmpty ? "HOLD \(mb.defaultLabel)" : "\(prefix)+\(mb.defaultLabel)"
		case .mouseClick(let mb):
			return mb.defaultLabel
		case .textPaste(let txt):
			return String(txt.prefix(10))
		case .switchHostLanguage:
			return "LANG"
		case .openDictation:
			return "VOICE"
		case .toggleZoom:
			return "ZOOM"
		}
	}

	var isHoldCapable: Bool {
		switch self {
		case .holdKey, .holdMouse, .holdModifiedMouse:
			return true
		default:
			return false
		}
	}
}

struct WorkShortcutTile: Identifiable, Codable, Equatable, Hashable {
	var id: UUID = UUID()
	var title: String
	var subtitle: String = ""
	var sfSymbol: String
	var accentHex: String? = nil
	var action: WorkShortcutAction
}

struct WorkAppPreset: Identifiable, Codable, Equatable {
	var id: UUID = UUID()
	var name: String
	var sfSymbol: String
	var accentHex: String
	var defaultJogMode: WorkJogMode
	var tiles: [WorkShortcutTile]
}

// MARK: - Extended Keyboard Key Catalog for Work Mode (Includes Brackets, Minus, Plus, Slash, Nav, Numpad)

struct WorkKeySpec: Identifiable, Hashable {
	var id: UInt32 { keyCode }
	let keyCode: UInt32
	let label: String
	let group: String

	static let catalog: [WorkKeySpec] = [
		// Letters
		WorkKeySpec(keyCode: 4, label: "A", group: "Letters"),
		WorkKeySpec(keyCode: 5, label: "B", group: "Letters"),
		WorkKeySpec(keyCode: 6, label: "C", group: "Letters"),
		WorkKeySpec(keyCode: 7, label: "D", group: "Letters"),
		WorkKeySpec(keyCode: 8, label: "E", group: "Letters"),
		WorkKeySpec(keyCode: 9, label: "F", group: "Letters"),
		WorkKeySpec(keyCode: 10, label: "G", group: "Letters"),
		WorkKeySpec(keyCode: 11, label: "H", group: "Letters"),
		WorkKeySpec(keyCode: 12, label: "I", group: "Letters"),
		WorkKeySpec(keyCode: 13, label: "J", group: "Letters"),
		WorkKeySpec(keyCode: 14, label: "K", group: "Letters"),
		WorkKeySpec(keyCode: 15, label: "L", group: "Letters"),
		WorkKeySpec(keyCode: 16, label: "M", group: "Letters"),
		WorkKeySpec(keyCode: 17, label: "N", group: "Letters"),
		WorkKeySpec(keyCode: 18, label: "O", group: "Letters"),
		WorkKeySpec(keyCode: 19, label: "P", group: "Letters"),
		WorkKeySpec(keyCode: 20, label: "Q", group: "Letters"),
		WorkKeySpec(keyCode: 21, label: "R", group: "Letters"),
		WorkKeySpec(keyCode: 22, label: "S", group: "Letters"),
		WorkKeySpec(keyCode: 23, label: "T", group: "Letters"),
		WorkKeySpec(keyCode: 24, label: "U", group: "Letters"),
		WorkKeySpec(keyCode: 25, label: "V", group: "Letters"),
		WorkKeySpec(keyCode: 26, label: "W", group: "Letters"),
		WorkKeySpec(keyCode: 27, label: "X", group: "Letters"),
		WorkKeySpec(keyCode: 28, label: "Y", group: "Letters"),
		WorkKeySpec(keyCode: 29, label: "Z", group: "Letters"),
		// Numbers & Symbols
		WorkKeySpec(keyCode: 30, label: "1", group: "Numbers"),
		WorkKeySpec(keyCode: 31, label: "2", group: "Numbers"),
		WorkKeySpec(keyCode: 32, label: "3", group: "Numbers"),
		WorkKeySpec(keyCode: 33, label: "4", group: "Numbers"),
		WorkKeySpec(keyCode: 34, label: "5", group: "Numbers"),
		WorkKeySpec(keyCode: 35, label: "6", group: "Numbers"),
		WorkKeySpec(keyCode: 36, label: "7", group: "Numbers"),
		WorkKeySpec(keyCode: 37, label: "8", group: "Numbers"),
		WorkKeySpec(keyCode: 38, label: "9", group: "Numbers"),
		WorkKeySpec(keyCode: 39, label: "0", group: "Numbers"),
		WorkKeySpec(keyCode: 45, label: "-", group: "Symbols"),
		WorkKeySpec(keyCode: 46, label: "=", group: "Symbols"),
		WorkKeySpec(keyCode: 47, label: "[", group: "Symbols"),
		WorkKeySpec(keyCode: 48, label: "]", group: "Symbols"),
		WorkKeySpec(keyCode: 49, label: "\\", group: "Symbols"),
		WorkKeySpec(keyCode: 53, label: "`", group: "Symbols"),
		WorkKeySpec(keyCode: 54, label: ",", group: "Symbols"),
		WorkKeySpec(keyCode: 55, label: ".", group: "Symbols"),
		WorkKeySpec(keyCode: 56, label: "/", group: "Symbols"),
		// Control & Navigation
		WorkKeySpec(keyCode: 40, label: "ENTER", group: "Nav"),
		WorkKeySpec(keyCode: 41, label: "ESC", group: "Nav"),
		WorkKeySpec(keyCode: 42, label: "BKSP", group: "Nav"),
		WorkKeySpec(keyCode: 43, label: "TAB", group: "Nav"),
		WorkKeySpec(keyCode: 44, label: "SPACE", group: "Nav"),
		WorkKeySpec(keyCode: 73, label: "INS", group: "Nav"),
		WorkKeySpec(keyCode: 74, label: "HOME", group: "Nav"),
		WorkKeySpec(keyCode: 75, label: "PGUP", group: "Nav"),
		WorkKeySpec(keyCode: 76, label: "DEL", group: "Nav"),
		WorkKeySpec(keyCode: 77, label: "END", group: "Nav"),
		WorkKeySpec(keyCode: 78, label: "PGDN", group: "Nav"),
		WorkKeySpec(keyCode: 79, label: "RIGHT", group: "Nav"),
		WorkKeySpec(keyCode: 80, label: "LEFT", group: "Nav"),
		WorkKeySpec(keyCode: 81, label: "DOWN", group: "Nav"),
		WorkKeySpec(keyCode: 82, label: "UP", group: "Nav"),
		WorkKeySpec(keyCode: 70, label: "PRTSC", group: "Nav"),
		// Function Keys
		WorkKeySpec(keyCode: 58, label: "F1", group: "Function"),
		WorkKeySpec(keyCode: 59, label: "F2", group: "Function"),
		WorkKeySpec(keyCode: 60, label: "F3", group: "Function"),
		WorkKeySpec(keyCode: 61, label: "F4", group: "Function"),
		WorkKeySpec(keyCode: 62, label: "F5", group: "Function"),
		WorkKeySpec(keyCode: 63, label: "F6", group: "Function"),
		WorkKeySpec(keyCode: 64, label: "F7", group: "Function"),
		WorkKeySpec(keyCode: 65, label: "F8", group: "Function"),
		WorkKeySpec(keyCode: 66, label: "F9", group: "Function"),
		WorkKeySpec(keyCode: 67, label: "F10", group: "Function"),
		WorkKeySpec(keyCode: 68, label: "F11", group: "Function"),
		WorkKeySpec(keyCode: 69, label: "F12", group: "Function"),
		// Numpad (Super useful for Blender camera views!)
		WorkKeySpec(keyCode: 89, label: "NUM1", group: "Numpad"),
		WorkKeySpec(keyCode: 91, label: "NUM3", group: "Numpad"),
		WorkKeySpec(keyCode: 95, label: "NUM7", group: "Numpad"),
		WorkKeySpec(keyCode: 98, label: "NUM0", group: "Numpad"),
		WorkKeySpec(keyCode: 99, label: "NUM.", group: "Numpad")
	]
}

// MARK: - Curated Pro Work Presets

enum WorkModePresets {
	static func makeAllDefaults() -> [WorkAppPreset] {
		return [
			windowsBrowserPreset(),
			revitPreset(),
			videoAudioPreset(),
			photoshopFigmaPreset(),
			blender3DPreset()
		]
	}

	// 1. Windows & Browser
	static func windowsBrowserPreset() -> WorkAppPreset {
		WorkAppPreset(
			name: "Windows & Browser",
			sfSymbol: "globe",
			accentHex: "#0A84FF",
			defaultJogMode: .scrollVertical,
			tiles: [
				WorkShortcutTile(title: "Copy", subtitle: "Ctrl+C", sfSymbol: "doc.on.doc", accentHex: "#0A84FF", action: .keyCombo(modifiers: [.ctrl], keyCode: 6, keyLabel: "C")),
				WorkShortcutTile(title: "Paste", subtitle: "Ctrl+V", sfSymbol: "doc.on.clipboard", accentHex: "#34C759", action: .keyCombo(modifiers: [.ctrl], keyCode: 25, keyLabel: "V")),
				WorkShortcutTile(title: "Undo", subtitle: "Ctrl+Z", sfSymbol: "arrow.uturn.backward", accentHex: "#FF9F0A", action: .keyCombo(modifiers: [.ctrl], keyCode: 29, keyLabel: "Z")),
				WorkShortcutTile(title: "Alt+Tab", subtitle: "Switch", sfSymbol: "rectangle.stack", accentHex: "#5AC8FA", action: .keyCombo(modifiers: [.alt], keyCode: 43, keyLabel: "TAB")),
				WorkShortcutTile(title: "New Tab", subtitle: "Ctrl+T", sfSymbol: "plus.square", accentHex: "#34C759", action: .keyCombo(modifiers: [.ctrl], keyCode: 23, keyLabel: "T")),
				WorkShortcutTile(title: "Close Tab", subtitle: "Ctrl+W", sfSymbol: "xmark.square", accentHex: "#FF453A", action: .keyCombo(modifiers: [.ctrl], keyCode: 26, keyLabel: "W")),
				WorkShortcutTile(title: "Reopen", subtitle: "Ctrl+⇧+T", sfSymbol: "arrow.counterclockwise", accentHex: "#5AC8FA", action: .keyCombo(modifiers: [.ctrl, .shift], keyCode: 23, keyLabel: "T")),
				WorkShortcutTile(title: "Back", subtitle: "Alt+◀", sfSymbol: "chevron.left", accentHex: nil, action: .keyCombo(modifiers: [.alt], keyCode: 80, keyLabel: "LEFT")),
				WorkShortcutTile(title: "Forward", subtitle: "Alt+▶", sfSymbol: "chevron.right", accentHex: nil, action: .keyCombo(modifiers: [.alt], keyCode: 79, keyLabel: "RIGHT")),
				WorkShortcutTile(title: "Reload", subtitle: "F5", sfSymbol: "arrow.clockwise", accentHex: nil, action: .keyCombo(modifiers: [], keyCode: 62, keyLabel: "F5")),
				WorkShortcutTile(title: "Find", subtitle: "Ctrl+F", sfSymbol: "magnifyingglass", accentHex: "#5AC8FA", action: .keyCombo(modifiers: [.ctrl], keyCode: 9, keyLabel: "F")),
				WorkShortcutTile(title: "Select All", subtitle: "Ctrl+A", sfSymbol: "selection.pin.in.out", accentHex: nil, action: .keyCombo(modifiers: [.ctrl], keyCode: 4, keyLabel: "A")),
				WorkShortcutTile(title: "Cut", subtitle: "Ctrl+X", sfSymbol: "scissors", accentHex: "#FF9F0A", action: .keyCombo(modifiers: [.ctrl], keyCode: 27, keyLabel: "X")),
				WorkShortcutTile(title: "Redo", subtitle: "Ctrl+Y", sfSymbol: "arrow.uturn.forward", accentHex: nil, action: .keyCombo(modifiers: [.ctrl], keyCode: 28, keyLabel: "Y")),
				WorkShortcutTile(title: "Desktop", subtitle: "Win+D", sfSymbol: "menubar.dock.rectangle", accentHex: "#7D7AFF", action: .keyCombo(modifiers: [.win], keyCode: 7, keyLabel: "D")),
				WorkShortcutTile(title: "Win+Tab", subtitle: "Tasks", sfSymbol: "square.grid.2x2", accentHex: "#7D7AFF", action: .keyCombo(modifiers: [.win], keyCode: 43, keyLabel: "TAB")),
				WorkShortcutTile(title: "Snip", subtitle: "Win+⇧+S", sfSymbol: "camera.viewfinder", accentHex: "#FFD60A", action: .keyCombo(modifiers: [.win, .shift], keyCode: 22, keyLabel: "S")),
				WorkShortcutTile(title: "Task Mgr", subtitle: "Ctrl+⇧+Esc", sfSymbol: "gauge", accentHex: "#FF453A", action: .keyCombo(modifiers: [.ctrl, .shift], keyCode: 41, keyLabel: "ESC"))
			]
		)
	}

	// 2. Video & Audio Editing (Premiere Pro / DaVinci Resolve / After Effects / FL Studio)
	static func videoAudioPreset() -> WorkAppPreset {
		WorkAppPreset(
			name: "Video & Audio",
			sfSymbol: "film.fill",
			accentHex: "#7D7AFF",
			defaultJogMode: .timelineFrames,
			tiles: [
				WorkShortcutTile(title: "Play", subtitle: "Space", sfSymbol: "playpause.fill", accentHex: "#34C759", action: .keyCombo(modifiers: [], keyCode: 44, keyLabel: "SPACE")),
				WorkShortcutTile(title: "Cut", subtitle: "Ctrl+B", sfSymbol: "scissors", accentHex: "#FF453A", action: .keyCombo(modifiers: [.ctrl], keyCode: 5, keyLabel: "B")),
				WorkShortcutTile(title: "Split K", subtitle: "Ctrl+K", sfSymbol: "line.diagonal", accentHex: "#FF9F0A", action: .keyCombo(modifiers: [.ctrl], keyCode: 14, keyLabel: "K")),
				WorkShortcutTile(title: "Frame ◀", subtitle: "Left", sfSymbol: "backward.frame.fill", accentHex: "#5AC8FA", action: .keyCombo(modifiers: [], keyCode: 80, keyLabel: "LEFT")),
				WorkShortcutTile(title: "Frame ▶", subtitle: "Right", sfSymbol: "forward.frame.fill", accentHex: "#5AC8FA", action: .keyCombo(modifiers: [], keyCode: 79, keyLabel: "RIGHT")),
				WorkShortcutTile(title: "Undo", subtitle: "Ctrl+Z", sfSymbol: "arrow.uturn.backward", accentHex: "#FF9F0A", action: .keyCombo(modifiers: [.ctrl], keyCode: 29, keyLabel: "Z")),
				WorkShortcutTile(title: "Select", subtitle: "V", sfSymbol: "cursorarrow", accentHex: "#0A84FF", action: .keyCombo(modifiers: [], keyCode: 25, keyLabel: "V")),
				WorkShortcutTile(title: "Razor", subtitle: "C", sfSymbol: "scissors.badge.ellipsis", accentHex: "#FF453A", action: .keyCombo(modifiers: [], keyCode: 6, keyLabel: "C")),
				WorkShortcutTile(title: "Mark In", subtitle: "I", sfSymbol: "arrow.right.to.line", accentHex: "#FFD60A", action: .keyCombo(modifiers: [], keyCode: 12, keyLabel: "I")),
				WorkShortcutTile(title: "Mark Out", subtitle: "O", sfSymbol: "arrow.left.to.line", accentHex: "#FFD60A", action: .keyCombo(modifiers: [], keyCode: 18, keyLabel: "O")),
				WorkShortcutTile(title: "Marker", subtitle: "M", sfSymbol: "bookmark.fill", accentHex: "#7D7AFF", action: .keyCombo(modifiers: [], keyCode: 16, keyLabel: "M")),
				WorkShortcutTile(title: "Ripple Del", subtitle: "Shift+Del", sfSymbol: "trash.fill", accentHex: "#FF453A", action: .keyCombo(modifiers: [.shift], keyCode: 76, keyLabel: "DEL")),
				WorkShortcutTile(title: "Zoom -", subtitle: "-", sfSymbol: "minus.magnifyingglass", accentHex: nil, action: .keyCombo(modifiers: [], keyCode: 45, keyLabel: "-")),
				WorkShortcutTile(title: "Zoom +", subtitle: "=", sfSymbol: "plus.magnifyingglass", accentHex: nil, action: .keyCombo(modifiers: [], keyCode: 46, keyLabel: "=")),
				WorkShortcutTile(title: "Fit", subtitle: "\\", sfSymbol: "arrow.up.left.and.arrow.down.right", accentHex: "#5AC8FA", action: .keyCombo(modifiers: [], keyCode: 49, keyLabel: "\\")),
				WorkShortcutTile(title: "Redo", subtitle: "Ctrl+⇧+Z", sfSymbol: "arrow.uturn.forward", accentHex: nil, action: .keyCombo(modifiers: [.ctrl, .shift], keyCode: 29, keyLabel: "Z")),
				WorkShortcutTile(title: "Save", subtitle: "Ctrl+S", sfSymbol: "square.and.arrow.down", accentHex: "#34C759", action: .keyCombo(modifiers: [.ctrl], keyCode: 22, keyLabel: "S")),
				WorkShortcutTile(title: "Pan Hold", subtitle: "Hold MMB", sfSymbol: "hand.raised.fill", accentHex: "#5AC8FA", action: .holdMouse(.middle))
			]
		)
	}

	// 3. 2D Design (Photoshop / Figma / Illustrator)
	static func photoshopFigmaPreset() -> WorkAppPreset {
		WorkAppPreset(
			name: "Photoshop & Figma",
			sfSymbol: "paintbrush.pointed.fill",
			accentHex: "#5AC8FA",
			defaultJogMode: .brushSize,
			tiles: [
				WorkShortcutTile(title: "Hand Pan", subtitle: "Hold Space", sfSymbol: "hand.raised.fill", accentHex: "#5AC8FA", action: .holdKey(keyCode: 44, keyLabel: "SPACE")),
				WorkShortcutTile(title: "Undo", subtitle: "Ctrl+Z", sfSymbol: "arrow.uturn.backward", accentHex: "#FF9F0A", action: .keyCombo(modifiers: [.ctrl], keyCode: 29, keyLabel: "Z")),
				WorkShortcutTile(title: "Brush", subtitle: "B", sfSymbol: "paintbrush.fill", accentHex: "#0A84FF", action: .keyCombo(modifiers: [], keyCode: 5, keyLabel: "B")),
				WorkShortcutTile(title: "Eraser", subtitle: "E", sfSymbol: "bandage.fill", accentHex: "#FF453A", action: .keyCombo(modifiers: [], keyCode: 8, keyLabel: "E")),
				WorkShortcutTile(title: "Size -", subtitle: "[", sfSymbol: "minus.circle", accentHex: "#5AC8FA", action: .keyCombo(modifiers: [], keyCode: 47, keyLabel: "[")),
				WorkShortcutTile(title: "Size +", subtitle: "]", sfSymbol: "plus.circle", accentHex: "#5AC8FA", action: .keyCombo(modifiers: [], keyCode: 48, keyLabel: "]")),
				WorkShortcutTile(title: "Move", subtitle: "V", sfSymbol: "cursorarrow", accentHex: nil, action: .keyCombo(modifiers: [], keyCode: 25, keyLabel: "V")),
				WorkShortcutTile(title: "Pipette", subtitle: "I", sfSymbol: "eyedropper", accentHex: "#FFD60A", action: .keyCombo(modifiers: [], keyCode: 12, keyLabel: "I")),
				WorkShortcutTile(title: "Redo", subtitle: "Ctrl+⇧+Z", sfSymbol: "arrow.uturn.forward", accentHex: nil, action: .keyCombo(modifiers: [.ctrl, .shift], keyCode: 29, keyLabel: "Z")),
				WorkShortcutTile(title: "Transform", subtitle: "Ctrl+T", sfSymbol: "crop", accentHex: "#7D7AFF", action: .keyCombo(modifiers: [.ctrl], keyCode: 23, keyLabel: "T")),
				WorkShortcutTile(title: "Group", subtitle: "Ctrl+G", sfSymbol: "square.stack.3d.up", accentHex: nil, action: .keyCombo(modifiers: [.ctrl], keyCode: 10, keyLabel: "G")),
				WorkShortcutTile(title: "Duplicate", subtitle: "Ctrl+J", sfSymbol: "plus.square.on.square", accentHex: "#34C759", action: .keyCombo(modifiers: [.ctrl], keyCode: 13, keyLabel: "J")),
				WorkShortcutTile(title: "Zoom -", subtitle: "Ctrl+-", sfSymbol: "minus.magnifyingglass", accentHex: nil, action: .keyCombo(modifiers: [.ctrl], keyCode: 45, keyLabel: "-")),
				WorkShortcutTile(title: "Zoom +", subtitle: "Ctrl+=", sfSymbol: "plus.magnifyingglass", accentHex: nil, action: .keyCombo(modifiers: [.ctrl], keyCode: 46, keyLabel: "=")),
				WorkShortcutTile(title: "Fit 100%", subtitle: "Ctrl+0", sfSymbol: "viewfinder", accentHex: "#5AC8FA", action: .keyCombo(modifiers: [.ctrl], keyCode: 39, keyLabel: "0")),
				WorkShortcutTile(title: "Deselect", subtitle: "Ctrl+D", sfSymbol: "xmark.circle", accentHex: nil, action: .keyCombo(modifiers: [.ctrl], keyCode: 7, keyLabel: "D")),
				WorkShortcutTile(title: "Save", subtitle: "Ctrl+S", sfSymbol: "square.and.arrow.down", accentHex: "#34C759", action: .keyCombo(modifiers: [.ctrl], keyCode: 22, keyLabel: "S")),
				WorkShortcutTile(title: "Swap Col", subtitle: "X", sfSymbol: "arrow.left.arrow.right", accentHex: nil, action: .keyCombo(modifiers: [], keyCode: 27, keyLabel: "X"))
			]
		)
	}

	// 4. Blender 3D Studio
	static func blender3DPreset() -> WorkAppPreset {
		WorkAppPreset(
			name: "Blender 3D",
			sfSymbol: "cube.fill",
			accentHex: "#FF9F0A",
			defaultJogMode: .appZoom,
			tiles: [
				WorkShortcutTile(title: "Orbit 3D", subtitle: "Hold MMB", sfSymbol: "rotate.3d", accentHex: "#FF9F0A", action: .holdMouse(.middle)),
				WorkShortcutTile(title: "Grab", subtitle: "G", sfSymbol: "arrow.up.and.down.and.arrow.left.and.right", accentHex: "#34C759", action: .keyCombo(modifiers: [], keyCode: 10, keyLabel: "G")),
				WorkShortcutTile(title: "Rotate", subtitle: "R", sfSymbol: "arrow.clockwise", accentHex: "#0A84FF", action: .keyCombo(modifiers: [], keyCode: 21, keyLabel: "R")),
				WorkShortcutTile(title: "Scale", subtitle: "S", sfSymbol: "arrow.up.left.and.arrow.down.right", accentHex: "#FFD60A", action: .keyCombo(modifiers: [], keyCode: 22, keyLabel: "S")),
				WorkShortcutTile(title: "Edit Mode", subtitle: "Tab", sfSymbol: "pencil.and.outline", accentHex: "#7D7AFF", action: .keyCombo(modifiers: [], keyCode: 43, keyLabel: "TAB")),
				WorkShortcutTile(title: "Extrude", subtitle: "E", sfSymbol: "cube.transparent", accentHex: "#5AC8FA", action: .keyCombo(modifiers: [], keyCode: 8, keyLabel: "E")),
				WorkShortcutTile(title: "Undo", subtitle: "Ctrl+Z", sfSymbol: "arrow.uturn.backward", accentHex: "#FF9F0A", action: .keyCombo(modifiers: [.ctrl], keyCode: 29, keyLabel: "Z")),
				WorkShortcutTile(title: "Delete", subtitle: "X", sfSymbol: "trash.fill", accentHex: "#FF453A", action: .keyCombo(modifiers: [], keyCode: 27, keyLabel: "X")),
				WorkShortcutTile(title: "Add Mesh", subtitle: "Shift+A", sfSymbol: "plus.circle.fill", accentHex: "#34C759", action: .keyCombo(modifiers: [.shift], keyCode: 4, keyLabel: "A")),
				WorkShortcutTile(title: "Duplicate", subtitle: "Shift+D", sfSymbol: "plus.square.on.square", accentHex: "#5AC8FA", action: .keyCombo(modifiers: [.shift], keyCode: 7, keyLabel: "D")),
				WorkShortcutTile(title: "Shading", subtitle: "Z", sfSymbol: "sun.max.fill", accentHex: "#FFD60A", action: .keyCombo(modifiers: [], keyCode: 29, keyLabel: "Z")),
				WorkShortcutTile(title: "Focus Sel", subtitle: "Num .", sfSymbol: "scope", accentHex: "#5AC8FA", action: .keyCombo(modifiers: [], keyCode: 99, keyLabel: "NUM.")),
				WorkShortcutTile(title: "Front", subtitle: "Num 1", sfSymbol: "1.square", accentHex: nil, action: .keyCombo(modifiers: [], keyCode: 89, keyLabel: "NUM1")),
				WorkShortcutTile(title: "Right", subtitle: "Num 3", sfSymbol: "3.square", accentHex: nil, action: .keyCombo(modifiers: [], keyCode: 91, keyLabel: "NUM3")),
				WorkShortcutTile(title: "Top", subtitle: "Num 7", sfSymbol: "7.square", accentHex: nil, action: .keyCombo(modifiers: [], keyCode: 95, keyLabel: "NUM7")),
				WorkShortcutTile(title: "Camera", subtitle: "Num 0", sfSymbol: "video.fill", accentHex: "#7D7AFF", action: .keyCombo(modifiers: [], keyCode: 98, keyLabel: "NUM0")),
				WorkShortcutTile(title: "Loop Cut", subtitle: "Ctrl+R", sfSymbol: "scissors", accentHex: nil, action: .keyCombo(modifiers: [.ctrl], keyCode: 21, keyLabel: "R")),
				WorkShortcutTile(title: "Save", subtitle: "Ctrl+S", sfSymbol: "square.and.arrow.down", accentHex: "#34C759", action: .keyCombo(modifiers: [.ctrl], keyCode: 22, keyLabel: "S"))
			]
		)
	}

	// 5. Autodesk Revit (BIM / Architecture — Native 2-Key Sequences + Shift+MMB 3D Orbit!)
	static func revitPreset() -> WorkAppPreset {
		WorkAppPreset(
			name: "Autodesk Revit",
			sfSymbol: "building.2.fill",
			accentHex: "#0A84FF",
			defaultJogMode: .scrollVertical, // Wheel zooms smoothly in Revit 2D/3D views!
			tiles: [
				// Quick Dock Row (Navigation, Selection, Core Modifiers)
				WorkShortcutTile(title: "Pan View", subtitle: "Hold MMB", sfSymbol: "hand.raised.fill", accentHex: "#5AC8FA", action: .holdMouse(.middle)),
				WorkShortcutTile(title: "3D Orbit", subtitle: "⇧+MMB", sfSymbol: "rotate.3d", accentHex: "#FF9F0A", action: .holdModifiedMouse(modifiers: [.shift], button: .middle)),
				WorkShortcutTile(title: "Esc", subtitle: "Cancel", sfSymbol: "xmark.circle.fill", accentHex: "#FF453A", action: .keyCombo(modifiers: [], keyCode: 41, keyLabel: "ESC")),
				WorkShortcutTile(title: "Chain", subtitle: "Tab", sfSymbol: "arrow.right.to.line", accentHex: "#5AC8FA", action: .keyCombo(modifiers: [], keyCode: 43, keyLabel: "TAB")),
				WorkShortcutTile(title: "Zoom Fit", subtitle: "ZE", sfSymbol: "viewfinder", accentHex: "#34C759", action: .keySequence(keyCodes: [29, 8], display: "ZE")),
				WorkShortcutTile(title: "Thin Line", subtitle: "TL", sfSymbol: "line.3.horizontal", accentHex: "#FFD60A", action: .keySequence(keyCodes: [23, 15], display: "TL")),
				WorkShortcutTile(title: "Undo", subtitle: "Ctrl+Z", sfSymbol: "arrow.uturn.backward", accentHex: "#FF9F0A", action: .keyCombo(modifiers: [.ctrl], keyCode: 29, keyLabel: "Z")),
				WorkShortcutTile(title: "Move", subtitle: "MV", sfSymbol: "arrow.up.and.down.and.arrow.left.and.right", accentHex: "#0A84FF", action: .keySequence(keyCodes: [16, 25], display: "MV")),
				WorkShortcutTile(title: "Align", subtitle: "AL", sfSymbol: "align.horizontal.left.fill", accentHex: "#0A84FF", action: .keySequence(keyCodes: [4, 15], display: "AL")),
				WorkShortcutTile(title: "Trim", subtitle: "TR", sfSymbol: "scissors", accentHex: "#0A84FF", action: .keySequence(keyCodes: [23, 21], display: "TR")),
				// Full Stream Deck Grid (Modify, Architecture, Visibility, Save)
				WorkShortcutTile(title: "Copy", subtitle: "CO", sfSymbol: "doc.on.doc", accentHex: "#5AC8FA", action: .keySequence(keyCodes: [6, 18], display: "CO")),
				WorkShortcutTile(title: "Rotate", subtitle: "RO", sfSymbol: "arrow.clockwise", accentHex: "#5AC8FA", action: .keySequence(keyCodes: [21, 18], display: "RO")),
				WorkShortcutTile(title: "Offset", subtitle: "OF", sfSymbol: "square.on.square", accentHex: nil, action: .keySequence(keyCodes: [18, 9], display: "OF")),
				WorkShortcutTile(title: "Mirror", subtitle: "MM", sfSymbol: "arrow.left.and.right.righttriangle.left.righttriangle.right", accentHex: nil, action: .keySequence(keyCodes: [16, 16], display: "MM")),
				WorkShortcutTile(title: "Split", subtitle: "SL", sfSymbol: "line.diagonal", accentHex: nil, action: .keySequence(keyCodes: [22, 15], display: "SL")),
				WorkShortcutTile(title: "Similar", subtitle: "CS", sfSymbol: "plus.square.on.square", accentHex: "#34C759", action: .keySequence(keyCodes: [6, 22], display: "CS")),
				WorkShortcutTile(title: "Match", subtitle: "MA", sfSymbol: "eyedropper", accentHex: "#FFD60A", action: .keySequence(keyCodes: [16, 4], display: "MA")),
				WorkShortcutTile(title: "Dimension", subtitle: "DI", sfSymbol: "ruler", accentHex: "#5AC8FA", action: .keySequence(keyCodes: [7, 12], display: "DI")),
				WorkShortcutTile(title: "Wall", subtitle: "WA", sfSymbol: "rectangle.split.3x1.fill", accentHex: "#34C759", action: .keySequence(keyCodes: [26, 4], display: "WA")),
				WorkShortcutTile(title: "Door", subtitle: "DR", sfSymbol: "rectangle.portrait.and.arrow.right", accentHex: "#34C759", action: .keySequence(keyCodes: [7, 21], display: "DR")),
				WorkShortcutTile(title: "Window", subtitle: "WN", sfSymbol: "square.grid.2x2", accentHex: "#34C759", action: .keySequence(keyCodes: [26, 17], display: "WN")),
				WorkShortcutTile(title: "Hide", subtitle: "HH", sfSymbol: "eye.slash.fill", accentHex: "#7D7AFF", action: .keySequence(keyCodes: [11, 11], display: "HH")),
				WorkShortcutTile(title: "Isolate", subtitle: "HI", sfSymbol: "scope", accentHex: "#7D7AFF", action: .keySequence(keyCodes: [11, 12], display: "HI")),
				WorkShortcutTile(title: "Reset Vis", subtitle: "HR", sfSymbol: "eye.fill", accentHex: "#7D7AFF", action: .keySequence(keyCodes: [11, 21], display: "HR")),
				WorkShortcutTile(title: "Vis/Graph", subtitle: "VG", sfSymbol: "slider.horizontal.3", accentHex: "#7D7AFF", action: .keySequence(keyCodes: [25, 10], display: "VG")),
				WorkShortcutTile(title: "Delete", subtitle: "DE", sfSymbol: "trash.fill", accentHex: "#FF453A", action: .keySequence(keyCodes: [7, 8], display: "DE")),
				WorkShortcutTile(title: "Redo", subtitle: "Ctrl+Y", sfSymbol: "arrow.uturn.forward", accentHex: nil, action: .keyCombo(modifiers: [.ctrl], keyCode: 28, keyLabel: "Y")),
				WorkShortcutTile(title: "Save", subtitle: "Ctrl+S", sfSymbol: "square.and.arrow.down", accentHex: "#34C759", action: .keyCombo(modifiers: [.ctrl], keyCode: 22, keyLabel: "S"))
			]
		)
	}
}

// MARK: - Work Mode Store & Live Host Input Engine

final class WorkModeStore: ObservableObject {
	static let shared = WorkModeStore()

	private let presetsKey = "openparsec.workmode.presets.v5"
	private let activePresetKey = "openparsec.workmode.activePresetId.v5"
	private let dockEdgeKey = "openparsec.workmode.dockEdge.v5"
	private let dockOpacityKey = "openparsec.workmode.dockOpacity.v5"
	private let snippetsKey = "openparsec.workmode.snippets.v6"

	@Published var isActive: Bool = false {
		didSet {
			if isActive {
				// Cleanly separate Gaming ↔ Work: turn off virtual gamepad when entering Work Mode
				if VirtualGamepadStore.shared.isVisible {
					VirtualGamepadStore.shared.isEditing = false
					VirtualGamepadStore.shared.isVisible = false
				}
			} else {
				activeDrawer = .none
				releaseAllHeldInputs()
			}
		}
	}

	@Published var isCollapsed: Bool = false {
		didSet {
			if isCollapsed { activeDrawer = .none }
		}
	}

	@Published var activeDrawer: WorkDrawerMode = .none
	@Published var dockEdge: WorkDockEdge = .bottom {
		didSet { UserDefaults.standard.set(dockEdge.rawValue, forKey: dockEdgeKey) }
	}
	@Published var dockOpacity: Double = 0.88 {
		didSet { UserDefaults.standard.set(dockOpacity, forKey: dockOpacityKey) }
	}
	@Published var jogOnRightSide: Bool = true
	@Published var jogMode: WorkJogMode = .scrollVertical

	// Live sticky modifiers, Drag-Lock, MMB-hold, zoom readout
	@Published var modifierStates: [WorkModifier: WorkModifierState] = [
		.ctrl: .off, .shift: .off, .alt: .off, .win: .off
	]
	@Published var dragLockActive: Bool = false
	@Published var mmbHoldActive: Bool = false
	@Published var activeHoldTileId: UUID? = nil
	@Published var currentZoomScale: Double = 1.0

	@Published var presets: [WorkAppPreset] = []
	@Published var activePresetId: UUID = UUID()
	@Published var snippets: [WorkSnippet] = []

	// Live stream QoL status mirrored for Pro Dock
	@Published var isStreamMuted: Bool = false
	@Published var currentBitrateMbps: Int = 0

	// Callbacks hooked by ParsecView / ParsecViewController
	var onRequestToggleZoom: (() -> Void)?
	var onRequestResetZoom: (() -> Void)?
	var onRequestDictation: (() -> Void)?
	var onRequestToggleTouchMode: (() -> Void)?
	var onRequestToggleMute: (() -> Void)?
	var onRequestChangeBitrate: ((Int) -> Void)?
	var onRequestPanicRelease: (() -> Void)?

	private var heldKeyCodes: Set<UInt32> = []
	private var heldMouseButtons: Set<VirtualMouseButton> = []
	private var lastModifierTapTime: [WorkModifier: CFTimeInterval] = [:]

	private init() {
		load()
	}

	var activePreset: WorkAppPreset {
		get {
			presets.first(where: { $0.id == activePresetId }) ?? presets[0]
		}
		set {
			if let idx = presets.firstIndex(where: { $0.id == newValue.id }) {
				presets[idx] = newValue
				save()
			}
		}
	}

	var anyStickyModifierActive: Bool {
		modifierStates.values.contains { $0 != .off }
	}

	func selectPreset(_ id: UUID) {
		guard let match = presets.first(where: { $0.id == id }) else { return }
		activePresetId = id
		jogMode = match.defaultJogMode
		UserDefaults.standard.set(id.uuidString, forKey: activePresetKey)
	}

	// MARK: - Sticky Modifiers (Off -> 1-Tap One-Shot -> Double-Tap Locked -> Off)

	func tapModifier(_ mod: WorkModifier) {
		let now = CACurrentMediaTime()
		let current = modifierStates[mod] ?? .off
		let lastTap = lastModifierTapTime[mod] ?? 0
		lastModifierTapTime[mod] = now

		switch current {
		case .off:
			modifierStates[mod] = .oneShot
			sendKeyDown(mod.keyCode)
			UIImpactFeedbackGenerator(style: .light).impactOccurred()

		case .oneShot:
			if now - lastTap < 0.45 {
				// Quick second tap locks modifier ON!
				modifierStates[mod] = .locked
				UIImpactFeedbackGenerator(style: .medium).impactOccurred()
			} else {
				// Slow tap turns it OFF
				modifierStates[mod] = .off
				sendKeyUp(mod.keyCode)
				UIImpactFeedbackGenerator(style: .light).impactOccurred()
			}

		case .locked:
			modifierStates[mod] = .off
			sendKeyUp(mod.keyCode)
			UIImpactFeedbackGenerator(style: .light).impactOccurred()
		}
	}

	func consumeOneShotModifiers() {
		var didRelease = false
		for mod in WorkModifier.allCases where modifierStates[mod] == .oneShot {
			modifierStates[mod] = .off
			sendKeyUp(mod.keyCode)
			didRelease = true
		}
		if didRelease {
			objectWillChange.send()
		}
	}

	// MARK: - One-Hand Mouse Bar (LMB / RMB / MMB / Drag-Lock)

	func toggleDragLock() {
		dragLockActive.toggle()
		if dragLockActive {
			heldMouseButtons.insert(.left)
			CParsec.sendMouseClickMessage(MOUSE_L, true)
			UIImpactFeedbackGenerator(style: .medium).impactOccurred()
		} else {
			heldMouseButtons.remove(.left)
			CParsec.sendMouseClickMessage(MOUSE_L, false)
			consumeOneShotModifiers()
			UIImpactFeedbackGenerator(style: .light).impactOccurred()
		}
	}

	func setMouseHold(_ button: VirtualMouseButton, pressed: Bool) {
		guard let parsecBtn = button.parsecMouseButton else { return }
		if button == .middle { mmbHoldActive = pressed }
		if pressed {
			heldMouseButtons.insert(button)
			CParsec.sendMouseClickMessage(parsecBtn, true)
		} else {
			heldMouseButtons.remove(button)
			CParsec.sendMouseClickMessage(parsecBtn, false)
			consumeOneShotModifiers()
		}
	}

	func clickMouse(_ button: VirtualMouseButton) {
		if button == .wheelUp {
			CParsec.sendWheelMsg(x: 0, y: 120)
			return
		}
		if button == .wheelDown {
			CParsec.sendWheelMsg(x: 0, y: -120)
			return
		}
		guard let parsecBtn = button.parsecMouseButton else { return }
		CParsec.sendMouseClickMessage(parsecBtn, true)
		DispatchQueue.main.asyncAfter(deadline: .now() + 0.03) { [weak self] in
			CParsec.sendMouseClickMessage(parsecBtn, false)
			self?.consumeOneShotModifiers()
		}
	}

	// MARK: - Shortcut Execution (Tap or Hold)

	func triggerShortcutTap(_ action: WorkShortcutAction) {
		switch action {
		case .keyCombo(let mods, let keyCode, _):
			sendKeyCombo(modifiers: mods, keyCode: keyCode)

		case .keySequence(let codes, _):
			sendKeySequence(codes)

		case .holdKey(let keyCode, _):
			sendKeyCombo(modifiers: [], keyCode: keyCode)

		case .holdMouse(let mb), .mouseClick(let mb):
			clickMouse(mb)

		case .holdModifiedMouse(_, let mb):
			clickMouse(mb)

		case .textPaste(let text):
			SmartTextDispatcher.sendText(text, pressEnterAfter: false)

		case .switchHostLanguage:
			SettingsStore.shared.hostLayoutShortcut.sendToHost()

		case .openDictation:
			onRequestDictation?()

		case .toggleZoom:
			onRequestToggleZoom?()
		}
	}

	func setShortcutHold(tileId: UUID, action: WorkShortcutAction, pressed: Bool) {
		switch action {
		case .holdKey(let keyCode, _):
			activeHoldTileId = pressed ? tileId : (activeHoldTileId == tileId ? nil : activeHoldTileId)
			if pressed {
				sendKeyDown(keyCode)
			} else {
				sendKeyUp(keyCode)
				consumeOneShotModifiers()
			}
		case .holdMouse(let mb):
			activeHoldTileId = pressed ? tileId : (activeHoldTileId == tileId ? nil : activeHoldTileId)
			setMouseHold(mb, pressed: pressed)
		case .holdModifiedMouse(let mods, let mb):
			activeHoldTileId = pressed ? tileId : (activeHoldTileId == tileId ? nil : activeHoldTileId)
			if pressed {
				for m in mods where (modifierStates[m] ?? .off) == .off {
					sendKeyDown(m.keyCode)
				}
				DispatchQueue.main.asyncAfter(deadline: .now() + 0.015) { [weak self] in
					guard let self = self, self.activeHoldTileId == tileId else { return }
					self.setMouseHold(mb, pressed: true)
				}
			} else {
				setMouseHold(mb, pressed: false)
				DispatchQueue.main.asyncAfter(deadline: .now() + 0.015) { [weak self] in
					guard let self = self else { return }
					for m in mods.reversed() where self.modifierStates[m] != .locked {
						self.sendKeyUp(m.keyCode)
					}
					self.consumeOneShotModifiers()
				}
			}
		default:
			if pressed {
				triggerShortcutTap(action)
			}
		}
	}

	func sendKeySequence(_ keyCodes: [UInt32]) {
		var offset: Double = 0.0
		for code in keyCodes {
			let start = offset
			DispatchQueue.main.asyncAfter(deadline: .now() + start) {
				CParsec.sendKeyboardMessage(keyCode: code, pressed: true)
				DispatchQueue.main.asyncAfter(deadline: .now() + 0.028) {
					CParsec.sendKeyboardMessage(keyCode: code, pressed: false)
				}
			}
			offset += 0.055
		}
	}

	func sendKeyCombo(modifiers: [WorkModifier], keyCode: UInt32) {
		// Only press modifiers not already held by sticky state
		let tempMods = modifiers.filter { (modifierStates[$0] ?? .off) == .off }
		for m in tempMods {
			CParsec.sendKeyboardMessage(keyCode: m.keyCode, pressed: true)
		}
		let keyDelay: Double = tempMods.isEmpty ? 0.0 : 0.018
		DispatchQueue.main.asyncAfter(deadline: .now() + keyDelay) { [weak self] in
			CParsec.sendKeyboardMessage(keyCode: keyCode, pressed: true)
			DispatchQueue.main.asyncAfter(deadline: .now() + 0.032) {
				CParsec.sendKeyboardMessage(keyCode: keyCode, pressed: false)
				DispatchQueue.main.asyncAfter(deadline: .now() + 0.015) {
					for m in tempMods.reversed() {
						CParsec.sendKeyboardMessage(keyCode: m.keyCode, pressed: false)
					}
					self?.consumeOneShotModifiers()
				}
			}
		}
	}

	func sendKeyDown(_ keyCode: UInt32) {
		heldKeyCodes.insert(keyCode)
		CParsec.sendKeyboardMessage(keyCode: keyCode, pressed: true)
	}

	func sendKeyUp(_ keyCode: UInt32) {
		heldKeyCodes.remove(keyCode)
		CParsec.sendKeyboardMessage(keyCode: keyCode, pressed: false)
	}

	// MARK: - Jog Wheel Tick Dispatcher (+1 Clockwise / -1 Counter-Clockwise)

	func handleJogTick(direction: Int) {
		guard direction != 0 else { return }
		let cw = direction > 0
		switch jogMode {
		case .scrollVertical:
			// Clockwise scrolls down, counter-clockwise scrolls up (natural jog feel)
			CParsec.sendWheelMsg(x: 0, y: cw ? -110 : 110)

		case .scrollHorizontal:
			CParsec.sendWheelMsg(x: cw ? 110 : -110, y: 0)

		case .timelineFrames:
			// Clockwise = Next Frame (Right Arrow 79), Counter-Clockwise = Prev Frame (Left Arrow 80)
			sendKeyCombo(modifiers: [], keyCode: cw ? 79 : 80)

		case .brushSize:
			// Clockwise = ] (48), Counter-Clockwise = [ (47)
			sendKeyCombo(modifiers: [], keyCode: cw ? 48 : 47)

		case .appZoom:
			// Ctrl + Mouse Wheel (works in Photoshop, Figma, Premiere, Blender, Browser, VS Code!)
			let needsCtrl = (modifierStates[.ctrl] ?? .off) == .off
			if needsCtrl { CParsec.sendKeyboardMessage(keyCode: WorkModifier.ctrl.keyCode, pressed: true) }
			DispatchQueue.main.asyncAfter(deadline: .now() + 0.012) {
				CParsec.sendWheelMsg(x: 0, y: cw ? 120 : -120)
				if needsCtrl {
					DispatchQueue.main.asyncAfter(deadline: .now() + 0.025) {
						CParsec.sendKeyboardMessage(keyCode: WorkModifier.ctrl.keyCode, pressed: false)
					}
				}
			}

		case .undoRedo:
			if cw {
				sendKeyCombo(modifiers: [.ctrl, .shift], keyCode: 29) // Redo Ctrl+Shift+Z
			} else {
				sendKeyCombo(modifiers: [.ctrl], keyCode: 29) // Undo Ctrl+Z
			}
		}
	}

	func handleJogCenterTap() {
		UIImpactFeedbackGenerator(style: .medium).impactOccurred()
		switch jogMode {
		case .scrollVertical:
			clickMouse(.middle)
		case .scrollHorizontal:
			sendKeyCombo(modifiers: [], keyCode: 44) // Space
		case .timelineFrames:
			sendKeyCombo(modifiers: [], keyCode: 44) // Space Play/Pause
		case .brushSize:
			sendKeyCombo(modifiers: [], keyCode: 5) // B (Brush toggle)
		case .appZoom:
			sendKeyCombo(modifiers: [.ctrl], keyCode: 39) // Ctrl+0 Reset 100%
		case .undoRedo:
			sendKeyCombo(modifiers: [.ctrl], keyCode: 22) // Ctrl+S Save
		}
	}

	// MARK: - Zero-Stuck Release

	func releaseAllHeldInputs() {
		for code in heldKeyCodes {
			CParsec.sendKeyboardMessage(keyCode: code, pressed: false)
		}
		heldKeyCodes.removeAll()

		for mod in WorkModifier.allCases {
			if modifierStates[mod] != .off {
				CParsec.sendKeyboardMessage(keyCode: mod.keyCode, pressed: false)
				modifierStates[mod] = .off
			}
		}

		for mb in heldMouseButtons {
			if let pb = mb.parsecMouseButton {
				CParsec.sendMouseClickMessage(pb, false)
			}
		}
		heldMouseButtons.removeAll()
		dragLockActive = false
		mmbHoldActive = false
		activeHoldTileId = nil
	}

	// MARK: - Preset, Tile & Snippet CRUD

	func addTile(_ tile: WorkShortcutTile) {
		var p = activePreset
		p.tiles.append(tile)
		activePreset = p
	}

	func updateTile(_ tile: WorkShortcutTile) {
		var p = activePreset
		if let idx = p.tiles.firstIndex(where: { $0.id == tile.id }) {
			p.tiles[idx] = tile
			activePreset = p
		}
	}

	func moveTile(id: UUID, offset: Int) {
		var p = activePreset
		guard let idx = p.tiles.firstIndex(where: { $0.id == id }) else { return }
		let target = idx + offset
		guard target >= 0 && target < p.tiles.count else { return }
		let item = p.tiles.remove(at: idx)
		p.tiles.insert(item, at: target)
		activePreset = p
	}

	func deleteTile(id: UUID) {
		var p = activePreset
		p.tiles.removeAll { $0.id == id }
		activePreset = p
	}

	// Quick Snippets & 1-Tap iPhone Clipboard -> PC Paste
	@discardableResult
	func pasteFromiPhoneClipboard(pressEnter: Bool = false) -> Bool {
		guard let str = UIPasteboard.general.string, !str.isEmpty else { return false }
		SmartTextDispatcher.sendText(str, pressEnterAfter: pressEnter)
		UIImpactFeedbackGenerator(style: .medium).impactOccurred()
		return true
	}

	func addSnippet(title: String, text: String, pressEnter: Bool) {
		let cleanText = text.trimmingCharacters(in: .whitespacesAndNewlines)
		guard !cleanText.isEmpty else { return }
		let cleanTitle = title.trimmingCharacters(in: .whitespacesAndNewlines)
		let sn = WorkSnippet(title: cleanTitle.isEmpty ? String(cleanText.prefix(16)) : cleanTitle, text: cleanText, pressEnter: pressEnter)
		snippets.append(sn)
		saveSnippets()
	}

	func deleteSnippet(id: UUID) {
		snippets.removeAll { $0.id == id }
		saveSnippets()
	}

	private func saveSnippets() {
		if let data = try? JSONEncoder().encode(snippets) {
			UserDefaults.standard.set(data, forKey: snippetsKey)
		}
	}

	func exportActivePresetJSON() -> String? {
		let encoder = JSONEncoder()
		encoder.outputFormatting = [.prettyPrinted]
		guard let data = try? encoder.encode(activePreset) else { return nil }
		return String(data: data, encoding: .utf8)
	}

	@discardableResult
	func importPresetJSON(_ json: String) -> Bool {
		guard let data = json.data(using: .utf8),
			  var decoded = try? JSONDecoder().decode(WorkAppPreset.self, from: data) else {
			return false
		}
		decoded.id = UUID()
		decoded.tiles = decoded.tiles.map { t in
			var copy = t
			copy.id = UUID()
			return copy
		}
		presets.append(decoded)
		activePresetId = decoded.id
		save()
		return true
	}

	func createPreset(name: String, sfSymbol: String = "square.grid.2x2.fill", copyCurrent: Bool) {
		let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
		let finalName = trimmed.isEmpty ? "Work \(presets.count + 1)" : trimmed
		let tiles = copyCurrent ? activePreset.tiles.map { t -> WorkShortcutTile in
			var copy = t
			copy.id = UUID()
			return copy
		} : []
		let newPreset = WorkAppPreset(
			name: finalName,
			sfSymbol: sfSymbol,
			accentHex: "#5AC8FA",
			defaultJogMode: .scrollVertical,
			tiles: tiles
		)
		presets.append(newPreset)
		activePresetId = newPreset.id
		save()
	}

	func deletePreset(id: UUID) {
		guard presets.count > 1 else { return }
		presets.removeAll { $0.id == id }
		if activePresetId == id {
			activePresetId = presets[0].id
		}
		save()
	}

	func resetPresetsToDefaults() {
		presets = WorkModePresets.makeAllDefaults()
		activePresetId = presets[0].id
		jogMode = presets[0].defaultJogMode
		save()
	}

	func save() {
		if let data = try? JSONEncoder().encode(presets) {
			UserDefaults.standard.set(data, forKey: presetsKey)
		}
		UserDefaults.standard.set(activePresetId.uuidString, forKey: activePresetKey)
	}

	private func load() {
		if let data = UserDefaults.standard.data(forKey: presetsKey),
		   var decoded = try? JSONDecoder().decode([WorkAppPreset].self, from: data),
		   !decoded.isEmpty {
			// Auto-merge newly shipped built-in presets (like Autodesk Revit) without wiping user custom presets!
			if !decoded.contains(where: { $0.name == "Autodesk Revit" }) {
				decoded.insert(WorkModePresets.revitPreset(), at: min(1, decoded.count))
				presets = decoded
				save()
			} else {
				presets = decoded
			}
		} else {
			presets = WorkModePresets.makeAllDefaults()
			save()
		}

		if let idStr = UserDefaults.standard.string(forKey: activePresetKey),
		   let uuid = UUID(uuidString: idStr),
		   let found = presets.first(where: { $0.id == uuid }) {
			activePresetId = uuid
			jogMode = found.defaultJogMode
		} else {
			activePresetId = presets[0].id
			jogMode = presets[0].defaultJogMode
		}

		if let edgeRaw = UserDefaults.standard.string(forKey: dockEdgeKey),
		   let edge = WorkDockEdge(rawValue: edgeRaw) {
			dockEdge = edge
		}

		let savedOp = UserDefaults.standard.double(forKey: dockOpacityKey)
		if savedOp >= 0.35 && savedOp <= 1.0 {
			dockOpacity = savedOp
		}

		if let sData = UserDefaults.standard.data(forKey: snippetsKey),
		   let decodedSnips = try? JSONDecoder().decode([WorkSnippet].self, from: sData) {
			snippets = decodedSnips
		} else {
			snippets = [
				WorkSnippet(title: "git status", text: "git status", pressEnter: true),
				WorkSnippet(title: "ipconfig", text: "ipconfig", pressEnter: true),
				WorkSnippet(title: "Email / Text", text: "Hello!", pressEnter: false)
			]
			saveSnippets()
		}
	}
}
