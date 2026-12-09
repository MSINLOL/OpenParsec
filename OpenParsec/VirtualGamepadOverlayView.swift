import UIKit
import ParsecSDK
import Combine

final class VirtualGamepadOverlayView: UIView {

	private struct ActiveTouchState {
		let controlId: UUID
		let kind: VirtualControlKind
		var startPoint: CGPoint
		var currentPoint: CGPoint
		var lastPoint: CGPoint
		var startTime: CFTimeInterval
		var stickOrigin: CGPoint
		var activeDirections: Set<DPadDirection> = []
		var activeWASD: Set<UInt32> = []
		var didMoveTrackpad: Bool = false
	}

	private enum DPadDirection: Hashable {
		case up, down, left, right
	}

	private let store = VirtualGamepadStore.shared
	private var cancellables = Set<AnyCancellable>()

	private var activeTouches: [ObjectIdentifier: ActiveTouchState] = [:]
	private var toggledControlIds: Set<UUID> = []

	// Track live pressed state for clean release
	private var pressedGamepadButtons: Set<UInt32> = []
	private var pressedKeyCodes: Set<UInt32> = []
	private var pressedMouseButtons: Set<UInt32> = []
	private var activeTriggers: Set<VirtualTriggerSide> = []
	private var activeStickAxes: Set<VirtualStickMode> = []

	// Edit mode drag state
	private var draggingControlId: UUID?
	private var draggingTouchId: ObjectIdentifier?
	private var dragOffset: CGPoint = .zero
	private var dragStartNormalized: CGPoint = .zero

	// Haptics
	private let impactLight = UIImpactFeedbackGenerator(style: .light)
	private let selectionFeedback = UISelectionFeedbackGenerator()

	private let controllerId: UInt32 = 1
	private static let accentCyan = UIColor(red: 0.20, green: 0.78, blue: 1.0, alpha: 1.0)

	override init(frame: CGRect) {
		super.init(frame: frame)
		commonInit()
	}

	required init?(coder: NSCoder) {
		super.init(coder: coder)
		commonInit()
	}

	private func commonInit() {
		backgroundColor = .clear
		isOpaque = false
		isMultipleTouchEnabled = true
		autoresizingMask = [.flexibleWidth, .flexibleHeight]
		contentMode = .redraw

		store.$isVisible
			.receive(on: DispatchQueue.main)
			.sink { [weak self] visible in
				guard let self = self else { return }
				if !visible { self.releaseAllInputs() }
				self.isHidden = !visible
				self.setNeedsDisplay()
			}
			.store(in: &cancellables)

		store.$isEditing
			.receive(on: DispatchQueue.main)
			.sink { [weak self] editing in
				guard let self = self else { return }
				if editing { self.releaseAllInputs() }
				self.draggingControlId = nil
				self.draggingTouchId = nil
				self.setNeedsDisplay()
			}
			.store(in: &cancellables)

		store.$profiles
			.receive(on: DispatchQueue.main)
			.sink { [weak self] _ in
				self?.setNeedsDisplay()
			}
			.store(in: &cancellables)

		store.$activeProfileId
			.receive(on: DispatchQueue.main)
			.sink { [weak self] _ in
				self?.releaseAllInputs()
				self?.setNeedsDisplay()
			}
			.store(in: &cancellables)

		store.$selectedControlId
			.receive(on: DispatchQueue.main)
			.sink { [weak self] _ in
				self?.setNeedsDisplay()
			}
			.store(in: &cancellables)

		isHidden = !store.isVisible
	}

	// MARK: - Hit Testing

	override func point(inside point: CGPoint, with event: UIEvent?) -> Bool {
		guard store.isVisible, !isHidden else { return false }
		if store.isEditing {
			return bounds.contains(point)
		}
		if !store.activeProfile.passThroughEmptyTouches {
			return bounds.contains(point)
		}
		return hitControl(at: point) != nil
	}

	func shouldCaptureTouch(_ touch: UITouch) -> Bool {
		guard store.isVisible, !isHidden else { return false }
		let tid = ObjectIdentifier(touch)
		if activeTouches[tid] != nil || draggingTouchId == tid {
			return true
		}
		let pt = touch.location(in: self)
		return point(inside: pt, with: nil)
	}

