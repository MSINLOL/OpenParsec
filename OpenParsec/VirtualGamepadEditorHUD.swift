import SwiftUI

struct VirtualGamepadEditorHUD: View {
	@ObservedObject var store = VirtualGamepadStore.shared

	@State private var showAddSheet = false
	@State private var showOptionsSheet = false

	private var accentCyan: Color {
		Color(red: 0.20, green: 0.78, blue: 1.0)
	}

	var body: some View {
		ZStack {
			// Top floating toolbar
			VStack {
				topToolbar
					.padding(.top, 10)
					.padding(.horizontal, 12)
				Spacer()
			}

			// Bottom inspector bar when a control is selected
			if let selected = store.selectedControl {
				VStack {
					Spacer()
					selectedInspector(for: selected)
						.padding(.bottom, 10)
						.padding(.horizontal, 12)
				}
			} else {
				VStack {
					Spacer()
					Text("Drag controls to move • Tap a control to resize, customize or delete")
						.font(.system(size: 12, weight: .medium))
						.foregroundColor(.white.opacity(0.9))
						.padding(.horizontal, 14)
						.padding(.vertical, 7)
						.background(Color.black.opacity(0.72))
						.cornerRadius(16)
						.allowsHitTesting(false)
						.padding(.bottom, 12)
				}
			}
		}
		.sheet(isPresented: $showAddSheet) {
			AddVirtualControlSheet(isPresented: $showAddSheet)
		}
		.sheet(isPresented: $showOptionsSheet) {
			GamepadProfileOptionsSheet(isPresented: $showOptionsSheet)
		}
	}

	private var topToolbar: some View {
		HStack(spacing: 8) {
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
					Label("Manage Profiles & Options...", systemImage: "slider.horizontal.3")
				}
			} label: {
				HStack(spacing: 5) {
					Image(systemName: "gamecontroller.fill")
						.font(.system(size: 13))
					Text(store.activeProfile.name)
						.font(.system(size: 13, weight: .semibold))
						.lineLimit(1)
					Image(systemName: "chevron.down")
						.font(.system(size: 10, weight: .bold))
				}
				.foregroundColor(.white)
				.padding(.horizontal, 11)
				.padding(.vertical, 7)
				.background(Color.white.opacity(0.14))
				.cornerRadius(8)
			}

			Button(action: { showAddSheet = true }) {
				HStack(spacing: 4) {
					Image(systemName: "plus.circle.fill")
						.font(.system(size: 14))
					Text("Add")
						.font(.system(size: 13, weight: .semibold))
				}
				.foregroundColor(.white)
				.padding(.horizontal, 11)
				.padding(.vertical, 7)
				.background(accentCyan.opacity(0.32))
				.cornerRadius(8)
			}

			Button(action: { showOptionsSheet = true }) {
				Image(systemName: "slider.horizontal.3")
					.font(.system(size: 14, weight: .semibold))
					.foregroundColor(.white)
					.padding(.horizontal, 10)
					.padding(.vertical, 7)
					.background(Color.white.opacity(0.14))
					.cornerRadius(8)
			}

