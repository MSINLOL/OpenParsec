import SwiftUI
import UIKit
import ParsecSDK

private enum WorkHUDSheet: Identifiable {
	case addTile
	case options
	var id: Int { self == .addTile ? 0 : 1 }
}

struct WorkModeHUD: View {
	@ObservedObject var store = WorkModeStore.shared
	@Environment(\.horizontalSizeClass) private var hSizeClass
	@Environment(\.verticalSizeClass) private var vSizeClass

	@State private var activeSheet: WorkHUDSheet? = nil
	@State private var isEditingDeck = false
	@State private var pillOffset: CGSize = .zero
	@State private var pillSavedOffset: CGSize = .zero

	private var accentCyan: Color { Color(red: 0.20, green: 0.78, blue: 1.0) }
	private var accentAmber: Color { Color(red: 1.0, green: 0.62, blue: 0.04) }
	private var accentIndigo: Color { Color(red: 0.49, green: 0.48, blue: 1.0) }

	private var isCompactLandscape: Bool {
		vSizeClass == .compact
	}

	var body: some View {
		ZStack {
			if store.isCollapsed {
				collapsedFloatingPill
			} else {
				// Floating Jog Wheel Panel (side-docked so screen center remains clear!)
				if store.activeDrawer == .jogWheel {
					jogWheelFloatingOverlay
				}

				// Main Pro Dock + Optional Stream Deck / Mini-Keyboard Drawer
				VStack(spacing: 6) {
					if store.dockEdge == .bottom {
						Spacer(minLength: 0)
						drawerContent
						proDockBar
							.padding(.bottom, 6)
					} else {
						proDockBar
							.padding(.top, 8)
						drawerContent
						Spacer(minLength: 0)
					}
				}
				.padding(.horizontal, 10)
			}
		}
		.sheet(item: $activeSheet) { sheet in
			if sheet == .addTile {
				WorkTileBuilderSheet(isPresented: Binding(
					get: { activeSheet == .addTile },
					set: { if !$0 { activeSheet = nil } }
				))
			} else {
				WorkModeOptionsSheet(isPresented: Binding(
					get: { activeSheet == .options },
					set: { if !$0 { activeSheet = nil } }
				))
			}
		}
	}

	// MARK: - Collapsed Floating Pill (1-Tap Reopen + Smart Zoom + Voice)

	private var collapsedFloatingPill: some View {
		VStack {
			Spacer()
			HStack {
				Spacer()
				HStack(spacing: 6) {
					Button(action: {
						withAnimation(.easeInOut(duration: 0.18)) {
							store.isCollapsed = false
						}
					}) {
						HStack(spacing: 5) {
							Image(systemName: "briefcase.fill")
								.font(.system(size: 12, weight: .bold))
								.foregroundColor(accentCyan)
							Text(L("work.pillTitle"))
								.font(.system(size: 12, weight: .bold))
								.foregroundColor(.white)
							if store.dragLockActive {
								Text("🔒")
									.font(.system(size: 10))
							}
						}
						.padding(.horizontal, 9)
						.padding(.vertical, 6)
						.background(Color.white.opacity(0.14))
						.cornerRadius(14)
					}

					Button(action: {
						store.onRequestToggleZoom?()
					}) {
						HStack(spacing: 3) {
							Image(systemName: store.currentZoomScale > 1.1 ? "minus.magnifyingglass" : "plus.magnifyingglass")
								.font(.system(size: 11, weight: .bold))
							Text(String(format: "%.1fx", store.currentZoomScale))
								.font(.system(size: 10, weight: .bold, design: .monospaced))
						}
						.foregroundColor(store.currentZoomScale > 1.1 ? .black : .white)
						.padding(.horizontal, 8)
						.padding(.vertical, 6)
						.background(store.currentZoomScale > 1.1 ? accentCyan : Color.white.opacity(0.14))
						.cornerRadius(14)
					}

					Button(action: {
						store.onRequestDictation?()
					}) {
						Image(systemName: "mic.fill")
							.font(.system(size: 12, weight: .bold))
							.foregroundColor(.white)
							.padding(.horizontal, 8)
							.padding(.vertical, 6)
							.background(Color.white.opacity(0.14))
							.cornerRadius(14)
					}
				}
				.padding(5)
				.background(Color.black.opacity(max(0.55, store.dockOpacity)))
				.overlay(
					Capsule().stroke(accentCyan.opacity(0.55), lineWidth: 1.2)
				)
				.clipShape(Capsule())
				.offset(x: pillSavedOffset.width + pillOffset.width, y: pillSavedOffset.height + pillOffset.height)
				.gesture(
					DragGesture()
						.onChanged { val in pillOffset = val.translation }
						.onEnded { val in
							pillSavedOffset.width += val.translation.width
							pillSavedOffset.height += val.translation.height
							pillOffset = .zero
						}
				)
				.padding(.trailing, 14)
				.padding(.bottom, 12)
			}
		}
	}

	// MARK: - Main Compact Pro Dock (2 Clean Rows)

