import SwiftUI
import UIKit

struct VirtualGamepadEditorHUD: View {
	@ObservedObject var store = VirtualGamepadStore.shared

	@State private var showAddSheet = false
	@State private var showOptionsSheet = false
	@State private var showTuneSheet = false

	private var accentCyan: Color {
		Color(red: 0.20, green: 0.78, blue: 1.0)
	}

	var body: some View {
		ZStack {
			// Top floating toolbar
			VStack {
				topToolbar
					.padding(.top, 8)
					.padding(.horizontal, 12)
				Spacer()
			}

			// Bottom inspector bar when a control is selected
			if let selected = store.selectedControl {
				VStack {
					Spacer()
					selectedInspector(for: selected)
						.padding(.bottom, 8)
						.padding(.horizontal, 12)
				}
			} else {
				VStack {
					Spacer()
					Text(L("gp.editHint"))
						.font(.system(size: 12, weight: .medium))
						.foregroundColor(.white.opacity(0.92))
						.padding(.horizontal, 14)
						.padding(.vertical, 7)
						.background(Color.black.opacity(0.76))
						.cornerRadius(16)
						.allowsHitTesting(false)
						.padding(.bottom, 10)
				}
			}
		}
		.sheet(isPresented: $showAddSheet) {
			AddVirtualControlSheet(isPresented: $showAddSheet)
		}
		.sheet(isPresented: $showOptionsSheet) {
			GamepadProfileOptionsSheet(isPresented: $showOptionsSheet)
		}
		.sheet(isPresented: $showTuneSheet) {
			if let selectedId = store.selectedControlId {
				ControlPrecisionInspectorSheet(controlId: selectedId, isPresented: $showTuneSheet)
			}
		}
	}

	private var topToolbar: some View {
		HStack(spacing: 7) {
			Menu {
				ForEach(store.profiles) { profile in
					Button(action: { store.selectProfile(profile.id) }) {
						if profile.id == store.activeProfileId {
							Label(profile.name, systemImage: "checkmark")
						} else {
							Text(profile.name)
						}
					}
				}
				Divider()
				Button(action: { showOptionsSheet = true }) {
					Label("Profiles, Theme & Gyro...", systemImage: "slider.horizontal.3")
				}
			} label: {
				HStack(spacing: 5) {
					Image(systemName: "gamecontroller.fill")
						.font(.system(size: 12))
					Text(store.activeProfile.name)
						.font(.system(size: 12, weight: .semibold))
						.lineLimit(1)
					Image(systemName: "chevron.down")
						.font(.system(size: 10, weight: .bold))
				}
				.foregroundColor(.white)
				.padding(.horizontal, 10)
				.padding(.vertical, 7)
				.background(Color.white.opacity(0.14))
				.cornerRadius(8)
			}

			Button(action: { showAddSheet = true }) {
				HStack(spacing: 4) {
					Image(systemName: "plus.circle.fill")
						.font(.system(size: 13))
					Text(L("gp.add"))
						.font(.system(size: 12, weight: .semibold))
				}
				.foregroundColor(.white)
				.padding(.horizontal, 10)
				.padding(.vertical, 7)
				.background(accentCyan.opacity(0.35))
				.cornerRadius(8)
			}

			Button(action: {
				var p = store.activeProfile
				p.gyro.enabled.toggle()
				store.activeProfile = p
			}) {
				HStack(spacing: 4) {
					Image(systemName: "gyroscope")
						.font(.system(size: 12))
					Text(store.activeProfile.gyro.enabled ? L("gp.gyroOn") : L("gp.gyro"))
						.font(.system(size: 11, weight: .semibold))
				}
				.foregroundColor(store.activeProfile.gyro.enabled ? .black : .white)
				.padding(.horizontal, 9)
				.padding(.vertical, 7)
				.background(store.activeProfile.gyro.enabled ? accentCyan : Color.white.opacity(0.14))
				.cornerRadius(8)
			}

			Button(action: { showOptionsSheet = true }) {
				Image(systemName: "slider.horizontal.3")
					.font(.system(size: 13, weight: .semibold))
					.foregroundColor(.white)
					.padding(.horizontal, 9)
					.padding(.vertical, 7)
					.background(Color.white.opacity(0.14))
					.cornerRadius(8)
			}

			Button(action: {
				store.save()
				store.isEditing = false
			}) {
				Text(L("gp.done"))
					.font(.system(size: 12, weight: .bold))
					.foregroundColor(.black)
					.padding(.horizontal, 13)
					.padding(.vertical, 7)
					.background(Color.green)
					.cornerRadius(8)
			}
		}
		.padding(.horizontal, 9)
		.padding(.vertical, 6)
		.background(Color.black.opacity(0.84))
		.overlay(
			RoundedRectangle(cornerRadius: 12)
				.stroke(Color.white.opacity(0.22), lineWidth: 1)
		)
		.cornerRadius(12)
	}

	private func selectedInspector(for item: VirtualControlItem) -> some View {
		VStack(spacing: 7) {
			HStack(spacing: 8) {
				Text(itemTitle(item))
					.font(.system(size: 13, weight: .bold))
					.foregroundColor(accentCyan)
					.lineLimit(1)

				Spacer()

				Button(action: { showTuneSheet = true }) {
					HStack(spacing: 4) {
						Image(systemName: "tuningfork")
							.font(.system(size: 11))
						Text(L("gp.tune"))
							.font(.system(size: 12, weight: .semibold))
					}
					.foregroundColor(.black)
					.padding(.horizontal, 10)
					.padding(.vertical, 5)
					.background(accentCyan)
					.cornerRadius(6)
				}

				Button(action: {
					store.duplicateControl(id: item.id)
				}) {
					Image(systemName: "plus.square.on.square")
						.font(.system(size: 12))
						.foregroundColor(.white)
						.padding(.horizontal, 8)
						.padding(.vertical, 5)
						.background(Color.white.opacity(0.16))
						.cornerRadius(6)
				}

				Button(action: {
					store.deleteControl(id: item.id)
				}) {
					Image(systemName: "trash.fill")
						.font(.system(size: 12))
						.foregroundColor(.white)
						.padding(.horizontal, 8)
						.padding(.vertical, 5)
						.background(Color.red.opacity(0.85))
						.cornerRadius(6)
				}
			}

			HStack(spacing: 14) {
				HStack(spacing: 6) {
					Text("Size")
						.font(.system(size: 11, weight: .medium))
						.foregroundColor(.white.opacity(0.78))
					Slider(
						value: Binding(
							get: { item.scale },
							set: { val in
								var updated = item
								updated.scale = val
								store.updateControl(updated)
							}
						),
						in: 0.50...2.2
					)
					.accentColor(accentCyan)
					Text("\(Int(round(item.scale * 100)))%")
						.font(.system(size: 11, weight: .semibold))
						.foregroundColor(.white)
						.frame(width: 36, alignment: .trailing)
				}

				HStack(spacing: 6) {
					Text("Alpha")
						.font(.system(size: 11, weight: .medium))
						.foregroundColor(.white.opacity(0.78))
					Slider(
						value: Binding(
							get: { item.opacity },
							set: { val in
								var updated = item
								updated.opacity = val
								store.updateControl(updated)
							}
						),
						in: 0.15...1.0
					)
					.accentColor(accentCyan)
					Text("\(Int(round(item.opacity * 100)))%")
						.font(.system(size: 11, weight: .semibold))
						.foregroundColor(.white)
						.frame(width: 36, alignment: .trailing)
				}
			}
		}
		.padding(.horizontal, 12)
		.padding(.vertical, 8)
		.frame(maxWidth: 600)
		.background(Color.black.opacity(0.86))
		.overlay(
			RoundedRectangle(cornerRadius: 12)
				.stroke(accentCyan.opacity(0.50), lineWidth: 1)
		)
		.cornerRadius(12)
	}

