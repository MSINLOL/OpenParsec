import SwiftUI
import UIKit

// MARK: - Profile Switch / Action Set Floating Banner

struct ProfileSwitchToastBanner: View {
	@ObservedObject var store = VirtualGamepadStore.shared
	@ObservedObject var settings = SettingsStore.shared

	private var accentCyan: Color {
		settings.appAccent.color
	}

	var body: some View {
		if let msg = store.activeSwitchBanner {
			VStack {
				HStack(spacing: 6) {
					Image(systemName: "gamecontroller.fill")
						.font(.system(size: 12, weight: .bold))
						.foregroundColor(accentCyan)
					Text(msg)
						.font(.system(size: 13, weight: .bold))
						.foregroundColor(.white)
				}
				.padding(.horizontal, 14)
				.padding(.vertical, 7)
				.background(Color.black.opacity(0.82))
				.overlay(
					Capsule().stroke(accentCyan.opacity(0.65), lineWidth: 1.2)
				)
				.clipShape(Capsule())
				.padding(.top, 14)
				Spacer()
			}
			.allowsHitTesting(false)
			.transition(.opacity)
			.animation(.easeInOut(duration: 0.18), value: store.activeSwitchBanner)
		}
	}
}

// MARK: - Compact Draggable Gaming Stats Badge (Ping ms • FPS • Battery)

struct MiniGamingStatsBadge: View {
	@ObservedObject var telemetry = StreamTelemetry.shared
	@ObservedObject var store = VirtualGamepadStore.shared
	@ObservedObject var settings = SettingsStore.shared
	@ObservedObject var optimizer = ConnectionOptimizer.shared
	@State private var dragOffset: CGSize = .zero
	@State private var batteryPct: Int = 100

	private let batteryTimer = Timer.publish(every: 20, on: .main, in: .common).autoconnect()

	private var pingColor: Color {
		if telemetry.networkMs <= 0 { return .white.opacity(0.7) }
		if telemetry.networkMs < 32 { return .green }
		if telemetry.networkMs < 68 { return .yellow }
		return .red
	}

	var body: some View {
		if !settings.hideAllStats && store.globalSettings.showMiniStatsBadge && !store.isEditing {
			GeometryReader { geo in
				let px = CGFloat(store.globalSettings.miniStatsX) * geo.size.width + dragOffset.width
				let py = CGFloat(store.globalSettings.miniStatsY) * geo.size.height + dragOffset.height

				HStack(spacing: 7) {
					HStack(spacing: 3) {
						Circle()
							.fill(pingColor)
							.frame(width: 6, height: 6)
						Text("\(Int(round(telemetry.networkMs)))ms")
							.foregroundColor(pingColor)
					}
					Text("•").foregroundColor(.white.opacity(0.35))
					Text("\(telemetry.drawFps)fps")
						.foregroundColor(.white.opacity(0.92))
					if optimizer.packetLossPercent >= 1.0 {
						Text("•").foregroundColor(.white.opacity(0.35))
						Text(String(format: "%.0f%%", optimizer.packetLossPercent))
							.foregroundColor(optimizer.packetLossPercent >= 3.0 ? .red : .yellow)
					}
					Text("•").foregroundColor(.white.opacity(0.35))
					HStack(spacing: 2) {
						Image(systemName: batteryPct <= 20 ? "battery.25" : "battery.100")
							.font(.system(size: 9))
							.foregroundColor(batteryPct <= 20 ? .red : .white.opacity(0.8))
						Text("\(batteryPct)%")
							.foregroundColor(.white.opacity(0.85))
					}
				}
				.font(.system(size: 10, weight: .bold, design: .monospaced))
				.padding(.horizontal, 9)
				.padding(.vertical, 4)
				.background(Color.black.opacity(0.58))
				.overlay(Capsule().stroke(Color.white.opacity(0.18), lineWidth: 0.8))
				.clipShape(Capsule())
				.position(
					x: max(75, min(geo.size.width - 75, px)),
					y: max(18, min(geo.size.height - 18, py))
				)
				.gesture(
					DragGesture()
						.onChanged { val in dragOffset = val.translation }
						.onEnded { val in
							guard geo.size.width > 0, geo.size.height > 0 else { return }
							let nx = Double((CGFloat(store.globalSettings.miniStatsX) * geo.size.width + val.translation.width) / geo.size.width)
							let ny = Double((CGFloat(store.globalSettings.miniStatsY) * geo.size.height + val.translation.height) / geo.size.height)
							store.globalSettings.miniStatsX = max(0.08, min(0.92, nx))
							store.globalSettings.miniStatsY = max(0.03, min(0.95, ny))
							dragOffset = .zero
						}
				)
				.onAppear { updateBattery() }
				.onReceive(batteryTimer) { _ in updateBattery() }
			}
		}
	}