	private var proDockBar: some View {
		VStack(spacing: 6) {
			// Row 1: Preset Switcher + Sticky Modifiers + Drawer Toggles + Smart Zoom + Utilities
			ScrollView(.horizontal, showsIndicators: false) {
				HStack(spacing: 6) {
					// Preset Picker Menu
					Menu {
						ForEach(store.presets) { preset in
							Button(action: { store.selectPreset(preset.id) }) {
								if preset.id == store.activePresetId {
									Label(preset.name, systemImage: "checkmark")
								} else {
									Label(preset.name, systemImage: preset.sfSymbol)
								}
							}
						}
						Divider()
						Button(action: { activeSheet = .addTile }) {
							Label(L("work.addTile"), systemImage: "plus.square")
						}
						Button(action: { activeSheet = .options }) {
							Label(L("work.options"), systemImage: "slider.horizontal.3")
						}
						Divider()
						Button(action: { store.isActive = false }) {
							Label(L("work.exitMode"), systemImage: "xmark.circle")
						}
					} label: {
						HStack(spacing: 4) {
							Image(systemName: store.activePreset.sfSymbol)
								.font(.system(size: 11, weight: .bold))
								.foregroundColor(Color(UIColor.fromHex(store.activePreset.accentHex) ?? .white))
							Text(store.activePreset.name)
								.font(.system(size: 11, weight: .bold))
								.lineLimit(1)
							Image(systemName: "chevron.down")
								.font(.system(size: 9, weight: .bold))
						}
						.foregroundColor(.white)
						.padding(.horizontal, 9)
						.padding(.vertical, 6)
						.background(Color.white.opacity(0.15))
						.cornerRadius(7)
					}

					// Sticky Modifiers (1-Tap One-Shot Cyan, Double-Tap Locked Amber)
					ForEach(WorkModifier.allCases, id: \.self) { mod in
						stickyModifierButton(mod)
					}

					dockDivider

					// Drawer Toggles: Stream Deck | Mini-Keyboard | Jog Wheel
					drawerToggleButton(title: L("work.deck"), symbol: "square.grid.2x2.fill", mode: .streamDeck)
					drawerToggleButton(title: L("work.nav"), symbol: "keyboard", mode: .miniKeyboard)
					drawerToggleButton(title: L("work.jog"), symbol: "dial.min.fill", mode: .jogWheel)

					dockDivider

					// Smart Cursor Zoom (1.0x -> 2.4x -> 3.6x -> 1.0x)
					Button(action: {
						store.onRequestToggleZoom?()
					}) {
						HStack(spacing: 3) {
							Image(systemName: store.currentZoomScale > 1.1 ? "minus.magnifyingglass" : "plus.magnifyingglass")
								.font(.system(size: 11, weight: .bold))
							Text(String(format: "%.1fx", store.currentZoomScale))
								.font(.system(size: 11, weight: .bold, design: .monospaced))
						}
						.foregroundColor(store.currentZoomScale > 1.1 ? .black : .white)
						.padding(.horizontal, 8)
						.padding(.vertical, 6)
						.background(store.currentZoomScale > 1.1 ? accentCyan : Color.white.opacity(0.15))
						.cornerRadius(7)
					}

					// Voice Dictation
					Button(action: { store.onRequestDictation?() }) {
						Image(systemName: "mic.fill")
							.font(.system(size: 12, weight: .bold))
							.foregroundColor(.white)
							.padding(.horizontal, 8)
							.padding(.vertical, 6)
							.background(Color.white.opacity(0.15))
							.cornerRadius(7)
					}

					// PC Language Switch
					Button(action: {
						SettingsStore.shared.hostLayoutShortcut.sendToHost()
						UIImpactFeedbackGenerator(style: .light).impactOccurred()
					}) {
						Text("🌐")
							.font(.system(size: 12))
							.padding(.horizontal, 7)
							.padding(.vertical, 5)
							.background(Color.white.opacity(0.15))
							.cornerRadius(7)
					}

					// Flip Dock Top <-> Bottom
					Button(action: {
						withAnimation(.easeInOut(duration: 0.18)) {
							store.dockEdge = (store.dockEdge == .bottom) ? .top : .bottom
						}
					}) {
						Image(systemName: store.dockEdge == .bottom ? "arrow.up.to.line" : "arrow.down.to.line")
							.font(.system(size: 11, weight: .bold))
							.foregroundColor(.white.opacity(0.85))
							.padding(.horizontal, 7)
							.padding(.vertical, 6)
							.background(Color.white.opacity(0.13))
							.cornerRadius(7)
					}

					// Collapse Dock to Floating Pill
					Button(action: {
						withAnimation(.easeInOut(duration: 0.18)) {
							store.isCollapsed = true
						}
					}) {
						Image(systemName: store.dockEdge == .bottom ? "chevron.down" : "chevron.up")
							.font(.system(size: 12, weight: .bold))
							.foregroundColor(.black)
							.padding(.horizontal, 8)
							.padding(.vertical, 6)
							.background(accentCyan)
							.cornerRadius(7)
					}
				}
			}

			// Row 2: One-Hand Mouse Bar + Quick Shortcut Strip
			HStack(spacing: 6) {
				// Pinned One-Hand Mouse Controls (LMB, Drag-Lock, RMB, MMB Hold, Scroll Strip)
				HStack(spacing: 4) {
					WorkHoldKeyButton(
						title: "LMB",
						sfSymbol: nil,
						accentColor: UIColor(red: 0.20, green: 0.78, blue: 1.0, alpha: 1.0),
						isActiveHighlight: false,
						autoRepeat: false,
						onDown: { store.setMouseHold(.left, pressed: true) },
						onUp: { store.setMouseHold(.left, pressed: false) }
					)
					.frame(width: 40, height: 32)

					Button(action: { store.toggleDragLock() }) {
						HStack(spacing: 2) {
							Image(systemName: store.dragLockActive ? "lock.fill" : "hand.draw")
								.font(.system(size: 10, weight: .bold))
							Text("DRAG")
								.font(.system(size: 10, weight: .bold))
						}
						.foregroundColor(store.dragLockActive ? .black : .white)
						.frame(width: 52, height: 32)
						.background(store.dragLockActive ? Color.green : Color.white.opacity(0.14))
						.cornerRadius(7)
					}

					WorkHoldKeyButton(
						title: "RMB",
						sfSymbol: nil,
						accentColor: UIColor(red: 1.0, green: 0.62, blue: 0.04, alpha: 1.0),
						isActiveHighlight: false,
						autoRepeat: false,
						onDown: { store.setMouseHold(.right, pressed: true) },
						onUp: { store.setMouseHold(.right, pressed: false) }
					)
					.frame(width: 40, height: 32)

					WorkHoldKeyButton(
						title: "MMB",
						sfSymbol: nil,
						accentColor: UIColor(red: 0.49, green: 0.48, blue: 1.0, alpha: 1.0),
						isActiveHighlight: store.mmbHoldActive,
						autoRepeat: false,
						onDown: { store.setMouseHold(.middle, pressed: true) },
						onUp: { store.setMouseHold(.middle, pressed: false) }
					)
					.frame(width: 42, height: 32)

					WorkScrollStripRepresentable { dx, dy in
						CParsec.sendWheelMsg(x: dx, y: dy)
					}
					.frame(width: 52, height: 32)
				}

				dockDivider

				// Horizontal Quick Shortcuts Strip from Active Preset
				ScrollView(.horizontal, showsIndicators: false) {
					HStack(spacing: 5) {
						ForEach(store.activePreset.tiles) { tile in
							dockQuickTile(tile)
						}
					}
				}
			}
		}
		.padding(.horizontal, 10)
		.padding(.vertical, 7)
		.frame(maxWidth: 760)
		.background(Color.black.opacity(store.dockOpacity))
		.overlay(
			RoundedRectangle(cornerRadius: 13)
				.stroke(accentCyan.opacity(0.42), lineWidth: 1.1)
		)
		.cornerRadius(13)
	}