	private func itemTitle(_ item: VirtualControlItem) -> String {
		switch item.kind {
		case .button: return "\(item.label) (\(item.action?.displayName ?? "Button"))"
		case .thumbstick(let mode): return mode.displayName
		case .dpad(let mode): return mode.displayName
		case .trackpad: return item.trackpadMode.displayName
		case .radialMenu: return "Radial Wheel (\(item.radialSlices.count))"
		}
	}
}

// MARK: - Precision Per-Control Inspector Sheet

struct ControlPrecisionInspectorSheet: View {
	@ObservedObject var store = VirtualGamepadStore.shared
	let controlId: UUID
	@Binding var isPresented: Bool

	@State private var newSliceLabel: String = ""
	@State private var newSliceActionIndex: Int = 0
	@State private var rebindIndex: Int = 0

	private var control: VirtualControlItem? {
		store.activeProfile.controls.first(where: { $0.id == controlId })
	}

	private func update(_ transform: (inout VirtualControlItem) -> Void) {
		guard var item = control else { return }
		transform(&item)
		store.updateControl(item)
	}

	var body: some View {
		NavigationView {
			Group {
				if let item = control {
					Form {
						Section(header: Text("Appearance & Label")) {
							HStack {
								Text("Label")
								TextField("Label", text: Binding(
									get: { item.label },
									set: { val in update { $0.label = val } }
								))
								.multilineTextAlignment(.trailing)
							}

							VStack(alignment: .leading) {
								HStack {
									Text(L("gp.size"))
									Spacer()
									Text("\(Int(round(item.scale * 100)))%").foregroundColor(.secondary)
								}
								Slider(value: Binding(get: { item.scale }, set: { v in update { $0.scale = v } }), in: 0.45...2.4)
							}

							VStack(alignment: .leading) {
								HStack {
									Text(L("gp.width"))
									Spacer()
									Text("\(Int(round(item.widthScale * 100)))%").foregroundColor(.secondary)
								}
								Slider(value: Binding(get: { item.widthScale }, set: { v in update { $0.widthScale = v } }), in: 0.45...2.8)
							}

							VStack(alignment: .leading) {
								HStack {
									Text(L("gp.height"))
									Spacer()
									Text("\(Int(round(item.heightScale * 100)))%").foregroundColor(.secondary)
								}
								Slider(value: Binding(get: { item.heightScale }, set: { v in update { $0.heightScale = v } }), in: 0.45...2.8)
							}

							VStack(alignment: .leading) {
								HStack {
									Text("Opacity")
									Spacer()
									Text("\(Int(round(item.opacity * 100)))%").foregroundColor(.secondary)
								}
								Slider(value: Binding(get: { item.opacity }, set: { v in update { $0.opacity = v } }), in: 0.15...1.0)
							}

							colorSwatchRow(for: item)
						}

						kindSpecificSections(for: item)

						Section {
							Button("Duplicate Control") {
								store.duplicateControl(id: controlId)
								isPresented = false
							}
							Button("Delete Control") {
								store.deleteControl(id: controlId)
								isPresented = false
							}
							.foregroundColor(.red)
						}
					}
				} else {
					Text("Control no longer exists.")
				}
			}
			.navigationBarTitle("Tune Control", displayMode: .inline)
			.navigationBarItems(trailing: Button("Done") { isPresented = false })
		}
		.navigationViewStyle(StackNavigationViewStyle())
	}