	private func updateBattery() {
		UIDevice.current.isBatteryMonitoringEnabled = true
		let lvl = UIDevice.current.batteryLevel
		if lvl >= 0 {
			batteryPct = Int(round(lvl * 100))
		}
	}
}

// MARK: - Live Gyroscope Visual Indicator

struct LiveGyroMeterView: View {
	@ObservedObject var motion = VirtualGamepadMotionManager.shared
	@ObservedObject var settings = SettingsStore.shared
	let active: Bool

	private var accentCyan: Color {
		settings.appAccent.color
	}

	var body: some View {
		ZStack {
			Circle()
				.fill(Color.white.opacity(0.08))
				.overlay(Circle().stroke(active ? accentCyan.opacity(0.8) : Color.white.opacity(0.25), lineWidth: 1.5))

			// Crosshair lines
			Rectangle().fill(Color.white.opacity(0.18)).frame(width: 1)
			Rectangle().fill(Color.white.opacity(0.18)).frame(height: 1)

			// Live tilt dot
			Circle()
				.fill(active && motion.isGateCurrentlyActive ? accentCyan : Color.gray)
				.frame(width: 8, height: 8)
				.offset(x: CGFloat(motion.liveX) * 14, y: CGFloat(motion.liveY) * 14)
		}
		.frame(width: 36, height: 36)
	}
}

// MARK: - Quick Live-Tuning Mini-Panel (Float at top while playing!)

struct QuickTunePanel: View {
	@ObservedObject var store = VirtualGamepadStore.shared
	@ObservedObject var motion = VirtualGamepadMotionManager.shared
	@ObservedObject var settings = SettingsStore.shared
	@Binding var isPresented: Bool
	let onOpenEditLayout: () -> Void
	let onOpenAllOptions: () -> Void

	private var accentCyan: Color {
		settings.appAccent.color
	}

