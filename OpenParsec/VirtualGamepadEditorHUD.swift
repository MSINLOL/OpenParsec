import SwiftUI
import UIKit

private enum GamepadEditorSheet: Identifiable {
	case add
	case options
	case tune(UUID)

	var id: String {
		switch self {
		case .add: return "add"
		case .options: return "options"
		case .tune(let uuid): return "tune_\(uuid.uuidString)"
		}
	}
}

struct VirtualGamepadEditorHUD: View {
	@ObservedObject var store = VirtualGamepadStore.shared
	@ObservedObject var settings = SettingsStore.shared

	@State private var activeSheet: GamepadEditorSheet? = nil

	private var accentCyan: Color {
		settings.appAccent.color
	}

	private var accentAmber: Color {
		Color(red: 1.0, green: 0.62, blue: 0.04)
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
		.sheet(item: $activeSheet) { sheet in
			switch sheet {
			case .add:
				AddVirtualControlSheet(isPresented: Binding(get: { activeSheet != nil }, set: { if !$0 { activeSheet = nil } }))
			case .options:
				GamepadProfileOptionsSheet(isPresented: Binding(get: { activeSheet != nil }, set: { if !$0 { activeSheet = nil } }))
			case .tune(let selectedId):
				ControlPrecisionInspectorSheet(controlId: selectedId, isPresented: Binding(get: { activeSheet != nil }, set: { if !$0 { activeSheet = nil } }))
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
				Button(action: { activeSheet = .options }) {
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

			Button(action: { store.undo() }) {
				Image(systemName: "arrow.uturn.backward")
					.font(.system(size: 12, weight: .bold))
					.foregroundColor(store.canUndo ? .white : .white.opacity(0.30))
					.padding(.horizontal, 8)
					.padding(.vertical, 7)
					.background(Color.white.opacity(0.12))
					.cornerRadius(8)
			}
			.disabled(!store.canUndo)

			Button(action: { store.redo() }) {
				Image(systemName: "arrow.uturn.forward")
					.font(.system(size: 12, weight: .bold))
					.foregroundColor(store.canRedo ? .white : .white.opacity(0.30))
					.padding(.horizontal, 8)
					.padding(.vertical, 7)
					.background(Color.white.opacity(0.12))
					.cornerRadius(8)
			}
			.disabled(!store.canRedo)

			Button(action: { activeSheet = .add }) {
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

			Button(action: { activeSheet = .options }) {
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
		let locked = item.isPositionLocked
		return VStack(spacing: 7) {
			// Row 1: Control Name + Coordinates + Action Buttons
			HStack(spacing: 6) {
				HStack(spacing: 5) {
					if locked {
						Image(systemName: "lock.fill")
							.font(.system(size: 11, weight: .bold))
							.foregroundColor(accentAmber)
					}
					Text(itemTitle(item))
						.font(.system(size: 13, weight: .bold))
						.foregroundColor(locked ? accentAmber : accentCyan)
						.lineLimit(1)

					Text("X:\(Int(round(item.x * 100)))% Y:\(Int(round(item.y * 100)))%\(abs(item.rotationDegrees) >= 1 ? " • \(Int(round(item.rotationDegrees)))°" : "")")
						.font(.system(size: 10, weight: .semibold, design: .monospaced))
						.foregroundColor(.white.opacity(0.68))
						.lineLimit(1)
				}

				Spacer(minLength: 4)

				Button(action: {
					if let id = store.selectedControlId {
						activeSheet = .tune(id)
					}
				}) {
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
					store.togglePositionLock(id: item.id)
					UIImpactFeedbackGenerator(style: .light).impactOccurred()
				}) {
					Image(systemName: locked ? "lock.fill" : "lock.open")
						.font(.system(size: 12, weight: .semibold))
						.foregroundColor(locked ? .black : .white)
						.padding(.horizontal, 8)
						.padding(.vertical, 5)
						.background(locked ? accentAmber : Color.white.opacity(0.16))
						.cornerRadius(6)
				}

				Button(action: {
					guard !locked else { return }
					store.mirrorControlX(id: item.id)
				}) {
					Image(systemName: "arrow.left.and.right.righttriangle.left.righttriangle.right")
						.font(.system(size: 11))
						.foregroundColor(locked ? .white.opacity(0.32) : .white)
						.padding(.horizontal, 7)
						.padding(.vertical, 5)
						.background(Color.white.opacity(0.16))
						.cornerRadius(6)
				}
				.disabled(locked)

				Button(action: {
					if store.copiedStyle != nil {
						store.pasteStyle(to: item.id)
					} else {
						store.copyStyle(from: item.id)
					}
				}) {
					Image(systemName: store.copiedStyle != nil ? "paintbrush.fill" : "eyedropper")
						.font(.system(size: 11))
						.foregroundColor(store.copiedStyle != nil ? .black : .white)
						.padding(.horizontal, 7)
						.padding(.vertical, 5)
						.background(store.copiedStyle != nil ? Color.yellow : Color.white.opacity(0.16))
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
					guard !locked else { return }
					store.deleteControl(id: item.id)
				}) {
					Image(systemName: "trash.fill")
						.font(.system(size: 12))
						.foregroundColor(locked ? .white.opacity(0.35) : .white)
						.padding(.horizontal, 8)
						.padding(.vertical, 5)
						.background(locked ? Color.red.opacity(0.28) : Color.red.opacity(0.85))
						.cornerRadius(6)
				}
				.disabled(locked)
			}

			// Row 2: Micro-Nudge D-Pad (1%) + Size + Alpha
			HStack(spacing: 10) {
				HStack(spacing: 3) {
					nudgeButton("chevron.left", locked: locked) { store.nudgeControl(id: item.id, dx: -0.01, dy: 0) }
					nudgeButton("chevron.up", locked: locked) { store.nudgeControl(id: item.id, dx: 0, dy: -0.01) }
					nudgeButton("chevron.down", locked: locked) { store.nudgeControl(id: item.id, dx: 0, dy: 0.01) }
					nudgeButton("chevron.right", locked: locked) { store.nudgeControl(id: item.id, dx: 0.01, dy: 0) }
				}

				HStack(spacing: 5) {
					Text(L("gp.size"))
						.font(.system(size: 11, weight: .medium))
						.foregroundColor(locked ? .white.opacity(0.40) : .white.opacity(0.78))
					Slider(
						value: Binding(
							get: { item.scale },
							set: { val in
								guard !locked else { return }
								var updated = item
								updated.scale = val
								store.updateControl(updated)
							}
						),
						in: 0.50...2.2
					)
					.accentColor(locked ? .gray : accentCyan)
					.disabled(locked)
					Text("\(Int(round(item.scale * 100)))%")
						.font(.system(size: 11, weight: .semibold))
						.foregroundColor(locked ? .white.opacity(0.45) : .white)
						.frame(width: 36, alignment: .trailing)
				}

				HStack(spacing: 5) {
					Text(L("gp.alpha"))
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
		.frame(maxWidth: 660)
		.background(Color.black.opacity(0.88))
		.overlay(
			RoundedRectangle(cornerRadius: 12)
				.stroke(locked ? accentAmber.opacity(0.72) : accentCyan.opacity(0.50), lineWidth: 1.2)
		)
		.cornerRadius(12)
	}

	private func nudgeButton(_ symbol: String, locked: Bool, action: @escaping () -> Void) -> some View {
		Button(action: {
			guard !locked else { return }
			action()
			UIImpactFeedbackGenerator(style: .light).impactOccurred()
		}) {
			Image(systemName: symbol)
				.font(.system(size: 11, weight: .bold))
				.foregroundColor(locked ? .white.opacity(0.28) : .white)
				.frame(width: 26, height: 26)
				.background(Color.white.opacity(locked ? 0.06 : 0.16))
				.cornerRadius(6)
		}
		.disabled(locked)
	}

	private func itemTitle(_ item: VirtualControlItem) -> String {
		switch item.kind {
		case .button: return "\(item.label) (\(item.action?.displayName ?? "Button"))"
		case .thumbstick(let mode): return mode.displayName
		case .dpad(let mode): return mode.displayName
		case .trackpad: return item.trackpadMode.displayName
		case .radialMenu:
			return item.radialAlwaysOpen ? "Ring Pad (\(item.radialSlices.count))" : "Radial Wheel (\(item.radialSlices.count))"
		}
	}
}

// MARK: - Live Visual Control Preview (Exact CoreGraphics Shape, Rotation, Colors & Icon)

private struct LiveControlPreviewView: UIViewRepresentable {
	let item: VirtualControlItem
	let theme: VirtualGamepadTheme

	func makeUIView(context: Context) -> LiveControlPreviewCanvas {
		let v = LiveControlPreviewCanvas()
		v.backgroundColor = .clear
		v.isOpaque = false
		return v
	}

	func updateUIView(_ uiView: LiveControlPreviewCanvas, context: Context) {
		uiView.item = item
		uiView.theme = theme
		uiView.setNeedsDisplay()
	}
}

private final class LiveControlPreviewCanvas: UIView {
	var item: VirtualControlItem?
	var theme: VirtualGamepadTheme = .glassPro

	override func draw(_ rect: CGRect) {
		guard let ctx = UIGraphicsGetCurrentContext(), let item = item else { return }

		// Subtle dark grid canvas
		let bgPath = UIBezierPath(roundedRect: rect.insetBy(dx: 0.5, dy: 0.5), cornerRadius: 12)
		ctx.saveGState()
		ctx.addPath(bgPath.cgPath)
		ctx.clip()

		ctx.setFillColor(UIColor(red: 0.08, green: 0.09, blue: 0.12, alpha: 1.0).cgColor)
		ctx.fill(rect)

		ctx.setStrokeColor(UIColor.white.withAlphaComponent(0.06).cgColor)
		ctx.setLineWidth(1)
		let step: CGFloat = 14
		var x = step
		while x < rect.width {
			ctx.move(to: CGPoint(x: x, y: 0)); ctx.addLine(to: CGPoint(x: x, y: rect.height)); x += step
		}
		var y = step
		while y < rect.height {
			ctx.move(to: CGPoint(x: 0, y: y)); ctx.addLine(to: CGPoint(x: rect.width, y: y)); y += step
		}
		ctx.strokePath()

		// Render control centered & scaled to fit nicely inside preview
		let baseW = item.baseSize.width * CGFloat(max(0.45, min(2.4, item.widthScale)))
		let baseH = item.baseSize.height * CGFloat(max(0.45, min(2.4, item.heightScale)))
		let maxW = rect.width * 0.70
		let maxH = rect.height * 0.72
		let fitScale = min(1.05, min(maxW / max(1, baseW), maxH / max(1, baseH)))
		let w = max(24, baseW * fitScale)
		let h = max(24, baseH * fitScale)
		let drawRect = CGRect(x: rect.midX - w / 2, y: rect.midY - h / 2, width: w, height: h)

		ctx.saveGState()
		ctx.setAlpha(CGFloat(max(0.25, min(1.0, item.opacity))))

		if abs(item.rotationDegrees) > 0.1 {
			let c = CGPoint(x: drawRect.midX, y: drawRect.midY)
			ctx.translateBy(x: c.x, y: c.y)
			ctx.rotate(by: CGFloat(item.rotationDegrees * Double.pi / 180.0))
			ctx.translateBy(x: -c.x, y: -c.y)
		}

		let accent = UIColor.fromHex(item.accentHex) ?? UIColor.white
		let customFill = UIColor.fromHex(item.fillHex)
		let customBorder = UIColor.fromHex(item.borderHex)
		let customText = UIColor.fromHex(item.textHex)

		switch item.kind {
		case .button:
			let path = VirtualButtonGeometry.bezierPath(shape: item.shape, in: drawRect, cornerRadiusOverride: item.cornerRadiusOverride)
			if item.shape == .ring {
				ctx.setFillColor(UIColor.black.withAlphaComponent(0.24).cgColor)
				ctx.addPath(path.cgPath); ctx.fillPath()
				ctx.setStrokeColor((customBorder ?? accent).withAlphaComponent(0.92).cgColor)
				ctx.setLineWidth(CGFloat(max(3.0, item.borderWidth * 2.0)))
				ctx.addPath(path.cgPath); ctx.strokePath()
			} else {
				ctx.saveGState()
				ctx.addPath(path.cgPath); ctx.clip()
				let fillCol: UIColor
				if let cf = customFill { fillCol = cf.withAlphaComponent(0.78) }
				else if theme == .outline { fillCol = UIColor.black.withAlphaComponent(0.18) }
				else { fillCol = UIColor(red: 0.08, green: 0.09, blue: 0.13, alpha: 0.80) }
				ctx.setFillColor(fillCol.cgColor); ctx.fill(drawRect)
				if customFill == nil && item.accentHex != nil && theme == .glassPro {
					ctx.setFillColor(accent.withAlphaComponent(0.16).cgColor); ctx.fill(drawRect)
				}
				if theme == .glassPro {
					ctx.setFillColor(UIColor.white.withAlphaComponent(0.10).cgColor)
					ctx.fill(CGRect(x: drawRect.minX, y: drawRect.minY, width: drawRect.width, height: drawRect.height * 0.42))
				}
				ctx.restoreGState()

				let bColor = customBorder ?? (item.accentHex != nil ? accent : UIColor.white).withAlphaComponent(0.82)
				ctx.setStrokeColor(bColor.cgColor)
				ctx.setLineWidth(CGFloat(max(0.5, min(4.5, item.borderWidth))))
				ctx.addPath(path.cgPath); ctx.strokePath()
			}

			// Behavior indicator pill
			if item.behavior != .hold {
				let pill = UIBezierPath(roundedRect: CGRect(x: drawRect.midX - 5, y: drawRect.maxY - 7, width: 10, height: 3.5), cornerRadius: 1.75)
				ctx.setFillColor(UIColor(red: 0.20, green: 0.84, blue: 0.42, alpha: 0.9).cgColor)
				ctx.addPath(pill.cgPath); ctx.fillPath()
			}

			// Label / Icon
			let minDim = min(drawRect.width, drawRect.height)
			let fontScale = CGFloat(max(0.6, min(1.8, item.fontSizeScale)))
			let textCol = customText ?? (theme == .glassPro ? .white : accent)
			if let sym = item.sfSymbol, !sym.isEmpty, let raw = UIImage(systemName: sym) {
				let iconSz = max(11, min(26, minDim * (item.label.isEmpty ? 0.48 : 0.34) * fontScale))
				let img = raw.withConfiguration(UIImage.SymbolConfiguration(pointSize: iconSz, weight: .bold))
					.withTintColor(textCol, renderingMode: .alwaysOriginal)
				if item.label.isEmpty {
					img.draw(at: CGPoint(x: drawRect.midX - img.size.width / 2, y: drawRect.midY - img.size.height / 2))
				} else {
					img.draw(at: CGPoint(x: drawRect.midX - img.size.width / 2, y: drawRect.midY - img.size.height * 0.85))
					drawText(item.label, in: CGRect(x: drawRect.minX, y: drawRect.midY + 1, width: drawRect.width, height: drawRect.height * 0.45), size: max(8, min(13, minDim * 0.24 * fontScale)), color: textCol)
				}
			} else {
				let baseF = item.label.count > 4 ? minDim * 0.26 : minDim * 0.36
				drawText(item.label, in: drawRect, size: max(9, min(20, baseF * fontScale)), color: textCol)
			}

		case .radialMenu:
			let center = CGPoint(x: drawRect.midX, y: drawRect.midY)
			let outerR = min(drawRect.width, drawRect.height) * 0.5
			if item.radialAlwaysOpen {
				let count = max(2, item.radialSlices.count)
				let innerR = outerR * 0.36
				let stepAngle = (2 * CGFloat.pi) / CGFloat(count)
				for i in 0..<count {
					let a0 = -CGFloat.pi / 2 - stepAngle / 2 + CGFloat(i) * stepAngle
					let a1 = a0 + stepAngle
					let p = UIBezierPath()
					p.addArc(withCenter: center, radius: outerR, startAngle: a0 + 0.03, endAngle: a1 - 0.03, clockwise: true)
					p.addArc(withCenter: center, radius: innerR, startAngle: a1 - 0.03, endAngle: a0 + 0.03, clockwise: false)
					p.close()
					ctx.setFillColor(UIColor(red: 0.12, green: 0.15, blue: 0.22, alpha: 0.88).cgColor)
					ctx.addPath(p.cgPath); ctx.fillPath()
					ctx.setStrokeColor(accent.withAlphaComponent(0.65).cgColor)
					ctx.setLineWidth(1.2)
					ctx.addPath(p.cgPath); ctx.strokePath()
				}
				let hubRect = CGRect(x: center.x - innerR * 0.85, y: center.y - innerR * 0.85, width: innerR * 1.7, height: innerR * 1.7)
				ctx.setFillColor(UIColor.black.withAlphaComponent(0.75).cgColor)
				ctx.fillEllipse(in: hubRect)
				ctx.setStrokeColor(accent.cgColor)
				ctx.setLineWidth(1.4)
				ctx.strokeEllipse(in: hubRect)
				drawText("\(count)", in: hubRect, size: 11, color: .white)
			} else {
				ctx.setFillColor(UIColor(red: 0.08, green: 0.10, blue: 0.16, alpha: 0.82).cgColor)
				ctx.fillEllipse(in: drawRect)
				ctx.setStrokeColor(accent.cgColor)
				ctx.setLineWidth(2.0)
				ctx.strokeEllipse(in: drawRect)
				drawText(item.label, in: drawRect, size: 10, color: .white)
			}

		case .thumbstick:
			ctx.setFillColor(UIColor.black.withAlphaComponent(0.45).cgColor)
			ctx.fillEllipse(in: drawRect)
			ctx.setStrokeColor(accent.withAlphaComponent(0.75).cgColor)
			ctx.setLineWidth(1.8)
			ctx.strokeEllipse(in: drawRect)
			let knob = drawRect.insetBy(dx: drawRect.width * 0.26, dy: drawRect.height * 0.26)
			ctx.setFillColor(UIColor.white.withAlphaComponent(0.22).cgColor)
			ctx.fillEllipse(in: knob)
			ctx.strokeEllipse(in: knob)
			drawText(item.label, in: knob, size: 12, color: .white)

		case .dpad:
			ctx.setFillColor(UIColor.black.withAlphaComponent(0.42).cgColor)
			ctx.fillEllipse(in: drawRect)
			ctx.setStrokeColor(accent.withAlphaComponent(0.70).cgColor)
			ctx.setLineWidth(1.6)
			ctx.strokeEllipse(in: drawRect)
			let arm = drawRect.width * 0.32
			let hBar = CGRect(x: drawRect.minX + 6, y: drawRect.midY - arm / 2, width: drawRect.width - 12, height: arm)
			let vBar = CGRect(x: drawRect.midX - arm / 2, y: drawRect.minY + 6, width: arm, height: drawRect.height - 12)
			ctx.setFillColor(UIColor.white.withAlphaComponent(0.22).cgColor)
			ctx.addPath(UIBezierPath(roundedRect: hBar, cornerRadius: 4).cgPath); ctx.fillPath()
			ctx.addPath(UIBezierPath(roundedRect: vBar, cornerRadius: 4).cgPath); ctx.fillPath()

		case .trackpad:
			let p = UIBezierPath(roundedRect: drawRect, cornerRadius: 12)
			ctx.setFillColor(UIColor.black.withAlphaComponent(0.35).cgColor)
			ctx.addPath(p.cgPath); ctx.fillPath()
			ctx.setStrokeColor(accent.withAlphaComponent(0.65).cgColor)
			ctx.setLineWidth(1.5)
			ctx.setLineDash(phase: 0, lengths: [4, 3])
			ctx.addPath(p.cgPath); ctx.strokePath()
			drawText(item.label, in: drawRect, size: 10, color: .white)
		}

		ctx.restoreGState()
		ctx.restoreGState()

		// Outer border of preview card
		ctx.setStrokeColor(UIColor.white.withAlphaComponent(0.16).cgColor)
		ctx.setLineWidth(1)
		ctx.addPath(bgPath.cgPath)
		ctx.strokePath()
	}

	private func drawText(_ text: String, in rect: CGRect, size: CGFloat, color: UIColor) {
		let p = NSMutableParagraphStyle()
		p.alignment = .center
		let attrs: [NSAttributedString.Key: Any] = [
			.font: UIFont.systemFont(ofSize: size, weight: .bold),
			.foregroundColor: color,
			.paragraphStyle: p
		]
		let ns = text as NSString
		let sz = ns.size(withAttributes: attrs)
		ns.draw(at: CGPoint(x: rect.midX - sz.width / 2, y: rect.midY - sz.height / 2), withAttributes: attrs)
	}
}

// MARK: - Searchable Categorized Action Picker (Replaces Flat 100-Item Picker Wheels!)

enum ActionChoiceCategory: String, CaseIterable {
	case all = "All"
	case gamepad = "Gamepad"
	case presets = "Presets"
	case keyboard = "Keyboard"
	case mouse = "Mouse"
	case special = "Special"
}

struct RebindActionChoice: Identifiable {
	let id: String
	let title: String
	let shortLabel: String
	let category: ActionChoiceCategory
	let symbol: String
	let action: VirtualControlAction

	static func all(profiles: [VirtualGamepadProfile]) -> [RebindActionChoice] {
		var list: [RebindActionChoice] = []

		// Gamepad Triggers & Buttons
		for t in VirtualTriggerSide.allCases {
			list.append(RebindActionChoice(
				id: "tr_\(t.rawValue)",
				title: "Trigger \(t.defaultLabel)",
				shortLabel: t.defaultLabel,
				category: .gamepad,
				symbol: "gamecontroller.fill",
				action: .gamepadTrigger(t)
			))
		}
		for b in VirtualGamepadButton.allCases {
			list.append(RebindActionChoice(
				id: "gp_\(b.rawValue)",
				title: "Gamepad \(b.defaultLabel)",
				shortLabel: b.defaultLabel,
				category: .gamepad,
				symbol: "circle.circle.fill",
				action: .gamepadButton(b)
			))
		}

		// Presets / Action Sets
		list.append(RebindActionChoice(
			id: "pr_cycle",
			title: "Cycle Next Profile",
			shortLabel: "NEXT",
			category: .presets,
			symbol: "arrow.left.arrow.right",
			action: .cycleNextProfile
		))
		for p in profiles {
			list.append(RebindActionChoice(
				id: "pr_sw_\(p.id.uuidString)",
				title: "Switch → \(p.name)",
				shortLabel: String(p.name.prefix(7)),
				category: .presets,
				symbol: "square.stack.3d.up.fill",
				action: .switchProfile(profileName: p.name)
			))
		}
		for p in profiles {
			list.append(RebindActionChoice(
				id: "pr_hl_\(p.id.uuidString)",
				title: "Hold Layer → \(p.name)",
				shortLabel: String(p.name.prefix(7)),
				category: .presets,
				symbol: "square.stack.3d.down.right.fill",
				action: .holdProfileLayer(profileName: p.name)
			))
		}

		// Special & Ready Combos
		list.append(RebindActionChoice(
			id: "sp_sniper45",
			title: "Sniper Slow-Aim (45%)",
			shortLabel: "FOCUS",
			category: .special,
			symbol: "scope",
			action: .sniperSens(multiplier: 0.45)
		))
		list.append(RebindActionChoice(
			id: "sp_scope20",
			title: "Optical Scope Zoom (2.0x + Slow Aim)",
			shortLabel: "SCOPE",
			category: .special,
			symbol: "scope",
			action: .scopeZoom(zoom: 2.0, sensMultiplier: 0.45)
		))
		list.append(RebindActionChoice(
			id: "sp_scope30",
			title: "Sniper Scope Zoom (3.0x + Ultra Slow)",
			shortLabel: "SCOPE3",
			category: .special,
			symbol: "scope",
			action: .scopeZoom(zoom: 3.0, sensMultiplier: 0.30)
		))
		list.append(RebindActionChoice(
			id: "sp_sniper25",
			title: "Ultra Sniper Aim (25%)",
			shortLabel: "SNIPE",
			category: .special,
			symbol: "scope",
			action: .sniperSens(multiplier: 0.25)
		))
		list.append(RebindActionChoice(
			id: "sp_gyro",
			title: "Toggle Gyroscope",
			shortLabel: "GYRO",
			category: .special,
			symbol: "gyroscope",
			action: .toggleGyro
		))
		list.append(RebindActionChoice(
			id: "sp_recenter",
			title: "Recenter Gyro",
			shortLabel: "ZERO",
			category: .special,
			symbol: "dot.scope",
			action: .recenterGyro
		))
		list.append(RebindActionChoice(
			id: "sp_l3r3",
			title: "Combo L3 + R3 (Special / Ult)",
			shortLabel: "ULT",
			category: .special,
			symbol: "bolt.fill",
			action: .combo([.gamepadButton(.l3), .gamepadButton(.r3)])
		))
		list.append(RebindActionChoice(
			id: "sp_lbrb",
			title: "Combo LB + RB",
			shortLabel: "LB+RB",
			category: .special,
			symbol: "bolt.fill",
			action: .combo([.gamepadButton(.lb), .gamepadButton(.rb)])
		))
		list.append(RebindActionChoice(
			id: "sp_alttab",
			title: "Combo Alt + Tab",
			shortLabel: "ALT+TAB",
			category: .special,
			symbol: "rectangle.stack.fill",
			action: .combo([.keyboardKey(keyCode: 226, keyName: "ALT"), .keyboardKey(keyCode: 43, keyName: "TAB")])
		))

		// Mouse
		for m in VirtualMouseButton.allCases {
			list.append(RebindActionChoice(
				id: "ms_\(m.rawValue)",
				title: "Mouse \(m.defaultLabel)",
				shortLabel: m.defaultLabel,
				category: .mouse,
				symbol: "computermouse.fill",
				action: .mouseButton(m)
			))
		}

		// Keyboard
		for k in VirtualKeyboardKeySpec.catalog {
			list.append(RebindActionChoice(
				id: "kb_\(k.keyCode)",
				title: "Key \(k.label)",
				shortLabel: k.label,
				category: .keyboard,
				symbol: "keyboard",
				action: .keyboardKey(keyCode: k.keyCode, keyName: k.label)
			))
		}

		return list
	}
}

// MARK: - Reusable Custom Keyboard Shortcut / Combo Builder (v8.2)

struct CustomShortcutBuilderView: View {
	@ObservedObject private var settings = SettingsStore.shared

	let initialAction: VirtualControlAction?
	let initialLabel: String
	let confirmTitle: String
	let onApply: (VirtualControlAction, String) -> Void

	@State private var useCtrl: Bool = false
	@State private var useShift: Bool = false
	@State private var useAlt: Bool = false
	@State private var useWin: Bool = false
	@State private var extraAtoms: [VirtualComboAtom] = []
	@State private var customLabel: String = ""
	@State private var keyQuery: String = ""
	@State private var didSeedInitial: Bool = false

	private var accent: Color { settings.appAccent.color }

	private struct QuickPreset: Identifiable {
		let id: String
		let title: String
		let ctrl: Bool
		let shift: Bool
		let alt: Bool
		let win: Bool
		let keyCode: UInt32
		let keyLabel: String
	}

	private static let quickPresets: [QuickPreset] = [
		QuickPreset(id: "cc", title: "Ctrl+C", ctrl: true, shift: false, alt: false, win: false, keyCode: 6, keyLabel: "C"),
		QuickPreset(id: "cv", title: "Ctrl+V", ctrl: true, shift: false, alt: false, win: false, keyCode: 25, keyLabel: "V"),
		QuickPreset(id: "cz", title: "Ctrl+Z", ctrl: true, shift: false, alt: false, win: false, keyCode: 29, keyLabel: "Z"),
		QuickPreset(id: "csz", title: "Ctrl+Shift+Z", ctrl: true, shift: true, alt: false, win: false, keyCode: 29, keyLabel: "Z"),
		QuickPreset(id: "cs", title: "Ctrl+S", ctrl: true, shift: false, alt: false, win: false, keyCode: 22, keyLabel: "S"),
		QuickPreset(id: "ca", title: "Ctrl+A", ctrl: true, shift: false, alt: false, win: false, keyCode: 4, keyLabel: "A"),
		QuickPreset(id: "atab", title: "Alt+Tab", ctrl: false, shift: false, alt: true, win: false, keyCode: 43, keyLabel: "TAB"),
		QuickPreset(id: "af4", title: "Alt+F4", ctrl: false, shift: false, alt: true, win: false, keyCode: 61, keyLabel: "F4"),
		QuickPreset(id: "stab", title: "Shift+Tab", ctrl: false, shift: true, alt: false, win: false, keyCode: 43, keyLabel: "TAB"),
		QuickPreset(id: "wind", title: "Win+D", ctrl: false, shift: false, alt: false, win: true, keyCode: 7, keyLabel: "D"),
		QuickPreset(id: "wing", title: "Win+G", ctrl: false, shift: false, alt: false, win: true, keyCode: 10, keyLabel: "G"),
		QuickPreset(id: "tm", title: "Ctrl+Shift+Esc", ctrl: true, shift: true, alt: false, win: false, keyCode: 41, keyLabel: "ESC"),
		QuickPreset(id: "cw", title: "Ctrl+W", ctrl: true, shift: false, alt: false, win: false, keyCode: 26, keyLabel: "W"),
		QuickPreset(id: "ct", title: "Ctrl+T", ctrl: true, shift: false, alt: false, win: false, keyCode: 23, keyLabel: "T")
	]

	private var composedAtoms: [VirtualComboAtom] {
		var list: [VirtualComboAtom] = []
		if useCtrl { list.append(.keyboardKey(keyCode: 224, keyName: "CTRL")) }
		if useShift { list.append(.keyboardKey(keyCode: 225, keyName: "SHIFT")) }
		if useAlt { list.append(.keyboardKey(keyCode: 226, keyName: "ALT")) }
		if useWin { list.append(.keyboardKey(keyCode: 227, keyName: "WIN")) }
		for atom in extraAtoms where !list.contains(atom) {
			list.append(atom)
		}
		return list
	}

	private var autoShortLabel: String {
		let atoms = composedAtoms
		if atoms.isEmpty { return "" }
		let full = atoms.map { $0.shortLabel }.joined(separator: "+")
		if full.count <= 9 { return full }
		let compact = atoms.map { a -> String in
			switch a.shortLabel {
			case "CTRL": return "C"
			case "SHIFT": return "S"
			case "ALT": return "A"
			case "WIN": return "W"
			default: return a.shortLabel
			}
		}.joined(separator: "+")
		return String(compact.prefix(10))
	}

	private var filteredKeys: [VirtualKeyboardKeySpec] {
		let nonMod = VirtualKeyboardKeySpec.catalog.filter { $0.keyCode < 224 || $0.keyCode > 231 }
		let q = keyQuery.trimmingCharacters(in: .whitespacesAndNewlines)
		if q.isEmpty { return nonMod }
		return nonMod.filter {
			$0.label.localizedCaseInsensitiveContains(q) || $0.category.localizedCaseInsensitiveContains(q)
		}
	}

	var body: some View {
		VStack(spacing: 8) {
			// Live Shortcut Preview + Apply / Clear
			VStack(alignment: .leading, spacing: 8) {
				HStack {
					Text(L("gp.shortcut.selected"))
						.font(.system(size: 11, weight: .bold))
						.foregroundColor(.secondary)
					Spacer()
					if !composedAtoms.isEmpty {
						Button(action: clearAll) {
							Text(L("gp.shortcut.clear"))
								.font(.system(size: 11, weight: .semibold))
								.foregroundColor(.red)
						}
						.buttonStyle(BorderlessButtonStyle())
					}
				}

				if composedAtoms.isEmpty {
					Text(L("gp.shortcut.emptyHint"))
						.font(.system(size: 12))
						.foregroundColor(.secondary)
						.frame(maxWidth: .infinity, alignment: .leading)
						.padding(.vertical, 6)
				} else {
					ScrollView(.horizontal, showsIndicators: false) {
						HStack(spacing: 6) {
							ForEach(Array(composedAtoms.enumerated()), id: \.offset) { idx, atom in
								if idx > 0 {
									Text("+")
										.font(.system(size: 13, weight: .bold))
										.foregroundColor(.secondary)
								}
								Button(action: { removeAtom(atom) }) {
									HStack(spacing: 4) {
										Text(atom.shortLabel)
											.font(.system(size: 12, weight: .bold, design: .monospaced))
										Image(systemName: "xmark.circle.fill")
											.font(.system(size: 11))
											.opacity(0.75)
									}
									.foregroundColor(.black)
									.padding(.horizontal, 9)
									.padding(.vertical, 5)
									.background(accent)
									.cornerRadius(7)
								}
								.buttonStyle(BorderlessButtonStyle())
							}
						}
					}
				}

				HStack(spacing: 8) {
					TextField(autoShortLabel.isEmpty ? L("gp.shortcut.label") : autoShortLabel, text: $customLabel)
						.textFieldStyle(RoundedBorderTextFieldStyle())
						.disableAutocorrection(true)

					Button(action: commitShortcut) {
						Text(confirmTitle)
							.font(.system(size: 13, weight: .bold))
							.foregroundColor(.black)
							.padding(.horizontal, 14)
							.padding(.vertical, 8)
							.background(composedAtoms.isEmpty ? Color.gray : Color.green)
							.cornerRadius(8)
					}
					.buttonStyle(BorderlessButtonStyle())
					.disabled(composedAtoms.isEmpty)
				}
			}
			.padding(10)
			.background(Color.gray.opacity(0.14))
			.cornerRadius(12)
			.padding(.horizontal, 14)

			// Row 1: 1-Tap Modifiers
			VStack(alignment: .leading, spacing: 5) {
				Text(L("gp.shortcut.mods"))
					.font(.system(size: 11, weight: .bold))
					.foregroundColor(.secondary)
				HStack(spacing: 7) {
					modChip("Ctrl", isOn: $useCtrl)
					modChip("Shift", isOn: $useShift)
					modChip("Alt", isOn: $useAlt)
					modChip("Win", isOn: $useWin)
				}
			}
			.padding(.horizontal, 14)

			// Row 2: Quick Popular Presets
			VStack(alignment: .leading, spacing: 5) {
				Text(L("gp.shortcut.presets"))
					.font(.system(size: 11, weight: .bold))
					.foregroundColor(.secondary)
					.padding(.horizontal, 14)
				ScrollView(.horizontal, showsIndicators: false) {
					HStack(spacing: 6) {
						ForEach(Self.quickPresets) { p in
							Button(action: { applyPreset(p) }) {
								Text(p.title)
									.font(.system(size: 11, weight: .semibold, design: .monospaced))
									.foregroundColor(.primary)
									.padding(.horizontal, 10)
									.padding(.vertical, 6)
									.background(Color.gray.opacity(0.18))
									.cornerRadius(8)
							}
							.buttonStyle(BorderlessButtonStyle())
						}
					}
					.padding(.horizontal, 14)
				}
			}

			// Row 3: Search + Mouse + Full Keyboard Catalog
			HStack(spacing: 8) {
				Image(systemName: "magnifyingglass")
					.foregroundColor(.secondary)
				TextField(L("gp.shortcut.keys"), text: $keyQuery)
					.autocapitalization(.none)
					.disableAutocorrection(true)
				if !keyQuery.isEmpty {
					Button(action: { keyQuery = "" }) {
						Image(systemName: "xmark.circle.fill")
							.foregroundColor(.secondary)
					}
				}
			}
			.padding(8)
			.background(Color.gray.opacity(0.15))
			.cornerRadius(9)
			.padding(.horizontal, 14)

			// Quick Mouse Click Combo Pills (e.g. Shift + LMB, Ctrl + RMB)
			HStack(spacing: 7) {
				mouseComboChip(.left)
				mouseComboChip(.right)
				mouseComboChip(.middle)
			}
			.padding(.horizontal, 14)

			List(filteredKeys) { spec in
				let atom = VirtualComboAtom.keyboardKey(keyCode: spec.keyCode, keyName: spec.label)
				let selected = extraAtoms.contains(atom)
				Button(action: { toggleExtraAtom(atom) }) {
					HStack {
						Text(spec.label)
							.font(.system(size: 14, weight: .bold, design: .monospaced))
							.foregroundColor(.primary)
						Spacer()
						Text(spec.category)
							.font(.caption)
							.foregroundColor(.secondary)
						Image(systemName: selected ? "checkmark.circle.fill" : "plus.circle")
							.foregroundColor(selected ? Color.green : accent)
					}
				}
			}
			.listStyle(PlainListStyle())
		}
		.onAppear {
			seedIfNeeded()
		}
	}

	private func modChip(_ title: String, isOn: Binding<Bool>) -> some View {
		Button(action: {
			isOn.wrappedValue.toggle()
			UIImpactFeedbackGenerator(style: .light).impactOccurred()
		}) {
			Text(title)
				.font(.system(size: 13, weight: .bold))
				.foregroundColor(isOn.wrappedValue ? .black : .primary)
				.frame(maxWidth: .infinity)
				.padding(.vertical, 8)
				.background(isOn.wrappedValue ? accent : Color.gray.opacity(0.18))
				.cornerRadius(9)
		}
		.buttonStyle(BorderlessButtonStyle())
	}

	private func mouseComboChip(_ mb: VirtualMouseButton) -> some View {
		let atom = VirtualComboAtom.mouseButton(mb)
		let selected = extraAtoms.contains(atom)
		return Button(action: { toggleExtraAtom(atom) }) {
			HStack(spacing: 4) {
				Image(systemName: selected ? "checkmark.circle.fill" : "plus")
					.font(.system(size: 10, weight: .bold))
				Text(mb.defaultLabel)
					.font(.system(size: 11, weight: .bold))
			}
			.foregroundColor(selected ? .black : .primary)
			.frame(maxWidth: .infinity)
			.padding(.vertical, 6)
			.background(selected ? accent : Color.gray.opacity(0.16))
			.cornerRadius(8)
		}
		.buttonStyle(BorderlessButtonStyle())
	}

	private func seedIfNeeded() {
		guard !didSeedInitial else { return }
		didSeedInitial = true
		customLabel = initialLabel
		guard let action = initialAction else { return }
		switch action {
		case .combo(let atoms):
			for atom in atoms { ingestInitialAtom(atom) }
		case .keyboardKey(let code, let name):
			ingestInitialAtom(.keyboardKey(keyCode: code, keyName: name))
		case .mouseButton(let mb):
			extraAtoms.append(.mouseButton(mb))
		default:
			break
		}
	}

	private func ingestInitialAtom(_ atom: VirtualComboAtom) {
		if case .keyboardKey(let code, _) = atom {
			if code == 224 || code == 228 { useCtrl = true; return }
			if code == 225 || code == 229 { useShift = true; return }
			if code == 226 || code == 230 { useAlt = true; return }
			if code == 227 || code == 231 { useWin = true; return }
		}
		if !extraAtoms.contains(atom) {
			extraAtoms.append(atom)
		}
	}

	private func toggleExtraAtom(_ atom: VirtualComboAtom) {
		if let idx = extraAtoms.firstIndex(of: atom) {
			extraAtoms.remove(at: idx)
		} else {
			extraAtoms.append(atom)
		}
		UIImpactFeedbackGenerator(style: .light).impactOccurred()
	}

	private func removeAtom(_ atom: VirtualComboAtom) {
		if case .keyboardKey(let code, _) = atom {
			if code == 224 { useCtrl = false; return }
			if code == 225 { useShift = false; return }
			if code == 226 { useAlt = false; return }
			if code == 227 { useWin = false; return }
		}
		extraAtoms.removeAll { $0 == atom }
	}

	private func applyPreset(_ p: QuickPreset) {
		useCtrl = p.ctrl
		useShift = p.shift
		useAlt = p.alt
		useWin = p.win
		extraAtoms = [.keyboardKey(keyCode: p.keyCode, keyName: p.keyLabel)]
		customLabel = p.title
		UIImpactFeedbackGenerator(style: .light).impactOccurred()
	}

	private func clearAll() {
		useCtrl = false
		useShift = false
		useAlt = false
		useWin = false
		extraAtoms = []
		customLabel = ""
	}

	private func commitShortcut() {
		let atoms = composedAtoms
		guard !atoms.isEmpty else { return }
		let action: VirtualControlAction
		if atoms.count == 1, case .keyboardKey(let code, let name) = atoms[0] {
			action = .keyboardKey(keyCode: code, keyName: name)
		} else {
			action = .combo(atoms)
		}
		let trimmed = customLabel.trimmingCharacters(in: .whitespacesAndNewlines)
		let finalLabel = trimmed.isEmpty ? autoShortLabel : trimmed
		onApply(action, finalLabel)
	}
}

struct SearchableActionPickerSheet: View {
	let title: String
	let profiles: [VirtualGamepadProfile]
	let allowClear: Bool
	var initialTab: Int = 0
	var initialAction: VirtualControlAction? = nil
	var initialLabel: String = ""
	let onPick: (VirtualControlAction?, String?) -> Void
	@Environment(\.presentationMode) private var presentationMode

	@State private var pickerMode: Int = 0
	@State private var didInitTab: Bool = false
	@State private var query: String = ""
	@State private var selectedCategory: ActionChoiceCategory = .all

	private var filteredChoices: [RebindActionChoice] {
		let all = RebindActionChoice.all(profiles: profiles)
		let trimmed = query.trimmingCharacters(in: .whitespacesAndNewlines)
		return all.filter { item in
			let catOK = (selectedCategory == .all || item.category == selectedCategory)
			let searchOK = trimmed.isEmpty ||
				item.title.localizedCaseInsensitiveContains(trimmed) ||
				item.shortLabel.localizedCaseInsensitiveContains(trimmed)
			return catOK && searchOK
		}
	}

	var body: some View {
		NavigationView {
			VStack(spacing: 8) {
				Picker("Mode", selection: $pickerMode) {
					Text(L("gp.shortcut.tabList")).tag(0)
					Text(L("gp.shortcut.tabBuilder")).tag(1)
				}
				.pickerStyle(SegmentedPickerStyle())
				.padding(.horizontal, 14)
				.padding(.top, 8)

				if pickerMode == 1 {
					CustomShortcutBuilderView(
						initialAction: initialAction,
						initialLabel: initialLabel,
						confirmTitle: L("gp.shortcut.apply")
					) { action, label in
						onPick(action, label)
						presentationMode.wrappedValue.dismiss()
					}
				} else {
					// Search input
					HStack(spacing: 8) {
						Image(systemName: "magnifyingglass")
							.foregroundColor(.secondary)
						TextField(L("gp.searchAction"), text: $query)
							.autocapitalization(.none)
							.disableAutocorrection(true)
						if !query.isEmpty {
							Button(action: { query = "" }) {
								Image(systemName: "xmark.circle.fill")
									.foregroundColor(.secondary)
							}
						}
					}
					.padding(9)
					.background(Color.gray.opacity(0.16))
					.cornerRadius(10)
					.padding(.horizontal, 14)

					// Category Filter Pills
					ScrollView(.horizontal, showsIndicators: false) {
						HStack(spacing: 7) {
							ForEach(ActionChoiceCategory.allCases, id: \.self) { cat in
								let active = selectedCategory == cat
								Button(action: { selectedCategory = cat }) {
									Text(cat.rawValue)
										.font(.system(size: 12, weight: .semibold))
										.foregroundColor(active ? .white : .primary)
										.padding(.horizontal, 11)
										.padding(.vertical, 6)
										.background(active ? Color.blue : Color.gray.opacity(0.18))
										.cornerRadius(14)
								}
								.buttonStyle(BorderlessButtonStyle())
							}
						}
						.padding(.horizontal, 14)
					}

					List {
						if allowClear {
							Button(action: {
								onPick(nil, nil)
								presentationMode.wrappedValue.dismiss()
							}) {
								HStack {
									Image(systemName: "nosign")
										.foregroundColor(.red)
										.frame(width: 22)
									Text("None (Clear Action)")
										.foregroundColor(.red)
									Spacer()
								}
							}
						}

						ForEach(filteredChoices) { choice in
							Button(action: {
								onPick(choice.action, choice.shortLabel)
								presentationMode.wrappedValue.dismiss()
							}) {
								HStack(spacing: 10) {
									Image(systemName: choice.symbol)
										.font(.system(size: 14))
										.foregroundColor(.blue)
										.frame(width: 22)
									VStack(alignment: .leading, spacing: 1) {
										Text(choice.title)
											.font(.system(size: 14, weight: .medium))
											.foregroundColor(.primary)
										Text(choice.category.rawValue)
											.font(.caption)
											.foregroundColor(.secondary)
									}
									Spacer()
									Text(choice.shortLabel)
										.font(.system(size: 11, weight: .bold, design: .monospaced))
										.foregroundColor(.secondary)
										.padding(.horizontal, 7)
										.padding(.vertical, 3)
										.background(Color.gray.opacity(0.15))
										.cornerRadius(5)
								}
							}
						}
					}
					.listStyle(PlainListStyle())
				}
			}
			.navigationBarTitle(title, displayMode: .inline)
			.navigationBarItems(trailing: Button(L("gp.close")) {
				presentationMode.wrappedValue.dismiss()
			})
		}
		.navigationViewStyle(StackNavigationViewStyle())
		.onAppear {
			if !didInitTab {
				didInitTab = true
				pickerMode = initialTab
			}
		}
	}
}

// MARK: - Refurbished 3-Tab Precision Inspector Sheet (Style | Action | Physics + Live Preview)

private enum TuneActionPickerTarget: Identifiable {
	case primary
	case primaryShortcut
	case longPress
	case doubleTap
	case trackpadTap
	case radialCenter
	case radialNewSlice

	var id: Int {
		switch self {
		case .primary: return 0
		case .primaryShortcut: return 6
		case .longPress: return 1
		case .doubleTap: return 2
		case .trackpadTap: return 3
		case .radialCenter: return 4
		case .radialNewSlice: return 5
		}
	}

	var title: String {
		switch self {
		case .primary: return "Primary Action"
		case .primaryShortcut: return L("gp.shortcut.title")
		case .longPress: return L("gp.longPressAction")
		case .doubleTap: return L("gp.doubleTapAction")
		case .trackpadTap: return "Quick Tap Action"
		case .radialCenter: return "Center Hub Action"
		case .radialNewSlice: return "Add Sector Action"
		}
	}

	var allowClear: Bool {
		switch self {
		case .primary, .primaryShortcut, .radialNewSlice: return false
		default: return true
		}
	}

	var defaultTab: Int {
		self == .primaryShortcut ? 1 : 0
	}
}

struct ControlPrecisionInspectorSheet: View {
	@ObservedObject var store = VirtualGamepadStore.shared
	let controlId: UUID
	@Binding var isPresented: Bool

	@State private var selectedTab: Int = 0
	@State private var newSliceLabel: String = ""
	@State private var activeActionPicker: TuneActionPickerTarget? = nil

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
					VStack(spacing: 0) {
						// Pinned Live Control Preview + 3-Tab Switcher
						VStack(spacing: 8) {
							HStack(spacing: 12) {
								LiveControlPreviewView(item: item, theme: store.activeProfile.theme)
									.frame(width: 148, height: 82)

								VStack(alignment: .leading, spacing: 4) {
									Text(item.label.isEmpty ? "Control" : item.label)
										.font(.system(size: 16, weight: .bold))
										.lineLimit(1)
									Text(subtitleText(for: item))
										.font(.caption)
										.foregroundColor(.secondary)
										.lineLimit(2)
									HStack(spacing: 6) {
										if item.isPositionLocked {
											Text("🔒 Locked")
												.font(.system(size: 10, weight: .bold))
												.foregroundColor(.orange)
												.padding(.horizontal, 6)
												.padding(.vertical, 2)
												.background(Color.orange.opacity(0.18))
												.cornerRadius(4)
										}
										if abs(item.rotationDegrees) >= 1 {
											Text("\(Int(round(item.rotationDegrees)))°")
												.font(.system(size: 10, weight: .bold, design: .monospaced))
												.foregroundColor(.blue)
												.padding(.horizontal, 6)
												.padding(.vertical, 2)
												.background(Color.blue.opacity(0.15))
												.cornerRadius(4)
										}
										if item.kind == .button {
											Text(item.shape.displayName)
												.font(.system(size: 10, weight: .semibold))
												.foregroundColor(.secondary)
												.padding(.horizontal, 6)
												.padding(.vertical, 2)
												.background(Color.gray.opacity(0.16))
												.cornerRadius(4)
										}
									}
								}
								Spacer()
							}
							.padding(.horizontal, 14)
							.padding(.top, 8)

							Picker("Section", selection: $selectedTab) {
								Text(L("gp.tabStyle")).tag(0)
								Text(L("gp.tabAction")).tag(1)
								Text(L("gp.tabPhysics")).tag(2)
							}
							.pickerStyle(SegmentedPickerStyle())
							.padding(.horizontal, 14)
							.padding(.bottom, 8)
						}
						.background(Color(UIColor.secondarySystemGroupedBackground))

						Form {
							if selectedTab == 0 {
								styleTabSections(for: item)
							} else if selectedTab == 1 {
								actionTabSections(for: item)
							} else {
								physicsTabSections(for: item)
							}
						}
					}
				} else {
					Text("Control no longer exists.")
				}
			}
			.navigationBarTitle(L("gp.tuneTitle"), displayMode: .inline)
			.navigationBarItems(trailing: Button(L("gp.done")) { isPresented = false })
		}
		.navigationViewStyle(StackNavigationViewStyle())
		.sheet(item: $activeActionPicker) { target in
			SearchableActionPickerSheet(
				title: target.title,
				profiles: store.profiles,
				allowClear: target.allowClear,
				initialTab: target.defaultTab,
				initialAction: target == .primaryShortcut ? control?.action : nil,
				initialLabel: target == .primaryShortcut ? (control?.label ?? "") : ""
			) { chosenAction, chosenShortLabel in
				handlePickedAction(target: target, action: chosenAction, shortLabel: chosenShortLabel)
			}
		}
	}

	private func subtitleText(for item: VirtualControlItem) -> String {
		switch item.kind {
		case .button:
			let act = item.action?.displayName ?? "No Action"
			return "\(act) • \(item.behavior.displayName)"
		case .thumbstick(let mode):
			return "\(mode.displayName) • \(item.stickCurve.displayName)"
		case .dpad(let mode):
			return "\(mode.displayName) • \(item.dpadEightWay ? "8-Way" : "4-Way")"
		case .trackpad:
			return "\(item.trackpadMode.displayName) • \(String(format: "%.1fx", item.trackpadSensitivityX))"
		case .radialMenu:
			return item.radialAlwaysOpen
				? "Always-Open Ring • \(item.radialSlices.count) sectors"
				: "Pop-Out Wheel • \(item.radialSlices.count) sectors"
		}
	}

	private func handlePickedAction(target: TuneActionPickerTarget, action: VirtualControlAction?, shortLabel: String?) {
		switch target {
		case .primary, .primaryShortcut:
			guard let act = action else { return }
			update {
				$0.action = act
				if let sl = shortLabel { $0.label = sl }
			}
		case .longPress:
			update { $0.longPressAction = action }
		case .doubleTap:
			update { $0.doubleTapAction = action }
		case .trackpadTap:
			update { $0.trackpadTapAction = action }
		case .radialCenter:
			update { $0.radialCenterAction = action }
		case .radialNewSlice:
			guard let act = action else { return }
			let trimmed = newSliceLabel.trimmingCharacters(in: .whitespacesAndNewlines)
			let lbl = trimmed.isEmpty ? (shortLabel ?? act.shortLabel) : trimmed
			let slice = VirtualRadialSlice(label: lbl, action: act)
			update { $0.radialSlices.append(slice) }
			newSliceLabel = ""
		}
	}

	// MARK: Tab 0 — Style (Shape, Rotation, Size, Colors, Icon)

	@ViewBuilder
	private func styleTabSections(for item: VirtualControlItem) -> some View {
		Section(header: Text("Label & Shape")) {
			HStack {
				Text("Label")
				TextField("Label", text: Binding(
					get: { item.label },
					set: { val in update { $0.label = val } }
				))
				.multilineTextAlignment(.trailing)
			}

			if item.kind == .button {
				VStack(alignment: .leading, spacing: 8) {
					Text("Button Shape (8 Shapes)")
						.font(.caption)
						.foregroundColor(.secondary)
					let row1: [VirtualButtonShape] = [.circle, .pill, .roundedRect, .pedal]
					let row2: [VirtualButtonShape] = [.diamond, .hexagon, .arcSector, .ring]
					HStack(spacing: 6) {
						ForEach(row1, id: \.self) { shape in
							shapeChip(shape, selected: item.shape == shape) {
								update { $0.shape = shape }
							}
						}
					}
					HStack(spacing: 6) {
						ForEach(row2, id: \.self) { shape in
							shapeChip(shape, selected: item.shape == shape) {
								update { $0.shape = shape }
							}
						}
					}
				}
				.padding(.vertical, 3)
			}

			// Free Rotation (-180° ... +180°) + Quick Angle Presets
			VStack(alignment: .leading, spacing: 6) {
				HStack {
					Text(L("gp.rotation"))
					Spacer()
					Text("\(Int(round(item.rotationDegrees)))°")
						.font(.system(size: 13, weight: .semibold, design: .monospaced))
						.foregroundColor(.secondary)
				}
				Slider(
					value: Binding(
						get: { item.rotationDegrees },
						set: { v in update { $0.rotationDegrees = v } }
					),
					in: -180.0...180.0,
					step: 1.0
				)
				ScrollView(.horizontal, showsIndicators: false) {
					HStack(spacing: 6) {
						ForEach([-90.0, -45.0, -30.0, 0.0, 30.0, 45.0, 90.0], id: \.self) { deg in
							let active = abs(item.rotationDegrees - deg) < 0.5
							Button(action: { update { $0.rotationDegrees = deg } }) {
								Text("\(Int(deg))°")
									.font(.system(size: 11, weight: .bold))
									.foregroundColor(active ? .white : .primary)
									.padding(.horizontal, 9)
									.padding(.vertical, 4)
									.background(active ? Color.blue : Color.gray.opacity(0.18))
									.cornerRadius(6)
							}
							.buttonStyle(BorderlessButtonStyle())
						}
					}
				}
			}
			.padding(.vertical, 2)
		}

		Section(header: Text("Dimensions & Opacity")) {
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
					Text(L("gp.opacity"))
					Spacer()
					Text("\(Int(round(item.opacity * 100)))%").foregroundColor(.secondary)
				}
				Slider(value: Binding(get: { item.opacity }, set: { v in update { $0.opacity = v } }), in: 0.15...1.0)
			}
		}

		Section(header: Text("Colors, Border & Icon")) {
			colorSwatchRow(title: "Accent Color", selectedHex: item.accentHex) { hex in
				update { $0.accentHex = hex }
			}
			colorSwatchRow(title: L("gp.fillColor"), selectedHex: item.fillHex) { hex in
				update { $0.fillHex = hex }
			}
			colorSwatchRow(title: L("gp.borderColor"), selectedHex: item.borderHex) { hex in
				update { $0.borderHex = hex }
			}
			colorSwatchRow(title: L("gp.textColor"), selectedHex: item.textHex) { hex in
				update { $0.textHex = hex }
			}

			VStack(alignment: .leading) {
				HStack {
					Text(L("gp.borderWidth"))
					Spacer()
					Text(String(format: "%.1f pt", item.borderWidth)).foregroundColor(.secondary)
				}
				Slider(value: Binding(get: { item.borderWidth }, set: { v in update { $0.borderWidth = v } }), in: 0.5...4.5)
			}

			VStack(alignment: .leading) {
				HStack {
					Text(L("gp.fontSize"))
					Spacer()
					Text("\(Int(round(item.fontSizeScale * 100)))%").foregroundColor(.secondary)
				}
				Slider(value: Binding(get: { item.fontSizeScale }, set: { v in update { $0.fontSizeScale = v } }), in: 0.60...1.80)
			}

			Toggle("Custom Corner Radius", isOn: Binding(
				get: { item.cornerRadiusOverride != nil },
				set: { on in update { $0.cornerRadiusOverride = on ? 12.0 : nil } }
			))
			if let cr = item.cornerRadiusOverride {
				VStack(alignment: .leading) {
					HStack {
						Text(L("gp.cornerRadius"))
						Spacer()
						Text("\(Int(round(cr))) pt").foregroundColor(.secondary)
					}
					Slider(value: Binding(get: { cr }, set: { v in update { $0.cornerRadiusOverride = v } }), in: 0...36)
				}
			}

			VStack(alignment: .leading, spacing: 6) {
				HStack {
					Text(L("gp.icon"))
					Spacer()
					if item.sfSymbol != nil {
						Button("Clear Icon") { update { $0.sfSymbol = nil } }
							.font(.caption)
							.foregroundColor(.red)
					}
				}
				ScrollView(.horizontal, showsIndicators: false) {
					HStack(spacing: 8) {
						ForEach(VirtualButtonIcons.catalog, id: \.symbol) { entry in
							let active = item.sfSymbol == entry.symbol
							Button(action: { update { $0.sfSymbol = entry.symbol } }) {
								Image(systemName: entry.symbol)
									.font(.system(size: 16, weight: .semibold))
									.foregroundColor(active ? .white : .primary)
									.frame(width: 34, height: 34)
									.background(active ? Color.blue : Color.gray.opacity(0.2))
									.cornerRadius(8)
							}
							.buttonStyle(BorderlessButtonStyle())
						}
					}
					.padding(.vertical, 2)
				}
			}

			HStack(spacing: 12) {
				Button(L("gp.copyStyle")) { store.copyStyle(from: controlId) }
					.buttonStyle(BorderlessButtonStyle())
				Spacer()
				Button(L("gp.pasteStyle")) { store.pasteStyle(to: controlId) }
					.buttonStyle(BorderlessButtonStyle())
					.disabled(store.copiedStyle == nil)
			}
		}
	}