	private func hitControl(at point: CGPoint) -> VirtualControlItem? {
		let controls = store.activeProfile.controls
		// Iterate in reverse so topmost drawn control wins
		for item in controls.reversed() {
			let rect = item.frame(in: bounds)
			let pad: CGFloat
			switch item.kind {
			case .button: pad = store.isEditing ? 10 : 6
			case .thumbstick: pad = store.isEditing ? 10 : 12
			case .dpad: pad = store.isEditing ? 10 : 8
			case .trackpad: pad = store.isEditing ? 8 : 0
			}
			if rect.insetBy(dx: -pad, dy: -pad).contains(point) {
				return item
			}
		}
		return nil
	}

	// MARK: - Touches

	override func touchesBegan(_ touches: Set<UITouch>, with event: UIEvent?) {
		guard store.isVisible else { return }

		if store.isEditing {
			guard let touch = touches.first else { return }
			let pt = touch.location(in: self)
			if let item = hitControl(at: pt) {
				store.selectedControlId = item.id
				draggingControlId = item.id
				draggingTouchId = ObjectIdentifier(touch)
				let center = CGPoint(x: CGFloat(item.x) * bounds.width, y: CGFloat(item.y) * bounds.height)
				dragOffset = CGPoint(x: center.x - pt.x, y: center.y - pt.y)
				dragStartNormalized = CGPoint(x: CGFloat(item.x), y: CGFloat(item.y))
				if store.activeProfile.hapticsEnabled {
					selectionFeedback.selectionChanged()
				}
			} else {
				store.selectedControlId = nil
				draggingControlId = nil
				draggingTouchId = nil
			}
			setNeedsDisplay()
			return
		}

		let haptics = store.activeProfile.hapticsEnabled
		if haptics {
			impactLight.prepare()
		}

		for touch in touches {
			let pt = touch.location(in: self)
			guard let item = hitControl(at: pt) else { continue }
			let tid = ObjectIdentifier(touch)
			let rect = item.frame(in: bounds)
			let rectCenter = CGPoint(x: rect.midX, y: rect.midY)

			var state = ActiveTouchState(
				controlId: item.id,
				kind: item.kind,
				startPoint: pt,
				currentPoint: pt,
				lastPoint: pt,
				startTime: touch.timestamp,
				stickOrigin: rectCenter
			)

			switch item.kind {
			case .button:
				if let action = item.action {
					if item.isToggle {
						if toggledControlIds.contains(item.id) {
							toggledControlIds.remove(item.id)
							sendAction(action, pressed: false)
						} else {
							toggledControlIds.insert(item.id)
							sendAction(action, pressed: true)
						}
					} else {
						sendAction(action, pressed: true)
					}
					if haptics { impactLight.impactOccurred() }
				}

			case .thumbstick(let mode):
				if item.floatingStick {
					// Clamp floating origin slightly inside control zone
					let maxShift = min(rect.width, rect.height) * 0.25
					let dx = max(-maxShift, min(maxShift, pt.x - rectCenter.x))
					let dy = max(-maxShift, min(maxShift, pt.y - rectCenter.y))
					state.stickOrigin = CGPoint(x: rectCenter.x + dx, y: rectCenter.y + dy)
				}
				updateStick(mode: mode, item: item, state: &state)
				if haptics { impactLight.impactOccurred() }

			case .dpad(let mode):
				updateDPad(mode: mode, rect: rect, point: pt, state: &state, haptics: haptics)

			case .trackpad:
				break
			}

			activeTouches[tid] = state
		}

		setNeedsDisplay()
	}

	override func touchesMoved(_ touches: Set<UITouch>, with event: UIEvent?) {
		guard store.isVisible else { return }

		if store.isEditing {
			guard let dragId = draggingControlId,
				  let dragTid = draggingTouchId,
				  let touch = touches.first(where: { ObjectIdentifier($0) == dragTid }),
				  bounds.width > 0, bounds.height > 0 else { return }

			let pt = touch.location(in: self)
			var nx = Double((pt.x + dragOffset.x) / bounds.width)
			var ny = Double((pt.y + dragOffset.y) / bounds.height)
			if store.activeProfile.snapToGrid {
				let step = 0.02
				nx = (nx / step).rounded() * step
				ny = (ny / step).rounded() * step
			}
			store.moveControl(id: dragId, x: nx, y: ny)
			setNeedsDisplay()
			return
		}

		let haptics = store.activeProfile.hapticsEnabled
		for touch in touches {
			let tid = ObjectIdentifier(touch)
			guard var state = activeTouches[tid],
				  let item = store.activeProfile.controls.first(where: { $0.id == state.controlId }) else { continue }

			let pt = touch.location(in: self)
			state.lastPoint = state.currentPoint
			state.currentPoint = pt

			switch item.kind {
			case .button:
				break

			case .thumbstick(let mode):
				updateStick(mode: mode, item: item, state: &state)

			case .dpad(let mode):
				let rect = item.frame(in: bounds)
				updateDPad(mode: mode, rect: rect, point: pt, state: &state, haptics: haptics)

			case .trackpad:
				let dx = pt.x - state.lastPoint.x
				let dy = pt.y - state.lastPoint.y
				if hypot(pt.x - state.startPoint.x, pt.y - state.startPoint.y) > 6 {
					state.didMoveTrackpad = true
				}
				if abs(dx) > 0.01 || abs(dy) > 0.01 {
					let sens = CGFloat(item.trackpadSensitivity * SettingsHandler.mouseSensitivity)
					let sendX = Int32(round(dx * sens))
					let sendY = Int32(round(dy * sens))
					if sendX != 0 || sendY != 0 {
						CParsec.sendMouseDelta(sendX, sendY)
					}
				}
			}

			activeTouches[tid] = state
		}

		setNeedsDisplay()
	}