	@ViewBuilder
	private func kindSpecificSections(for item: VirtualControlItem) -> some View {
		switch item.kind {
		case .button:
			Section(header: Text("Button Behavior")) {
				Picker("Press Mode", selection: Binding(get: { item.behavior }, set: { v in update { $0.behavior = v } })) {
					ForEach(VirtualButtonBehavior.allCases, id: \.self) { b in
						Text(b.displayName).tag(b)
					}
				}
				.pickerStyle(SegmentedPickerStyle())

				if item.behavior == .swipeLock {
					Text("Swipe finger UP on this button during gameplay to lock it ON (cruise control). Tap again to release.")
						.font(.caption)
						.foregroundColor(.secondary)
				}

				Picker("Shape", selection: Binding(get: { item.shape }, set: { v in update { $0.shape = v } })) {
					ForEach(VirtualButtonShape.allCases, id: \.self) { s in
						Text(s.displayName).tag(s)
					}
				}
				.pickerStyle(SegmentedPickerStyle())

				if case .gamepadTrigger = item.action {
					Toggle("Analog Trigger Slide (0–100%)", isOn: Binding(
						get: { item.analogTriggerSlide },
						set: { v in update { $0.analogTriggerSlide = v } }
					))
					Text("Slide finger vertically to modulate throttle/brake analog level smoothly.")
						.font(.caption)
						.foregroundColor(.secondary)
				}

				Toggle(L("gp.turbo"), isOn: Binding(
					get: { item.turboEnabled },
					set: { v in update { $0.turboEnabled = v } }
				))

				if item.turboEnabled {
					VStack(alignment: .leading) {
						HStack {
							Text(L("gp.turboRate"))
							Spacer()
							Text("\(Int(round(item.turboHz))) Hz").foregroundColor(.secondary)
						}
						Slider(value: Binding(get: { item.turboHz }, set: { v in update { $0.turboHz = v } }), in: 3.0...20.0, step: 1.0)
					}
				}
			}

			Section(header: Text(L("gp.rebindAction"))) {
				let choices = RebindActionChoice.all
				Picker("Action", selection: $rebindIndex) {
					ForEach(0..<choices.count, id: \.self) { idx in
						Text(choices[idx].title).tag(idx)
					}
				}
				Button("Apply Action to This Button") {
					let chosen = choices[rebindIndex]
					update {
						$0.action = chosen.action
						$0.label = chosen.shortLabel
					}
				}
			}

		case .thumbstick(let mode):
			Section(header: Text("Stick Precision")) {
				Toggle("Floating Stick Origin", isOn: Binding(
					get: { item.floatingStick },
					set: { v in update { $0.floatingStick = v } }
				))

				Picker("Response Curve", selection: Binding(
					get: { item.stickCurve },
					set: { v in update { $0.stickCurve = v } }
				)) {
					ForEach(VirtualStickCurve.allCases, id: \.self) { c in
						Text(c.displayName).tag(c)
					}
				}
				.pickerStyle(SegmentedPickerStyle())

				VStack(alignment: .leading) {
					HStack {
						Text("Deadzone")
						Spacer()
						Text("\(Int(round(item.stickDeadzone * 100)))%").foregroundColor(.secondary)
					}
					Slider(value: Binding(get: { item.stickDeadzone }, set: { v in update { $0.stickDeadzone = v } }), in: 0.0...0.35)
				}

				Toggle("Invert X Axis", isOn: Binding(get: { item.invertX }, set: { v in update { $0.invertX = v } }))
				Toggle("Invert Y Axis", isOn: Binding(get: { item.invertY }, set: { v in update { $0.invertY = v } }))
			}

			Section(header: Text("Outer-Ring Auto-Sprint")) {
				Toggle(mode == .wasd ? "Auto-Sprint (Shift at Edge)" : "Auto-Sprint (L3 at Edge)", isOn: Binding(
					get: { item.autoSprintEnabled },
					set: { v in update { $0.autoSprintEnabled = v } }
				))

				if item.autoSprintEnabled {
					VStack(alignment: .leading) {
						HStack {
							Text("Activation Threshold")
							Spacer()
							Text("\(Int(round(item.autoSprintThreshold * 100)))%").foregroundColor(.secondary)
						}
						Slider(value: Binding(get: { item.autoSprintThreshold }, set: { v in update { $0.autoSprintThreshold = v } }), in: 0.72...0.98)
					}
				}
			}

		case .dpad(let mode):
			Section(header: Text("D-Pad Precision")) {
				Picker("Output Mode", selection: Binding(
					get: { mode },
					set: { newMode in update { $0.kind = .dpad(newMode) } }
				)) {
					ForEach(VirtualDPadMode.allCases, id: \.self) { m in
						Text(m.displayName).tag(m)
					}
				}

				Toggle("8-Way Diagonals", isOn: Binding(
					get: { item.dpadEightWay },
					set: { v in update { $0.dpadEightWay = v } }
				))

				VStack(alignment: .leading) {
					HStack {
						Text("Center Deadzone")
						Spacer()
						Text("\(Int(round(item.dpadDeadzone * 100)))%").foregroundColor(.secondary)
					}
					Slider(value: Binding(get: { item.dpadDeadzone }, set: { v in update { $0.dpadDeadzone = v } }), in: 0.10...0.40)
				}
			}

		case .trackpad:
			Section(header: Text("Touch Aim / Trackpad")) {
				Picker("Output Target", selection: Binding(
					get: { item.trackpadMode },
					set: { v in update { $0.trackpadMode = v } }
				)) {
					ForEach(VirtualTrackpadMode.allCases, id: \.self) { m in
						Text(m.displayName).tag(m)
					}
				}
				.pickerStyle(SegmentedPickerStyle())

				VStack(alignment: .leading) {
					HStack {
						Text("Horizontal Sensitivity")
						Spacer()
						Text(String(format: "%.2fx", item.trackpadSensitivityX)).foregroundColor(.secondary)
					}
					Slider(value: Binding(get: { item.trackpadSensitivityX }, set: { v in update { $0.trackpadSensitivityX = v } }), in: 0.40...8.0)
				}

				VStack(alignment: .leading) {
					HStack {
						Text("Vertical Sensitivity")
						Spacer()
						Text(String(format: "%.2fx", item.trackpadSensitivityY)).foregroundColor(.secondary)
					}
					Slider(value: Binding(get: { item.trackpadSensitivityY }, set: { v in update { $0.trackpadSensitivityY = v } }), in: 0.40...8.0)
				}

				VStack(alignment: .leading) {
					HStack {
						Text("One-Euro Smoothing")
						Spacer()
						Text("\(Int(round(item.trackpadSmoothing * 100)))%").foregroundColor(.secondary)
					}
					Slider(value: Binding(get: { item.trackpadSmoothing }, set: { v in update { $0.trackpadSmoothing = v } }), in: 0.0...1.0)
				}

				if item.trackpadMode == .rightStick {
					VStack(alignment: .leading) {
						HStack {
							Text("Flick Acceleration")
							Spacer()
							Text("\(Int(round(item.trackpadAcceleration * 100)))%").foregroundColor(.secondary)
						}
						Slider(value: Binding(get: { item.trackpadAcceleration }, set: { v in update { $0.trackpadAcceleration = v } }), in: 0.0...1.0)
					}

					VStack(alignment: .leading) {
						HStack {
							Text("Game Deadzone Boost")
							Spacer()
							Text("\(Int(round(item.trackpadDeadzoneBoost * 100)))%").foregroundColor(.secondary)
						}
						Slider(value: Binding(get: { item.trackpadDeadzoneBoost }, set: { v in update { $0.trackpadDeadzoneBoost = v } }), in: 0.0...0.35)
						Text("Raises minimum right-stick output so small finger movements immediately move the camera.")
							.font(.caption)
							.foregroundColor(.secondary)
					}
				}

				Toggle("Invert Y Axis", isOn: Binding(
					get: { item.trackpadInvertY },
					set: { v in update { $0.trackpadInvertY = v } }
				))

				Picker("Quick Tap Action", selection: Binding(
					get: { tapActionTag(item.trackpadTapAction) },
					set: { tag in update { $0.trackpadTapAction = actionForTapTag(tag) } }
				)) {
					Text("None").tag(0)
					Text("Left Mouse Click").tag(1)
					Text("Right Mouse Click").tag(2)
					Text("Gamepad R3").tag(3)
					Text("Gamepad A").tag(4)
					Text("Gamepad RT").tag(5)
				}
			}

		case .radialMenu:
			Section(header: Text("Radial Wheel Slices (\(item.radialSlices.count))")) {
				ForEach(item.radialSlices) { slice in
					HStack {
						VStack(alignment: .leading) {
							Text(slice.label).fontWeight(.semibold)
							Text(slice.action.displayName).font(.caption).foregroundColor(.secondary)
						}
						Spacer()
						if item.radialSlices.count > 2 {
							Button(action: {
								update { $0.radialSlices.removeAll { $0.id == slice.id } }
							}) {
								Image(systemName: "trash").foregroundColor(.red)
							}
							.buttonStyle(BorderlessButtonStyle())
						}
					}
				}

				if item.radialSlices.count < 8 {
					let quickActions = RadialQuickAction.presets
					TextField("New slice label (optional)", text: $newSliceLabel)
					Picker("Slice Action", selection: $newSliceActionIndex) {
						ForEach(0..<quickActions.count, id: \.self) { idx in
							Text(quickActions[idx].title).tag(idx)
						}
					}
					Button("Add Slice to Wheel") {
						let chosen = quickActions[newSliceActionIndex]
						let lbl = newSliceLabel.trimmingCharacters(in: .whitespacesAndNewlines)
						let slice = VirtualRadialSlice(label: lbl.isEmpty ? chosen.shortLabel : lbl, action: chosen.action)
						update { $0.radialSlices.append(slice) }
						newSliceLabel = ""
					}
				}
			}
		}
	}