	private func stickyModifierButton(_ mod: WorkModifier) -> some View {
		let state = store.modifierStates[mod] ?? .off
		let bg: Color
		let fg: Color
		switch state {
		case .off:
			bg = Color.white.opacity(0.14)
			fg = .white
		case .oneShot:
			bg = accentCyan
			fg = .black
		case .locked:
			bg = accentAmber
			fg = .black
		}
		return Button(action: { store.tapModifier(mod) }) {
			HStack(spacing: 2) {
				if state == .locked {
					Image(systemName: "lock.fill")
						.font(.system(size: 8, weight: .bold))
				}
				Text(mod.shortLabel)
					.font(.system(size: 10, weight: .bold))
			}
			.foregroundColor(fg)
			.padding(.horizontal, 7)
			.padding(.vertical, 6)
			.background(bg)
			.cornerRadius(7)
		}
	}

	private func drawerToggleButton(title: String, symbol: String, mode: WorkDrawerMode) -> some View {
		let active = store.activeDrawer == mode
		return Button(action: {
			withAnimation(.easeInOut(duration: 0.16)) {
				store.activeDrawer = active ? .none : mode
			}
			UIImpactFeedbackGenerator(style: .light).impactOccurred()
		}) {
			HStack(spacing: 4) {
				Image(systemName: symbol)
					.font(.system(size: 11, weight: .bold))
				Text(title)
					.font(.system(size: 11, weight: .semibold))
			}
			.foregroundColor(active ? .black : .white)
			.padding(.horizontal, 8)
			.padding(.vertical, 6)
			.background(active ? accentIndigo : Color.white.opacity(0.14))
			.cornerRadius(7)
		}
	}