	private func shapeChip(_ shape: VirtualButtonShape, selected: Bool, onTap: @escaping () -> Void) -> some View {
		Button(action: onTap) {
			VStack(spacing: 3) {
				Image(systemName: shapeSymbol(shape))
					.font(.system(size: 15, weight: .semibold))
				Text(shape.displayName)
					.font(.system(size: 10, weight: .semibold))
					.lineLimit(1)
			}
			.foregroundColor(selected ? .white : .primary)
			.frame(maxWidth: .infinity)
			.padding(.vertical, 7)
			.background(selected ? Color.blue : Color.gray.opacity(0.16))
			.cornerRadius(8)
		}
		.buttonStyle(BorderlessButtonStyle())
	}

	private func shapeSymbol(_ shape: VirtualButtonShape) -> String {
		switch shape {
		case .circle: return "circle.fill"
		case .pill: return "capsule.fill"
		case .roundedRect: return "app.fill"
		case .pedal: return "rectangle.portrait.fill"
		case .diamond: return "diamond.fill"
		case .hexagon: return "hexagon.fill"
		case .arcSector: return "moon.fill"
		case .ring: return "circle"
		}
	}

	// MARK: Tab 1 — Action (Searchable Rebind, Press/Lock Mode, Multi-Action, Radial/Ring)