	private func colorSwatchRow(for item: VirtualControlItem) -> some View {
		let swatches: [String?] = [nil, "#34C759", "#FF453A", "#0A84FF", "#FFD60A", "#FF9F0A", "#5AC8FA", "#7D7AFF"]
		return HStack {
			Text("Accent Color")
			Spacer()
			HStack(spacing: 6) {
				ForEach(0..<swatches.count, id: \.self) { idx in
					let hex = swatches[idx]
					let uiColor = UIColor.fromHex(hex) ?? UIColor.white
					Button(action: { update { $0.accentHex = hex } }) {
						Circle()
							.fill(Color(uiColor))
							.frame(width: 22, height: 22)
							.overlay(
								Circle().stroke(Color.primary, lineWidth: item.accentHex == hex ? 2.5 : 0)
							)
					}
					.buttonStyle(BorderlessButtonStyle())
				}
			}
		}
	}

	private func tapActionTag(_ action: VirtualControlAction?) -> Int {
		guard let a = action else { return 0 }
		switch a {
		case .mouseButton(.left): return 1
		case .mouseButton(.right): return 2
		case .gamepadButton(.r3): return 3
		case .gamepadButton(.a): return 4
		case .gamepadTrigger(.rt): return 5
		default: return 0
		}
	}

	private func actionForTapTag(_ tag: Int) -> VirtualControlAction? {
		switch tag {
		case 1: return .mouseButton(.left)
		case 2: return .mouseButton(.right)
		case 3: return .gamepadButton(.r3)
		case 4: return .gamepadButton(.a)
		case 5: return .gamepadTrigger(.rt)
		default: return nil
		}
	}
}

private struct RebindActionChoice {
	let title: String
	let shortLabel: String
	let action: VirtualControlAction

	static var all: [RebindActionChoice] {
		var list: [RebindActionChoice] = []
		for t in VirtualTriggerSide.allCases {
			list.append(RebindActionChoice(title: "Trigger \(t.defaultLabel)", shortLabel: t.defaultLabel, action: .gamepadTrigger(t)))
		}
		for b in VirtualGamepadButton.allCases {
			list.append(RebindActionChoice(title: "Gamepad \(b.defaultLabel)", shortLabel: b.defaultLabel, action: .gamepadButton(b)))
		}
		for m in VirtualMouseButton.allCases {
			list.append(RebindActionChoice(title: "Mouse \(m.defaultLabel)", shortLabel: m.defaultLabel, action: .mouseButton(m)))
		}
		for k in VirtualKeyboardKeySpec.catalog {
			list.append(RebindActionChoice(title: "Key \(k.label)", shortLabel: k.label, action: .keyboardKey(keyCode: k.keyCode, keyName: k.label)))
		}
		return list
	}
}

private struct RadialQuickAction {
	let title: String
	let shortLabel: String
	let action: VirtualControlAction

	static let presets: [RadialQuickAction] = [
		RadialQuickAction(title: "Gamepad START", shortLabel: "START", action: .gamepadButton(.start)),
		RadialQuickAction(title: "Gamepad BACK", shortLabel: "BACK", action: .gamepadButton(.back)),
		RadialQuickAction(title: "Gamepad HOME", shortLabel: "HOME", action: .gamepadButton(.guide)),
		RadialQuickAction(title: "Gamepad L3", shortLabel: "L3", action: .gamepadButton(.l3)),
		RadialQuickAction(title: "Gamepad R3", shortLabel: "R3", action: .gamepadButton(.r3)),
		RadialQuickAction(title: "Gamepad LB", shortLabel: "LB", action: .gamepadButton(.lb)),
		RadialQuickAction(title: "Gamepad RB", shortLabel: "RB", action: .gamepadButton(.rb)),
		RadialQuickAction(title: "Key ESC", shortLabel: "ESC", action: .keyboardKey(keyCode: 41, keyName: "ESC")),
		RadialQuickAction(title: "Key TAB", shortLabel: "TAB", action: .keyboardKey(keyCode: 43, keyName: "TAB")),
		RadialQuickAction(title: "Key M (Map)", shortLabel: "MAP", action: .keyboardKey(keyCode: 16, keyName: "M")),
		RadialQuickAction(title: "Key I (Inventory)", shortLabel: "INV", action: .keyboardKey(keyCode: 12, keyName: "I")),
		RadialQuickAction(title: "Key F5 (Quick Save)", shortLabel: "SAVE", action: .keyboardKey(keyCode: 62, keyName: "F5")),
		RadialQuickAction(title: "Key F9 (Quick Load)", shortLabel: "LOAD", action: .keyboardKey(keyCode: 66, keyName: "F9")),
		RadialQuickAction(title: "Key 1", shortLabel: "1", action: .keyboardKey(keyCode: 30, keyName: "1")),
		RadialQuickAction(title: "Key 2", shortLabel: "2", action: .keyboardKey(keyCode: 31, keyName: "2")),
		RadialQuickAction(title: "Key 3", shortLabel: "3", action: .keyboardKey(keyCode: 32, keyName: "3")),
		RadialQuickAction(title: "Key 4", shortLabel: "4", action: .keyboardKey(keyCode: 33, keyName: "4")),
		RadialQuickAction(title: "Combo L3+R3", shortLabel: "ULT", action: .combo([.gamepadButton(.l3), .gamepadButton(.r3)])),
		RadialQuickAction(title: "Combo LB+RB", shortLabel: "LB+RB", action: .combo([.gamepadButton(.lb), .gamepadButton(.rb)])),
		RadialQuickAction(title: "Combo Alt+Tab", shortLabel: "ALT+TAB", action: .combo([.keyboardKey(keyCode: 226, keyName: "ALT"), .keyboardKey(keyCode: 43, keyName: "TAB")]))
	]
}