	@ViewBuilder
	private func dockQuickTile(_ tile: WorkShortcutTile) -> some View {
		let uiAccent = UIColor.fromHex(tile.accentHex) ?? UIColor(red: 0.20, green: 0.78, blue: 1.0, alpha: 1.0)
		if tile.action.isHoldCapable {
			WorkHoldKeyButton(
				title: tile.title,
				sfSymbol: tile.sfSymbol,
				accentColor: uiAccent,
				isActiveHighlight: store.activeHoldTileId == tile.id,
				autoRepeat: false,
				onDown: { store.setShortcutHold(tileId: tile.id, action: tile.action, pressed: true) },
				onUp: { store.setShortcutHold(tileId: tile.id, action: tile.action, pressed: false) }
			)
			.frame(width: 78, height: 32)
		} else {
			Button(action: {
				UIImpactFeedbackGenerator(style: .light).impactOccurred()
				store.triggerShortcutTap(tile.action)
			}) {
				HStack(spacing: 4) {
					Image(systemName: tile.sfSymbol)
						.font(.system(size: 11, weight: .semibold))
						.foregroundColor(Color(uiAccent))
					Text(tile.title)
						.font(.system(size: 11, weight: .semibold))
						.foregroundColor(.white)
						.lineLimit(1)
				}
				.padding(.horizontal, 9)
				.frame(height: 32)
				.background(Color.white.opacity(0.13))
				.overlay(
					RoundedRectangle(cornerRadius: 7)
						.stroke(Color(uiAccent).opacity(0.35), lineWidth: 0.9)
				)
				.cornerRadius(7)
			}
		}
	}

	private var dockDivider: some View {
		Rectangle()
			.fill(Color.white.opacity(0.20))
			.frame(width: 1, height: 20)
	}

	// MARK: - Expandable Drawers (Stream Deck Grid OR Mini-Keyboard)

	@ViewBuilder
	private var drawerContent: some View {
		switch store.activeDrawer {
		case .streamDeck:
			streamDeckDrawer
				.transition(.opacity)
		case .miniKeyboard:
			miniKeyboardDrawer
				.transition(.opacity)
		case .jogWheel, .none:
			EmptyView()
		}
	}

	// MARK: Stream Deck Full Tile Grid

	private var streamDeckDrawer: some View {
		let colCount = isCompactLandscape ? 6 : 3
		let columns = Array(repeating: GridItem(.flexible(), spacing: 7), count: colCount)

		return VStack(spacing: 7) {
			HStack(spacing: 8) {
				Image(systemName: store.activePreset.sfSymbol)
					.foregroundColor(Color(UIColor.fromHex(store.activePreset.accentHex) ?? .white))
					.font(.system(size: 13, weight: .bold))
				Text("\(L("work.deckTitle")): \(store.activePreset.name)")
					.font(.system(size: 12, weight: .bold))
					.foregroundColor(.white)
					.lineLimit(1)

				Spacer()

				Button(action: { activeSheet = .addTile }) {
					HStack(spacing: 3) {
						Image(systemName: "plus.circle.fill")
						Text(L("work.addTile"))
					}
					.font(.system(size: 11, weight: .semibold))
					.foregroundColor(.black)
					.padding(.horizontal, 8)
					.padding(.vertical, 4)
					.background(accentCyan)
					.cornerRadius(6)
				}

				Button(action: { isEditingDeck.toggle() }) {
					Text(isEditingDeck ? L("gp.done") : "Edit")
						.font(.system(size: 11, weight: .semibold))
						.foregroundColor(isEditingDeck ? .black : .white)
						.padding(.horizontal, 8)
						.padding(.vertical, 4)
						.background(isEditingDeck ? Color.orange : Color.white.opacity(0.15))
						.cornerRadius(6)
				}

				Button(action: {
					withAnimation(.easeInOut(duration: 0.16)) { store.activeDrawer = .none }
				}) {
					Image(systemName: "xmark.circle.fill")
						.font(.system(size: 16))
						.foregroundColor(.white.opacity(0.75))
				}
			}

			ScrollView(.vertical, showsIndicators: true) {
				LazyVGrid(columns: columns, spacing: 7) {
					ForEach(store.activePreset.tiles) { tile in
						streamDeckCard(tile)
					}
				}
				.padding(.vertical, 2)
			}
			.frame(maxHeight: isCompactLandscape ? 168 : 240)
		}
		.padding(10)
		.frame(maxWidth: 740)
		.background(Color.black.opacity(max(0.84, store.dockOpacity)))
		.overlay(
			RoundedRectangle(cornerRadius: 14)
				.stroke(accentIndigo.opacity(0.55), lineWidth: 1.2)
		)
		.cornerRadius(14)
	}

	@ViewBuilder
	private func streamDeckCard(_ tile: WorkShortcutTile) -> some View {
		let uiAccent = UIColor.fromHex(tile.accentHex) ?? UIColor(red: 0.20, green: 0.78, blue: 1.0, alpha: 1.0)
		ZStack(alignment: .topTrailing) {
			if tile.action.isHoldCapable && !isEditingDeck {
				WorkHoldKeyButton(
					title: tile.title,
					sfSymbol: tile.sfSymbol,
					accentColor: uiAccent,
					isActiveHighlight: store.activeHoldTileId == tile.id,
					autoRepeat: false,
					onDown: { store.setShortcutHold(tileId: tile.id, action: tile.action, pressed: true) },
					onUp: { store.setShortcutHold(tileId: tile.id, action: tile.action, pressed: false) }
				)
				.frame(height: 52)
			} else {
				Button(action: {
					guard !isEditingDeck else { return }
					UIImpactFeedbackGenerator(style: .light).impactOccurred()
					store.triggerShortcutTap(tile.action)
				}) {
					VStack(spacing: 3) {
						Image(systemName: tile.sfSymbol)
							.font(.system(size: 15, weight: .semibold))
							.foregroundColor(Color(uiAccent))
						Text(tile.title)
							.font(.system(size: 11, weight: .bold))
							.foregroundColor(.white)
							.lineLimit(1)
						Text(tile.subtitle.isEmpty ? tile.action.badgeText : tile.subtitle)
							.font(.system(size: 9, weight: .medium, design: .monospaced))
							.foregroundColor(.white.opacity(0.62))
							.lineLimit(1)
					}
					.frame(maxWidth: .infinity)
					.frame(height: 52)
					.background(Color(red: 0.10, green: 0.11, blue: 0.15, opacity: 0.92))
					.overlay(
						RoundedRectangle(cornerRadius: 9)
							.stroke(Color(uiAccent).opacity(0.45), lineWidth: 1.0)
					)
					.cornerRadius(9)
				}
			}

			if isEditingDeck {
				Button(action: {
					store.deleteTile(id: tile.id)
				}) {
					Image(systemName: "minus.circle.fill")
						.font(.system(size: 15))
						.foregroundColor(.red)
						.background(Circle().fill(Color.white).frame(width: 11, height: 11))
				}
				.offset(x: 4, y: -4)
			}
		}
	}

