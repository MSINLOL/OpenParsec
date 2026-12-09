import UIKit
import ParsecSDK
import Combine

final class VirtualGamepadOverlayView: UIView {

	private enum TouchRole {
		case control(UUID, VirtualControlKind)
		case emptyRightStickAim
	}

	private struct ActiveTouchState {
		let role: TouchRole
		var startPoint: CGPoint
		var currentPoint: CGPoint
		var lastPoint: CGPoint
		var startTime: CFTimeInterval
		var lastMoveTime: CFTimeInterval
		var stickOrigin: CGPoint
		var activeDirections: Set<DPadDirection> = []
		var activeWASD: Set<UInt32> = []
		var autoSprintActive: Bool = false
		var didMoveTrackpad: Bool = false
		var analogValue: Double = 1.0
		var didSwipeLockThisTouch: Bool = false
		var radialSelectedIndex: Int? = nil
		var radialCenter: CGPoint = .zero
		// Touch-to-right-stick velocity state
		var touchAimX: Double = 0
		var touchAimY: Double = 0
	}

	private enum DPadDirection: Hashable {
		case up, down, left, right
	}

	private let store = VirtualGamepadStore.shared
	private let motion = VirtualGamepadMotionManager.shared
	private var cancellables = Set<AnyCancellable>()

	private var activeTouches: [ObjectIdentifier: ActiveTouchState] = [:]
	private var lockedControlIds: Set<UUID> = []

	// Track live pressed state for guaranteed zero-stuck release
	private var pressedGamepadButtons: Set<UInt32> = []
	private var pressedKeyCodes: Set<UInt32> = []
	private var pressedMouseButtons: Set<UInt32> = []
	private var activeTriggers: Set<VirtualTriggerSide> = []
	private var activeStickAxes: Set<VirtualStickMode> = []
	private var touchAimSendingRightStick: Bool = false

	// DisplayLink for smooth touch-to-right-stick decay when finger pauses
	private var aimDecayLink: CADisplayLink?

	// Edit mode drag state
	private var draggingControlId: UUID?
	private var draggingTouchId: ObjectIdentifier?
	private var dragOffset: CGPoint = .zero

	// Haptics
	private let impactLight = UIImpactFeedbackGenerator(style: .light)
	private let impactMedium = UIImpactFeedbackGenerator(style: .medium)
	private let selectionFeedback = UISelectionFeedbackGenerator()

	private let controllerId: UInt32 = 1
	private static let accentCyan = UIColor(red: 0.20, green: 0.78, blue: 1.0, alpha: 1.0)
	private static let accentAmber = UIColor(red: 1.0, green: 0.62, blue: 0.04, alpha: 1.0)
	private static let accentGreen = UIColor(red: 0.20, green: 0.82, blue: 0.36, alpha: 1.0)

	override init(frame: CGRect) {
		super.init(frame: frame)
		commonInit()
	}

	required init?(coder: NSCoder) {
		super.init(coder: coder)
		commonInit()
	}