	@ViewBuilder
	private func actionTabSections(for item: VirtualControlItem) -> some View {
		switch item.kind {
		case .button:
			Section(header: Text(L("gp.rebindAction"))) {
				Button(action: { activeActionPicker = .primary }) {
					HStack {
						VStack(alignment: .leading, spacing: 2) {
							Text("Primary Action")
								.foregroundColor(.primary)
							Text(item.action?.displayName ?? "None")
								.font(.caption)
								.foregroundColor(.blue)
						}
						Spacer()
						Text("Change...")
							.font(.caption)
							.fontWeight(.semibold)
							.foregroundColor(.blue)
						Image(systemName: "chevron.right")
							.font(.caption)
							.foregroundColor(.secondary)
					}
				}

				Button(action: { activeActionPicker = .primaryShortcut }) {
					HStack {
						Image(systemName: "command")
							.foregroundColor(SettingsStore.shared.appAccent.color)
						Text(L("gp.shortcut.btn"))
							.font(.system(size: 14, weight: .semibold))
							.foregroundColor(.primary)
						Spacer()
						Image(systemName: "chevron.right")
							.font(.caption)
							.foregroundColor(.secondary)
					}
				}
			}

			Section(header: Text("Press & Lock Mode")) {
				Picker("Press Mode", selection: Binding(get: { item.behavior }, set: { v in update { $0.behavior = v } })) {
					ForEach(VirtualButtonBehavior.allCases, id: \.self) { b in
						Text(b.displayName).tag(b)
					}
				}
				.pickerStyle(SegmentedPickerStyle())

				if item.behavior == .swipeLock {
					Text("Swipe finger UP on this button during gameplay to lock it ON. Tap again to release.")
						.font(.caption)
						.foregroundColor(.secondary)
				} else if item.behavior == .autoHoldLock {
					VStack(alignment: .leading, spacing: 4) {
						HStack {
							Text(L("gp.autoLockTime"))
							Spacer()
							Text(String(format: "%.2fs", item.autoLockSeconds)).foregroundColor(.secondary)
						}
						Slider(
							value: Binding(get: { item.autoLockSeconds }, set: { v in update { $0.autoLockSeconds = v } }),
							in: 0.45...3.0,
							step: 0.05
						)
						Text("Hold continuously until the circular progress arc completes to lock ON. Tap again to unlock.")
							.font(.caption)
							.foregroundColor(.secondary)
					}
				} else if item.behavior == .toggle {
					Text("Tap once to keep pressed ON, tap again to release.")
						.font(.caption)
						.foregroundColor(.secondary)
				}

				let isTriggerOrPedal: Bool = {
					if case .gamepadTrigger = item.action { return true }
					return item.shape == .pedal || item.triggerTravelMode == .dualGasBrake
				}()
				if isTriggerOrPedal {
					Toggle(L("gp.pedalAnalog"), isOn: Binding(
						get: { item.analogTriggerSlide },
						set: { v in update { $0.analogTriggerSlide = v } }
					))

					if item.analogTriggerSlide {
						Picker("Travel Mode", selection: Binding(
							get: { item.triggerTravelMode },
							set: { v in update { $0.triggerTravelMode = v } }
						)) {
							ForEach(VirtualTriggerTravelMode.allCases, id: \.self) { m in
								Text(m.displayName).tag(m)
							}
						}
						.pickerStyle(SegmentedPickerStyle())

						Picker("Pedal Curve", selection: Binding(
							get: { item.triggerCurve },
							set: { v in update { $0.triggerCurve = v } }
						)) {
							ForEach(VirtualTriggerCurve.allCases, id: \.self) { c in
								Text(c.displayName).tag(c)
							}
						}
						.pickerStyle(SegmentedPickerStyle())

						if item.triggerTravelMode == .smoothRamp {
							VStack(alignment: .leading) {
								HStack {
									Text("Ramp Time (0 → 100%)")
									Spacer()
									Text(String(format: "%.2fs", item.triggerRampSeconds)).foregroundColor(.secondary)
								}
								Slider(value: Binding(get: { item.triggerRampSeconds }, set: { v in update { $0.triggerRampSeconds = v } }), in: 0.25...2.5, step: 0.05)
							}
						}

						Toggle("Haptic Detents (50% & 100% Kickdown)", isOn: Binding(
							get: { item.triggerHapticDetents },
							set: { v in update { $0.triggerHapticDetents = v } }
						))

						Text(item.triggerTravelMode == .dualGasBrake
							 ? "Center = 0%, slide UP for RT Gas (0–100%), DOWN for LT Brake (0–100%). Swipe sideways to lock cruise %."
							 : "0–100% analog travel with live gauge & %. In Swipe-Lock, swipe sideways to lock cruise at current %!")
							.font(.caption)
							.foregroundColor(.secondary)
					}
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

			Section(header: Text(L("gp.scopeZoom"))) {
				if case .scopeZoom(let curZ, let curS) = item.action {
					VStack(alignment: .leading) {
						HStack {
							Text("Zoom Magnification")
							Spacer()
							Text(String(format: "%.1fx", curZ)).foregroundColor(.secondary)
						}
						Slider(value: Binding(
							get: { curZ },
							set: { v in update { $0.action = .scopeZoom(zoom: v, sensMultiplier: curS) } }
						), in: 1.4...3.5, step: 0.1)
					}
					VStack(alignment: .leading) {
						HStack {
							Text("Aim Sensitivity")
							Spacer()
							Text("\(Int(round(curS * 100)))%").foregroundColor(.secondary)
						}
						Slider(value: Binding(
							get: { curS },
							set: { v in update { $0.action = .scopeZoom(zoom: curZ, sensMultiplier: v) } }
						), in: 0.20...0.85, step: 0.05)
					}
					Toggle("Show Scope Reticle & Vignette", isOn: Binding(
						get: { item.scopeShowReticle },
						set: { v in update { $0.scopeShowReticle = v } }
					))
				} else {
					Toggle("Auto-Scope Zoom While Held", isOn: Binding(
						get: { item.scopeZoomOnHold },
						set: { v in update { $0.scopeZoomOnHold = v } }
					))
					if item.scopeZoomOnHold {
						VStack(alignment: .leading) {
							HStack {
								Text("Zoom Magnification")
								Spacer()
								Text(String(format: "%.1fx", item.scopeZoomScale)).foregroundColor(.secondary)
							}
							Slider(value: Binding(get: { item.scopeZoomScale }, set: { v in update { $0.scopeZoomScale = v } }), in: 1.4...3.5, step: 0.1)
						}
						VStack(alignment: .leading) {
							HStack {
								Text("Aim Sensitivity")
								Spacer()
								Text("\(Int(round(item.scopeSensMultiplier * 100)))%").foregroundColor(.secondary)
							}
							Slider(value: Binding(get: { item.scopeSensMultiplier }, set: { v in update { $0.scopeSensMultiplier = v } }), in: 0.20...0.85, step: 0.05)
						}
						Toggle("Show Scope Reticle & Vignette", isOn: Binding(
							get: { item.scopeShowReticle },
							set: { v in update { $0.scopeShowReticle = v } }
						))
					}
				}
			}

			Section(header: Text(L("gp.multiAction"))) {
				Button(action: { activeActionPicker = .longPress }) {
					HStack {
						VStack(alignment: .leading, spacing: 2) {
							Text(L("gp.longPressAction")).foregroundColor(.primary)
							Text(item.longPressAction?.displayName ?? "None")
								.font(.caption)
								.foregroundColor(item.longPressAction != nil ? .blue : .secondary)
						}
						Spacer()
						Text("Pick...").font(.caption).foregroundColor(.blue)
					}
				}

				if item.longPressAction != nil {
					VStack(alignment: .leading) {
						HStack {
							Text(L("gp.longPressDelay"))
							Spacer()
							Text(String(format: "%.2fs", item.longPressDelay)).foregroundColor(.secondary)
						}
						Slider(value: Binding(get: { item.longPressDelay }, set: { v in update { $0.longPressDelay = v } }), in: 0.22...0.90)
					}
				}

				Button(action: { activeActionPicker = .doubleTap }) {
					HStack {
						VStack(alignment: .leading, spacing: 2) {
							Text(L("gp.doubleTapAction")).foregroundColor(.primary)
							Text(item.doubleTapAction?.displayName ?? "None")
								.font(.caption)
								.foregroundColor(item.doubleTapAction != nil ? .blue : .secondary)
						}
						Spacer()
						Text("Pick...").font(.caption).foregroundColor(.blue)
					}
				}
			}

		case .radialMenu:
			Section(header: Text("Circular Ring / Wheel Mode")) {
				Toggle(L("gp.ringAlwaysOpen"), isOn: Binding(
					get: { item.radialAlwaysOpen },
					set: { v in update { $0.radialAlwaysOpen = v } }
				))
				Text(item.radialAlwaysOpen
					 ? "All sectors stay permanently visible around a ring — tap or slide between sectors directly."
					 : "Compact button that expands into a pop-out radial wheel when held.")
					.font(.caption)
					.foregroundColor(.secondary)

				VStack(alignment: .leading) {
					HStack {
						Text(L("gp.ringRadius"))
						Spacer()
						Text(String(format: "%.2fx", item.radialRadiusScale)).foregroundColor(.secondary)
					}
					Slider(value: Binding(get: { item.radialRadiusScale }, set: { v in update { $0.radialRadiusScale = v } }), in: 0.60...1.75)
				}

				if item.radialAlwaysOpen {
					Button(action: { activeActionPicker = .radialCenter }) {
						HStack {
							VStack(alignment: .leading, spacing: 2) {
								Text("Center Hub Action").foregroundColor(.primary)
								Text(item.radialCenterAction?.displayName ?? "None")
									.font(.caption)
									.foregroundColor(item.radialCenterAction != nil ? .blue : .secondary)
							}
							Spacer()
							Text("Pick...").font(.caption).foregroundColor(.blue)
						}
					}
				}
			}

			Section(header: Text("Sectors (\(item.radialSlices.count) / 12)")) {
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

				if item.radialSlices.count < 12 {
					TextField("Custom sector label (optional)", text: $newSliceLabel)
					Button(action: { activeActionPicker = .radialNewSlice }) {
						HStack {
							Image(systemName: "plus.circle.fill").foregroundColor(.blue)
							Text("Add Sector (Search All Actions)...")
								.fontWeight(.semibold)
								.foregroundColor(.blue)
						}
					}
				}
			}

		case .thumbstick(let mode):
			Section(header: Text("Stick Output Target")) {
				Picker("Stick Mode", selection: Binding(
					get: { mode },
					set: { newMode in update { $0.kind = .thumbstick(newMode); $0.label = newMode.defaultLabel } }
				)) {
					ForEach(VirtualStickMode.allCases, id: \.self) { m in
						Text(m.displayName).tag(m)
					}
				}
				.pickerStyle(SegmentedPickerStyle())
			}

		case .dpad(let mode):
			Section(header: Text("D-Pad Output Mode")) {
				Picker("Output Mode", selection: Binding(
					get: { mode },
					set: { newMode in update { $0.kind = .dpad(newMode) } }
				)) {
					ForEach(VirtualDPadMode.allCases, id: \.self) { m in
						Text(m.displayName).tag(m)
					}
				}
				.pickerStyle(SegmentedPickerStyle())
			}

		case .trackpad:
			Section(header: Text("Trackpad Output")) {
				Picker("Output Target", selection: Binding(
					get: { item.trackpadMode },
					set: { v in update { $0.trackpadMode = v } }
				)) {
					ForEach(VirtualTrackpadMode.allCases, id: \.self) { m in
						Text(m.displayName).tag(m)
					}
				}
				.pickerStyle(SegmentedPickerStyle())

				Button(action: { activeActionPicker = .trackpadTap }) {
					HStack {
						VStack(alignment: .leading, spacing: 2) {
							Text("Quick Tap Action").foregroundColor(.primary)
							Text(item.trackpadTapAction?.displayName ?? "None")
								.font(.caption)
								.foregroundColor(item.trackpadTapAction != nil ? .blue : .secondary)
						}
						Spacer()
						Text("Pick...").font(.caption).foregroundColor(.blue)
					}
				}
			}
		}
	}

	// MARK: Tab 2 — Physics, Locking & Alignment

	@ViewBuilder
	private func physicsTabSections(for item: VirtualControlItem) -> some View {
		Section(header: Text("Position & Editor Lock")) {
			Toggle(L("gp.lockPosition"), isOn: Binding(
				get: { item.isPositionLocked },
				set: { v in update { $0.isPositionLocked = v } }
			))

			VStack(alignment: .leading) {
				HStack {
					Text("Position X")
					Spacer()
					Text("\(Int(round(item.x * 100)))%").foregroundColor(.secondary)
				}
				Slider(
					value: Binding(get: { item.x }, set: { v in update { $0.x = v } }),
					in: 0.04...0.96
				)
				.disabled(item.isPositionLocked)
			}

			VStack(alignment: .leading) {
				HStack {
					Text("Position Y")
					Spacer()
					Text("\(Int(round(item.y * 100)))%").foregroundColor(.secondary)
				}
				Slider(
					value: Binding(get: { item.y }, set: { v in update { $0.y = v } }),
					in: 0.06...0.94
				)
				.disabled(item.isPositionLocked)
			}

			HStack(spacing: 8) {
				Button(L("gp.flipX")) { store.mirrorControlX(id: controlId) }
					.buttonStyle(BorderlessButtonStyle())
					.disabled(item.isPositionLocked)
				Spacer()
				Button(L("gp.centerX")) { store.alignControlCenterX(id: controlId) }
					.buttonStyle(BorderlessButtonStyle())
					.disabled(item.isPositionLocked)
				Spacer()
				Button(L("gp.centerY")) { store.alignControlCenterY(id: controlId) }
					.buttonStyle(BorderlessButtonStyle())
					.disabled(item.isPositionLocked)
			}

			Button("Reset Size & Rotation") {
				update {
					$0.scale = 1.0
					$0.widthScale = 1.0
					$0.heightScale = 1.0
					$0.rotationDegrees = 0.0
				}
			}
		}

		switch item.kind {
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

		case .dpad:
			Section(header: Text("D-Pad Precision")) {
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
			Section(header: Text("Touch Aim Physics")) {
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
					}
				}

				Toggle("Invert Y Axis", isOn: Binding(
					get: { item.trackpadInvertY },
					set: { v in update { $0.trackpadInvertY = v } }
				))
			}

		case .button, .radialMenu:
			EmptyView()
		}

		Section(header: Text("Manage Control")) {
			Button("Duplicate Control") {
				store.duplicateControl(id: controlId)
				isPresented = false
			}
			Button("Delete Control") {
				guard !item.isPositionLocked else { return }
				store.deleteControl(id: controlId)
				isPresented = false
			}
			.foregroundColor(item.isPositionLocked ? .secondary : .red)
			.disabled(item.isPositionLocked)

			if item.isPositionLocked {
				Text("Unlock position above before deleting this control.")
					.font(.caption)
					.foregroundColor(.secondary)
			}
		}
	}

	private func colorSwatchRow(title: String, selectedHex: String?, onPick: @escaping (String?) -> Void) -> some View {
		let swatches: [String?] = [nil, "#34C759", "#FF453A", "#0A84FF", "#FFD60A", "#FF9F0A", "#5AC8FA", "#7D7AFF", "#1C1C1E"]
		return HStack {
			Text(title)
			Spacer()
			HStack(spacing: 5) {
				ForEach(0..<swatches.count, id: \.self) { idx in
					let hex = swatches[idx]
					let uiColor = UIColor.fromHex(hex) ?? UIColor.white
					Button(action: { onPick(hex) }) {
						Circle()
							.fill(Color(uiColor))
							.frame(width: 20, height: 20)
							.overlay(
								Circle().stroke(Color.primary, lineWidth: selectedHex == hex ? 2.4 : 0.4)
							)
					}
					.buttonStyle(BorderlessButtonStyle())
				}
			}
		}
	}
}

// MARK: - Add Control Sheet

struct AddVirtualControlSheet: View {
	@ObservedObject var store = VirtualGamepadStore.shared
	@Binding var isPresented: Bool