	var body: some View {
		VStack {
			VStack(spacing: 8) {
				// Header row: Single 1-Stop Gamepad Hub (ON/OFF + Profile + Edit + All Options + Close)
				HStack(spacing: 7) {
					Button(action: {
						store.isVisible.toggle()
						UIImpactFeedbackGenerator(style: .medium).impactOccurred()
					}) {
						HStack(spacing: 4) {
							Image(systemName: store.isVisible ? "gamecontroller.fill" : "gamecontroller")
								.font(.system(size: 12, weight: .bold))
							Text(store.isVisible ? "ON" : "OFF")
								.font(.system(size: 11, weight: .bold))
						}
						.foregroundColor(store.isVisible ? .black : .white)
						.padding(.horizontal, 9)
						.padding(.vertical, 5)
						.background(store.isVisible ? Color.green : Color.red.opacity(0.65))
						.cornerRadius(7)
					}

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
					} label: {
						HStack(spacing: 4) {
							Text(store.activeProfile.name)
								.font(.system(size: 12, weight: .semibold))
								.lineLimit(1)
							Image(systemName: "chevron.down")
								.font(.system(size: 9, weight: .bold))
						}
						.foregroundColor(.white.opacity(0.94))
						.padding(.horizontal, 9)
						.padding(.vertical, 5)
						.background(Color.white.opacity(0.15))
						.cornerRadius(7)
					}

					Spacer(minLength: 4)

					Button(action: {
						isPresented = false
						onOpenEditLayout()
					}) {
						Text(L("gp.editLayoutBtn"))
							.font(.system(size: 11, weight: .semibold))
							.foregroundColor(.white)
							.padding(.horizontal, 9)
							.padding(.vertical, 5)
							.background(accentCyan.opacity(0.35))
							.cornerRadius(7)
					}

					Button(action: {
						store.onRequestPanicRelease?()
						store.showBanner(L("gp.panicDone"), duration: 1.0)
						UIImpactFeedbackGenerator(style: .medium).impactOccurred()
					}) {
						Image(systemName: "arrow.counterclockwise.circle.fill")
							.font(.system(size: 14, weight: .bold))
							.foregroundColor(.orange)
							.padding(.horizontal, 6)
							.padding(.vertical, 4)
							.background(Color.orange.opacity(0.18))
							.cornerRadius(7)
					}

					Button(action: {
						onOpenAllOptions()
					}) {
						Text(L("gp.optionsBtn"))
							.font(.system(size: 11, weight: .semibold))
							.foregroundColor(.white)
							.padding(.horizontal, 9)
							.padding(.vertical, 5)
							.background(Color.white.opacity(0.15))
							.cornerRadius(7)
					}

					Button(action: { isPresented = false }) {
						Image(systemName: "xmark.circle.fill")
							.font(.system(size: 18))
							.foregroundColor(.white.opacity(0.75))
					}
				}

				// Row 1: Touch Aim Mode 1-Tap Switcher
				HStack(spacing: 6) {
					Text(L("gp.aimMode"))
						.font(.system(size: 11, weight: .semibold))
						.foregroundColor(.white.opacity(0.75))
						.frame(width: 66, alignment: .leading)

					aimModePill("Stick Pro", mode: .rightStickAim)
					aimModePill("Mouse 1:1", mode: .directMouseLook)
					aimModePill("Cursor", mode: .passThroughMouse)
				}

				// Row 2: Touch Aim Sensitivity + Smoothing
				if store.activeProfile.emptyTouchMode == .rightStickAim || store.activeProfile.emptyTouchMode == .directMouseLook {
					HStack(spacing: 12) {
						HStack(spacing: 5) {
							Text(L("gp.aimSens"))
								.font(.system(size: 11, weight: .medium))
								.foregroundColor(.white.opacity(0.75))
							Slider(
								value: Binding(
									get: { store.activeProfile.emptyTouchAim.sensitivityX },
									set: { val in
										var p = store.activeProfile
										let ratio = p.emptyTouchAim.sensitivityX > 0.01 ? (p.emptyTouchAim.sensitivityY / p.emptyTouchAim.sensitivityX) : 0.85
										p.emptyTouchAim.sensitivityX = val
										p.emptyTouchAim.sensitivityY = max(0.4, min(8.0, val * ratio))
										// Also sync any trackpad controls in this profile for immediate feel
										for i in p.controls.indices where p.controls[i].kind == .trackpad {
											p.controls[i].trackpadSensitivityX = val
											p.controls[i].trackpadSensitivityY = p.emptyTouchAim.sensitivityY
										}
										store.activeProfile = p
									}
								),
								in: 0.4...8.0
							)
							.accentColor(accentCyan)
							Text(String(format: "%.1fx", store.activeProfile.emptyTouchAim.sensitivityX))
								.font(.system(size: 11, weight: .bold))
								.foregroundColor(.white)
								.frame(width: 34, alignment: .trailing)
						}

						HStack(spacing: 5) {
							Text(L("gp.aimSmooth"))
								.font(.system(size: 11, weight: .medium))
								.foregroundColor(.white.opacity(0.75))
							Slider(
								value: Binding(
									get: { store.activeProfile.emptyTouchAim.smoothing },
									set: { val in
										var p = store.activeProfile
										p.emptyTouchAim.smoothing = val
										for i in p.controls.indices where p.controls[i].kind == .trackpad {
											p.controls[i].trackpadSmoothing = val
										}
										store.activeProfile = p
									}
								),
								in: 0.0...1.0
							)
							.accentColor(accentCyan)
							Text("\(Int(round(store.activeProfile.emptyTouchAim.smoothing * 100)))%")
								.font(.system(size: 11, weight: .bold))
								.foregroundColor(.white)
								.frame(width: 34, alignment: .trailing)
						}
					}
				}

				// Row 3: Gyroscope Toggle + Live Sens + Recenter + Live Tilt Meter + Opacity
				HStack(spacing: 8) {
					Button(action: {
						var p = store.activeProfile
						p.gyro.enabled.toggle()
						store.activeProfile = p
					}) {
						HStack(spacing: 4) {
							Image(systemName: "gyroscope")
								.font(.system(size: 11))
							Text(store.activeProfile.gyro.enabled ? L("gp.gyroOn") : L("gp.gyro"))
								.font(.system(size: 11, weight: .bold))
						}
						.foregroundColor(store.activeProfile.gyro.enabled ? .black : .white)
						.padding(.horizontal, 9)
						.padding(.vertical, 5)
						.background(store.activeProfile.gyro.enabled ? accentCyan : Color.white.opacity(0.15))
						.cornerRadius(7)
					}

					if store.activeProfile.gyro.enabled {
						LiveGyroMeterView(active: true)

						Slider(
							value: Binding(
								get: { store.activeProfile.gyro.sensitivityX },
								set: { val in
									var p = store.activeProfile
									p.gyro.sensitivityX = val
									p.gyro.sensitivityY = max(0.3, val * 0.9)
									store.activeProfile = p
								}
							),
							in: 0.4...6.0
						)
						.accentColor(accentCyan)

						Text(String(format: "%.1fx", store.activeProfile.gyro.sensitivityX))
							.font(.system(size: 11, weight: .bold))
							.foregroundColor(.white)
							.frame(width: 32, alignment: .trailing)

						Button(action: {
							motion.recenterSteering()
							UIImpactFeedbackGenerator(style: .light).impactOccurred()
						}) {
							Text(L("gp.recenter"))
								.font(.system(size: 10, weight: .semibold))
								.foregroundColor(.white)
								.padding(.horizontal, 7)
								.padding(.vertical, 4)
								.background(Color.white.opacity(0.16))
								.cornerRadius(6)
						}
					} else {
						HStack(spacing: 5) {
							Text(L("gp.opacity"))
								.font(.system(size: 11, weight: .medium))
								.foregroundColor(.white.opacity(0.75))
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
							.accentColor(accentCyan)
							Text("\(Int(round(store.activeProfile.globalOpacity * 100)))%")
								.font(.system(size: 11, weight: .bold))
								.foregroundColor(.white)
								.frame(width: 36, alignment: .trailing)
						}
					}
				}

				// Row 4: Master Layout Scale (70% - 130%) for instant resize of all controls at once!
				HStack(spacing: 6) {
					Text(L("gp.masterScale"))
						.font(.system(size: 11, weight: .medium))
						.foregroundColor(.white.opacity(0.75))
					Slider(
						value: Binding(
							get: { store.activeProfile.masterScale },
							set: { val in
								var p = store.activeProfile
								p.masterScale = val
								store.activeProfile = p
							}
						),
						in: 0.70...1.30
					)
					.accentColor(accentCyan)
					Text("\(Int(round(store.activeProfile.masterScale * 100)))%")
						.font(.system(size: 11, weight: .bold))
						.foregroundColor(.white)
						.frame(width: 36, alignment: .trailing)
					if abs(store.activeProfile.masterScale - 1.0) > 0.02 {
						Button("100%") {
							var p = store.activeProfile
							p.masterScale = 1.0
							store.activeProfile = p
						}
						.font(.system(size: 10, weight: .bold))
						.foregroundColor(.black)
						.padding(.horizontal, 6)
						.padding(.vertical, 3)
						.background(accentCyan)
						.cornerRadius(5)
					}
				}
			}
			.padding(.horizontal, 12)
			.padding(.vertical, 9)
			.frame(maxWidth: 600)
			.background(Color.black.opacity(0.86))
			.overlay(
				RoundedRectangle(cornerRadius: 14)
					.stroke(accentCyan.opacity(0.45), lineWidth: 1)
			)
			.cornerRadius(14)
			.padding(.top, 8)
			.padding(.horizontal, 12)

			Spacer()
		}
	}

	private func aimModePill(_ title: String, mode: VirtualEmptyTouchMode) -> some View {
		let selected = store.activeProfile.emptyTouchMode == mode
		return Button(action: {
			var p = store.activeProfile
			p.emptyTouchMode = mode
			if mode == .rightStickAim || mode == .directMouseLook {
				let tpMode: VirtualTrackpadMode = (mode == .directMouseLook) ? .mouse : .rightStick
				for i in p.controls.indices where p.controls[i].kind == .trackpad {
					p.controls[i].trackpadMode = tpMode
				}
			}
			store.activeProfile = p
		}) {
			Text(title)
				.font(.system(size: 11, weight: .semibold))
				.foregroundColor(selected ? .black : .white)
				.frame(maxWidth: .infinity)
				.padding(.vertical, 5)
				.background(selected ? accentCyan : Color.white.opacity(0.13))
				.cornerRadius(7)
		}
	}
}