// MARK: - Add Control Sheet

struct AddVirtualControlSheet: View {
	@ObservedObject var store = VirtualGamepadStore.shared
	@Binding var isPresented: Bool

	@State private var selectedTab: Int = 0
	@State private var keySearch: String = ""
	@State private var comboAtoms: [VirtualComboAtom] = []
	@State private var comboLabel: String = ""

	var body: some View {
		NavigationView {
			VStack(spacing: 0) {
				Picker("Category", selection: $selectedTab) {
					Text("Gamepad").tag(0)
					Text("Sticks/Aim").tag(1)
					Text("Keyboard").tag(2)
					Text("Mouse/Combo").tag(3)
				}
				.pickerStyle(SegmentedPickerStyle())
				.padding()

				if selectedTab == 0 {
					gamepadButtonsList
				} else if selectedTab == 1 {
					sticksAndPadsList
				} else if selectedTab == 2 {
					keyboardList
				} else {
					mouseAndCombosList
				}
			}
			.navigationBarTitle("Add Control", displayMode: .inline)
			.navigationBarItems(trailing: Button("Close") { isPresented = false })
		}
		.navigationViewStyle(StackNavigationViewStyle())
	}

	private var gamepadButtonsList: some View {
		List {
			Section(header: Text("Triggers (Analog + Swipe-Lock Ready)")) {
				ForEach(VirtualTriggerSide.allCases, id: \.self) { side in
					Button(action: {
						let item = VirtualControlItem(
							kind: .button,
							label: side.defaultLabel,
							x: 0.5,
							y: 0.5,
							action: .gamepadTrigger(side),
							shape: .pill,
							accentHex: "#FF9F0A",
							behavior: .swipeLock,
							analogTriggerSlide: true
						)
						store.addControl(item)
						isPresented = false
					}) {
						HStack {
							Text("Trigger \(side.defaultLabel)")
							Spacer()
							Image(systemName: "plus.circle")
						}
					}
				}
			}

			Section(header: Text("Gamepad Buttons")) {
				ForEach(VirtualGamepadButton.allCases, id: \.self) { btn in
					Button(action: {
						let isPill = (btn == .lb || btn == .rb || btn == .start || btn == .back)
						let item = VirtualControlItem(
							kind: .button,
							label: btn.defaultLabel,
							x: 0.5,
							y: 0.5,
							action: .gamepadButton(btn),
							shape: isPill ? .pill : .circle,
							accentHex: btn.defaultAccentHex
						)
						store.addControl(item)
						isPresented = false
					}) {
						HStack {
							Text(btn.defaultLabel)
							Spacer()
							Image(systemName: "plus.circle")
						}
					}
				}
			}
		}
		.listStyle(GroupedListStyle())
	}

	private var sticksAndPadsList: some View {
		List {
			Section(header: Text("Touch Camera / Aim Zones")) {
				Button(action: {
					let item = VirtualControlItem(
						kind: .trackpad,
						label: "TOUCH AIM",
						x: 0.65,
						y: 0.58,
						opacity: 0.45,
						trackpadMode: .rightStick,
						trackpadSensitivityX: 1.5,
						trackpadSensitivityY: 1.3,
						trackpadDeadzoneBoost: 0.14
					)
					store.addControl(item)
					isPresented = false
				}) {
					HStack {
						VStack(alignment: .leading) {
							Text("Touch-to-Right-Stick Aim Pad").fontWeight(.semibold)
							Text("Aim gamepad camera directly with thumb drag")
								.font(.caption)
								.foregroundColor(.secondary)
						}
						Spacer()
						Image(systemName: "plus.circle")
					}
				}

				Button(action: {
					let item = VirtualControlItem(
						kind: .trackpad,
						label: "MOUSE PAD",
						x: 0.65,
						y: 0.58,
						opacity: 0.45,
						trackpadMode: .mouse,
						trackpadSensitivityX: 1.5,
						trackpadSensitivityY: 1.35,
						trackpadTapAction: .mouseButton(.left)
					)
					store.addControl(item)
					isPresented = false
				}) {
					HStack {
						VStack(alignment: .leading) {
							Text("Mouse Look Trackpad")
							Text("Drag to aim PC mouse, tap to Left Click")
								.font(.caption)
								.foregroundColor(.secondary)
						}
						Spacer()
						Image(systemName: "plus.circle")
					}
				}
			}

			Section(header: Text("Radial Touch Wheel (Steam Link Style)")) {
				Button(action: {
					let item = VirtualControlItem(
						kind: .radialMenu,
						label: "WHEEL",
						x: 0.5,
						y: 0.5,
						accentHex: "#5AC8FA",
						radialSlices: [
							VirtualRadialSlice(label: "START", action: .gamepadButton(.start)),
							VirtualRadialSlice(label: "BACK", action: .gamepadButton(.back)),
							VirtualRadialSlice(label: "L3", action: .gamepadButton(.l3)),
							VirtualRadialSlice(label: "R3", action: .gamepadButton(.r3)),
							VirtualRadialSlice(label: "ESC", action: .keyboardKey(keyCode: 41, keyName: "ESC")),
							VirtualRadialSlice(label: "TAB", action: .keyboardKey(keyCode: 43, keyName: "TAB"))
						]
					)
					store.addControl(item)
					isPresented = false
				}) {
					HStack {
						VStack(alignment: .leading) {
							Text("Radial Touch Menu").fontWeight(.semibold)
							Text("Hold & slide to trigger 6+ customizable actions")
								.font(.caption)
								.foregroundColor(.secondary)
						}
						Spacer()
						Image(systemName: "plus.circle")
					}
				}
			}

			Section(header: Text("Analog & WASD Sticks")) {
				ForEach(VirtualStickMode.allCases, id: \.self) { mode in
					Button(action: {
						let item = VirtualControlItem(
							kind: .thumbstick(mode),
							label: mode.defaultLabel,
							x: 0.5,
							y: 0.5,
							floatingStick: true,
							autoSprintEnabled: mode != .rightStick
						)
						store.addControl(item)
						isPresented = false
					}) {
						HStack {
							VStack(alignment: .leading) {
								Text(mode.displayName)
								if mode == .wasd {
									Text("Sends W / A / S / D + optional Shift auto-sprint")
										.font(.caption)
										.foregroundColor(.secondary)
								}
							}
							Spacer()
							Image(systemName: "plus.circle")
						}
					}
				}
			}

			Section(header: Text("D-Pad")) {
				ForEach(VirtualDPadMode.allCases, id: \.self) { mode in
					Button(action: {
						let item = VirtualControlItem(
							kind: .dpad(mode),
							label: "DPAD",
							x: 0.5,
							y: 0.5
						)
						store.addControl(item)
						isPresented = false
					}) {
						HStack {
							Text(mode.displayName)
							Spacer()
							Image(systemName: "plus.circle")
						}
					}
				}
			}
		}
		.listStyle(GroupedListStyle())
	}