	deinit {
		stopAimDecayLink()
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
		if store.activeProfile.emptyTouchMode != .passThroughMouse {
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
		for item in controls.reversed() {
			let rect = item.frame(in: bounds)
			let pad: CGFloat
			switch item.kind {
			case .button: pad = store.isEditing ? 10 : 7
			case .thumbstick: pad = store.isEditing ? 10 : 12
			case .dpad: pad = store.isEditing ? 10 : 8
			case .trackpad: pad = store.isEditing ? 8 : 0
			case .radialMenu: pad = store.isEditing ? 10 : 8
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

		let profile = store.activeProfile
		let haptics = profile.hapticsEnabled
		if haptics { impactLight.prepare() }

		for touch in touches {
			let pt = touch.location(in: self)
			let tid = ObjectIdentifier(touch)
			let now = CACurrentMediaTime()

			if let item = hitControl(at: pt) {
				let rect = item.frame(in: bounds)
				let rectCenter = CGPoint(x: rect.midX, y: rect.midY)

				var state = ActiveTouchState(
					role: .control(item.id, item.kind),
					startPoint: pt,
					currentPoint: pt,
					lastPoint: pt,
					startTime: now,
					lastMoveTime: now,
					stickOrigin: rectCenter
				)

				switch item.kind {
				case .button:
					if let action = item.action {
						if item.behavior == .toggle {
							if lockedControlIds.contains(item.id) {
								lockedControlIds.remove(item.id)
								sendAction(action, pressed: false)
							} else {
								lockedControlIds.insert(item.id)
								sendAction(action, pressed: true)
							}
						} else {
							// If it was swipe-locked, tapping again unlocks it
							if lockedControlIds.contains(item.id) {
								lockedControlIds.remove(item.id)
								state.didSwipeLockThisTouch = true // prevent instant re-press on release
								sendAction(action, pressed: false)
							} else {
								if case .gamepadTrigger(let side) = action, item.analogTriggerSlide {
									let val = computeAnalogTriggerValue(item: item, rect: rect, point: pt, isInitialTouch: true)
									state.analogValue = val
									sendAnalogTrigger(side, value: val)
								} else {
									sendAction(action, pressed: true)
								}
							}
						}
						if haptics { impactLight.impactOccurred() }
					}

				case .thumbstick(let mode):
					if item.floatingStick {
						let maxShift = min(rect.width, rect.height) * 0.26
						let dx = max(-maxShift, min(maxShift, pt.x - rectCenter.x))
						let dy = max(-maxShift, min(maxShift, pt.y - rectCenter.y))
						state.stickOrigin = CGPoint(x: rectCenter.x + dx, y: rectCenter.y + dy)
					}
					updateStick(mode: mode, item: item, state: &state, haptics: haptics)
					if haptics { impactLight.impactOccurred() }

				case .dpad(let mode):
					updateDPad(mode: mode, item: item, rect: rect, point: pt, state: &state, haptics: haptics)

				case .trackpad:
					if item.trackpadMode == .rightStick {
						ensureAimDecayLink()
					}

				case .radialMenu:
					let wheelRadius: CGFloat = 112
					let clampedX = max(wheelRadius + 16, min(bounds.width - wheelRadius - 16, rectCenter.x))
					let clampedY = max(wheelRadius + 16, min(bounds.height - wheelRadius - 16, rectCenter.y))
					state.radialCenter = CGPoint(x: clampedX, y: clampedY)
					if haptics { impactLight.impactOccurred() }
				}

				activeTouches[tid] = state
			} else if profile.emptyTouchMode == .rightStickAim {
				// Empty space Touch-to-Right-Stick Camera Aim!
				let state = ActiveTouchState(
					role: .emptyRightStickAim,
					startPoint: pt,
					currentPoint: pt,
					lastPoint: pt,
					startTime: now,
					lastMoveTime: now,
					stickOrigin: pt
				)
				activeTouches[tid] = state
				ensureAimDecayLink()
			}
		}

		syncMotionGates()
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

		let profile = store.activeProfile
		let haptics = profile.hapticsEnabled
		let now = CACurrentMediaTime()

		for touch in touches {
			let tid = ObjectIdentifier(touch)
			guard var state = activeTouches[tid] else { continue }
			let pt = touch.location(in: self)
			let dt = max(0.004, min(0.05, now - state.lastMoveTime))
			state.lastPoint = state.currentPoint
			state.currentPoint = pt
			state.lastMoveTime = now

			switch state.role {
			case .emptyRightStickAim:
				let dx = pt.x - state.lastPoint.x
				let dy = pt.y - state.lastPoint.y
				if hypot(pt.x - state.startPoint.x, pt.y - state.startPoint.y) > 6 {
					state.didMoveTrackpad = true
				}
				updateTouchAimRightStick(
					dx: dx, dy: dy, dt: dt,
					sensX: profile.emptyTouchAim.sensitivityX,
					sensY: profile.emptyTouchAim.sensitivityY,
					deadzoneBoost: profile.emptyTouchAim.stickDeadzoneBoost,
					invertY: profile.emptyTouchAim.invertY,
					state: &state
				)

			case .control(let controlId, _):
				guard let item = profile.controls.first(where: { $0.id == controlId }) else { continue }
				let rect = item.frame(in: bounds)

				switch item.kind {
				case .button:
					guard let action = item.action else { break }
					if item.behavior == .swipeLock && !state.didSwipeLockThisTouch && !lockedControlIds.contains(item.id) {
						// Swipe UP to engage lock / cruise control
						if state.startPoint.y - pt.y >= 30 {
							lockedControlIds.insert(item.id)
							state.didSwipeLockThisTouch = true
							if case .gamepadTrigger(let side) = action {
								state.analogValue = 1.0
								sendAnalogTrigger(side, value: 1.0)
							} else {
								sendAction(action, pressed: true)
							}
							if haptics { impactMedium.impactOccurred() }
						}
					}
					if !lockedControlIds.contains(item.id),
					   case .gamepadTrigger(let side) = action,
					   item.analogTriggerSlide {
						let val = computeAnalogTriggerValue(item: item, rect: rect, point: pt, isInitialTouch: false)
						state.analogValue = val
						sendAnalogTrigger(side, value: val)
					}

				case .thumbstick(let mode):
					updateStick(mode: mode, item: item, state: &state, haptics: haptics)

				case .dpad(let mode):
					updateDPad(mode: mode, item: item, rect: rect, point: pt, state: &state, haptics: haptics)

				case .trackpad:
					let dx = pt.x - state.lastPoint.x
					let dy = pt.y - state.lastPoint.y
					if hypot(pt.x - state.startPoint.x, pt.y - state.startPoint.y) > 6 {
						state.didMoveTrackpad = true
					}
					switch item.trackpadMode {
					case .rightStick:
						updateTouchAimRightStick(
							dx: dx, dy: dy, dt: dt,
							sensX: item.trackpadSensitivityX,
							sensY: item.trackpadSensitivityY,
							deadzoneBoost: item.trackpadDeadzoneBoost,
							invertY: item.trackpadInvertY,
							state: &state
						)
					case .mouse:
						if abs(dx) > 0.01 || abs(dy) > 0.01 {
							let sendX = Int32(round(Double(dx) * item.trackpadSensitivityX * SettingsHandler.mouseSensitivity))
							let sendY = Int32(round(Double(dy) * item.trackpadSensitivityY * SettingsHandler.mouseSensitivity * (item.trackpadInvertY ? -1.0 : 1.0)))
							if sendX != 0 || sendY != 0 {
								CParsec.sendMouseDelta(sendX, sendY)
							}
						}
					}

				case .radialMenu:
					let count = item.radialSlices.count
					guard count > 0 else { break }
					let dx = pt.x - state.radialCenter.x
					let dy = pt.y - state.radialCenter.y
					let dist = hypot(dx, dy)
					let newIdx: Int?
					if dist > 26 {
						// Angle starting from top (-pi/2), clockwise
						var angle = atan2(dy, dx) + (.pi / 2)
						if angle < 0 { angle += 2 * .pi }
						let sliceAngle = (2 * .pi) / CGFloat(count)
						let shifted = (angle + sliceAngle / 2).truncatingRemainder(dividingBy: 2 * .pi)
						newIdx = Int(shifted / sliceAngle) % count
					} else {
						newIdx = nil
					}
					if newIdx != state.radialSelectedIndex {
						state.radialSelectedIndex = newIdx
						if haptics && newIdx != nil {
							selectionFeedback.selectionChanged()
						}
					}
				}
			}

			activeTouches[tid] = state
		}

		syncMotionGates()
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

		let profile = store.activeProfile
		let now = CACurrentMediaTime()

		for touch in touches {
			let tid = ObjectIdentifier(touch)
			guard let state = activeTouches.removeValue(forKey: tid) else { continue }

			switch state.role {
			case .emptyRightStickAim:
				releaseTouchAimRightStickIfUnused()
				if !cancelled && !state.didMoveTrackpad && (now - state.startTime) < 0.22,
				   let tapAction = profile.emptyTouchAim.tapAction {
					fireMomentaryAction(tapAction)
				}

			case .control(let controlId, let kind):
				let item = profile.controls.first(where: { $0.id == controlId })
				switch kind {
				case .button:
					if let item = item, let action = item.action {
						if !lockedControlIds.contains(item.id) && !state.didSwipeLockThisTouch {
							let stillHeld = activeTouches.values.contains {
								if case .control(let cid, _) = $0.role { return cid == controlId }
								return false
							}
							if !stillHeld {
								sendAction(action, pressed: false)
							}
						}
					}

				case .thumbstick(let mode):
					releaseStick(mode: mode, state: state)

				case .dpad(let mode):
					releaseDPad(mode: mode, directions: state.activeDirections)

				case .trackpad:
					if item?.trackpadMode == .rightStick {
						releaseTouchAimRightStickIfUnused()
					}
					if !cancelled && !state.didMoveTrackpad && (now - state.startTime) < 0.24 {
						if let tapAction = item?.trackpadTapAction {
							fireMomentaryAction(tapAction)
						} else if item?.trackpadMode == .mouse {
							fireMomentaryAction(.mouseButton(.left))
						}
					}

				case .radialMenu:
					if !cancelled,
					   let idx = state.radialSelectedIndex,
					   let item = item,
					   idx >= 0 && idx < item.radialSlices.count {
						let slice = item.radialSlices[idx]
						fireMomentaryAction(slice.action)
						if profile.hapticsEnabled { impactMedium.impactOccurred() }
					}
				}
			}
		}

		if !hasAnyRightStickTouchAim() {
			stopAimDecayLink()
		}
		syncMotionGates()
		setNeedsDisplay()
	}

	// MARK: - Analog Trigger Helper

	private func computeAnalogTriggerValue(item: VirtualControlItem, rect: CGRect, point: CGPoint, isInitialTouch: Bool) -> Double {
		if item.shape == .pedal {
			// Tall pedal: bottom = 15%, top = 100%
			let progress = Double((rect.maxY - point.y) / max(1, rect.height))
			return max(0.15, min(1.0, progress))
		} else {
			if isInitialTouch { return 1.0 }
			// Pill trigger: starts at 100%, dragging down feathers down to 15%
			let downShift = Double(max(0, point.y - rect.midY))
			let range = Double(max(40, rect.height * 1.4))
			return max(0.15, min(1.0, 1.0 - (downShift / range)))
		}
	}

	// MARK: - Touch-to-Right-Stick Camera Aim Engine

	private func updateTouchAimRightStick(
		dx: CGFloat, dy: CGFloat, dt: CFTimeInterval,
		sensX: Double, sensY: Double, deadzoneBoost: Double, invertY: Bool,
		state: inout ActiveTouchState
	) {
		guard ParsecBackgroundManager.shared.hasActiveConnection else { return }
		let vx = Double(dx) / dt
		let vy = Double(dy) / dt
		let refSpeed = 680.0

		var nx = (vx / refSpeed) * sensX
		var ny = (vy / refSpeed) * sensY * (invertY ? -1.0 : 1.0)

		// Apply deadzone boost so micro-aim movements clear PC game stick deadzones
		let mag = hypot(nx, ny)
		if mag > 0.012 {
			let clamped = min(1.0, mag)
			let boosted = deadzoneBoost + clamped * (1.0 - deadzoneBoost)
			let scale = boosted / mag
			nx *= scale
			ny *= scale
		} else {
			nx = 0
			ny = 0
		}

		// Light exponential smoothing for silky camera motion
		state.touchAimX = state.touchAimX * 0.25 + max(-1.0, min(1.0, nx)) * 0.75
		state.touchAimY = state.touchAimY * 0.25 + max(-1.0, min(1.0, ny)) * 0.75

		let ix = Int16(max(-32767, min(32767, Int(round(state.touchAimX * 32767.0)))))
		let iy = Int16(max(-32767, min(32767, Int(round(state.touchAimY * 32767.0)))))
		CParsec.sendGameControllerAxisMessage(controllerId: controllerId, GAMEPAD_AXIS_RX, ix)
		CParsec.sendGameControllerAxisMessage(controllerId: controllerId, GAMEPAD_AXIS_RY, iy)
		touchAimSendingRightStick = true
	}

	private func ensureAimDecayLink() {
		guard aimDecayLink == nil else { return }
		let link = CADisplayLink(target: self, selector: #selector(onAimDecayTick))
		link.add(to: .main, forMode: .common)
		aimDecayLink = link
	}

	private func stopAimDecayLink() {
		aimDecayLink?.invalidate()
		aimDecayLink = nil
	}

	@objc private func onAimDecayTick() {
		guard touchAimSendingRightStick else { return }
		let now = CACurrentMediaTime()
		var anyActive = false
		var needsZero = false

		for (tid, var st) in activeTouches {
			let isTouchAim: Bool
			switch st.role {
			case .emptyRightStickAim:
				isTouchAim = true
			case .control(let cid, .trackpad):
				isTouchAim = store.activeProfile.controls.first(where: { $0.id == cid })?.trackpadMode == .rightStick
			default:
				isTouchAim = false
			}
			guard isTouchAim else { continue }
			anyActive = true
			if now - st.lastMoveTime > 0.032 {
				st.touchAimX *= 0.45
				st.touchAimY *= 0.45
				if abs(st.touchAimX) < 0.02 && abs(st.touchAimY) < 0.02 {
					st.touchAimX = 0
					st.touchAimY = 0
					needsZero = true
				} else if ParsecBackgroundManager.shared.hasActiveConnection {
					let ix = Int16(max(-32767, min(32767, Int(round(st.touchAimX * 32767.0)))))
					let iy = Int16(max(-32767, min(32767, Int(round(st.touchAimY * 32767.0)))))
					CParsec.sendGameControllerAxisMessage(controllerId: controllerId, GAMEPAD_AXIS_RX, ix)
					CParsec.sendGameControllerAxisMessage(controllerId: controllerId, GAMEPAD_AXIS_RY, iy)
				}
				activeTouches[tid] = st
			}
		}

		if needsZero || !anyActive {
			if ParsecBackgroundManager.shared.hasActiveConnection {
				CParsec.sendGameControllerAxisMessage(controllerId: controllerId, GAMEPAD_AXIS_RX, 0)
				CParsec.sendGameControllerAxisMessage(controllerId: controllerId, GAMEPAD_AXIS_RY, 0)
			}
			touchAimSendingRightStick = false
			if !anyActive { stopAimDecayLink() }
		}
	}

	private func hasAnyRightStickTouchAim() -> Bool {
		for st in activeTouches.values {
			switch st.role {
			case .emptyRightStickAim:
				return true
			case .control(let cid, .trackpad):
				if store.activeProfile.controls.first(where: { $0.id == cid })?.trackpadMode == .rightStick {
					return true
				}
			default:
				break
			}
		}
		return false
	}

	private func releaseTouchAimRightStickIfUnused() {
		guard !hasAnyRightStickTouchAim(), touchAimSendingRightStick else { return }
		touchAimSendingRightStick = false
		if ParsecBackgroundManager.shared.hasActiveConnection {
			CParsec.sendGameControllerAxisMessage(controllerId: controllerId, GAMEPAD_AXIS_RX, 0)
			CParsec.sendGameControllerAxisMessage(controllerId: controllerId, GAMEPAD_AXIS_RY, 0)
		}
	}

	// MARK: - Motion Gates Sync

	private func syncMotionGates() {
		motion.isLTActive = activeTriggers.contains(.lt)
		motion.isRTActive = activeTriggers.contains(.rt)
		motion.isAimTouchActive = hasAnyRightStickTouchAim() || activeTouches.values.contains {
			if case .control(_, .trackpad) = $0.role { return true }
			return false
		}
		motion.isLeftStickTouched = activeTouches.values.contains {
			if case .control(_, .thumbstick(.leftStick)) = $0.role { return true }
			return false
		}
		motion.isRightStickTouched = touchAimSendingRightStick || activeTouches.values.contains {
			if case .control(_, .thumbstick(.rightStick)) = $0.role { return true }
			return false
		}
	}

	// MARK: - Input Dispatch

	func releaseAllInputs() {
		stopAimDecayLink()
		activeTouches.removeAll()
		lockedControlIds.removeAll()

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
			if touchAimSendingRightStick {
				CParsec.sendGameControllerAxisMessage(controllerId: controllerId, GAMEPAD_AXIS_RX, 0)
				CParsec.sendGameControllerAxisMessage(controllerId: controllerId, GAMEPAD_AXIS_RY, 0)
			}
			for keyCode in pressedKeyCodes {
				CParsec.sendKeyboardMessage(keyCode: keyCode, pressed: false)
			}
			for mbRaw in pressedMouseButtons {
				CParsec.sendMouseClickMessage(ParsecMouseButton(rawValue: mbRaw), false)
			}
		}

		touchAimSendingRightStick = false
		pressedGamepadButtons.removeAll()
		activeTriggers.removeAll()
		activeStickAxes.removeAll()
		pressedKeyCodes.removeAll()
		pressedMouseButtons.removeAll()
		motion.resetGates()
		setNeedsDisplay()
	}

	private func fireMomentaryAction(_ action: VirtualControlAction) {
		sendAction(action, pressed: true)
		DispatchQueue.main.asyncAfter(deadline: .now() + 0.055) { [weak self] in
			self?.sendAction(action, pressed: false)
		}
	}

	private func sendAnalogTrigger(_ side: VirtualTriggerSide, value: Double) {
		guard ParsecBackgroundManager.shared.hasActiveConnection else { return }
		let clamped = max(0.0, min(1.0, value))
		if clamped > 0.01 {
			activeTriggers.insert(side)
		} else {
			activeTriggers.remove(side)
		}
		let iv = Int16(max(0, min(32767, Int(round(clamped * 32767.0)))))
		CParsec.sendGameControllerAxisMessage(controllerId: controllerId, side.parsecAxis, iv)
	}

	private func sendComboAtom(_ atom: VirtualComboAtom, pressed: Bool) {
		switch atom {
		case .gamepadButton(let b): sendAction(.gamepadButton(b), pressed: pressed)
		case .gamepadTrigger(let t): sendAction(.gamepadTrigger(t), pressed: pressed)
		case .keyboardKey(let code, let name): sendAction(.keyboardKey(keyCode: code, keyName: name), pressed: pressed)
		case .mouseButton(let m): sendAction(.mouseButton(m), pressed: pressed)
		}
	}

	private func sendAction(_ action: VirtualControlAction, pressed: Bool) {
		guard ParsecBackgroundManager.shared.hasActiveConnection else { return }
		switch action {
		case .gamepadButton(let btn):
			let pb = btn.parsecButton
			if pressed { pressedGamepadButtons.insert(pb.rawValue) } else { pressedGamepadButtons.remove(pb.rawValue) }
			CParsec.sendGameControllerButtonMessage(controllerId: controllerId, pb, pressed: pressed)

		case .gamepadTrigger(let side):
			sendAnalogTrigger(side, value: pressed ? 1.0 : 0.0)

		case .keyboardKey(let keyCode, _):
			if pressed { pressedKeyCodes.insert(keyCode) } else { pressedKeyCodes.remove(keyCode) }
			CParsec.sendKeyboardMessage(keyCode: keyCode, pressed: pressed)

		case .mouseButton(let mb):
			switch mb {
			case .wheelUp:
				if pressed { CParsec.sendWheelMsg(x: 0, y: 120) }
			case .wheelDown:
				if pressed { CParsec.sendWheelMsg(x: 0, y: -120) }
			default:
				if let pmb = mb.parsecMouseButton {
					if pressed { pressedMouseButtons.insert(pmb.rawValue) } else { pressedMouseButtons.remove(pmb.rawValue) }
					CParsec.sendMouseClickMessage(pmb, pressed)
				}
			}

		case .combo(let atoms):
			for atom in atoms {
				sendComboAtom(atom, pressed: pressed)
			}
		}
	}

	private func updateStick(mode: VirtualStickMode, item: VirtualControlItem, state: inout ActiveTouchState, haptics: Bool) {
		let rect = item.frame(in: bounds)
		let maxRadius = max(16, min(rect.width, rect.height) * 0.38)
		let dx = state.currentPoint.x - state.stickOrigin.x
		let dy = state.currentPoint.y - state.stickOrigin.y
		let dist = hypot(dx, dy)
		let clampedDist = min(dist, maxRadius)
		let angle = atan2(dy, dx)

		let rawMag = dist > 0.001 ? Double(clampedDist / maxRadius) : 0.0
		let dz = max(0.0, min(0.45, item.stickDeadzone))

		var nx = 0.0
		var ny = 0.0
		if rawMag > dz {
			let rescaled = (rawMag - dz) / max(0.01, 1.0 - dz)
			let curved = item.stickCurve.apply(to: rescaled)
			nx = Double(cos(angle)) * curved
			ny = Double(sin(angle)) * curved
		}

		if item.invertX { nx = -nx }
		if item.invertY { ny = -ny }

		guard ParsecBackgroundManager.shared.hasActiveConnection else { return }

		// Outer-ring auto-sprint with hysteresis
		if item.autoSprintEnabled {
			let thresh = max(0.70, min(0.98, item.autoSprintThreshold))
			if !state.autoSprintActive && rawMag >= thresh {
				state.autoSprintActive = true
				if mode == .wasd {
					sendAction(.keyboardKey(keyCode: 225, keyName: "SHIFT"), pressed: true)
				} else {
					sendAction(.gamepadButton(.l3), pressed: true)
				}
				if haptics { selectionFeedback.selectionChanged() }
			} else if state.autoSprintActive && rawMag < (thresh - 0.10) {
				state.autoSprintActive = false
				if mode == .wasd {
					sendAction(.keyboardKey(keyCode: 225, keyName: "SHIFT"), pressed: false)
				} else {
					sendAction(.gamepadButton(.l3), pressed: false)
				}
			}
		}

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
			if ny < -0.25 { desired.insert(26) } // W
			if ny > 0.25 { desired.insert(22) }  // S
			if nx < -0.25 { desired.insert(4) }  // A
			if nx > 0.25 { desired.insert(7) }   // D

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
		if state.autoSprintActive {
			if mode == .wasd {
				sendAction(.keyboardKey(keyCode: 225, keyName: "SHIFT"), pressed: false)
			} else {
				sendAction(.gamepadButton(.l3), pressed: false)
			}
		}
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

	private func updateDPad(mode: VirtualDPadMode, item: VirtualControlItem, rect: CGRect, point: CGPoint, state: inout ActiveTouchState, haptics: Bool) {
		let cx = rect.midX
		let cy = rect.midY
		let dx = point.x - cx
		let dy = point.y - cy
		let radius = min(rect.width, rect.height) * 0.5
		let dist = hypot(dx, dy)
		let dz = CGFloat(max(0.10, min(0.45, item.dpadDeadzone)))

		var desired = Set<DPadDirection>()
		if dist > radius * dz {
			let deg = atan2(dy, dx) * 180.0 / .pi
			if item.dpadEightWay {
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
			} else {
				// Crisp 4-way cardinal lock
				if abs(dx) > abs(dy) {
					desired.insert(dx > 0 ? .right : .left)
				} else {
					desired.insert(dy > 0 ? .down : .up)
				}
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
		let theme = profile.theme

		if editing {
			drawEditGrid(in: ctx)
		}

		// Collect any open radial menu to draw last (on top of everything)
		var openRadial: (VirtualControlItem, ActiveTouchState)?

		for item in profile.controls {
			let frame = item.frame(in: bounds)
			let effectiveAlpha = CGFloat(max(0.15, min(1.0, item.opacity * profile.globalOpacity)))
			let isSelected = editing && store.selectedControlId == item.id
			let activeState = activeTouches.values.first {
				if case .control(let cid, _) = $0.role { return cid == item.id }
				return false
			}
			let isLocked = lockedControlIds.contains(item.id)
			let isPressed = activeState != nil || isLocked

			ctx.saveGState()
			ctx.setAlpha(editing ? max(0.62, effectiveAlpha) : effectiveAlpha)

			switch item.kind {
			case .button:
				drawButton(item: item, frame: frame, theme: theme, isPressed: isPressed, isLocked: isLocked, analogValue: isLocked ? 1.0 : (activeState?.analogValue ?? 0.0), in: ctx)
			case .thumbstick(let mode):
				drawThumbstick(item: item, mode: mode, frame: frame, theme: theme, activeState: activeState, in: ctx)
			case .dpad:
				drawDPad(item: item, frame: frame, theme: theme, activeDirs: activeState?.activeDirections ?? [], in: ctx)
			case .trackpad:
				drawTrackpad(item: item, frame: frame, theme: theme, isActive: activeState != nil, in: ctx)
			case .radialMenu:
				drawRadialButton(item: item, frame: frame, theme: theme, isOpen: activeState != nil, in: ctx)
				if let st = activeState, !editing {
					openRadial = (item, st)
				}
			}

			ctx.restoreGState()

			if editing {
				drawEditSelection(frame: frame, isSelected: isSelected, in: ctx)
			}
		}

		// Render expanded radial wheel on top of all other controls
		if let (radialItem, radialState) = openRadial {
			drawExpandedRadialWheel(item: radialItem, state: radialState, in: ctx)
		}
	}

	private func drawEditGrid(in ctx: CGContext) {
		ctx.saveGState()
		ctx.setFillColor(UIColor.black.withAlphaComponent(0.24).cgColor)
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
		// Center alignment crosshairs
		ctx.setStrokeColor(Self.accentCyan.withAlphaComponent(0.22).cgColor)
		ctx.setLineDash(phase: 0, lengths: [6, 6])
		ctx.move(to: CGPoint(x: bounds.midX, y: 0))
		ctx.addLine(to: CGPoint(x: bounds.midX, y: bounds.height))
		ctx.move(to: CGPoint(x: 0, y: bounds.midY))
		ctx.addLine(to: CGPoint(x: bounds.width, y: bounds.midY))
		ctx.strokePath()
		ctx.restoreGState()
	}

	private func drawEditSelection(frame: CGRect, isSelected: Bool, in ctx: CGContext) {
		ctx.saveGState()
		let box = frame.insetBy(dx: -4, dy: -4)
		let path = UIBezierPath(roundedRect: box, cornerRadius: 10)
		if isSelected {
			ctx.setStrokeColor(Self.accentCyan.cgColor)
			ctx.setLineWidth(2.6)
			ctx.addPath(path.cgPath)
			ctx.strokePath()
		} else {
			ctx.setStrokeColor(UIColor.white.withAlphaComponent(0.32).cgColor)
			ctx.setLineWidth(1.0)
			ctx.setLineDash(phase: 0, lengths: [4, 4])
			ctx.addPath(path.cgPath)
			ctx.strokePath()
		}
		ctx.restoreGState()
	}

	private func drawCenteredLabel(_ text: String, in rect: CGRect, fontSize: CGFloat, color: UIColor, shadow: Bool = true) {
		let paragraph = NSMutableParagraphStyle()
		paragraph.alignment = .center
		var attrs: [NSAttributedString.Key: Any] = [
			.font: UIFont.systemFont(ofSize: fontSize, weight: .bold),
			.foregroundColor: color,
			.paragraphStyle: paragraph
		]
		if shadow {
			let sh = NSShadow()
			sh.shadowColor = UIColor.black.withAlphaComponent(0.85)
			sh.shadowBlurRadius = 3
			sh.shadowOffset = CGSize(width: 0, height: 1)
			attrs[.shadow] = sh
		}
		let ns = text as NSString
		let sz = ns.size(withAttributes: attrs)
		let origin = CGPoint(x: rect.midX - sz.width / 2, y: rect.midY - sz.height / 2)
		ns.draw(at: origin, withAttributes: attrs)
	}

	private func drawButton(item: VirtualControlItem, frame: CGRect, theme: VirtualGamepadTheme, isPressed: Bool, isLocked: Bool, analogValue: Double, in ctx: CGContext) {
		let accent = UIColor.fromHex(item.accentHex) ?? UIColor.white
		let drawRect = isPressed ? frame.insetBy(dx: 1.5, dy: 1.5) : frame

		let cornerRadius: CGFloat
		switch item.shape {
		case .circle: cornerRadius = min(drawRect.width, drawRect.height) / 2
		case .pill: cornerRadius = min(drawRect.width, drawRect.height) / 2
		case .roundedRect: cornerRadius = 12
		case .pedal: cornerRadius = 14
		}

		let path = UIBezierPath(roundedRect: drawRect, cornerRadius: cornerRadius)

		// Base fill by theme
		switch theme {
		case .glassPro:
			ctx.saveGState()
			ctx.addPath(path.cgPath)
			ctx.clip()

			let baseFill = isPressed
				? accent.withAlphaComponent(0.50)
				: UIColor(red: 0.06, green: 0.07, blue: 0.10, alpha: 0.72)
			ctx.setFillColor(baseFill.cgColor)
			ctx.fill(drawRect)

			// Subtle colored inner ambient tint on accent buttons
			if !isPressed && item.accentHex != nil {
				ctx.setFillColor(accent.withAlphaComponent(0.14).cgColor)
				ctx.fill(drawRect)
			}

			// Analog trigger vertical fill gauge
			if isPressed && item.analogTriggerSlide && analogValue > 0.01 {
				let fillH = drawRect.height * CGFloat(analogValue)
				let gaugeRect = CGRect(x: drawRect.minX, y: drawRect.maxY - fillH, width: drawRect.width, height: fillH)
				ctx.setFillColor(accent.withAlphaComponent(0.45).cgColor)
				ctx.fill(gaugeRect)
			}

			// Top glass specular sheen
			let sheenRect = CGRect(x: drawRect.minX, y: drawRect.minY, width: drawRect.width, height: drawRect.height * 0.42)
			ctx.setFillColor(UIColor.white.withAlphaComponent(isPressed ? 0.16 : 0.09).cgColor)
			ctx.fill(sheenRect)
			ctx.restoreGState()

		case .classic:
			let fillColor = isPressed ? accent.withAlphaComponent(0.55) : UIColor(white: 0.08, alpha: 0.65)
			ctx.setFillColor(fillColor.cgColor)
			ctx.addPath(path.cgPath)
			ctx.fillPath()

		case .outline:
			let fillColor = isPressed ? accent.withAlphaComponent(0.38) : UIColor.black.withAlphaComponent(0.14)
			ctx.setFillColor(fillColor.cgColor)
			ctx.addPath(path.cgPath)
			ctx.fillPath()
		}

		// Border stroke
		let borderColor: UIColor
		if isLocked {
			borderColor = Self.accentGreen
		} else if isPressed {
			borderColor = accent
		} else {
			borderColor = (item.accentHex != nil ? accent : UIColor.white).withAlphaComponent(theme == .outline ? 0.85 : 0.72)
		}
		ctx.setStrokeColor(borderColor.cgColor)
		ctx.setLineWidth(isPressed || isLocked ? 2.6 : (theme == .glassPro ? 1.9 : 1.6))
		ctx.addPath(path.cgPath)
		ctx.strokePath()

		// Toggle / Swipe-Lock indicator pill at bottom
		if item.behavior != .hold {
			let badgeW: CGFloat = isLocked ? 14 : 6
			let badgeH: CGFloat = 4
			let badgeRect = CGRect(x: drawRect.midX - badgeW / 2, y: drawRect.maxY - badgeH - 4, width: badgeW, height: badgeH)
			let badgePath = UIBezierPath(roundedRect: badgeRect, cornerRadius: 2)
			ctx.setFillColor((isLocked ? Self.accentGreen : UIColor.white.withAlphaComponent(0.45)).cgColor)
			ctx.addPath(badgePath.cgPath)
			ctx.fillPath()
		}

		// High-contrast crisp label (always bright white in Glass Pro!)
		let minDim = min(drawRect.width, drawRect.height)
		let factor: CGFloat = item.label.count <= 2 ? 0.37 : (item.label.count <= 4 ? 0.28 : 0.22)
		let fontSize = max(10, min(19, minDim * factor))
		let textColor: UIColor = (theme == .glassPro || isPressed) ? .white : (UIColor.fromHex(item.accentHex) ?? .white)
		let displayLabel = isLocked && item.behavior == .swipeLock ? "\(item.label) 🔒" : item.label
		drawCenteredLabel(displayLabel, in: drawRect, fontSize: fontSize, color: textColor, shadow: true)
	}

	private func drawThumbstick(item: VirtualControlItem, mode: VirtualStickMode, frame: CGRect, theme: VirtualGamepadTheme, activeState: ActiveTouchState?, in ctx: CGContext) {
		let radius = min(frame.width, frame.height) * 0.5
		let baseCenter = activeState?.stickOrigin ?? CGPoint(x: frame.midX, y: frame.midY)
		let baseRect = CGRect(x: baseCenter.x - radius, y: baseCenter.y - radius, width: radius * 2, height: radius * 2)

		// Outer ring background
		switch theme {
		case .glassPro:
			ctx.setFillColor(UIColor(red: 0.05, green: 0.06, blue: 0.09, alpha: 0.58).cgColor)
			ctx.fillEllipse(in: baseRect)
		case .classic:
			ctx.setFillColor(UIColor(white: 0.07, alpha: 0.50).cgColor)
			ctx.fillEllipse(in: baseRect)
		case .outline:
			ctx.setFillColor(UIColor.black.withAlphaComponent(0.12).cgColor)
			ctx.fillEllipse(in: baseRect)
		}

		let isSprinting = activeState?.autoSprintActive == true
		let rimColor: UIColor = isSprinting
			? Self.accentGreen
			: (activeState != nil ? Self.accentCyan.withAlphaComponent(0.85) : UIColor.white.withAlphaComponent(theme == .outline ? 0.65 : 0.48))
		ctx.setStrokeColor(rimColor.cgColor)
		ctx.setLineWidth(isSprinting ? 2.8 : 1.8)
		ctx.strokeEllipse(in: baseRect)

		// Subtle sprint threshold ring hint if auto-sprint enabled
		if item.autoSprintEnabled && theme == .glassPro {
			let sprintR = radius * CGFloat(item.autoSprintThreshold)
			let sprintRect = CGRect(x: baseCenter.x - sprintR, y: baseCenter.y - sprintR, width: sprintR * 2, height: sprintR * 2)
			ctx.saveGState()
			ctx.setStrokeColor((isSprinting ? Self.accentGreen : UIColor.white.withAlphaComponent(0.18)).cgColor)
			ctx.setLineWidth(1.0)
			ctx.setLineDash(phase: 0, lengths: [3, 4])
			ctx.strokeEllipse(in: sprintRect)
			ctx.restoreGState()
		}

		// Cardinal ticks
		let tickInset: CGFloat = 7
		ctx.setStrokeColor(UIColor.white.withAlphaComponent(0.28).cgColor)
		ctx.setLineWidth(1.3)
		for angle in [0.0, Double.pi / 2, Double.pi, -Double.pi / 2] {
			let p1 = CGPoint(x: baseCenter.x + CGFloat(cos(angle)) * (radius - tickInset), y: baseCenter.y + CGFloat(sin(angle)) * (radius - tickInset))
			let p2 = CGPoint(x: baseCenter.x + CGFloat(cos(angle)) * (radius - 2), y: baseCenter.y + CGFloat(sin(angle)) * (radius - 2))
			ctx.move(to: p1)
			ctx.addLine(to: p2)
		}
		ctx.strokePath()

		// Thumb puck & directional glow arc
		let maxTravel = radius * 0.70
		var puckCenter = baseCenter
		if let st = activeState {
			let dx = st.currentPoint.x - baseCenter.x
			let dy = st.currentPoint.y - baseCenter.y
			let d = hypot(dx, dy)
			if d > 2.0 {
				let clamped = min(d, maxTravel)
				let a = atan2(dy, dx)
				puckCenter = CGPoint(x: baseCenter.x + cos(a) * clamped, y: baseCenter.y + sin(a) * clamped)

				// Glowing directional arc on bezel (Glass Pro & Outline)
				if theme != .classic {
					ctx.saveGState()
					let arcColor = isSprinting ? Self.accentGreen : Self.accentCyan
					ctx.setStrokeColor(arcColor.cgColor)
					ctx.setLineWidth(3.4)
					ctx.setLineCap(.round)
					ctx.addArc(center: baseCenter, radius: radius - 1.5, startAngle: a - 0.45, endAngle: a + 0.45, clockwise: false)
					ctx.strokePath()
					ctx.restoreGState()
				}
			}
		}

		let puckRadius = radius * 0.42
		let puckRect = CGRect(x: puckCenter.x - puckRadius, y: puckCenter.y - puckRadius, width: puckRadius * 2, height: puckRadius * 2)
		let puckAccent: UIColor = isSprinting ? Self.accentGreen : (mode == .wasd ? Self.accentCyan : .white)

		ctx.setFillColor((activeState != nil ? puckAccent.withAlphaComponent(0.42) : UIColor(white: 0.20, alpha: theme == .outline ? 0.35 : 0.78)).cgColor)
		ctx.fillEllipse(in: puckRect)

		// Inner concave thumb ring for Glass Pro
		if theme == .glassPro {
			let innerRect = puckRect.insetBy(dx: 5, dy: 5)
			ctx.setStrokeColor(UIColor.white.withAlphaComponent(0.22).cgColor)
			ctx.setLineWidth(1.0)
			ctx.strokeEllipse(in: innerRect)
		}

		ctx.setStrokeColor(puckAccent.withAlphaComponent(0.92).cgColor)
		ctx.setLineWidth(2.1)
		ctx.strokeEllipse(in: puckRect)

		let label = isSprinting ? "RUN" : (item.label.isEmpty ? mode.defaultLabel : item.label)
		drawCenteredLabel(label, in: puckRect, fontSize: max(10, puckRadius * 0.48), color: .white, shadow: true)
	}

	private func drawDPad(item: VirtualControlItem, frame: CGRect, theme: VirtualGamepadTheme, activeDirs: Set<DPadDirection>, in ctx: CGContext) {
		let size = min(frame.width, frame.height)
		let cx = frame.midX
		let cy = frame.midY
		let armW = size * 0.34
		let armL = size * 0.34
		let halfW = armW / 2

		if theme != .outline {
			let diskRect = CGRect(x: cx - size / 2, y: cy - size / 2, width: size, height: size)
			ctx.setFillColor(UIColor(red: 0.05, green: 0.06, blue: 0.09, alpha: 0.42).cgColor)
			ctx.fillEllipse(in: diskRect)
		}

		let arms: [(DPadDirection, CGRect, String)] = [
			(.up, CGRect(x: cx - halfW, y: cy - halfW - armL, width: armW, height: armL), "▲"),
			(.down, CGRect(x: cx - halfW, y: cy + halfW, width: armW, height: armL), "▼"),
			(.left, CGRect(x: cx - halfW - armL, y: cy - halfW, width: armL, height: armW), "◀"),
			(.right, CGRect(x: cx + halfW, y: cy - halfW, width: armL, height: armW), "▶")
		]

		for (dir, armRect, glyph) in arms {
			let pressed = activeDirs.contains(dir)
			let path = UIBezierPath(roundedRect: armRect.insetBy(dx: 1, dy: 1), cornerRadius: 8)
			let fill: UIColor = pressed
				? Self.accentCyan.withAlphaComponent(0.62)
				: (theme == .outline ? UIColor.black.withAlphaComponent(0.18) : UIColor(red: 0.08, green: 0.09, blue: 0.13, alpha: 0.78))
			ctx.setFillColor(fill.cgColor)
			ctx.addPath(path.cgPath)
			ctx.fillPath()

			ctx.setStrokeColor((pressed ? Self.accentCyan : UIColor.white.withAlphaComponent(0.68)).cgColor)
			ctx.setLineWidth(pressed ? 2.2 : 1.5)
			ctx.addPath(path.cgPath)
			ctx.strokePath()

			drawCenteredLabel(glyph, in: armRect, fontSize: max(11, armW * 0.38), color: .white, shadow: true)
		}

		let centerRect = CGRect(x: cx - halfW, y: cy - halfW, width: armW, height: armW)
		ctx.setFillColor(UIColor(white: 0.12, alpha: theme == .outline ? 0.35 : 0.85).cgColor)
		ctx.fill(centerRect)
	}

	private func drawTrackpad(item: VirtualControlItem, frame: CGRect, theme: VirtualGamepadTheme, isActive: Bool, in ctx: CGContext) {
		let path = UIBezierPath(roundedRect: frame, cornerRadius: 18)
		let baseAlpha: CGFloat = theme == .outline ? 0.10 : 0.34
		ctx.setFillColor((isActive ? Self.accentCyan.withAlphaComponent(0.20) : UIColor(red: 0.06, green: 0.08, blue: 0.12, alpha: baseAlpha)).cgColor)
		ctx.addPath(path.cgPath)
		ctx.fillPath()

		ctx.setStrokeColor((isActive ? Self.accentCyan.withAlphaComponent(0.90) : UIColor.white.withAlphaComponent(0.45)).cgColor)
		ctx.setLineWidth(isActive ? 2.2 : 1.4)
		ctx.addPath(path.cgPath)
		ctx.strokePath()

		// Subtle dot matrix
		ctx.setFillColor(UIColor.white.withAlphaComponent(0.20).cgColor)
		let cols = 5
		let rows = 4
		for r in 1...rows {
			for c in 1...cols {
				let x = frame.minX + frame.width * CGFloat(c) / CGFloat(cols + 1)
				let y = frame.minY + frame.height * CGFloat(r) / CGFloat(rows + 1)
				ctx.fillEllipse(in: CGRect(x: x - 1.5, y: y - 1.5, width: 3, height: 3))
			}
		}

		let badge = item.label.isEmpty ? (item.trackpadMode == .rightStick ? "TOUCH AIM" : "MOUSE PAD") : item.label
		let titleRect = CGRect(x: frame.minX, y: frame.minY + 6, width: frame.width, height: 18)
		drawCenteredLabel(badge, in: titleRect, fontSize: 11, color: UIColor.white.withAlphaComponent(0.85), shadow: true)
	}

	private func drawRadialButton(item: VirtualControlItem, frame: CGRect, theme: VirtualGamepadTheme, isOpen: Bool, in ctx: CGContext) {
		let accent = UIColor.fromHex(item.accentHex) ?? Self.accentCyan
		let r = min(frame.width, frame.height) / 2
		let circleRect = CGRect(x: frame.midX - r, y: frame.midY - r, width: r * 2, height: r * 2)

		ctx.setFillColor((isOpen ? accent.withAlphaComponent(0.45) : UIColor(red: 0.06, green: 0.08, blue: 0.12, alpha: theme == .outline ? 0.20 : 0.74)).cgColor)
		ctx.fillEllipse(in: circleRect)

		ctx.setStrokeColor(accent.withAlphaComponent(0.88).cgColor)
		ctx.setLineWidth(isOpen ? 2.5 : 1.9)
		ctx.strokeEllipse(in: circleRect)

		// Inner dashed wheel ring
		ctx.saveGState()
		ctx.setStrokeColor(UIColor.white.withAlphaComponent(0.35).cgColor)
		ctx.setLineWidth(1.1)
		ctx.setLineDash(phase: 0, lengths: [3, 3])
		ctx.strokeEllipse(in: circleRect.insetBy(dx: 6, dy: 6))
		ctx.restoreGState()

		drawCenteredLabel(item.label.isEmpty ? "WHEEL" : item.label, in: circleRect, fontSize: max(9, r * 0.40), color: .white, shadow: true)
	}

	private func drawExpandedRadialWheel(item: VirtualControlItem, state: ActiveTouchState, in ctx: CGContext) {
		let slices = item.radialSlices
		guard !slices.isEmpty else { return }

		let center = state.radialCenter
		let outerR: CGFloat = 110
		let innerR: CGFloat = 28
		let count = slices.count
		let sliceAngle = (2 * CGFloat.pi) / CGFloat(count)

		ctx.saveGState()
		// Backdrop wheel ring
		let wheelRect = CGRect(x: center.x - outerR, y: center.y - outerR, width: outerR * 2, height: outerR * 2)
		ctx.setFillColor(UIColor(red: 0.05, green: 0.06, blue: 0.10, alpha: 0.86).cgColor)
		ctx.fillEllipse(in: wheelRect)

		for i in 0..<count {
			let slice = slices[i]
			let midAngle = -CGFloat.pi / 2 + CGFloat(i) * sliceAngle
			let startAngle = midAngle - sliceAngle / 2
			let endAngle = midAngle + sliceAngle / 2
			let isSelected = state.radialSelectedIndex == i
			let accent = UIColor.fromHex(slice.accentHex) ?? Self.accentCyan

			let wedge = UIBezierPath()
			wedge.addArc(withCenter: center, radius: outerR, startAngle: startAngle, endAngle: endAngle, clockwise: true)
			wedge.addArc(withCenter: center, radius: innerR, startAngle: endAngle, endAngle: startAngle, clockwise: false)
			wedge.close()

			if isSelected {
				ctx.setFillColor(accent.withAlphaComponent(0.58).cgColor)
				ctx.addPath(wedge.cgPath)
				ctx.fillPath()
			}

			ctx.setStrokeColor(UIColor.white.withAlphaComponent(isSelected ? 0.95 : 0.25).cgColor)
			ctx.setLineWidth(isSelected ? 2.2 : 1.0)
			ctx.addPath(wedge.cgPath)
			ctx.strokePath()

			let labelR = (innerR + outerR) * 0.54
			let lx = center.x + cos(midAngle) * labelR
			let ly = center.y + sin(midAngle) * labelR
			let lRect = CGRect(x: lx - 36, y: ly - 12, width: 72, height: 24)
			drawCenteredLabel(slice.label, in: lRect, fontSize: isSelected ? 13 : 11, color: .white, shadow: true)
		}

		// Center cancel hub
		let hubRect = CGRect(x: center.x - innerR, y: center.y - innerR, width: innerR * 2, height: innerR * 2)
		ctx.setFillColor(UIColor(white: 0.10, alpha: 0.92).cgColor)
		ctx.fillEllipse(in: hubRect)
		ctx.setStrokeColor(UIColor.white.withAlphaComponent(0.45).cgColor)
		ctx.setLineWidth(1.5)
		ctx.strokeEllipse(in: hubRect)
		drawCenteredLabel(state.radialSelectedIndex == nil ? "✕" : slices[state.radialSelectedIndex!].label, in: hubRect, fontSize: 10, color: .white, shadow: false)

		ctx.restoreGState()
	}
}