// MARK: - Voice Dictation & Multilingual Text Bar (Native UITextField for 100% reliable iOS Dictation!)

struct VoiceDictationBar: View {
	@ObservedObject var settings = SettingsStore.shared
	@Binding var isPresented: Bool
	@State private var inputText: String = ""
	@State private var keepOpen: Bool = false
	@State private var pasteFeedback: Bool = false

	private var accentCyan: Color {
		settings.appAccent.color
	}

	var body: some View {
		VStack {
			VStack(spacing: 8) {
				HStack(spacing: 6) {
					Image(systemName: "mic.fill")
						.foregroundColor(accentCyan)
					Text(L("dictate.title"))
						.font(.system(size: 13, weight: .bold))
						.foregroundColor(.white)
						.lineLimit(1)

					Spacer(minLength: 4)

					Button(action: {
						if SmartTextDispatcher.pastePhoneClipboard() {
							pasteFeedback = true
							UIImpactFeedbackGenerator(style: .light).impactOccurred()
							DispatchQueue.main.asyncAfter(deadline: .now() + 1.1) { pasteFeedback = false }
						}
					}) {
						HStack(spacing: 3) {
							Image(systemName: pasteFeedback ? "checkmark" : "doc.on.clipboard")
								.font(.system(size: 11, weight: .semibold))
							Text(L("dictate.paste"))
								.font(.system(size: 11, weight: .semibold))
						}
						.foregroundColor(pasteFeedback ? .black : .white)
						.padding(.horizontal, 8)
						.padding(.vertical, 5)
						.background(pasteFeedback ? Color.green : Color.white.opacity(0.16))
						.cornerRadius(7)
					}

					Button(action: {
						keepOpen.toggle()
						UIImpactFeedbackGenerator(style: .light).impactOccurred()
					}) {
						Image(systemName: keepOpen ? "pin.fill" : "pin")
							.font(.system(size: 11, weight: .bold))
							.foregroundColor(keepOpen ? .black : .white.opacity(0.85))
							.padding(.horizontal, 7)
							.padding(.vertical, 5)
							.background(keepOpen ? accentCyan : Color.white.opacity(0.14))
							.cornerRadius(7)
					}

					Button(action: {
						settings.hostLayoutShortcut.sendToHost()
						UIImpactFeedbackGenerator(style: .light).impactOccurred()
					}) {
						HStack(spacing: 3) {
							Text("🌐")
							Text(settings.hostLayoutShortcut.displayName)
								.font(.system(size: 10, weight: .semibold))
						}
						.foregroundColor(.white)
						.padding(.horizontal, 8)
						.padding(.vertical, 5)
						.background(Color.white.opacity(0.16))
						.cornerRadius(7)
					}

					Button(action: { isPresented = false }) {
						Image(systemName: "xmark.circle.fill")
							.font(.system(size: 18))
							.foregroundColor(.white.opacity(0.75))
					}
				}

				HStack(spacing: 8) {
					AutoFocusTextField(text: $inputText, placeholder: L("dictate.placeholder"), accentColor: settings.appAccent.uiColor, onSubmit: {
						sendAndClose(pressEnter: true)
					})
					.frame(height: 38)
					.padding(.horizontal, 10)
					.background(Color.white.opacity(0.12))
					.cornerRadius(8)

					Button(action: { sendAndClose(pressEnter: false) }) {
						Text(L("dictate.send"))
							.font(.system(size: 12, weight: .bold))
							.foregroundColor(.black)
							.padding(.horizontal, 12)
							.padding(.vertical, 9)
							.background(inputText.isEmpty ? Color.gray : accentCyan)
							.cornerRadius(8)
					}
					.disabled(inputText.isEmpty)

					Button(action: { sendAndClose(pressEnter: true) }) {
						Text("↵")
							.font(.system(size: 14, weight: .bold))
							.foregroundColor(.black)
							.padding(.horizontal, 12)
							.padding(.vertical, 8)
							.background(inputText.isEmpty ? Color.gray : Color.green)
							.cornerRadius(8)
					}
					.disabled(inputText.isEmpty)
				}
			}
			.padding(12)
			.frame(maxWidth: 620)
			.background(Color.black.opacity(0.88))
			.overlay(
				RoundedRectangle(cornerRadius: 14)
					.stroke(accentCyan.opacity(0.55), lineWidth: 1)
			)
			.cornerRadius(14)
			.padding(.top, 10)
			.padding(.horizontal, 14)

			Spacer()
		}
	}