	private var keyboardList: some View {
		let filtered = keySearch.isEmpty
			? VirtualKeyboardKeySpec.catalog
			: VirtualKeyboardKeySpec.catalog.filter { $0.label.localizedCaseInsensitiveContains(keySearch) }

		return VStack(spacing: 0) {
			TextField("Search key (e.g. SPACE, SHIFT, F5)...", text: $keySearch)
				.textFieldStyle(RoundedBorderTextFieldStyle())
				.padding(.horizontal)
				.padding(.bottom, 8)

			List(filtered) { spec in
				Button(action: {
					let shape: VirtualButtonShape = spec.label.count >= 3 ? .pill : .roundedRect
					let item = VirtualControlItem(
						kind: .button,
						label: spec.label,
						x: 0.5,
						y: 0.5,
						action: .keyboardKey(keyCode: spec.keyCode, keyName: spec.label),
						shape: shape
					)
					store.addControl(item)
					isPresented = false
				}) {
					HStack {
						Text(spec.label).fontWeight(.semibold)
						Spacer()
						Text(spec.category).font(.caption).foregroundColor(.secondary)
						Image(systemName: "plus.circle")
					}
				}
			}
			.listStyle(PlainListStyle())
		}
	}

	private var mouseAndCombosList: some View {
		List {
			Section(header: Text("Mouse Buttons")) {
				ForEach(VirtualMouseButton.allCases, id: \.self) { mb in
					Button(action: {
						let item = VirtualControlItem(
							kind: .button,
							label: mb.defaultLabel,
							x: 0.5,
							y: 0.5,
							action: .mouseButton(mb),
							shape: (mb == .wheelUp || mb == .wheelDown) ? .pill : .circle,
							accentHex: mb == .left ? "#FF453A" : (mb == .right ? "#FF9F0A" : nil)
						)
						store.addControl(item)
						isPresented = false
					}) {
						HStack {
							Text("Mouse \(mb.defaultLabel)")
							Spacer()
							Image(systemName: "plus.circle")
						}
					}
				}
			}

			Section(header: Text("Ready-Made Combo Buttons")) {
				comboPresetRow("Auto-Run (Shift + W)", label: "RUN", atoms: [.keyboardKey(keyCode: 225, keyName: "SHIFT"), .keyboardKey(keyCode: 26, keyName: "W")], toggle: true)
				comboPresetRow("Super / Ult (L3 + R3)", label: "L3+R3", atoms: [.gamepadButton(.l3), .gamepadButton(.r3)], toggle: false)
				comboPresetRow("Both Bumpers (LB + RB)", label: "LB+RB", atoms: [.gamepadButton(.lb), .gamepadButton(.rb)], toggle: false)
				comboPresetRow("Switch App (Alt + Tab)", label: "ALT+TAB", atoms: [.keyboardKey(keyCode: 226, keyName: "ALT"), .keyboardKey(keyCode: 43, keyName: "TAB")], toggle: false)
				comboPresetRow("Task View (Alt + F4)", label: "ALT+F4", atoms: [.keyboardKey(keyCode: 226, keyName: "ALT"), .keyboardKey(keyCode: 61, keyName: "F4")], toggle: false)
			}

			Section(header: Text("Custom Combo Builder")) {
				Text(comboAtoms.isEmpty ? "Tap buttons below to chain (up to 4)" : comboAtoms.map { $0.shortLabel }.joined(separator: " + "))
					.font(.system(size: 13, weight: .semibold))
					.foregroundColor(comboAtoms.isEmpty ? .secondary : .blue)

				ScrollView(.horizontal, showsIndicators: false) {
					HStack(spacing: 6) {
						comboChip("LB", .gamepadButton(.lb))
						comboChip("RB", .gamepadButton(.rb))
						comboChip("LT", .gamepadTrigger(.lt))
						comboChip("RT", .gamepadTrigger(.rt))
						comboChip("A", .gamepadButton(.a))
						comboChip("B", .gamepadButton(.b))
						comboChip("X", .gamepadButton(.x))
						comboChip("Y", .gamepadButton(.y))
						comboChip("L3", .gamepadButton(.l3))
						comboChip("R3", .gamepadButton(.r3))
						comboChip("SHIFT", .keyboardKey(keyCode: 225, keyName: "SHIFT"))
						comboChip("CTRL", .keyboardKey(keyCode: 224, keyName: "CTRL"))
						comboChip("ALT", .keyboardKey(keyCode: 226, keyName: "ALT"))
						comboChip("W", .keyboardKey(keyCode: 26, keyName: "W"))
						comboChip("SPACE", .keyboardKey(keyCode: 44, keyName: "SPACE"))
						comboChip("TAB", .keyboardKey(keyCode: 43, keyName: "TAB"))
						comboChip("LMB", .mouseButton(.left))
						comboChip("RMB", .mouseButton(.right))
					}
					.padding(.vertical, 4)
				}

				TextField("Custom button label (optional)", text: $comboLabel)

				HStack {
					Button("Clear") {
						comboAtoms.removeAll()
					}
					.foregroundColor(.red)
					.disabled(comboAtoms.isEmpty)

					Spacer()

					Button("Add Combo Button") {
						guard !comboAtoms.isEmpty else { return }
						let trimmed = comboLabel.trimmingCharacters(in: .whitespacesAndNewlines)
						let lbl = trimmed.isEmpty ? comboAtoms.map { $0.shortLabel }.joined(separator: "+") : trimmed
						let item = VirtualControlItem(
							kind: .button,
							label: lbl,
							x: 0.5,
							y: 0.5,
							action: .combo(comboAtoms),
							shape: .pill,
							accentHex: "#5AC8FA"
						)
						store.addControl(item)
						comboAtoms.removeAll()
						comboLabel = ""
						isPresented = false
					}
					.disabled(comboAtoms.isEmpty)
				}
			}
		}
		.listStyle(GroupedListStyle())
	}

	private func comboPresetRow(_ title: String, label: String, atoms: [VirtualComboAtom], toggle: Bool) -> some View {
		Button(action: {
			let item = VirtualControlItem(
				kind: .button,
				label: label,
				x: 0.5,
				y: 0.5,
				action: .combo(atoms),
				shape: .pill,
				accentHex: "#5AC8FA",
				behavior: toggle ? .toggle : .hold
			)
			store.addControl(item)
			isPresented = false
		}) {
			HStack {
				Text(title)
				Spacer()
				Image(systemName: "plus.circle")
			}
		}
	}