	// MARK: Mini Navigation & Function Keyboard Drawer (No Full-Screen iOS Keyboard Block!)

	private var miniKeyboardDrawer: some View {
		VStack(spacing: 7) {
			HStack {
				Image(systemName: "keyboard")
					.foregroundColor(accentCyan)
					.font(.system(size: 12, weight: .bold))
				Text(L("work.navTitle"))
					.font(.system(size: 12, weight: .bold))
					.foregroundColor(.white)
				Spacer()
				Button(action: {
					withAnimation(.easeInOut(duration: 0.16)) { store.activeDrawer = .none }
				}) {
					Image(systemName: "xmark.circle.fill")
						.font(.system(size: 16))
						.foregroundColor(.white.opacity(0.75))
				}
			}

			// Row 1: Special Navigation + F1..F12
			ScrollView(.horizontal, showsIndicators: false) {
				HStack(spacing: 5) {
					miniTapKey("ESC", code: 41, accent: "#FF453A")
					miniTapKey("TAB", code: 43, accent: "#5AC8FA")
					miniRepeatKey("BKSP", symbol: "delete.left", code: 42, width: 52, accent: "#FF9F0A")
					miniRepeatKey("DEL", symbol: nil, code: 76, width: 42, accent: "#FF453A")
					miniTapKey("HOME", code: 74, accent: nil)
					miniTapKey("END", code: 77, accent: nil)
					miniTapKey("PGUP", code: 75, accent: nil)
					miniTapKey("PGDN", code: 78, accent: nil)
					miniTapKey("INS", code: 73, accent: nil)
					miniTapKey("PRTSC", code: 70, accent: "#FFD60A")
					ForEach(1...12, id: \.self) { idx in
						miniTapKey("F\(idx)", code: UInt32(57 + idx), accent: nil)
					}
				}
			}

			// Row 2: Quick Edit & Space/Enter on Left + Auto-Repeat Arrow Cross on Right
			HStack(spacing: 8) {
				VStack(spacing: 5) {
					HStack(spacing: 5) {
						miniComboKey("Cut", mods: [.ctrl], code: 27)
						miniComboKey("Copy", mods: [.ctrl], code: 6)
						miniComboKey("Paste", mods: [.ctrl], code: 25)
						miniComboKey("Undo", mods: [.ctrl], code: 29)
					}
					HStack(spacing: 5) {
						miniTapKey("SPACE", code: 44, accent: "#5AC8FA", wide: true)
						miniTapKey("ENTER ↵", code: 40, accent: "#34C759", wide: true)
					}
				}

				Spacer(minLength: 4)

				// Crisp Arrow Cluster (Auto-Repeat on Hold!)
				VStack(spacing: 4) {
					miniRepeatKey("", symbol: "chevron.up", code: 82, width: 44, accent: "#5AC8FA")
					HStack(spacing: 4) {
						miniRepeatKey("", symbol: "chevron.left", code: 80, width: 44, accent: "#5AC8FA")
						miniRepeatKey("", symbol: "chevron.down", code: 81, width: 44, accent: "#5AC8FA")
						miniRepeatKey("", symbol: "chevron.right", code: 79, width: 44, accent: "#5AC8FA")
					}
				}
			}
		}
		.padding(10)
		.frame(maxWidth: 660)
		.background(Color.black.opacity(max(0.84, store.dockOpacity)))
		.overlay(
			RoundedRectangle(cornerRadius: 14)
				.stroke(accentCyan.opacity(0.48), lineWidth: 1.1)
		)
		.cornerRadius(14)
	}