	override func touchesEnded(_ touches: Set<UITouch>, with event: UIEvent?) {
		handleTouchesFinished(touches, cancelled: false)
	}

	override func touchesCancelled(_ touches: Set<UITouch>, with event: UIEvent?) {
		handleTouchesFinished(touches, cancelled: true)
	}

	private func handleTouchesFinished(_ touches: Set<UITouch>, cancelled: Bool) {
		if store.isEditing {
			for touch in touches where ObjectIdentifier(touch) == draggingTouchId {
				draggingControlId = nil
				draggingTouchId = nil
			}
			setNeedsDisplay()
			return
		}

		for touch in touches {
			let tid = ObjectIdentifier(touch)
			guard let state = activeTouches.removeValue(forKey: tid) else { continue }
			let item = store.activeProfile.controls.first(where: { $0.id == state.controlId })

			switch state.kind {
			case .button:
				if let item = item, !item.isToggle, let action = item.action {
					// Only release if no other active touch is holding the same control
					let stillHeld = activeTouches.values.contains(where: { $0.controlId == state.controlId })
					if !stillHeld {
						sendAction(action, pressed: false)
					}
				}

			case .thumbstick(let mode):
				releaseStick(mode: mode, state: state)

			case .dpad(let mode):
				releaseDPad(mode: mode, directions: state.activeDirections)

			case .trackpad:
				if !cancelled && !state.didMoveTrackpad && (touch.timestamp - state.startTime) < 0.24 {
					// Quick tap on trackpad = Left Click
					guard ParsecBackgroundManager.shared.hasActiveConnection else { break }
					CParsec.sendMouseClickMessage(MOUSE_L, true)
					DispatchQueue.main.asyncAfter(deadline: .now() + 0.025) {
						CParsec.sendMouseClickMessage(MOUSE_L, false)
					}
				}
			}
		}

		setNeedsDisplay()
	}

	// MARK: - Input Dispatch

	func releaseAllInputs() {
		activeTouches.removeAll()
		toggledControlIds.removeAll()

		if ParsecBackgroundManager.shared.hasActiveConnection {
			for btnRaw in pressedGamepadButtons {
				CParsec.sendGameControllerButtonMessage(controllerId: controllerId, ParsecGamepadButton(rawValue: btnRaw), pressed: false)
			}
			for trig in activeTriggers {
				CParsec.sendGameControllerAxisMessage(controllerId: controllerId, trig.parsecAxis, 0)
			}
			for mode in activeStickAxes {
				switch mode {
				case .leftStick:
					CParsec.sendGameControllerAxisMessage(controllerId: controllerId, GAMEPAD_AXIS_LX, 0)
					CParsec.sendGameControllerAxisMessage(controllerId: controllerId, GAMEPAD_AXIS_LY, 0)
				case .rightStick:
					CParsec.sendGameControllerAxisMessage(controllerId: controllerId, GAMEPAD_AXIS_RX, 0)
					CParsec.sendGameControllerAxisMessage(controllerId: controllerId, GAMEPAD_AXIS_RY, 0)
				case .wasd:
					break
				}
			}
			for keyCode in pressedKeyCodes {
				CParsec.sendKeyboardMessage(keyCode: keyCode, pressed: false)
			}
			for mbRaw in pressedMouseButtons {
				CParsec.sendMouseClickMessage(ParsecMouseButton(rawValue: mbRaw), false)
			}
		}

		pressedGamepadButtons.removeAll()
		activeTriggers.removeAll()
		activeStickAxes.removeAll()
		pressedKeyCodes.removeAll()
		pressedMouseButtons.removeAll()
		setNeedsDisplay()
	}