	private func sendAndClose(pressEnter: Bool) {
		let text = inputText
		guard !text.isEmpty else { return }
		SmartTextDispatcher.sendText(text, pressEnterAfter: pressEnter)
		inputText = ""
		if !keepOpen {
			isPresented = false
		}
	}
}

private struct AutoFocusTextField: UIViewRepresentable {
	@Binding var text: String
	let placeholder: String
	let accentColor: UIColor
	let onSubmit: () -> Void

	func makeUIView(context: Context) -> UITextField {
		let tf = UITextField()
		tf.delegate = context.coordinator
		tf.textColor = .white
		tf.tintColor = accentColor
		tf.keyboardType = .default
		tf.returnKeyType = .send
		tf.autocorrectionType = .default
		tf.attributedPlaceholder = NSAttributedString(
			string: placeholder,
			attributes: [.foregroundColor: UIColor.white.withAlphaComponent(0.45)]
		)
		tf.addTarget(context.coordinator, action: #selector(Coordinator.textChanged(_:)), for: .editingChanged)
		DispatchQueue.main.asyncAfter(deadline: .now() + 0.08) {
			tf.becomeFirstResponder()
		}
		return tf
	}

	func updateUIView(_ uiView: UITextField, context: Context) {
		uiView.tintColor = accentColor
		if uiView.text != text {
			uiView.text = text
		}
	}

	func makeCoordinator() -> Coordinator {
		Coordinator(self)
	}

	final class Coordinator: NSObject, UITextFieldDelegate {
		let parent: AutoFocusTextField
		init(_ parent: AutoFocusTextField) { self.parent = parent }

		@objc func textChanged(_ sender: UITextField) {
			parent.text = sender.text ?? ""
		}

		func textFieldShouldReturn(_ textField: UITextField) -> Bool {
			parent.onSubmit()
			return true
		}
	}
}