	private func miniTapKey(_ label: String, code: UInt32, accent: String?, wide: Bool = false) -> some View {
		let col = UIColor.fromHex(accent)
		return Button(action: {
			UIImpactFeedbackGenerator(style: .light).impactOccurred()
			store.sendKeyCombo(modifiers: [], keyCode: code)
		}) {
			Text(label)
				.font(.system(size: 11, weight: .bold))
				.foregroundColor(.white)
				.padding(.horizontal, wide ? 14 : 9)
				.frame(maxWidth: wide ? .infinity : nil)
				.frame(height: 32)
				.background(col != nil ? Color(col!).opacity(0.26) : Color.white.opacity(0.14))
				.overlay(
					RoundedRectangle(cornerRadius: 7)
						.stroke(col != nil ? Color(col!).opacity(0.55) : Color.white.opacity(0.20), lineWidth: 0.9)
				)
				.cornerRadius(7)
		}
	}

	private func miniComboKey(_ label: String, mods: [WorkModifier], code: UInt32) -> some View {
		Button(action: {
			UIImpactFeedbackGenerator(style: .light).impactOccurred()
			store.sendKeyCombo(modifiers: mods, keyCode: code)
		}) {
			Text(label)
				.font(.system(size: 11, weight: .semibold))
				.foregroundColor(.white)
				.frame(maxWidth: .infinity)
				.frame(height: 30)
				.background(Color.white.opacity(0.13))
				.cornerRadius(7)
		}
	}

	private func miniRepeatKey(_ title: String, symbol: String?, code: UInt32, width: CGFloat, accent: String) -> some View {
		let col = UIColor.fromHex(accent) ?? UIColor(red: 0.20, green: 0.78, blue: 1.0, alpha: 1.0)
		return WorkHoldKeyButton(
			title: title,
			sfSymbol: symbol,
			accentColor: col,
			isActiveHighlight: false,
			autoRepeat: true,
			onDown: { store.sendKeyCombo(modifiers: [], keyCode: code) },
			onUp: {}
		)
		.frame(width: width, height: 32)
	}

	// MARK: - Floating Side-Docked Tactile Jog Wheel Panel

	private var jogWheelFloatingOverlay: some View {
		VStack {
			Spacer()
			HStack {
				if store.jogOnRightSide { Spacer() }

				VStack(spacing: 8) {
					HStack(spacing: 6) {
						Image(systemName: store.jogMode.sfSymbol)
							.font(.system(size: 11, weight: .bold))
							.foregroundColor(accentCyan)
						Text(store.jogMode.shortLabel)
							.font(.system(size: 12, weight: .bold))
							.foregroundColor(.white)

						Spacer(minLength: 4)

						Button(action: {
							withAnimation(.easeInOut(duration: 0.16)) { store.jogOnRightSide.toggle() }
						}) {
							Image(systemName: "arrow.left.arrow.right")
								.font(.system(size: 11, weight: .bold))
								.foregroundColor(.white.opacity(0.85))
								.padding(5)
								.background(Color.white.opacity(0.14))
								.cornerRadius(6)
						}

						Button(action: {
							withAnimation(.easeInOut(duration: 0.16)) { store.activeDrawer = .none }
						}) {
							Image(systemName: "xmark.circle.fill")
								.font(.system(size: 16))
								.foregroundColor(.white.opacity(0.75))
						}
					}

					// Mode Pills (2 compact rows of 3)
					let row1: [WorkJogMode] = [.scrollVertical, .scrollHorizontal, .timelineFrames]
					let row2: [WorkJogMode] = [.brushSize, .appZoom, .undoRedo]
					VStack(spacing: 4) {
						HStack(spacing: 4) {
							ForEach(row1, id: \.self) { m in jogModePill(m) }
						}
						HStack(spacing: 4) {
							ForEach(row2, id: \.self) { m in jogModePill(m) }
						}
					}

					WorkJogWheelRepresentable(
						centerLabel: store.jogMode.centerActionLabel,
						accentColor: UIColor(red: 0.20, green: 0.78, blue: 1.0, alpha: 1.0),
						onTick: { dir in store.handleJogTick(direction: dir) },
						onCenterTap: { store.handleJogCenterTap() }
					)
					.frame(width: 146, height: 146)
				}
				.padding(10)
				.frame(width: 214)
				.background(Color.black.opacity(max(0.84, store.dockOpacity)))
				.overlay(
					RoundedRectangle(cornerRadius: 16)
						.stroke(accentCyan.opacity(0.55), lineWidth: 1.2)
				)
				.cornerRadius(16)
				.padding(.horizontal, 12)
				.padding(.bottom, store.dockEdge == .bottom ? 98 : 14)

				if !store.jogOnRightSide { Spacer() }
			}
		}
	}

	private func jogModePill(_ mode: WorkJogMode) -> some View {
		let active = store.jogMode == mode
		return Button(action: {
			store.jogMode = mode
			UIImpactFeedbackGenerator(style: .light).impactOccurred()
		}) {
			Text(mode.shortLabel)
				.font(.system(size: 9, weight: .bold))
				.foregroundColor(active ? .black : .white.opacity(0.88))
				.lineLimit(1)
				.frame(maxWidth: .infinity)
				.padding(.vertical, 4)
				.background(active ? accentCyan : Color.white.opacity(0.13))
				.cornerRadius(5)
		}
	}
}

// MARK: - Custom Work Shortcut Tile Builder Sheet

struct WorkTileBuilderSheet: View {
	@ObservedObject var store = WorkModeStore.shared
	@Binding var isPresented: Bool