	private func sendAction(_ action: VirtualControlAction, pressed: Bool) {
		guard ParsecBackgroundManager.shared.hasActiveConnection else { return }
		switch action {
		case .gamepadButton(let btn):
			let pb = btn.parsecButton
			if pressed {
				pressedGamepadButtons.insert(pb.rawValue)
			} else {
				pressedGamepadButtons.remove(pb.rawValue)
			}
			CParsec.sendGameControllerButtonMessage(controllerId: controllerId, pb, pressed: pressed)

		case .gamepadTrigger(let side):
			if pressed {
				activeTriggers.insert(side)
			} else {
				activeTriggers.remove(side)
			}
			CParsec.sendGameControllerAxisMessage(controllerId: controllerId, side.parsecAxis, pressed ? 32767 : 0)

		case .keyboardKey(let keyCode, _):
			if pressed {
				pressedKeyCodes.insert(keyCode)
			} else {
				pressedKeyCodes.remove(keyCode)
			}
			CParsec.sendKeyboardMessage(keyCode: keyCode, pressed: pressed)

		case .mouseButton(let mb):
			switch mb {
			case .wheelUp:
				if pressed { CParsec.sendWheelMsg(x: 0, y: 120) }
			case .wheelDown:
				if pressed { CParsec.sendWheelMsg(x: 0, y: -120) }
			default:
				if let pmb = mb.parsecMouseButton {
					if pressed {
						pressedMouseButtons.insert(pmb.rawValue)
					} else {
						pressedMouseButtons.remove(pmb.rawValue)
					}
					CParsec.sendMouseClickMessage(pmb, pressed)
				}
			}
		}
	}

	private func updateStick(mode: VirtualStickMode, item: VirtualControlItem, state: inout ActiveTouchState) {
		let rect = item.frame(in: bounds)
		let maxRadius = max(16, min(rect.width, rect.height) * 0.36)
		let dx = state.currentPoint.x - state.stickOrigin.x
		let dy = state.currentPoint.y - state.stickOrigin.y
		let dist = hypot(dx, dy)
		let clampedDist = min(dist, maxRadius)
		let angle = atan2(dy, dx)

		var nx = dist > 0.001 ? Double((cos(angle) * clampedDist) / maxRadius) : 0
		var ny = dist > 0.001 ? Double((sin(angle) * clampedDist) / maxRadius) : 0

		// Subtle 8% deadzone
		let mag = hypot(nx, ny)
		if mag < 0.08 {
			nx = 0
			ny = 0
		}

		guard ParsecBackgroundManager.shared.hasActiveConnection else { return }

		switch mode {
		case .leftStick:
			activeStickAxes.insert(.leftStick)
			let ix = Int16(max(-32767, min(32767, Int(round(nx * 32767.0)))))
			let iy = Int16(max(-32767, min(32767, Int(round(ny * 32767.0)))))
			CParsec.sendGameControllerAxisMessage(controllerId: controllerId, GAMEPAD_AXIS_LX, ix)
			CParsec.sendGameControllerAxisMessage(controllerId: controllerId, GAMEPAD_AXIS_LY, iy)

		case .rightStick:
			activeStickAxes.insert(.rightStick)
			let ix = Int16(max(-32767, min(32767, Int(round(nx * 32767.0)))))
			let iy = Int16(max(-32767, min(32767, Int(round(ny * 32767.0)))))
			CParsec.sendGameControllerAxisMessage(controllerId: controllerId, GAMEPAD_AXIS_RX, ix)
			CParsec.sendGameControllerAxisMessage(controllerId: controllerId, GAMEPAD_AXIS_RY, iy)

		case .wasd:
			var desired = Set<UInt32>()
			if ny < -0.28 { desired.insert(26) } // W
			if ny > 0.28 { desired.insert(22) }  // S
			if nx < -0.28 { desired.insert(4) }  // A
			if nx > 0.28 { desired.insert(7) }   // D

			let toRelease = state.activeWASD.subtracting(desired)
			let toPress = desired.subtracting(state.activeWASD)
			for code in toRelease {
				pressedKeyCodes.remove(code)
				CParsec.sendKeyboardMessage(keyCode: code, pressed: false)
			}
			for code in toPress {
				pressedKeyCodes.insert(code)
				CParsec.sendKeyboardMessage(keyCode: code, pressed: true)
			}
			state.activeWASD = desired
		}
	}