	private func comboChip(_ title: String, _ atom: VirtualComboAtom) -> some View {
		Button(action: {
			if comboAtoms.count < 4 {
				comboAtoms.append(atom)
			}
		}) {
			Text(title)
				.font(.system(size: 12, weight: .bold))
				.padding(.horizontal, 10)
				.padding(.vertical, 6)
				.background(Color.blue.opacity(0.18))
				.cornerRadius(8)
		}
		.buttonStyle(BorderlessButtonStyle())
	}
}

// MARK: - Profile Options, Gyro, HUD/Shake & Profiles Sheet

struct GamepadProfileOptionsSheet: View {
	@ObservedObject var store = VirtualGamepadStore.shared
	@Binding var isPresented: Bool

	@State private var newName: String = ""
	@State private var renameText: String = ""
	@State private var importFeedback: String? = nil

	var body: some View {
		NavigationView {
			Form {
				Section(header: Text("Visual Style & Feel")) {
					Picker("Theme", selection: Binding(
						get: { store.activeProfile.theme },
						set: { v in var p = store.activeProfile; p.theme = v; store.activeProfile = p }
					)) {
						ForEach(VirtualGamepadTheme.allCases, id: \.self) { t in
							Text(t.displayName).tag(t)
						}
					}
					.pickerStyle(SegmentedPickerStyle())

					VStack(alignment: .leading) {
						HStack {
							Text("Global Opacity")
							Spacer()
							Text("\(Int(round(store.activeProfile.globalOpacity * 100)))%").foregroundColor(.secondary)
						}
						Slider(
							value: Binding(
								get: { store.activeProfile.globalOpacity },
								set: { val in var p = store.activeProfile; p.globalOpacity = val; store.activeProfile = p }
							),
							in: 0.20...1.0
						)
					}

					Toggle("Haptic Vibration", isOn: Binding(
						get: { store.activeProfile.hapticsEnabled },
						set: { val in var p = store.activeProfile; p.hapticsEnabled = val; store.activeProfile = p }
					))

					Toggle("Snap to Grid in Editor", isOn: Binding(
						get: { store.activeProfile.snapToGrid },
						set: { val in var p = store.activeProfile; p.snapToGrid = val; store.activeProfile = p }
					))
				}

				Section(header: Text("Empty Screen Touch Behavior")) {
					Picker("Empty Space Mode", selection: Binding(
						get: { store.activeProfile.emptyTouchMode },
						set: { val in var p = store.activeProfile; p.emptyTouchMode = val; store.activeProfile = p }
					)) {
						ForEach(VirtualEmptyTouchMode.allCases, id: \.self) { m in
							Text(m.displayName).tag(m)
						}
					}

					if store.activeProfile.emptyTouchMode == .rightStickAim || store.activeProfile.emptyTouchMode == .directMouseLook {
						VStack(alignment: .leading) {
							HStack {
								Text("Touch Aim Sensitivity X")
								Spacer()
								Text(String(format: "%.2fx", store.activeProfile.emptyTouchAim.sensitivityX)).foregroundColor(.secondary)
							}
							Slider(
								value: Binding(
									get: { store.activeProfile.emptyTouchAim.sensitivityX },
									set: { val in var p = store.activeProfile; p.emptyTouchAim.sensitivityX = val; store.activeProfile = p }
								),
								in: 0.40...8.0
							)
						}

						VStack(alignment: .leading) {
							HStack {
								Text("Touch Aim Sensitivity Y")
								Spacer()
								Text(String(format: "%.2fx", store.activeProfile.emptyTouchAim.sensitivityY)).foregroundColor(.secondary)
							}
							Slider(
								value: Binding(
									get: { store.activeProfile.emptyTouchAim.sensitivityY },
									set: { val in var p = store.activeProfile; p.emptyTouchAim.sensitivityY = val; store.activeProfile = p }
								),
								in: 0.40...8.0
							)
						}

						VStack(alignment: .leading) {
							HStack {
								Text("One-Euro Smoothing")
								Spacer()
								Text("\(Int(round(store.activeProfile.emptyTouchAim.smoothing * 100)))%").foregroundColor(.secondary)
							}
							Slider(
								value: Binding(
									get: { store.activeProfile.emptyTouchAim.smoothing },
									set: { val in var p = store.activeProfile; p.emptyTouchAim.smoothing = val; store.activeProfile = p }
								),
								in: 0.0...1.0
							)
						}

						if store.activeProfile.emptyTouchMode == .rightStickAim {
							VStack(alignment: .leading) {
								HStack {
									Text("Flick Acceleration")
									Spacer()
									Text("\(Int(round(store.activeProfile.emptyTouchAim.acceleration * 100)))%").foregroundColor(.secondary)
								}
								Slider(
									value: Binding(
										get: { store.activeProfile.emptyTouchAim.acceleration },
										set: { val in var p = store.activeProfile; p.emptyTouchAim.acceleration = val; store.activeProfile = p }
									),
									in: 0.0...1.0
								)
							}

							VStack(alignment: .leading) {
								HStack {
									Text("Game Deadzone Boost")
									Spacer()
									Text("\(Int(round(store.activeProfile.emptyTouchAim.stickDeadzoneBoost * 100)))%").foregroundColor(.secondary)
								}
								Slider(
									value: Binding(
										get: { store.activeProfile.emptyTouchAim.stickDeadzoneBoost },
										set: { val in var p = store.activeProfile; p.emptyTouchAim.stickDeadzoneBoost = val; store.activeProfile = p }
									),
									in: 0.0...0.35
								)
							}
						}

						Toggle("Invert Touch Aim Y", isOn: Binding(
							get: { store.activeProfile.emptyTouchAim.invertY },
							set: { val in var p = store.activeProfile; p.emptyTouchAim.invertY = val; store.activeProfile = p }
						))
					}
				}

				Section(header: Text("Gyroscope (Aim / Steering)")) {
					Toggle("Enable Gyroscope", isOn: Binding(
						get: { store.activeProfile.gyro.enabled },
						set: { val in var p = store.activeProfile; p.gyro.enabled = val; store.activeProfile = p }
					))

					if store.activeProfile.gyro.enabled {
						HStack {
							Text("Live Gyro Test")
							Spacer()
							LiveGyroMeterView(active: true)
							Button(L("gp.recenter")) {
								VirtualGamepadMotionManager.shared.recenterSteering()
							}
							.padding(.leading, 8)
						}

						Picker("Gyro Output", selection: Binding(
							get: { store.activeProfile.gyro.target },
							set: { val in var p = store.activeProfile; p.gyro.target = val; store.activeProfile = p }
						)) {
							ForEach(VirtualGyroTarget.allCases, id: \.self) { t in
								Text(t.displayName).tag(t)
							}
						}

						Picker("Activation", selection: Binding(
							get: { store.activeProfile.gyro.activation },
							set: { val in var p = store.activeProfile; p.gyro.activation = val; store.activeProfile = p }
						)) {
							ForEach(VirtualGyroActivation.allCases, id: \.self) { a in
								Text(a.displayName).tag(a)
							}
						}

						if store.activeProfile.gyro.target == .leftStickSteer {
							VStack(alignment: .leading) {
								HStack {
									Text("Max Steering Angle")
									Spacer()
									Text("\(Int(round(store.activeProfile.gyro.maxSteerAngleDegrees)))°").foregroundColor(.secondary)
								}
								Slider(
									value: Binding(
										get: { store.activeProfile.gyro.maxSteerAngleDegrees },
										set: { val in var p = store.activeProfile; p.gyro.maxSteerAngleDegrees = val; store.activeProfile = p }
									),
									in: 15.0...65.0
								)
							}
						} else {
							VStack(alignment: .leading) {
								HStack {
									Text("Gyro Sensitivity X")
									Spacer()
									Text(String(format: "%.2fx", store.activeProfile.gyro.sensitivityX)).foregroundColor(.secondary)
								}
								Slider(
									value: Binding(
										get: { store.activeProfile.gyro.sensitivityX },
										set: { val in var p = store.activeProfile; p.gyro.sensitivityX = val; store.activeProfile = p }
									),
									in: 0.40...6.0
								)
							}

							VStack(alignment: .leading) {
								HStack {
									Text("Gyro Sensitivity Y")
									Spacer()
									Text(String(format: "%.2fx", store.activeProfile.gyro.sensitivityY)).foregroundColor(.secondary)
								}
								Slider(
									value: Binding(
										get: { store.activeProfile.gyro.sensitivityY },
										set: { val in var p = store.activeProfile; p.gyro.sensitivityY = val; store.activeProfile = p }
									),
									in: 0.40...6.0
								)
							}
						}

						VStack(alignment: .leading) {
							HStack {
								Text("Gyro Deadzone")
								Spacer()
								Text(String(format: "%.2f", store.activeProfile.gyro.deadzone)).foregroundColor(.secondary)
							}
							Slider(
								value: Binding(
									get: { store.activeProfile.gyro.deadzone },
									set: { val in var p = store.activeProfile; p.gyro.deadzone = val; store.activeProfile = p }
								),
								in: 0.0...0.20
							)
						}

						Toggle("Invert Gyro X", isOn: Binding(
							get: { store.activeProfile.gyro.invertX },
							set: { val in var p = store.activeProfile; p.gyro.invertX = val; store.activeProfile = p }
						))

						if store.activeProfile.gyro.target != .leftStickSteer {
							Toggle("Invert Gyro Y", isOn: Binding(
								get: { store.activeProfile.gyro.invertY },
								set: { val in var p = store.activeProfile; p.gyro.invertY = val; store.activeProfile = p }
							))
						}
					}
				}

				Section(header: Text("HUD Buttons & Shake Gesture (Global)")) {
					Toggle("Auto-Hide HUD When Gamepad ON", isOn: Binding(
						get: { store.globalSettings.autoHideHUDWhenGamepadOn },
						set: { val in store.globalSettings.autoHideHUDWhenGamepadOn = val }
					))

					Toggle("Shake Device to Toggle HUD", isOn: Binding(
						get: { store.globalSettings.shakeToToggleHUD },
						set: { val in store.globalSettings.shakeToToggleHUD = val }
					))

					if store.globalSettings.shakeToToggleHUD {
						VStack(alignment: .leading) {
							HStack {
								Text("Shake Sensitivity")
								Spacer()
								Text(String(format: "%.1fx", store.globalSettings.shakeSensitivity)).foregroundColor(.secondary)
							}
							Slider(
								value: Binding(
									get: { store.globalSettings.shakeSensitivity },
									set: { val in store.globalSettings.shakeSensitivity = val }
								),
								in: 0.5...1.8
							)
						}
					}

					Toggle("Top-Edge Swipe Shows HUD", isOn: Binding(
						get: { store.globalSettings.topEdgeSwipeForHUD },
						set: { val in store.globalSettings.topEdgeSwipeForHUD = val }
					))
				}

				Section(header: Text("Manage Profile: \(store.activeProfile.name)")) {
					HStack {
						TextField("Rename profile...", text: $renameText)
						Button("Rename") {
							store.renameProfile(id: store.activeProfileId, newName: renameText)
							renameText = ""
						}
						.disabled(renameText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
					}

					Button("Copy Profile JSON to Clipboard") {
						if let json = store.exportActiveProfileJSON() {
							UIPasteboard.general.string = json
							importFeedback = "Copied \"\(store.activeProfile.name)\" JSON!"
						}
					}

					Button("Import Profile JSON from Clipboard") {
						if let clip = UIPasteboard.general.string, store.importProfileJSON(clip) {
							importFeedback = "Imported profile from clipboard!"
						} else {
							importFeedback = "Clipboard does not contain valid profile JSON."
						}
					}

					if let fb = importFeedback {
						Text(fb).font(.caption).foregroundColor(.blue)
					}

					Button("Reset Layout to Default") {
						store.resetCurrentProfileToDefault()
					}
					.foregroundColor(.orange)
				}

				Section(header: Text("Create New Profile")) {
					TextField("Profile name (e.g. GTA V, Forza)", text: $newName)
					Button("Duplicate Current Layout") {
						store.createNewProfile(name: newName, copyCurrent: true)
						newName = ""
					}
					Button("Create Blank Layout") {
						store.createNewProfile(name: newName, copyCurrent: false)
						newName = ""
					}
				}

				Section(header: Text("Saved Profiles")) {
					ForEach(store.profiles) { profile in
						HStack {
							Button(action: { store.selectProfile(profile.id) }) {
								HStack {
									VStack(alignment: .leading) {
										Text(profile.name).foregroundColor(.primary)
										Text("\(profile.theme.displayName) • \(profile.controls.count) controls\(profile.gyro.enabled ? " • Gyro" : "")")
											.font(.caption)
											.foregroundColor(.secondary)
									}
									Spacer()
									if profile.id == store.activeProfileId {
										Image(systemName: "checkmark").foregroundColor(.blue)
									}
								}
							}
							if store.profiles.count > 1 {
								Button(action: { store.deleteProfile(id: profile.id) }) {
									Image(systemName: "trash").foregroundColor(.red)
								}
								.buttonStyle(BorderlessButtonStyle())
								.padding(.leading, 8)
							}
						}
					}
				}
			}
			.navigationBarTitle("Gamepad Options", displayMode: .inline)
			.navigationBarItems(trailing: Button("Done") { isPresented = false })
		}
		.navigationViewStyle(StackNavigationViewStyle())
	}
}