	@State private var tileTitle: String = ""
	@State private var actionKind: Int = 0 // 0 = Hotkey Combo, 1 = Hold Key, 2 = Hold Mouse, 3 = Paste Text
	@State private var modCtrl: Bool = true
	@State private var modShift: Bool = false
	@State private var modAlt: Bool = false
	@State private var modWin: Bool = false
	@State private var keySearch: String = ""
	@State private var selectedKey: WorkKeySpec = WorkKeySpec.catalog[0]
	@State private var selectedMouse: VirtualMouseButton = .middle
	@State private var pasteText: String = ""
	@State private var selectedIcon: String = "command"
	@State private var selectedHex: String? = "#5AC8FA"

	private let icons = [
		"command", "bolt.fill", "scissors", "paintbrush.fill", "hand.raised.fill",
		"rotate.3d", "magnifyingglass", "doc.on.doc", "doc.on.clipboard",
		"arrow.uturn.backward", "square.and.arrow.down", "playpause.fill",
		"film", "cube.fill", "terminal.fill", "star.fill", "globe", "camera.viewfinder"
	]

	private let swatches: [String?] = ["#0A84FF", "#5AC8FA", "#34C759", "#FF9F0A", "#FF453A", "#7D7AFF", "#FFD60A", nil]

	private var filteredKeys: [WorkKeySpec] {
		let q = keySearch.trimmingCharacters(in: .whitespacesAndNewlines)
		if q.isEmpty { return WorkKeySpec.catalog }
		return WorkKeySpec.catalog.filter { $0.label.localizedCaseInsensitiveContains(q) || $0.group.localizedCaseInsensitiveContains(q) }
	}

	var body: some View {
		NavigationView {
			Form {
				Section(header: Text("Tile Appearance")) {
					TextField("Button Name (e.g. Export, Render, Orbit)", text: $tileTitle)

					ScrollView(.horizontal, showsIndicators: false) {
						HStack(spacing: 8) {
							ForEach(icons, id: \.self) { sym in
								let active = selectedIcon == sym
								Button(action: { selectedIcon = sym }) {
									Image(systemName: sym)
										.font(.system(size: 16, weight: .semibold))
										.foregroundColor(active ? .white : .primary)
										.frame(width: 34, height: 34)
										.background(active ? Color.blue : Color.gray.opacity(0.18))
										.cornerRadius(8)
								}
								.buttonStyle(BorderlessButtonStyle())
							}
						}
						.padding(.vertical, 2)
					}

					HStack {
						Text("Color")
						Spacer()
						HStack(spacing: 6) {
							ForEach(0..<swatches.count, id: \.self) { idx in
								let hex = swatches[idx]
								let uiCol = UIColor.fromHex(hex) ?? .white
								Button(action: { selectedHex = hex }) {
									Circle()
										.fill(Color(uiCol))
										.frame(width: 22, height: 22)
										.overlay(Circle().stroke(Color.primary, lineWidth: selectedHex == hex ? 2.5 : 0.5))
								}
								.buttonStyle(BorderlessButtonStyle())
							}
						}
					}
				}

				Section(header: Text("Action Type")) {
					Picker("Type", selection: $actionKind) {
						Text("Hotkey").tag(0)
						Text("Hold Key").tag(1)
						Text("Mouse").tag(2)
						Text("Text").tag(3)
					}
					.pickerStyle(SegmentedPickerStyle())

					if actionKind == 0 {
						HStack(spacing: 8) {
							modChip("CTRL", active: $modCtrl)
							modChip("SHIFT", active: $modShift)
							modChip("ALT", active: $modAlt)
							modChip("WIN", active: $modWin)
						}
					}

					if actionKind == 0 || actionKind == 1 {
						TextField("Search key (e.g. S, SPACE, F5, NUM1)...", text: $keySearch)
						ScrollView(.horizontal, showsIndicators: false) {
							HStack(spacing: 6) {
								ForEach(filteredKeys) { spec in
									let active = selectedKey.keyCode == spec.keyCode
									Button(action: { selectedKey = spec }) {
										Text(spec.label)
											.font(.system(size: 12, weight: .bold))
											.foregroundColor(active ? .white : .primary)
											.padding(.horizontal, 10)
											.padding(.vertical, 6)
											.background(active ? Color.blue : Color.gray.opacity(0.18))
											.cornerRadius(7)
									}
									.buttonStyle(BorderlessButtonStyle())
								}
							}
							.padding(.vertical, 2)
						}
						Text("Selected Key: \(selectedKey.label)")
							.font(.caption)
							.foregroundColor(.secondary)
					} else if actionKind == 2 {
						Picker("Hold Mouse Button", selection: $selectedMouse) {
							Text("Left (LMB)").tag(VirtualMouseButton.left)
							Text("Right (RMB)").tag(VirtualMouseButton.right)
							Text("Middle (MMB Orbit/Pan)").tag(VirtualMouseButton.middle)
						}
						.pickerStyle(SegmentedPickerStyle())
					} else {
						TextField("Text or command to paste...", text: $pasteText)
					}
				}

				Section {
					Button("Add Tile to \"\(store.activePreset.name)\"") {
						addTileAndClose()
					}
					.font(.headline)
					.disabled(actionKind == 3 && pasteText.isEmpty)
				}
			}
			.navigationBarTitle(L("work.addTile"), displayMode: .inline)
			.navigationBarItems(trailing: Button(L("gp.close")) { isPresented = false })
		}
		.navigationViewStyle(StackNavigationViewStyle())
	}