	private func releaseStick(mode: VirtualStickMode, state: ActiveTouchState) {
		guard ParsecBackgroundManager.shared.hasActiveConnection else { return }
		switch mode {
		case .leftStick:
			activeStickAxes.remove(.leftStick)
			CParsec.sendGameControllerAxisMessage(controllerId: controllerId, GAMEPAD_AXIS_LX, 0)
			CParsec.sendGameControllerAxisMessage(controllerId: controllerId, GAMEPAD_AXIS_LY, 0)
		case .rightStick:
			activeStickAxes.remove(.rightStick)
			CParsec.sendGameControllerAxisMessage(controllerId: controllerId, GAMEPAD_AXIS_RX, 0)
			CParsec.sendGameControllerAxisMessage(controllerId: controllerId, GAMEPAD_AXIS_RY, 0)
		case .wasd:
			for code in state.activeWASD {
				pressedKeyCodes.remove(code)
				CParsec.sendKeyboardMessage(keyCode: code, pressed: false)
			}
		}
	}

	private func updateDPad(mode: VirtualDPadMode, rect: CGRect, point: CGPoint, state: inout ActiveTouchState, haptics: Bool) {
		let cx = rect.midX
		let cy = rect.midY
		let dx = point.x - cx
		let dy = point.y - cy
		let radius = min(rect.width, rect.height) * 0.5
		let dist = hypot(dx, dy)

		var desired = Set<DPadDirection>()
		if dist > radius * 0.20 {
			let deg = atan2(dy, dx) * 180.0 / .pi // -180 ... 180
			// 8-way sectors (45 deg each, 22.5 deg overlap around diagonals)
			if deg >= -112.5 && deg <= -67.5 {
				desired.insert(.up)
			} else if deg > -67.5 && deg < -22.5 {
				desired.insert(.up); desired.insert(.right)
			} else if deg >= -22.5 && deg <= 22.5 {
				desired.insert(.right)
			} else if deg > 22.5 && deg < 67.5 {
				desired.insert(.down); desired.insert(.right)
			} else if deg >= 67.5 && deg <= 112.5 {
				desired.insert(.down)
			} else if deg > 112.5 && deg < 157.5 {
				desired.insert(.down); desired.insert(.left)
			} else if deg >= 157.5 || deg <= -157.5 {
				desired.insert(.left)
			} else {
				desired.insert(.up); desired.insert(.left)
			}
		}

		if desired != state.activeDirections {
			let toRelease = state.activeDirections.subtracting(desired)
			let toPress = desired.subtracting(state.activeDirections)
			for dir in toRelease { sendDPadDirection(dir, mode: mode, pressed: false) }
			for dir in toPress { sendDPadDirection(dir, mode: mode, pressed: true) }
			state.activeDirections = desired
			if haptics && !toPress.isEmpty {
				selectionFeedback.selectionChanged()
			}
		}
	}

	private func releaseDPad(mode: VirtualDPadMode, directions: Set<DPadDirection>) {
		for dir in directions {
			sendDPadDirection(dir, mode: mode, pressed: false)
		}
	}

	private func sendDPadDirection(_ dir: DPadDirection, mode: VirtualDPadMode, pressed: Bool) {
		guard ParsecBackgroundManager.shared.hasActiveConnection else { return }
		switch mode {
		case .gamepad:
			let btn: ParsecGamepadButton
			switch dir {
			case .up: btn = GAMEPAD_BUTTON_DPAD_UP
			case .down: btn = GAMEPAD_BUTTON_DPAD_DOWN
			case .left: btn = GAMEPAD_BUTTON_DPAD_LEFT
			case .right: btn = GAMEPAD_BUTTON_DPAD_RIGHT
			}
			if pressed { pressedGamepadButtons.insert(btn.rawValue) } else { pressedGamepadButtons.remove(btn.rawValue) }
			CParsec.sendGameControllerButtonMessage(controllerId: controllerId, btn, pressed: pressed)

		case .arrows:
			let code: UInt32
			switch dir {
			case .up: code = 82
			case .down: code = 81
			case .left: code = 80
			case .right: code = 79
			}
			if pressed { pressedKeyCodes.insert(code) } else { pressedKeyCodes.remove(code) }
			CParsec.sendKeyboardMessage(keyCode: code, pressed: pressed)

		case .wasd:
			let code: UInt32
			switch dir {
			case .up: code = 26
			case .down: code = 22
			case .left: code = 4
			case .right: code = 7
			}
			if pressed { pressedKeyCodes.insert(code) } else { pressedKeyCodes.remove(code) }
			CParsec.sendKeyboardMessage(keyCode: code, pressed: pressed)
		}
	}

	// MARK: - Rendering