	@State private var selectedTab: Int = 0
	@State private var keyboardSubTab: Int = 0
	@State private var keySearch: String = ""
	@State private var comboAtoms: [VirtualComboAtom] = []
	@State private var comboLabel: String = ""
	@State private var macroSteps: [VirtualMacroStep] = []
	@State private var macroHoldMs: Double = 55
	@State private var macroDelayMs: Double = 60
	@State private var macroLabel: String = ""

	var body: some View {
		NavigationView {
			VStack(spacing: 0) {
				Picker("Category", selection: $selectedTab) {
					Text("Gamepad").tag(0)
					Text("Sticks/Ring").tag(1)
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
			.navigationBarTitle(L("gp.addTitle"), displayMode: .inline)
			.navigationBarItems(trailing: Button(L("gp.close")) { isPresented = false })
		}
		.navigationViewStyle(StackNavigationViewStyle())
	}

	private var gamepadButtonsList: some View {
		List {
			Section(header: Text("Analog Pedals & Triggers (v6)")) {
				Button(action: {
					let item = VirtualControlItem(
						kind: .button,
						label: "GAS",
						x: 0.88,
						y: 0.68,
						scale: 1.12,
						action: .gamepadTrigger(.rt),
						shape: .pedal,
						accentHex: "#34C759",
						behavior: .swipeLock,
						analogTriggerSlide: true,
						triggerTravelMode: .slider,
						triggerCurve: .softDrift,
						triggerHapticDetents: true
					)
					store.addControl(item)
					isPresented = false
				}) {
					HStack {
						VStack(alignment: .leading) {
							Text("Analog Gas Pedal (0–100% Slider + Cruise)").fontWeight(.semibold)
							Text("Soft/Drift curve, live %, swipe sideways for cruise control")
								.font(.caption).foregroundColor(.secondary)
						}
						Spacer()
						Image(systemName: "plus.circle")
					}
				}

				Button(action: {
					let item = VirtualControlItem(
						kind: .button,
						label: "BRAKE",
						x: 0.77,
						y: 0.70,
						scale: 1.06,
						action: .gamepadTrigger(.lt),
						shape: .pedal,
						accentHex: "#FF453A",
						behavior: .hold,
						analogTriggerSlide: true,
						triggerTravelMode: .slider,
						triggerCurve: .softDrift,
						triggerHapticDetents: true
					)
					store.addControl(item)
					isPresented = false
				}) {
					HStack {
						VStack(alignment: .leading) {
							Text("Analog Brake Pedal (0–100% Slider)").fontWeight(.semibold)
							Text("Smooth progressive trail-braking with live gauge")
								.font(.caption).foregroundColor(.secondary)
						}
						Spacer()
						Image(systemName: "plus.circle")
					}
				}

				Button(action: {
					let item = VirtualControlItem(
						kind: .button,
						label: "GAS/BRK",
						x: 0.88,
						y: 0.66,
						scale: 1.18,
						action: .gamepadTrigger(.rt),
						shape: .pedal,
						accentHex: "#5AC8FA",
						behavior: .swipeLock,
						analogTriggerSlide: true,
						triggerTravelMode: .dualGasBrake,
						triggerCurve: .softDrift,
						triggerHapticDetents: true
					)
					store.addControl(item)
					isPresented = false
				}) {
					HStack {
						VStack(alignment: .leading) {
							Text("Dual 1-Finger Gas / Brake Pedal").fontWeight(.semibold)
							Text("Center = 0%, slide UP = Gas (RT), slide DOWN = Brake (LT)")
								.font(.caption).foregroundColor(.secondary)
						}
						Spacer()
						Image(systemName: "plus.circle")
					}
				}

				Button(action: {
					let item = VirtualControlItem(
						kind: .button,
						label: "RAMP RT",
						x: 0.86,
						y: 0.22,
						action: .gamepadTrigger(.rt),
						shape: .pill,
						accentHex: "#34C759",
						behavior: .hold,
						analogTriggerSlide: true,
						triggerTravelMode: .smoothRamp,
						triggerCurve: .softDrift,
						triggerRampSeconds: 0.90,
						triggerHapticDetents: true
					)
					store.addControl(item)
					isPresented = false
				}) {
					HStack {
						VStack(alignment: .leading) {
							Text("Smooth Ramp Gas Trigger (Auto 0→100%)")
							Text("Hold to smoothly accelerate 0→100% without wheelspin")
								.font(.caption).foregroundColor(.secondary)
						}
						Spacer()
						Image(systemName: "plus.circle")
					}
				}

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

			Section(header: Text("Custom Shaped Buttons (v4.5)")) {
				shapedTemplateRow("Arc Sector Button (Curved)", label: "ARC", shape: .arcSector, accent: "#5AC8FA", action: .gamepadButton(.a))
				shapedTemplateRow("Luminous Ring Button", label: "RING", shape: .ring, accent: "#34C759", action: .gamepadButton(.a))
				shapedTemplateRow("Hexagon Tactical Button", label: "HEX", shape: .hexagon, accent: "#FF9F0A", action: .gamepadButton(.x))
				shapedTemplateRow("Diamond Button", label: "DIA", shape: .diamond, accent: "#7D7AFF", action: .gamepadButton(.y))
				shapedTemplateRow("Auto-Lock Hold Button", label: "HOLD", shape: .pill, accent: "#FF453A", action: .gamepadTrigger(.rt), behavior: .autoHoldLock)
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

	private func shapedTemplateRow(_ title: String, label: String, shape: VirtualButtonShape, accent: String, action: VirtualControlAction, behavior: VirtualButtonBehavior = .hold) -> some View {
		Button(action: {
			let item = VirtualControlItem(
				kind: .button,
				label: label,
				x: 0.5,
				y: 0.5,
				action: action,
				shape: shape,
				accentHex: accent,
				behavior: behavior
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

	private var sticksAndPadsList: some View {
		List {
			Section(header: Text("Circular Ring Pad & Radial Wheels")) {
				Button(action: {
					let item = VirtualControlItem(
						kind: .radialMenu,
						label: "RING",
						x: 0.5,
						y: 0.5,
						accentHex: "#5AC8FA",
						radialSlices: [
							VirtualRadialSlice(label: "Y", action: .gamepadButton(.y), accentHex: "#FFD60A"),
							VirtualRadialSlice(label: "B", action: .gamepadButton(.b), accentHex: "#FF453A"),
							VirtualRadialSlice(label: "A", action: .gamepadButton(.a), accentHex: "#34C759"),
							VirtualRadialSlice(label: "X", action: .gamepadButton(.x), accentHex: "#0A84FF"),
							VirtualRadialSlice(label: "LB", action: .gamepadButton(.lb)),
							VirtualRadialSlice(label: "RB", action: .gamepadButton(.rb))
						],
						radialAlwaysOpen: true,
						radialRadiusScale: 1.0,
						radialCenterAction: .gamepadButton(.r3)
					)
					store.addControl(item)
					isPresented = false
				}) {
					HStack {
						VStack(alignment: .leading) {
							Text("Always-Open Circular Ring Pad").fontWeight(.semibold)
							Text("Permanent circular ring of 2–12 buttons + center hub")
								.font(.caption)
								.foregroundColor(.secondary)
						}
						Spacer()
						Image(systemName: "plus.circle")
					}
				}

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
						],
						radialAlwaysOpen: false
					)
					store.addControl(item)
					isPresented = false
				}) {
					HStack {
						VStack(alignment: .leading) {
							Text("Pop-Out Radial Wheel (Steam Link Style)")
							Text("Hold compact button & slide to trigger 6+ actions")
								.font(.caption)
								.foregroundColor(.secondary)
						}
						Spacer()
						Image(systemName: "plus.circle")
					}
				}
			}

			Section(header: Text("Touch Camera / Aim Zones")) {
				Button(action: {
					let item = VirtualControlItem(
						kind: .trackpad,
						label: "TOUCH AIM",
						x: 0.65,
						y: 0.58,
						opacity: 0.45,
						trackpadMode: .rightStick,
						trackpadSensitivityX: 2.2,
						trackpadSensitivityY: 1.8,
						trackpadDeadzoneBoost: 0.16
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
						trackpadSensitivityX: 2.0,
						trackpadSensitivityY: 1.7,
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

			Section(header: Text("Analog & WASD Sticks")) {
				ForEach(VirtualStickMode.allCases, id: \.self) { mode in
					Button(action: {
						let item = VirtualControlItem(
							kind: .thumbstick(mode),
							label: mode.defaultLabel,
							x: 0.5,
							y: 0.5,
							floatingStick: true,
							autoSprintEnabled: false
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

		return VStack(spacing: 8) {
			Picker("Keyboard Mode", selection: $keyboardSubTab) {
				Text("Single Key").tag(0)
				Text(L("gp.shortcut.tabBuilder")).tag(1)
			}
			.pickerStyle(SegmentedPickerStyle())
			.padding(.horizontal)

			if keyboardSubTab == 1 {
				CustomShortcutBuilderView(
					initialAction: nil,
					initialLabel: "",
					confirmTitle: L("gp.shortcut.add")
				) { action, label in
					let item = VirtualControlItem(
						kind: .button,
						label: label,
						x: 0.5,
						y: 0.5,
						action: action,
						shape: .pill,
						accentHex: SettingsStore.shared.appAccent.hex
					)
					store.addControl(item)
					isPresented = false
				}
			} else {
				TextField("Search key (e.g. SPACE, SHIFT, F5)...", text: $keySearch)
					.textFieldStyle(RoundedBorderTextFieldStyle())
					.padding(.horizontal)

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
	}

	private var mouseAndCombosList: some View {
		List {
			Section(header: Text("Action Sets & Profile Switch Buttons")) {
				Button(action: {
					let item = VirtualControlItem(
						kind: .button,
						label: "NEXT",
						x: 0.5,
						y: 0.20,
						action: .cycleNextProfile,
						shape: .pill,
						accentHex: "#5AC8FA",
						sfSymbol: "arrow.left.arrow.right"
					)
					store.addControl(item)
					isPresented = false
				}) {
					HStack {
						Text("Cycle Next Profile Button")
						Spacer()
						Image(systemName: "plus.circle")
					}
				}

				ForEach(store.profiles) { profile in
					Button(action: {
						let item = VirtualControlItem(
							kind: .button,
							label: String(profile.name.prefix(8)),
							x: 0.5,
							y: 0.20,
							action: .switchProfile(profileName: profile.name),
							shape: .pill,
							accentHex: "#34C759",
							sfSymbol: "square.stack.3d.up.fill"
						)
						store.addControl(item)
						isPresented = false
					}) {
						HStack {
							Text("Switch → \(profile.name)")
							Spacer()
							Image(systemName: "plus.circle")
						}
					}
				}

				ForEach(store.profiles) { profile in
					Button(action: {
						let item = VirtualControlItem(
							kind: .button,
							label: "HOLD",
							x: 0.5,
							y: 0.28,
							action: .holdProfileLayer(profileName: profile.name),
							shape: .pill,
							accentHex: "#FF9F0A",
							sfSymbol: "square.stack.3d.up.fill"
						)
						store.addControl(item)
						isPresented = false
					}) {
						HStack {
							Text("Hold Layer → \(profile.name)")
							Spacer()
							Image(systemName: "plus.circle")
						}
					}
				}
			}

			Section(header: Text("Special Gaming Controls")) {
				Button(action: {
					let item = VirtualControlItem(
						kind: .button,
						label: "SCOPE",
						x: 0.68,
						y: 0.34,
						action: .scopeZoom(zoom: 2.0, sensMultiplier: 0.45),
						shape: .ring,
						accentHex: "#5AC8FA",
						sfSymbol: "scope",
						scopeShowReticle: true
					)
					store.addControl(item)
					isPresented = false
				}) {
					HStack {
						VStack(alignment: .leading) {
							Text(L("gp.scopeZoom")).fontWeight(.semibold)
							Text("Zooms screen center 2.0x + slows aim + clean reticle while held")
								.font(.caption)
								.foregroundColor(.secondary)
						}
						Spacer()
						Image(systemName: "plus.circle")
					}
				}

				Button(action: {
					let item = VirtualControlItem(
						kind: .button,
						label: "FOCUS",
						x: 0.65,
						y: 0.35,
						action: .sniperSens(multiplier: 0.45),
						shape: .circle,
						accentHex: "#5AC8FA",
						sfSymbol: "scope"
					)
					store.addControl(item)
					isPresented = false
				}) {
					HStack {
						VStack(alignment: .leading) {
							Text(L("gp.sniperSlow")).fontWeight(.semibold)
							Text("Halves Aim & Gyro sensitivity while held")
								.font(.caption)
								.foregroundColor(.secondary)
						}
						Spacer()
						Image(systemName: "plus.circle")
					}
				}

				Button(action: {
					let item = VirtualControlItem(
						kind: .button,
						label: "GYRO",
						x: 0.50,
						y: 0.16,
						action: .toggleGyro,
						shape: .pill,
						accentHex: "#5AC8FA",
						sfSymbol: "gyroscope",
						longPressAction: .recenterGyro,
						longPressDelay: 0.35
					)
					store.addControl(item)
					isPresented = false
				}) {
					HStack {
						VStack(alignment: .leading) {
							Text("On-Screen Gyro Toggle").fontWeight(.semibold)
							Text("Tap to toggle Gyro, Long-Press to recenter")
								.font(.caption)
								.foregroundColor(.secondary)
						}
						Spacer()
						Image(systemName: "plus.circle")
					}
				}
			}

			Section(header: Text(L("gp.macroBuilder"))) {
				Text(macroSteps.isEmpty ? "Tap chips below to add timed sequence steps" : macroSteps.map { "\($0.atom.shortLabel)(\($0.holdMs)ms)" }.joined(separator: " → "))
					.font(.system(size: 12, weight: .semibold))
					.foregroundColor(macroSteps.isEmpty ? .secondary : .blue)

				HStack {
					Text("Hold: \(Int(macroHoldMs))ms").font(.caption)
					Slider(value: $macroHoldMs, in: 20...400, step: 10)
				}
				HStack {
					Text("Delay: \(Int(macroDelayMs))ms").font(.caption)
					Slider(value: $macroDelayMs, in: 0...500, step: 10)
				}

				ScrollView(.horizontal, showsIndicators: false) {
					HStack(spacing: 6) {
						macroChip("A", .gamepadButton(.a))
						macroChip("B", .gamepadButton(.b))
						macroChip("X", .gamepadButton(.x))
						macroChip("Y", .gamepadButton(.y))
						macroChip("LB", .gamepadButton(.lb))
						macroChip("RB", .gamepadButton(.rb))
						macroChip("LT", .gamepadTrigger(.lt))
						macroChip("RT", .gamepadTrigger(.rt))
						macroChip("TAB", .keyboardKey(keyCode: 43, keyName: "TAB"))
						macroChip("E", .keyboardKey(keyCode: 8, keyName: "E"))
						macroChip("F", .keyboardKey(keyCode: 9, keyName: "F"))
						macroChip("R", .keyboardKey(keyCode: 21, keyName: "R"))
						macroChip("SPACE", .keyboardKey(keyCode: 44, keyName: "SPACE"))
						macroChip("ESC", .keyboardKey(keyCode: 41, keyName: "ESC"))
					}
					.padding(.vertical, 3)
				}

				TextField("Macro label (optional)", text: $macroLabel)

				HStack {
					Button("Clear") { macroSteps.removeAll() }
						.foregroundColor(.red)
						.disabled(macroSteps.isEmpty)
					Spacer()
					Button("Add Timed Macro") {
						guard !macroSteps.isEmpty else { return }
						let trimmed = macroLabel.trimmingCharacters(in: .whitespacesAndNewlines)
						let lbl = trimmed.isEmpty ? "MACRO" : trimmed
						let item = VirtualControlItem(
							kind: .button,
							label: lbl,
							x: 0.5,
							y: 0.5,
							action: .macro(macroSteps),
							shape: .pill,
							accentHex: "#FF9F0A",
							sfSymbol: "bolt.fill"
						)
						store.addControl(item)
						macroSteps.removeAll()
						macroLabel = ""
						isPresented = false
					}
					.disabled(macroSteps.isEmpty)
				}
			}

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

	private func macroChip(_ title: String, _ atom: VirtualComboAtom) -> some View {
		Button(action: {
			if macroSteps.count < 8 {
				macroSteps.append(VirtualMacroStep(atom: atom, holdMs: Int(macroHoldMs), delayAfterMs: Int(macroDelayMs)))
			}
		}) {
			Text(title)
				.font(.system(size: 12, weight: .bold))
				.padding(.horizontal, 10)
				.padding(.vertical, 6)
				.background(Color.orange.opacity(0.20))
				.cornerRadius(8)
		}
		.buttonStyle(BorderlessButtonStyle())
	}
}

// MARK: - Refurbished 4-Tab Profile Options Sheet (Style | Aim & Gyro | HUD & QoL | Profiles)

struct GamepadProfileOptionsSheet: View {
	@ObservedObject var store = VirtualGamepadStore.shared
	@Binding var isPresented: Bool

	@State private var selectedTab: Int = 0
	@State private var newName: String = ""
	@State private var renameText: String = ""
	@State private var importFeedback: String? = nil

	var body: some View {
		NavigationView {
			VStack(spacing: 0) {
				Picker("Options Tab", selection: $selectedTab) {
					Text(L("gp.tabStyle")).tag(0)
					Text(L("gp.tabAimGyro")).tag(1)
					Text(L("gp.tabHudQol")).tag(2)
					Text(L("gp.tabProfiles")).tag(3)
				}
				.pickerStyle(SegmentedPickerStyle())
				.padding(.horizontal, 14)
				.padding(.vertical, 9)
				.background(Color(UIColor.secondarySystemGroupedBackground))

				Form {
					if selectedTab == 0 {
						styleOptionsTab
					} else if selectedTab == 1 {
						aimAndGyroTab
					} else if selectedTab == 2 {
						hudAndQolTab
					} else {
						profilesTab
					}
				}
			}
			.navigationBarTitle(L("gp.optionsTitle"), displayMode: .inline)
			.navigationBarItems(trailing: Button(L("gp.done")) { isPresented = false })
		}
		.navigationViewStyle(StackNavigationViewStyle())
	}

	// MARK: Options Tab 0 — Style & Ghost Mode

	@ViewBuilder
	private var styleOptionsTab: some View {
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

			VStack(alignment: .leading) {
				HStack {
					Text(L("gp.masterScale"))
					Spacer()
					Text("\(Int(round(store.activeProfile.masterScale * 100)))%").foregroundColor(.secondary)
					if abs(store.activeProfile.masterScale - 1.0) > 0.02 {
						Button("100%") {
							var p = store.activeProfile; p.masterScale = 1.0; store.activeProfile = p
						}
						.font(.caption)
						.buttonStyle(BorderlessButtonStyle())
					}
				}
				Slider(
					value: Binding(
						get: { store.activeProfile.masterScale },
						set: { val in var p = store.activeProfile; p.masterScale = val; store.activeProfile = p }
					),
					in: 0.70...1.30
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

		Section(header: Text(L("gp.ghostMode"))) {
			Toggle(L("gp.ghostMode"), isOn: Binding(
				get: { store.activeProfile.autoFadeEnabled },
				set: { val in var p = store.activeProfile; p.autoFadeEnabled = val; store.activeProfile = p }
			))

			if store.activeProfile.autoFadeEnabled {
				VStack(alignment: .leading) {
					HStack {
						Text(L("gp.ghostDelay"))
						Spacer()
						Text(String(format: "%.1fs", store.activeProfile.autoFadeDelay)).foregroundColor(.secondary)
					}
					Slider(
						value: Binding(
							get: { store.activeProfile.autoFadeDelay },
							set: { val in var p = store.activeProfile; p.autoFadeDelay = val; store.activeProfile = p }
						),
						in: 1.5...10.0,
						step: 0.5
					)
				}

				VStack(alignment: .leading) {
					HStack {
						Text(L("gp.ghostOpacity"))
						Spacer()
						Text("\(Int(round(store.activeProfile.autoFadeOpacity * 100)))%").foregroundColor(.secondary)
					}
					Slider(
						value: Binding(
							get: { store.activeProfile.autoFadeOpacity },
							set: { val in var p = store.activeProfile; p.autoFadeOpacity = val; store.activeProfile = p }
						),
						in: 0.10...0.65
					)
				}
			}
		}
	}

	// MARK: Options Tab 1 — Touch Aim & Gyroscope

	@ViewBuilder
	private var aimAndGyroTab: some View {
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
	}

	// MARK: Options Tab 2 — HUD, Shake & QoL

	@ViewBuilder
	private var hudAndQolTab: some View {
		Section(header: Text("HUD Visibility & Gestures (Global)")) {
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

		Section(header: Text("Gaming Telemetry")) {
			Toggle(L("gp.miniStats"), isOn: Binding(
				get: { store.globalSettings.showMiniStatsBadge },
				set: { val in store.globalSettings.showMiniStatsBadge = val }
			))
			Text("Drag the mini Ping • FPS • Battery badge anywhere on screen during gameplay.")
				.font(.caption)
				.foregroundColor(.secondary)
		}
	}

	// MARK: Options Tab 3 — Profiles

	@ViewBuilder
	private var profilesTab: some View {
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

		Section(header: Text("Active Profile: \(store.activeProfile.name)")) {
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
	}
}
