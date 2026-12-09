import SwiftUI
import UIKit

// MARK: - Live Gyroscope Visual Indicator

struct LiveGyroMeterView: View {
	@ObservedObject var motion = VirtualGamepadMotionManager.shared
	let active: Bool

	private var accentCyan: Color {
		Color(red: 0.20, green: 0.78, blue: 1.0)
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
		Color(red: 0.20, green: 0.78, blue: 1.0)
	}

	var body: some View {
		VStack {
			VStack(spacing: 8) {
				// Header row
				HStack(spacing: 8) {
					Image(systemName: "slider.horizontal.3")
						.foregroundColor(accentCyan)
						.font(.system(size: 13, weight: .bold))
					Text(L("gp.quickTuneTitle"))
						.font(.system(size: 13, weight: .bold))
						.foregroundColor(.white)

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
						HStack(spacing: 3) {
							Text(store.activeProfile.name)
								.font(.system(size: 11, weight: .semibold))
								.lineLimit(1)
							Image(systemName: "chevron.down")
								.font(.system(size: 9))
						}
						.foregroundColor(.white.opacity(0.9))
						.padding(.horizontal, 8)
						.padding(.vertical, 4)
						.background(Color.white.opacity(0.14))
						.cornerRadius(6)
					}

					Spacer()

					Button(action: {
						isPresented = false
						onOpenEditLayout()
					}) {
						Text(L("gp.editLayoutBtn"))
							.font(.system(size: 11, weight: .semibold))
							.foregroundColor(.white)
							.padding(.horizontal, 8)
							.padding(.vertical, 4)
							.background(accentCyan.opacity(0.32))
							.cornerRadius(6)
					}

					Button(action: {
						onOpenAllOptions()
					}) {
						Text(L("gp.optionsBtn"))
							.font(.system(size: 11, weight: .semibold))
							.foregroundColor(.white)
							.padding(.horizontal, 8)
							.padding(.vertical, 4)
							.background(Color.white.opacity(0.14))
							.cornerRadius(6)
					}

					Button(action: { isPresented = false }) {
						Image(systemName: "xmark.circle.fill")
							.font(.system(size: 17))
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
			}
			.padding(.horizontal, 12)
			.padding(.vertical, 9)
			.frame(maxWidth: 560)
			.background(Color.black.opacity(0.84))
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

	private var accentCyan: Color {
		Color(red: 0.20, green: 0.78, blue: 1.0)
	}

	var body: some View {
		VStack {
			VStack(spacing: 8) {
				HStack(spacing: 8) {
					Image(systemName: "mic.fill")
						.foregroundColor(accentCyan)
					Text(L("dictate.title"))
						.font(.system(size: 13, weight: .bold))
						.foregroundColor(.white)

					Spacer()

					Button(action: {
						settings.hostLayoutShortcut.sendToHost()
						UIImpactFeedbackGenerator(style: .light).impactOccurred()
					}) {
						HStack(spacing: 4) {
							Text("🌐")
							Text("\(L("dictate.switchLang")) (\(settings.hostLayoutShortcut.displayName))")
								.font(.system(size: 11, weight: .semibold))
						}
						.foregroundColor(.white)
						.padding(.horizontal, 9)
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
					AutoFocusTextField(text: $inputText, placeholder: L("dictate.placeholder"), onSubmit: {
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
			.frame(maxWidth: 580)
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
		isPresented = false
	}
}

private struct AutoFocusTextField: UIViewRepresentable {
	@Binding var text: String
	let placeholder: String
	let onSubmit: () -> Void

	func makeUIView(context: Context) -> UITextField {
		let tf = UITextField()
		tf.delegate = context.coordinator
		tf.textColor = .white
		tf.tintColor = UIColor(red: 0.20, green: 0.78, blue: 1.0, alpha: 1.0)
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