	override func draw(_ rect: CGRect) {
		guard store.isVisible, let ctx = UIGraphicsGetCurrentContext() else { return }
		let profile = store.activeProfile
		let editing = store.isEditing

		// Subtle grid in edit mode
		if editing {
			drawEditGrid(in: ctx)
		}

		for item in profile.controls {
			let frame = item.frame(in: bounds)
			let effectiveAlpha = CGFloat(max(0.15, min(1.0, item.opacity * profile.globalOpacity)))
			let isSelected = editing && store.selectedControlId == item.id
			let activeState = activeTouches.values.first(where: { $0.controlId == item.id })
			let isToggled = toggledControlIds.contains(item.id)
			let isPressed = activeState != nil || isToggled

			ctx.saveGState()
			ctx.setAlpha(editing ? max(0.55, effectiveAlpha) : effectiveAlpha)

			switch item.kind {
			case .button:
				drawButton(item: item, frame: frame, isPressed: isPressed, isToggled: isToggled, in: ctx)
			case .thumbstick(let mode):
				drawThumbstick(item: item, mode: mode, frame: frame, activeState: activeState, in: ctx)
			case .dpad:
				drawDPad(item: item, frame: frame, activeDirs: activeState?.activeDirections ?? [], in: ctx)
			case .trackpad:
				drawTrackpad(item: item, frame: frame, isActive: activeState != nil, in: ctx)
			}

			ctx.restoreGState()

			if editing {
				drawEditSelection(frame: frame, isSelected: isSelected, in: ctx)
			}
		}
	}

	private func drawEditGrid(in ctx: CGContext) {
		ctx.saveGState()
		ctx.setFillColor(UIColor.black.withAlphaComponent(0.22).cgColor)
		ctx.fill(bounds)

		ctx.setStrokeColor(UIColor.white.withAlphaComponent(0.08).cgColor)
		ctx.setLineWidth(1)
		let stepX = bounds.width * 0.05
		let stepY = bounds.height * 0.05
		if stepX > 4 && stepY > 4 {
			var x = stepX
			while x < bounds.width {
				ctx.move(to: CGPoint(x: x, y: 0))
				ctx.addLine(to: CGPoint(x: x, y: bounds.height))
				x += stepX
			}
			var y = stepY
			while y < bounds.height {
				ctx.move(to: CGPoint(x: 0, y: y))
				ctx.addLine(to: CGPoint(x: bounds.width, y: y))
				y += stepY
			}
			ctx.strokePath()
		}
		ctx.restoreGState()
	}

	private func drawEditSelection(frame: CGRect, isSelected: Bool, in ctx: CGContext) {
		ctx.saveGState()
		let box = frame.insetBy(dx: -4, dy: -4)
		let path = UIBezierPath(roundedRect: box, cornerRadius: 10)
		if isSelected {
			ctx.setStrokeColor(Self.accentCyan.cgColor)
			ctx.setLineWidth(2.4)
			ctx.addPath(path.cgPath)
			ctx.strokePath()
		} else {
			ctx.setStrokeColor(UIColor.white.withAlphaComponent(0.35).cgColor)
			ctx.setLineWidth(1.0)
			ctx.setLineDash(phase: 0, lengths: [4, 4])
			ctx.addPath(path.cgPath)
			ctx.strokePath()
		}
		ctx.restoreGState()
	}