	private func modChip(_ label: String, active: Binding<Bool>) -> some View {
		Button(action: { active.wrappedValue.toggle() }) {
			Text(label)
				.font(.system(size: 11, weight: .bold))
				.foregroundColor(active.wrappedValue ? .white : .primary)
				.frame(maxWidth: .infinity)
				.padding(.vertical, 7)
				.background(active.wrappedValue ? Color.blue : Color.gray.opacity(0.18))
				.cornerRadius(7)
		}
		.buttonStyle(BorderlessButtonStyle())
	}

	private func addTileAndClose() {
		let trimmed = tileTitle.trimmingCharacters(in: .whitespacesAndNewlines)
		let action: WorkShortcutAction
		let autoTitle: String
		let subtitle: String

		switch actionKind {
		case 0:
			var mods: [WorkModifier] = []
			if modCtrl { mods.append(.ctrl) }
			if modShift { mods.append(.shift) }
			if modAlt { mods.append(.alt) }
			if modWin { mods.append(.win) }
			action = .keyCombo(modifiers: mods, keyCode: selectedKey.keyCode, keyLabel: selectedKey.label)
			autoTitle = selectedKey.label
			subtitle = action.badgeText
		case 1:
			action = .holdKey(keyCode: selectedKey.keyCode, keyLabel: selectedKey.label)
			autoTitle = "Hold \(selectedKey.label)"
			subtitle = "Hold"
		case 2:
			action = .holdMouse(selectedMouse)
			autoTitle = "Hold \(selectedMouse.defaultLabel)"
			subtitle = "Hold"
		default:
			action = .textPaste(pasteText)
			autoTitle = String(pasteText.prefix(10))
			subtitle = "Paste"
		}

		let tile = WorkShortcutTile(
			title: trimmed.isEmpty ? autoTitle : trimmed,
			subtitle: subtitle,
			sfSymbol: selectedIcon,
			accentHex: selectedHex,
			action: action
		)
		store.addTile(tile)
		isPresented = false
	}
}

// MARK: - Work Mode Settings & Presets Manager Sheet

struct WorkModeOptionsSheet: View {
	@ObservedObject var store = WorkModeStore.shared
	@Binding var isPresented: Bool
	@State private var newPresetName: String = ""

	var body: some View {
		NavigationView {
			Form {
				Section(header: Text("Dock Appearance")) {
					Picker("Dock Position", selection: $store.dockEdge) {
						ForEach(WorkDockEdge.allCases, id: \.self) { edge in
							Text(edge.displayName).tag(edge)
						}
					}
					.pickerStyle(SegmentedPickerStyle())

					VStack(alignment: .leading) {
						HStack {
							Text("Dock Opacity")
							Spacer()
							Text("\(Int(round(store.dockOpacity * 100)))%").foregroundColor(.secondary)
						}
						Slider(value: $store.dockOpacity, in: 0.45...1.0)
					}

					Toggle("Jog Wheel on Right Side", isOn: $store.jogOnRightSide)
				}

				Section(header: Text("Work App Presets")) {
					ForEach(store.presets) { preset in
						HStack {
							Button(action: { store.selectPreset(preset.id) }) {
								HStack {
									Image(systemName: preset.sfSymbol)
										.foregroundColor(Color(UIColor.fromHex(preset.accentHex) ?? .blue))
										.frame(width: 22)
									VStack(alignment: .leading) {
										Text(preset.name).foregroundColor(.primary)
										Text("\(preset.tiles.count) shortcuts • Jog: \(preset.defaultJogMode.shortLabel)")
											.font(.caption)
											.foregroundColor(.secondary)
									}
									Spacer()
									if preset.id == store.activePresetId {
										Image(systemName: "checkmark").foregroundColor(.blue)
									}
								}
							}
							if store.presets.count > 1 {
								Button(action: { store.deletePreset(id: preset.id) }) {
									Image(systemName: "trash").foregroundColor(.red)
								}
								.buttonStyle(BorderlessButtonStyle())
								.padding(.leading, 8)
							}
						}
					}
				}

				Section(header: Text("Create New Work Preset")) {
					TextField("Preset name (e.g. FL Studio, AutoCAD)", text: $newPresetName)
					Button("Duplicate Current Preset") {
						store.createPreset(name: newPresetName, copyCurrent: true)
						newPresetName = ""
					}
					Button("Create Blank Preset") {
						store.createPreset(name: newPresetName, copyCurrent: false)
						newPresetName = ""
					}
					Button("Restore Default Presets") {
						store.resetPresetsToDefaults()
					}
					.foregroundColor(.orange)
				}
			}
			.navigationBarTitle(L("work.options"), displayMode: .inline)
			.navigationBarItems(trailing: Button(L("gp.done")) { isPresented = false })
		}
		.navigationViewStyle(StackNavigationViewStyle())
	}
}
