import SwiftUI
import UIKit
import ParsecSDK

private enum WorkHUDSheet: Identifiable {
	case addTile
	case editTile(WorkShortcutTile)
	case options

	var id: String {
		switch self {
		case .addTile: return "add"
		case .editTile(let t): return "edit_\(t.id.uuidString)"
		case .options: return "options"
		}
	}
}

struct WorkModeHUD: View {
	@ObservedObject var store = WorkModeStore.shared
	@ObservedObject var settingsStore = SettingsStore.shared
	@Environment(\.horizontalSizeClass) private var hSizeClass
	@Environment(\.verticalSizeClass) private var vSizeClass

	@State private var activeSheet: WorkHUDSheet? = nil
	@State private var isEditingDeck = false
	@State private var pillOffset: CGSize = .zero
	@State private var pillSavedOffset: CGSize = .zero
	@State private var newSnippetTitle: String = ""
	@State private var newSnippetText: String = ""
	@State private var newSnippetEnter: Bool = false
	@State private var clipPasteFeedback: String? = nil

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
			switch sheet {
			case .addTile:
				WorkTileBuilderSheet(editingTile: nil, isPresented: Binding(
					get: { activeSheet != nil },
					set: { if !$0 { activeSheet = nil } }
				))
			case .editTile(let tile):
				WorkTileBuilderSheet(editingTile: tile, isPresented: Binding(
					get: { activeSheet != nil },
					set: { if !$0 { activeSheet = nil } }
				))
			case .options:
				WorkModeOptionsSheet(isPresented: Binding(
					get: { activeSheet != nil },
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

					// Drawer Toggles: Stream Deck | Mini-Keyboard | Jog Wheel | Snippets
					drawerToggleButton(title: L("work.deck"), symbol: "square.grid.2x2.fill", mode: .streamDeck)
					drawerToggleButton(title: L("work.nav"), symbol: "keyboard", mode: .miniKeyboard)
					drawerToggleButton(title: L("work.jog"), symbol: "dial.min.fill", mode: .jogWheel)
					drawerToggleButton(title: L("work.snip"), symbol: "doc.on.clipboard.fill", mode: .snippets)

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

					// 1-Tap Touchpad <-> Direct Touch Switcher (Crucial for Revit/Photoshop vs quick taps!)
					Button(action: {
						store.onRequestToggleTouchMode?()
						UIImpactFeedbackGenerator(style: .light).impactOccurred()
					}) {
						HStack(spacing: 3) {
							Image(systemName: settingsStore.cursorMode == .direct ? "hand.tap.fill" : "cursorarrow.rays")
								.font(.system(size: 11, weight: .bold))
							Text(settingsStore.cursorMode == .direct ? "Direct" : "Track")
								.font(.system(size: 10, weight: .bold))
						}
						.foregroundColor(settingsStore.cursorMode == .direct ? .black : .white)
						.padding(.horizontal, 7)
						.padding(.vertical, 6)
						.background(settingsStore.cursorMode == .direct ? Color.green : Color.white.opacity(0.15))
						.cornerRadius(7)
					}

					// 1-Tap Stream Mute Toggle
					Button(action: {
						store.onRequestToggleMute?()
						UIImpactFeedbackGenerator(style: .light).impactOccurred()
					}) {
						Image(systemName: store.isStreamMuted ? "speaker.slash.fill" : "speaker.wave.2.fill")
							.font(.system(size: 11, weight: .bold))
							.foregroundColor(store.isStreamMuted ? .red : .white)
							.padding(.horizontal, 7)
							.padding(.vertical, 6)
							.background(store.isStreamMuted ? Color.red.opacity(0.22) : Color.white.opacity(0.15))
							.cornerRadius(7)
					}

					// Quick Bitrate Switcher (Great for Mobile Data!)
					Menu {
						Button("Auto (Host)") { store.onRequestChangeBitrate?(0) }
						ForEach([5, 10, 15, 25, 35, 50], id: \.self) { mbps in
							Button(action: { store.onRequestChangeBitrate?(mbps) }) {
								if store.currentBitrateMbps == mbps {
									Label("\(mbps) Mbps", systemImage: "checkmark")
								} else {
									Text("\(mbps) Mbps")
								}
							}
						}
					} label: {
						Text(store.currentBitrateMbps > 0 ? "\(store.currentBitrateMbps)M" : "Auto")
							.font(.system(size: 10, weight: .bold, design: .monospaced))
							.foregroundColor(.white.opacity(0.92))
							.padding(.horizontal, 7)
							.padding(.vertical, 6)
							.background(Color.white.opacity(0.15))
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

					// Panic Release All Stuck Keys
					Button(action: {
						store.onRequestPanicRelease?()
						UIImpactFeedbackGenerator(style: .medium).impactOccurred()
					}) {
						Image(systemName: "arrow.counterclockwise.circle.fill")
							.font(.system(size: 12, weight: .bold))
							.foregroundColor(.orange)
							.padding(.horizontal, 7)
							.padding(.vertical, 6)
							.background(Color.orange.opacity(0.18))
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
		case .snippets:
			snippetsDrawer
				.transition(.opacity)
		case .jogWheel, .none:
			EmptyView()
		}
	}

	// MARK: Quick Snippets & 1-Tap iPhone Clipboard Drawer

	private var snippetsDrawer: some View {
		VStack(spacing: 8) {
			HStack(spacing: 8) {
				Image(systemName: "doc.on.clipboard.fill")
					.foregroundColor(accentCyan)
					.font(.system(size: 12, weight: .bold))
				Text(L("work.snipTitle"))
					.font(.system(size: 12, weight: .bold))
					.foregroundColor(.white)

				if let fb = clipPasteFeedback {
					Text(fb)
						.font(.system(size: 10, weight: .semibold))
						.foregroundColor(.green)
				}

				Spacer()

				Button(action: {
					withAnimation(.easeInOut(duration: 0.16)) { store.activeDrawer = .none }
				}) {
					Image(systemName: "xmark.circle.fill")
						.font(.system(size: 16))
						.foregroundColor(.white.opacity(0.75))
				}
			}

			// 1-Tap Paste from iPhone Clipboard directly to PC!
			HStack(spacing: 7) {
				Button(action: {
					if store.pasteFromiPhoneClipboard(pressEnter: false) {
						clipPasteFeedback = "Sent!"
						DispatchQueue.main.asyncAfter(deadline: .now() + 1.4) { clipPasteFeedback = nil }
					} else {
						clipPasteFeedback = "Clipboard empty"
						DispatchQueue.main.asyncAfter(deadline: .now() + 1.4) { clipPasteFeedback = nil }
					}
				}) {
					HStack(spacing: 5) {
						Image(systemName: "doc.on.clipboard")
						Text(L("work.pastePhone"))
							.fontWeight(.bold)
					}
					.font(.system(size: 12))
					.foregroundColor(.black)
					.frame(maxWidth: .infinity)
					.padding(.vertical, 7)
					.background(accentCyan)
					.cornerRadius(8)
				}

				Button(action: {
					if store.pasteFromiPhoneClipboard(pressEnter: true) {
						clipPasteFeedback = "Sent + ↵"
						DispatchQueue.main.asyncAfter(deadline: .now() + 1.4) { clipPasteFeedback = nil }
					}
				}) {
					Text("📋 + ↵")
						.font(.system(size: 12, weight: .bold))
						.foregroundColor(.black)
						.padding(.horizontal, 12)
						.padding(.vertical, 7)
						.background(Color.green)
						.cornerRadius(8)
				}
			}

			// Saved Snippets Horizontal / Grid List
			if !store.snippets.isEmpty {
				ScrollView(.horizontal, showsIndicators: false) {
					HStack(spacing: 6) {
						ForEach(store.snippets) { snip in
							HStack(spacing: 4) {
								Button(action: {
									SmartTextDispatcher.sendText(snip.text, pressEnterAfter: snip.pressEnter)
									UIImpactFeedbackGenerator(style: .light).impactOccurred()
								}) {
									VStack(alignment: .leading, spacing: 1) {
										Text(snip.title)
											.font(.system(size: 11, weight: .bold))
											.foregroundColor(.white)
											.lineLimit(1)
										Text(snip.text)
											.font(.system(size: 9, design: .monospaced))
											.foregroundColor(.white.opacity(0.60))
											.lineLimit(1)
									}
								}
								Button(action: { store.deleteSnippet(id: snip.id) }) {
									Image(systemName: "xmark")
										.font(.system(size: 9, weight: .bold))
										.foregroundColor(.white.opacity(0.55))
										.padding(4)
								}
							}
							.padding(.horizontal, 9)
							.padding(.vertical, 6)
							.background(Color.white.opacity(0.13))
							.overlay(RoundedRectangle(cornerRadius: 8).stroke(Color.white.opacity(0.20), lineWidth: 0.8))
							.cornerRadius(8)
						}
					}
				}
			}

			// Quick Add Snippet Row
			HStack(spacing: 6) {
				TextField("Label", text: $newSnippetTitle)
					.font(.system(size: 12))
					.foregroundColor(.white)
					.padding(.horizontal, 8)
					.padding(.vertical, 6)
					.frame(width: 96)
					.background(Color.white.opacity(0.12))
					.cornerRadius(7)

				TextField("Text or command...", text: $newSnippetText)
					.font(.system(size: 12))
					.foregroundColor(.white)
					.padding(.horizontal, 8)
					.padding(.vertical, 6)
					.background(Color.white.opacity(0.12))
					.cornerRadius(7)

				Button(action: { newSnippetEnter.toggle() }) {
					Text("↵")
						.font(.system(size: 12, weight: .bold))
						.foregroundColor(newSnippetEnter ? .black : .white)
						.padding(.horizontal, 8)
						.padding(.vertical, 6)
						.background(newSnippetEnter ? Color.green : Color.white.opacity(0.15))
						.cornerRadius(7)
				}

				Button(action: {
					store.addSnippet(title: newSnippetTitle, text: newSnippetText, pressEnter: newSnippetEnter)
					newSnippetTitle = ""
					newSnippetText = ""
				}) {
					Image(systemName: "plus.circle.fill")
						.font(.system(size: 16))
						.foregroundColor(newSnippetText.isEmpty ? .gray : accentCyan)
				}
				.disabled(newSnippetText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
			}
		}
		.padding(10)
		.frame(maxWidth: 680)
		.background(Color.black.opacity(max(0.86, store.dockOpacity)))
		.overlay(
			RoundedRectangle(cornerRadius: 14)
				.stroke(accentCyan.opacity(0.50), lineWidth: 1.1)
		)
		.cornerRadius(14)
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
				VStack(spacing: 3) {
					HStack(spacing: 4) {
						Button(action: { store.moveTile(id: tile.id, offset: -1) }) {
							Image(systemName: "chevron.left")
								.font(.system(size: 10, weight: .bold))
								.foregroundColor(.white)
								.frame(width: 22, height: 22)
								.background(Color.black.opacity(0.82))
								.cornerRadius(5)
						}
						Button(action: { activeSheet = .editTile(tile) }) {
							Image(systemName: "pencil")
								.font(.system(size: 10, weight: .bold))
								.foregroundColor(.black)
								.frame(width: 22, height: 22)
								.background(accentCyan)
								.cornerRadius(5)
						}
						Button(action: { store.moveTile(id: tile.id, offset: 1) }) {
							Image(systemName: "chevron.right")
								.font(.system(size: 10, weight: .bold))
								.foregroundColor(.white)
								.frame(width: 22, height: 22)
								.background(Color.black.opacity(0.82))
								.cornerRadius(5)
						}
						Button(action: { store.deleteTile(id: tile.id) }) {
							Image(systemName: "trash.fill")
								.font(.system(size: 10, weight: .bold))
								.foregroundColor(.white)
								.frame(width: 22, height: 22)
								.background(Color.red.opacity(0.90))
								.cornerRadius(5)
						}
					}
				}
				.padding(3)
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
	let editingTile: WorkShortcutTile?
	@Binding var isPresented: Bool

	@State private var tileTitle: String
	@State private var actionKind: Int // 0 = Hotkey, 1 = 2-Key Seq (Revit), 2 = Hold Key, 3 = Mouse, 4 = Text
	@State private var modCtrl: Bool
	@State private var modShift: Bool
	@State private var modAlt: Bool
	@State private var modWin: Bool
	@State private var keySearch: String = ""
	@State private var selectedKey: WorkKeySpec
	@State private var selectedKey2: WorkKeySpec
	@State private var selectedMouse: VirtualMouseButton
	@State private var pasteText: String
	@State private var selectedIcon: String
	@State private var selectedHex: String?

	init(editingTile: WorkShortcutTile? = nil, isPresented: Binding<Bool>) {
		self.editingTile = editingTile
		self._isPresented = isPresented

		let defaultKey1 = WorkKeySpec.catalog[0]
		let defaultKey2 = WorkKeySpec.catalog[1]

		if let tile = editingTile {
			_tileTitle = State(initialValue: tile.title)
			_selectedIcon = State(initialValue: tile.sfSymbol)
			_selectedHex = State(initialValue: tile.accentHex)
			switch tile.action {
			case .keyCombo(let mods, let code, _):
				_actionKind = State(initialValue: 0)
				_modCtrl = State(initialValue: mods.contains(.ctrl))
				_modShift = State(initialValue: mods.contains(.shift))
				_modAlt = State(initialValue: mods.contains(.alt))
				_modWin = State(initialValue: mods.contains(.win))
				_selectedKey = State(initialValue: WorkKeySpec.catalog.first(where: { $0.keyCode == code }) ?? defaultKey1)
				_selectedKey2 = State(initialValue: defaultKey2)
				_selectedMouse = State(initialValue: .middle)
				_pasteText = State(initialValue: "")
			case .keySequence(let codes, _):
				_actionKind = State(initialValue: 1)
				_modCtrl = State(initialValue: false)
				_modShift = State(initialValue: false)
				_modAlt = State(initialValue: false)
				_modWin = State(initialValue: false)
				let k1 = codes.first.flatMap { c in WorkKeySpec.catalog.first(where: { $0.keyCode == c }) } ?? defaultKey1
				let k2 = (codes.count > 1 ? WorkKeySpec.catalog.first(where: { $0.keyCode == codes[1] }) : nil) ?? defaultKey2
				_selectedKey = State(initialValue: k1)
				_selectedKey2 = State(initialValue: k2)
				_selectedMouse = State(initialValue: .middle)
				_pasteText = State(initialValue: "")
			case .holdKey(let code, _):
				_actionKind = State(initialValue: 2)
				_modCtrl = State(initialValue: false)
				_modShift = State(initialValue: false)
				_modAlt = State(initialValue: false)
				_modWin = State(initialValue: false)
				_selectedKey = State(initialValue: WorkKeySpec.catalog.first(where: { $0.keyCode == code }) ?? defaultKey1)
				_selectedKey2 = State(initialValue: defaultKey2)
				_selectedMouse = State(initialValue: .middle)
				_pasteText = State(initialValue: "")
			case .holdMouse(let mb), .mouseClick(let mb):
				_actionKind = State(initialValue: 3)
				_modCtrl = State(initialValue: false)
				_modShift = State(initialValue: false)
				_modAlt = State(initialValue: false)
				_modWin = State(initialValue: false)
				_selectedKey = State(initialValue: defaultKey1)
				_selectedKey2 = State(initialValue: defaultKey2)
				_selectedMouse = State(initialValue: mb)
				_pasteText = State(initialValue: "")
			case .holdModifiedMouse(let mods, let mb):
				_actionKind = State(initialValue: 3)
				_modCtrl = State(initialValue: mods.contains(.ctrl))
				_modShift = State(initialValue: mods.contains(.shift))
				_modAlt = State(initialValue: mods.contains(.alt))
				_modWin = State(initialValue: mods.contains(.win))
				_selectedKey = State(initialValue: defaultKey1)
				_selectedKey2 = State(initialValue: defaultKey2)
				_selectedMouse = State(initialValue: mb)
				_pasteText = State(initialValue: "")
			case .textPaste(let txt):
				_actionKind = State(initialValue: 4)
				_modCtrl = State(initialValue: false)
				_modShift = State(initialValue: false)
				_modAlt = State(initialValue: false)
				_modWin = State(initialValue: false)
				_selectedKey = State(initialValue: defaultKey1)
				_selectedKey2 = State(initialValue: defaultKey2)
				_selectedMouse = State(initialValue: .middle)
				_pasteText = State(initialValue: txt)
			default:
				_actionKind = State(initialValue: 0)
				_modCtrl = State(initialValue: true)
				_modShift = State(initialValue: false)
				_modAlt = State(initialValue: false)
				_modWin = State(initialValue: false)
				_selectedKey = State(initialValue: defaultKey1)
				_selectedKey2 = State(initialValue: defaultKey2)
				_selectedMouse = State(initialValue: .middle)
				_pasteText = State(initialValue: "")
			}
		} else {
			_tileTitle = State(initialValue: "")
			_actionKind = State(initialValue: 0)
			_modCtrl = State(initialValue: true)
			_modShift = State(initialValue: false)
			_modAlt = State(initialValue: false)
			_modWin = State(initialValue: false)
			_selectedKey = State(initialValue: defaultKey1)
			_selectedKey2 = State(initialValue: defaultKey2)
			_selectedMouse = State(initialValue: .middle)
			_pasteText = State(initialValue: "")
			_selectedIcon = State(initialValue: "command")
			_selectedHex = State(initialValue: "#5AC8FA")
		}
	}

	private let icons = [
		"command", "bolt.fill", "scissors", "paintbrush.fill", "hand.raised.fill",
		"rotate.3d", "magnifyingglass", "doc.on.doc", "doc.on.clipboard",
		"arrow.uturn.backward", "square.and.arrow.down", "playpause.fill",
		"film", "cube.fill", "building.2.fill", "ruler", "eye.slash.fill", "globe", "camera.viewfinder"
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
						Text("2-Key").tag(1)
						Text("Hold").tag(2)
						Text("Mouse").tag(3)
						Text("Text").tag(4)
					}
					.pickerStyle(SegmentedPickerStyle())

					if actionKind == 0 || actionKind == 3 {
						HStack(spacing: 8) {
							modChip("CTRL", active: $modCtrl)
							modChip("SHIFT", active: $modShift)
							modChip("ALT", active: $modAlt)
							modChip("WIN", active: $modWin)
						}
					}

					if actionKind == 0 || actionKind == 1 || actionKind == 2 {
						TextField("Search key (e.g. W, A, S, SPACE, F5, NUM1)...", text: $keySearch)
						VStack(alignment: .leading, spacing: 4) {
							Text(actionKind == 1 ? "Key 1: \(selectedKey.label)" : "Selected Key: \(selectedKey.label)")
								.font(.caption)
								.foregroundColor(.secondary)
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
						}

						if actionKind == 1 {
							VStack(alignment: .leading, spacing: 4) {
								Text("Key 2 (Revit / AutoCAD): \(selectedKey2.label) → \(selectedKey.label)\(selectedKey2.label)")
									.font(.caption)
									.foregroundColor(.blue)
								ScrollView(.horizontal, showsIndicators: false) {
									HStack(spacing: 6) {
										ForEach(filteredKeys) { spec in
											let active = selectedKey2.keyCode == spec.keyCode
											Button(action: { selectedKey2 = spec }) {
												Text(spec.label)
													.font(.system(size: 12, weight: .bold))
													.foregroundColor(active ? .white : .primary)
													.padding(.horizontal, 10)
													.padding(.vertical, 6)
													.background(active ? Color.green : Color.gray.opacity(0.18))
													.cornerRadius(7)
											}
											.buttonStyle(BorderlessButtonStyle())
										}
									}
									.padding(.vertical, 2)
								}
							}
						}
					} else if actionKind == 3 {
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
					Button(editingTile != nil ? "Save Changes" : "Add Tile to \"\(store.activePreset.name)\"") {
						saveTileAndClose()
					}
					.font(.headline)
					.disabled(actionKind == 4 && pasteText.isEmpty)
				}
			}
			.navigationBarTitle(editingTile != nil ? "Edit Tile" : L("work.addTile"), displayMode: .inline)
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

	private func saveTileAndClose() {
		let trimmed = tileTitle.trimmingCharacters(in: .whitespacesAndNewlines)
		let action: WorkShortcutAction
		let autoTitle: String
		let subtitle: String

		var mods: [WorkModifier] = []
		if modCtrl { mods.append(.ctrl) }
		if modShift { mods.append(.shift) }
		if modAlt { mods.append(.alt) }
		if modWin { mods.append(.win) }

		switch actionKind {
		case 0:
			action = .keyCombo(modifiers: mods, keyCode: selectedKey.keyCode, keyLabel: selectedKey.label)
			autoTitle = selectedKey.label
			subtitle = action.badgeText
		case 1:
			let disp = "\(selectedKey.label)\(selectedKey2.label)"
			action = .keySequence(keyCodes: [selectedKey.keyCode, selectedKey2.keyCode], display: disp)
			autoTitle = disp
			subtitle = disp
		case 2:
			action = .holdKey(keyCode: selectedKey.keyCode, keyLabel: selectedKey.label)
			autoTitle = "Hold \(selectedKey.label)"
			subtitle = "Hold"
		case 3:
			if mods.isEmpty {
				action = .holdMouse(selectedMouse)
				autoTitle = "Hold \(selectedMouse.defaultLabel)"
				subtitle = "Hold \(selectedMouse.defaultLabel)"
			} else {
				action = .holdModifiedMouse(modifiers: mods, button: selectedMouse)
				autoTitle = action.badgeText
				subtitle = action.badgeText
			}
		default:
			action = .textPaste(pasteText)
			autoTitle = String(pasteText.prefix(10))
			subtitle = "Paste"
		}

		let tile = WorkShortcutTile(
			id: editingTile?.id ?? UUID(),
			title: trimmed.isEmpty ? autoTitle : trimmed,
			subtitle: subtitle,
			sfSymbol: selectedIcon,
			accentHex: selectedHex,
			action: action
		)
		if editingTile != nil {
			store.updateTile(tile)
		} else {
			store.addTile(tile)
		}
		isPresented = false
	}
}

// MARK: - Work Mode Settings & Presets Manager Sheet

struct WorkModeOptionsSheet: View {
	@ObservedObject var store = WorkModeStore.shared
	@Binding var isPresented: Bool
	@State private var newPresetName: String = ""
	@State private var jsonFeedback: String? = nil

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

				Section(header: Text("Create & Share Work Preset")) {
					TextField("Preset name (e.g. FL Studio, AutoCAD)", text: $newPresetName)
					Button("Duplicate Current Preset") {
						store.createPreset(name: newPresetName, copyCurrent: true)
						newPresetName = ""
					}
					Button("Create Blank Preset") {
						store.createPreset(name: newPresetName, copyCurrent: false)
						newPresetName = ""
					}
					Button("Copy Active Preset JSON to Clipboard") {
						if let json = store.exportActivePresetJSON() {
							UIPasteboard.general.string = json
							jsonFeedback = "Copied \"\(store.activePreset.name)\" JSON!"
						}
					}
					Button("Import Preset JSON from Clipboard") {
						if let clip = UIPasteboard.general.string, store.importPresetJSON(clip) {
							jsonFeedback = "Imported preset successfully!"
						} else {
							jsonFeedback = "Clipboard has no valid Work Preset JSON."
						}
					}
					if let fb = jsonFeedback {
						Text(fb).font(.caption).foregroundColor(.blue)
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