	private func drawButton(item: VirtualControlItem, frame: CGRect, isPressed: Bool, isToggled: Bool, in ctx: CGContext) {
		let accent = UIColor.fromHex(item.accentHex) ?? UIColor.white
		let drawRect = isPressed ? frame.insetBy(dx: 1.5, dy: 1.5) : frame

		let cornerRadius: CGFloat
		switch item.shape {
		case .circle: cornerRadius = min(drawRect.width, drawRect.height) / 2
		case .pill: cornerRadius = min(drawRect.width, drawRect.height) / 2
		case .roundedRect: cornerRadius = 12
		}

		let path = UIBezierPath(roundedRect: drawRect, cornerRadius: cornerRadius)

		let fillColor = isPressed
			? accent.withAlphaComponent(0.55)
			: UIColor(white: 0.08, alpha: 0.65)
		ctx.setFillColor(fillColor.cgColor)
		ctx.addPath(path.cgPath)
		ctx.fillPath()

		let borderColor = isPressed
			? accent.withAlphaComponent(0.98)
			: accent.withAlphaComponent(0.65)
		ctx.setStrokeColor(borderColor.cgColor)
		ctx.setLineWidth(isPressed ? 2.5 : 1.7)
		ctx.addPath(path.cgPath)
		ctx.strokePath()

		// Toggle badge dot
		if item.isToggle {
			let dotSize: CGFloat = 6
			let dotRect = CGRect(x: drawRect.midX - dotSize / 2, y: drawRect.maxY - dotSize - 4, width: dotSize, height: dotSize)
			ctx.setFillColor((isToggled ? UIColor.systemGreen : UIColor.white.withAlphaComponent(0.4)).cgColor)
			ctx.fillEllipse(in: dotRect)
		}

		// Label
		let fontSize = max(10, min(18, drawRect.height * (item.label.count <= 2 ? 0.36 : 0.27)))
		let attrs: [NSAttributedString.Key: Any] = [
			.font: UIFont.systemFont(ofSize: fontSize, weight: .bold),
			.foregroundColor: isPressed ? UIColor.white : (UIColor.fromHex(item.accentHex) ?? UIColor.white)
		]
		let ns = item.label as NSString
		let textSize = ns.size(withAttributes: attrs)
		let textOrigin = CGPoint(x: drawRect.midX - textSize.width / 2, y: drawRect.midY - textSize.height / 2)
		ns.draw(at: textOrigin, withAttributes: attrs)
	}

	private func drawThumbstick(item: VirtualControlItem, mode: VirtualStickMode, frame: CGRect, activeState: ActiveTouchState?, in ctx: CGContext) {
		let radius = min(frame.width, frame.height) * 0.5
		let baseCenter = activeState?.stickOrigin ?? CGPoint(x: frame.midX, y: frame.midY)
		let baseRect = CGRect(x: baseCenter.x - radius, y: baseCenter.y - radius, width: radius * 2, height: radius * 2)

		// Outer ring
		ctx.setFillColor(UIColor(white: 0.07, alpha: 0.50).cgColor)
		ctx.fillEllipse(in: baseRect)
		ctx.setStrokeColor(UIColor.white.withAlphaComponent(activeState != nil ? 0.72 : 0.42).cgColor)
		ctx.setLineWidth(1.8)
		ctx.strokeEllipse(in: baseRect)

		// Inner guide ticks
		let tickInset: CGFloat = 8
		ctx.setStrokeColor(UIColor.white.withAlphaComponent(0.22).cgColor)
		ctx.setLineWidth(1.2)
		for angle in [0.0, Double.pi / 2, Double.pi, -Double.pi / 2] {
			let p1 = CGPoint(x: baseCenter.x + CGFloat(cos(angle)) * (radius - tickInset), y: baseCenter.y + CGFloat(sin(angle)) * (radius - tickInset))
			let p2 = CGPoint(x: baseCenter.x + CGFloat(cos(angle)) * (radius - 2), y: baseCenter.y + CGFloat(sin(angle)) * (radius - 2))
			ctx.move(to: p1)
			ctx.addLine(to: p2)
		}
		ctx.strokePath()

		// Thumb puck
		let maxTravel = radius * 0.72
		var puckCenter = baseCenter
		if let st = activeState {
			let dx = st.currentPoint.x - baseCenter.x
			let dy = st.currentPoint.y - baseCenter.y
			let d = hypot(dx, dy)
			if d > 0.001 {
				let clamped = min(d, maxTravel)
				let a = atan2(dy, dx)
				puckCenter = CGPoint(x: baseCenter.x + cos(a) * clamped, y: baseCenter.y + sin(a) * clamped)
			}
		}

		let puckRadius = radius * 0.42
		let puckRect = CGRect(x: puckCenter.x - puckRadius, y: puckCenter.y - puckRadius, width: puckRadius * 2, height: puckRadius * 2)
		let accent = mode == .wasd ? Self.accentCyan : UIColor.white

		ctx.setFillColor((activeState != nil ? accent.withAlphaComponent(0.45) : UIColor(white: 0.22, alpha: 0.75)).cgColor)
		ctx.fillEllipse(in: puckRect)
		ctx.setStrokeColor(accent.withAlphaComponent(0.85).cgColor)
		ctx.setLineWidth(2.0)
		ctx.strokeEllipse(in: puckRect)

		let label = item.label.isEmpty ? mode.defaultLabel : item.label
		let attrs: [NSAttributedString.Key: Any] = [
			.font: UIFont.systemFont(ofSize: max(10, puckRadius * 0.55), weight: .bold),
			.foregroundColor: UIColor.white
		]
		let ns = label as NSString
		let sz = ns.size(withAttributes: attrs)
		ns.draw(at: CGPoint(x: puckCenter.x - sz.width / 2, y: puckCenter.y - sz.height / 2), withAttributes: attrs)
	}