			Button(action: {
				store.save()
				store.isEditing = false
			}) {
				Text("Done")
					.font(.system(size: 13, weight: .bold))
					.foregroundColor(.black)
					.padding(.horizontal, 14)
					.padding(.vertical, 7)
					.background(Color.green)
					.cornerRadius(8)
			}
		}
		.padding(.horizontal, 10)
		.padding(.vertical, 6)
		.background(Color.black.opacity(0.82))
		.overlay(
			RoundedRectangle(cornerRadius: 12)
				.stroke(Color.white.opacity(0.20), lineWidth: 1)
		)
		.cornerRadius(12)
	}

	private func selectedInspector(for item: VirtualControlItem) -> some View {
		VStack(spacing: 8) {
			HStack(spacing: 10) {
				Text(itemTitle(item))
					.font(.system(size: 13, weight: .bold))
					.foregroundColor(accentCyan)
					.lineLimit(1)

				Spacer()

				// Kind-specific quick toggles
				if case .button = item.kind {
					Button(action: {
						var updated = item
						let shapes = VirtualButtonShape.allCases
						if let idx = shapes.firstIndex(of: updated.shape) {
							updated.shape = shapes[(idx + 1) % shapes.count]
						}
						store.updateControl(updated)
					}) {
						Text(item.shape.displayName)
							.font(.system(size: 11, weight: .semibold))
							.foregroundColor(.white)
							.padding(.horizontal, 8)
							.padding(.vertical, 4)
							.background(Color.white.opacity(0.16))
							.cornerRadius(6)
					}

					Button(action: {
						var updated = item
						updated.isToggle.toggle()
						store.updateControl(updated)
					}) {
						Text(item.isToggle ? "Toggle: ON" : "Hold")
							.font(.system(size: 11, weight: .semibold))
							.foregroundColor(item.isToggle ? .black : .white)
							.padding(.horizontal, 8)
							.padding(.vertical, 4)
							.background(item.isToggle ? Color.green : Color.white.opacity(0.16))
							.cornerRadius(6)
					}

					colorSwatches(for: item)
				} else if case .thumbstick = item.kind {
					Button(action: {
						var updated = item
						updated.floatingStick.toggle()
						store.updateControl(updated)
					}) {
						Text(item.floatingStick ? "Floating: ON" : "Fixed Stick")
							.font(.system(size: 11, weight: .semibold))
							.foregroundColor(item.floatingStick ? .black : .white)
							.padding(.horizontal, 8)
							.padding(.vertical, 4)
							.background(item.floatingStick ? accentCyan : Color.white.opacity(0.16))
							.cornerRadius(6)
					}
				}

				Button(action: {
					store.deleteControl(id: item.id)
				}) {
					Image(systemName: "trash.fill")
						.font(.system(size: 13))
						.foregroundColor(.white)
						.padding(.horizontal, 9)
						.padding(.vertical, 5)
						.background(Color.red.opacity(0.85))
						.cornerRadius(6)
				}
			}

			HStack(spacing: 14) {
				HStack(spacing: 6) {
					Text("Size")
						.font(.system(size: 11, weight: .medium))
						.foregroundColor(.white.opacity(0.75))
					Slider(
						value: Binding(
							get: { item.scale },
							set: { val in
								var updated = item
								updated.scale = val
								store.updateControl(updated)
							}
						),
						in: 0.55...2.0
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
						.foregroundColor(.white.opacity(0.75))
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

				if case .trackpad = item.kind {
					HStack(spacing: 6) {
						Text("Sens")
							.font(.system(size: 11, weight: .medium))
							.foregroundColor(.white.opacity(0.75))
						Slider(
							value: Binding(
								get: { item.trackpadSensitivity },
								set: { val in
									var updated = item
									updated.trackpadSensitivity = val
									store.updateControl(updated)
								}
							),
							in: 0.4...3.5
						)
						.accentColor(accentCyan)
						Text(String(format: "%.1fx", item.trackpadSensitivity))
							.font(.system(size: 11, weight: .semibold))
							.foregroundColor(.white)
							.frame(width: 32, alignment: .trailing)
					}
				}
			}
		}
		.padding(.horizontal, 12)
		.padding(.vertical, 9)
		.frame(maxWidth: 620)
		.background(Color.black.opacity(0.84))
		.overlay(
			RoundedRectangle(cornerRadius: 12)
				.stroke(accentCyan.opacity(0.45), lineWidth: 1)
		)
		.cornerRadius(12)
	}

	private func colorSwatches(for item: VirtualControlItem) -> some View {
		let swatches: [String?] = [nil, "#34C759", "#FF3B30", "#0A84FF", "#FFCC00", "#FF9F0A"]
		return HStack(spacing: 4) {
			ForEach(0..<swatches.count, id: \.self) { idx in
				let hex = swatches[idx]
				let uiColor = UIColor.fromHex(hex) ?? UIColor.white
				Button(action: {
					var updated = item
					updated.accentHex = hex
					store.updateControl(updated)
				}) {
					Circle()
						.fill(Color(uiColor))
						.frame(width: 16, height: 16)
						.overlay(
							Circle()
								.stroke(Color.white, lineWidth: item.accentHex == hex ? 2 : 0)
						)
				}
			}
		}
	}

	private func itemTitle(_ item: VirtualControlItem) -> String {
		switch item.kind {
		case .button:
			return item.action?.displayName ?? item.label
		case .thumbstick(let mode):
			return mode.displayName
		case .dpad(let mode):
			return mode.displayName
		case .trackpad:
			return "Mouse Trackpad"
		}
	}
}

// MARK: - Add Control Sheet

struct AddVirtualControlSheet: View {
	@ObservedObject var store = VirtualGamepadStore.shared
	@Binding var isPresented: Bool

	@State private var selectedTab: Int = 0
	@State private var keySearch: String = ""

	var body: some View {
		NavigationView {
			VStack(spacing: 0) {
				Picker("Category", selection: $selectedTab) {
					Text("Gamepad").tag(0)
					Text("Sticks & Pad").tag(1)
					Text("Keyboard").tag(2)
					Text("Mouse").tag(3)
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
					mouseList
				}
			}
			.navigationBarTitle("Add Control", displayMode: .inline)
			.navigationBarItems(trailing: Button("Close") { isPresented = false })
		}
		.navigationViewStyle(StackNavigationViewStyle())
	}

	private var gamepadButtonsList: some View {
		List {
			Section(header: Text("Triggers")) {
				ForEach(VirtualTriggerSide.allCases, id: \.self) { side in
					Button(action: {
						let item = VirtualControlItem(
							kind: .button,
							label: side.defaultLabel,
							x: 0.5,
							y: 0.5,
							action: .gamepadTrigger(side),
							shape: .pill,
							accentHex: "#FF9F0A"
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
			Section(header: Text("Analog & WASD Sticks")) {
				ForEach(VirtualStickMode.allCases, id: \.self) { mode in
					Button(action: {
						let item = VirtualControlItem(
							kind: .thumbstick(mode),
							label: mode.defaultLabel,
							x: 0.5,
							y: 0.5,
							floatingStick: true
						)
						store.addControl(item)
						isPresented = false
					}) {
						HStack {
							VStack(alignment: .leading) {
								Text(mode.displayName)
								if mode == .wasd {
									Text("Sends W / A / S / D keys when tilted")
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

			Section(header: Text("8-Way D-Pad")) {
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

			Section(header: Text("Touch Camera / Aim Zone")) {
				Button(action: {
					let item = VirtualControlItem(
						kind: .trackpad,
						label: "AIM PAD",
						x: 0.65,
						y: 0.55,
						opacity: 0.50
					)
					store.addControl(item)
					isPresented = false
				}) {
					HStack {
						VStack(alignment: .leading) {
							Text("Mouse Trackpad Zone")
							Text("Drag to aim/look, tap to Left Click")
								.font(.caption)
								.foregroundColor(.secondary)
						}
						Spacer()
						Image(systemName: "plus.circle")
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
						Text(spec.label)
							.fontWeight(.semibold)
						Spacer()
						Text(spec.category)
							.font(.caption)
							.foregroundColor(.secondary)
						Image(systemName: "plus.circle")
					}
				}
			}
			.listStyle(PlainListStyle())
		}
	}

	private var mouseList: some View {
		List(VirtualMouseButton.allCases, id: \.self) { mb in
			Button(action: {
				let item = VirtualControlItem(
					kind: .button,
					label: mb.defaultLabel,
					x: 0.5,
					y: 0.5,
					action: .mouseButton(mb),
					shape: (mb == .wheelUp || mb == .wheelDown) ? .pill : .circle,
					accentHex: mb == .left ? "#FF3B30" : (mb == .right ? "#FF9F0A" : nil)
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
		.listStyle(GroupedListStyle())
	}
}

// MARK: - Profile Options & Management Sheet

struct GamepadProfileOptionsSheet: View {
	@ObservedObject var store = VirtualGamepadStore.shared
	@Binding var isPresented: Bool

	@State private var newName: String = ""
	@State private var renameText: String = ""

	var body: some View {
		NavigationView {
			Form {
				Section(header: Text("Active Profile: \(store.activeProfile.name)")) {
					VStack(alignment: .leading) {
						HStack {
							Text("Global Opacity")
							Spacer()
							Text("\(Int(round(store.activeProfile.globalOpacity * 100)))%")
								.foregroundColor(.secondary)
						}
						Slider(
							value: Binding(
								get: { store.activeProfile.globalOpacity },
								set: { val in
									var p = store.activeProfile
									p.globalOpacity = val
									store.activeProfile = p
								}
							),
							in: 0.20...1.0
						)
					}

					Toggle("Haptic Vibration", isOn: Binding(
						get: { store.activeProfile.hapticsEnabled },
						set: { val in
							var p = store.activeProfile
							p.hapticsEnabled = val
							store.activeProfile = p
						}
					))

					Toggle("Empty Space Controls Mouse", isOn: Binding(
						get: { store.activeProfile.passThroughEmptyTouches },
						set: { val in
							var p = store.activeProfile
							p.passThroughEmptyTouches = val
							store.activeProfile = p
						}
					))

					Toggle("Snap to Grid in Editor", isOn: Binding(
						get: { store.activeProfile.snapToGrid },
						set: { val in
							var p = store.activeProfile
							p.snapToGrid = val
							store.activeProfile = p
						}
					))

					HStack {
						TextField("Rename profile...", text: $renameText)
						Button("Rename") {
							store.renameProfile(id: store.activeProfileId, newName: renameText)
							renameText = ""
						}
						.disabled(renameText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
					}

					Button("Reset Layout to Default") {
						store.resetCurrentProfileToDefault()
					}
					.foregroundColor(.orange)
				}

				Section(header: Text("Create New Profile")) {
					TextField("Profile name (e.g. Cyberpunk, Dota)", text: $newName)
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
									Text(profile.name)
										.foregroundColor(.primary)
									Spacer()
									if profile.id == store.activeProfileId {
										Image(systemName: "checkmark")
											.foregroundColor(.blue)
									}
								}
							}
							if store.profiles.count > 1 {
								Button(action: { store.deleteProfile(id: profile.id) }) {
									Image(systemName: "trash")
										.foregroundColor(.red)
								}
								.buttonStyle(BorderlessButtonStyle())
								.padding(.leading, 8)
							}
						}
					}
				}
			}
			.navigationBarTitle("Gamepad Profiles", displayMode: .inline)
			.navigationBarItems(trailing: Button("Done") { isPresented = false })
		}
		.navigationViewStyle(StackNavigationViewStyle())
	}
}