	private func drawDPad(item: VirtualControlItem, frame: CGRect, activeDirs: Set<DPadDirection>, in ctx: CGContext) {
		let size = min(frame.width, frame.height)
		let cx = frame.midX
		let cy = frame.midY
		let armW = size * 0.34
		let armL = size * 0.34
		let halfW = armW / 2

		// Subtle backing disk
		let diskRect = CGRect(x: cx - size / 2, y: cy - size / 2, width: size, height: size)
		ctx.setFillColor(UIColor(white: 0.05, alpha: 0.35).cgColor)
		ctx.fillEllipse(in: diskRect)

		let arms: [(DPadDirection, CGRect, String)] = [
			(.up, CGRect(x: cx - halfW, y: cy - halfW - armL, width: armW, height: armL), "▲"),
			(.down, CGRect(x: cx - halfW, y: cy + halfW, width: armW, height: armL), "▼"),
			(.left, CGRect(x: cx - halfW - armL, y: cy - halfW, width: armL, height: armW), "◀"),
			(.right, CGRect(x: cx + halfW, y: cy - halfW, width: armL, height: armW), "▶")
		]

		for (dir, armRect, glyph) in arms {
			let pressed = activeDirs.contains(dir)
			let path = UIBezierPath(roundedRect: armRect.insetBy(dx: 1, dy: 1), cornerRadius: 7)
			ctx.setFillColor((pressed ? Self.accentCyan.withAlphaComponent(0.6) : UIColor(white: 0.10, alpha: 0.72)).cgColor)
			ctx.addPath(path.cgPath)
			ctx.fillPath()

			ctx.setStrokeColor(UIColor.white.withAlphaComponent(pressed ? 0.95 : 0.55).cgColor)
			ctx.setLineWidth(pressed ? 2.0 : 1.4)
			ctx.addPath(path.cgPath)
			ctx.strokePath()

			let attrs: [NSAttributedString.Key: Any] = [
				.font: UIFont.systemFont(ofSize: max(10, armW * 0.38), weight: .bold),
				.foregroundColor: UIColor.white.withAlphaComponent(pressed ? 1.0 : 0.85)
			]
			let ns = glyph as NSString
			let sz = ns.size(withAttributes: attrs)
			ns.draw(at: CGPoint(x: armRect.midX - sz.width / 2, y: armRect.midY - sz.height / 2), withAttributes: attrs)
		}

		// Center pivot
		let centerRect = CGRect(x: cx - halfW, y: cy - halfW, width: armW, height: armW)
		ctx.setFillColor(UIColor(white: 0.14, alpha: 0.85).cgColor)
		ctx.fill(centerRect)
	}

	private func drawTrackpad(item: VirtualControlItem, frame: CGRect, isActive: Bool, in ctx: CGContext) {
		let path = UIBezierPath(roundedRect: frame, cornerRadius: 16)
		ctx.setFillColor((isActive ? Self.accentCyan.withAlphaComponent(0.18) : UIColor(white: 0.08, alpha: 0.35)).cgColor)
		ctx.addPath(path.cgPath)
		ctx.fillPath()

		ctx.setStrokeColor((isActive ? Self.accentCyan.withAlphaComponent(0.85) : UIColor.white.withAlphaComponent(0.40)).cgColor)
		ctx.setLineWidth(isActive ? 2.0 : 1.4)
		ctx.addPath(path.cgPath)
		ctx.strokePath()

		// Subtle dot matrix
		ctx.setFillColor(UIColor.white.withAlphaComponent(0.18).cgColor)
		let cols = 5
		let rows = 4
		for r in 1...rows {
			for c in 1...cols {
				let x = frame.minX + frame.width * CGFloat(c) / CGFloat(cols + 1)
				let y = frame.minY + frame.height * CGFloat(r) / CGFloat(rows + 1)
				ctx.fillEllipse(in: CGRect(x: x - 1.5, y: y - 1.5, width: 3, height: 3))
			}
		}

		let attrs: [NSAttributedString.Key: Any] = [
			.font: UIFont.systemFont(ofSize: 11, weight: .semibold),
			.foregroundColor: UIColor.white.withAlphaComponent(0.65)
		]
		let ns = (item.label.isEmpty ? "TRACKPAD" : item.label) as NSString
		let sz = ns.size(withAttributes: attrs)
		ns.draw(at: CGPoint(x: frame.midX - sz.width / 2, y: frame.minY + 8), withAttributes: attrs)
	}
}
