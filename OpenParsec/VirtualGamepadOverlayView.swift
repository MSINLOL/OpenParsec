import UIKit
import ParsecSDK
import Combine

final class VirtualGamepadOverlayView: UIView {

	private enum TouchRole {
		case control(UUID, VirtualControlKind)
		case emptyTouchCamera(VirtualTrackpadMode)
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
		var didFireLongPress: Bool = false
		var isHoldLayerTouch: Bool = false
		var isSniperTouch: Bool = false
		var radialSelectedIndex: Int? = nil
		var radialCenter: CGPoint = .zero
	}

	private enum DPadDirection: Hashable {
		case up, down, left, right
	}

	private enum EditInteractionMode {
		case none
		case dragging(controlId: UUID, offset: CGPoint)
		case resizing(controlId: UUID, startPoint: CGPoint, startW: Double, startH: Double, lockAspect: Bool)
	}

	private let store = VirtualGamepadStore.shared
	private let motion = VirtualGamepadMotionManager.shared
	private var cancellables = Set<AnyCancellable>()

	private var activeTouches: [ObjectIdentifier: ActiveTouchState] = [:]
	private var lockedControlIds: Set<UUID> = []

	// Multi-action timers (Long-Press & Double-Tap) + Timed Macros
	private var longPressWorkItems: [ObjectIdentifier: DispatchWorkItem] = [:]
	private var lastTapTimeByControl: [UUID: CFTimeInterval] = [:]
	private var macroWorkItems: [DispatchWorkItem] = []

	// Hold-layer touch tracking (survives activeProfileId swap!)
	private var activeHoldLayerTouchId: ObjectIdentifier? = nil

	// Track live pressed state for guaranteed zero-stuck release
	private var pressedGamepadButtons: Set<UInt32> = []
	private var pressedKeyCodes: Set<UInt32> = []
	private var pressedMouseButtons: Set<UInt32> = []
	private var activeTriggers: Set<VirtualTriggerSide> = []
	private var activeStickAxes: Set<VirtualStickMode> = []

	// Fixed-timestep 60/120Hz One-Euro Touch Camera translation layer
	private let cameraEngine = TouchCameraEngine()
	private var cameraOwnerTouchId: ObjectIdentifier? = nil

	// Turbo / Rapid-Fire timers per control
	private var turboTimers: [UUID: Timer] = [:]
	private var turboTogglePhase: [UUID: Bool] = [:]

	// Pro Editor state (drag, direct corner resize, Figma magnetic snap guides)
	private var editMode: EditInteractionMode = .none
	private var editTouchId: ObjectIdentifier? = nil
	private var activeSnapGuideX: CGFloat? = nil
	private var activeSnapGuideY: CGFloat? = nil

	// Ghost Mode (Auto-Fade when idle)
	private var ghostIdleTimer: Timer?
	private var isGhostFaded: Bool = false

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
		cameraEngine.end()
		stopAllTurboTimers()
		cancelAllMacros()
		ghostIdleTimer?.invalidate()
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
				self.wakeGhostOverlayAndSchedule()
				self.setNeedsDisplay()
			}
			.store(in: &cancellables)

		store.$isEditing
			.receive(on: DispatchQueue.main)
			.sink { [weak self] editing in
				guard let self = self else { return }
				if editing { self.releaseAllInputs() }
				self.editMode = .none
				self.editTouchId = nil
				self.activeSnapGuideX = nil
				self.activeSnapGuideY = nil
				self.wakeGhostOverlayAndSchedule()
				self.setNeedsDisplay()
			}
			.store(in: &cancellables)

		store.$profiles
			.receive(on: DispatchQueue.main)
			.sink { [weak self] _ in
				self?.wakeGhostOverlayAndSchedule()
				self?.setNeedsDisplay()
			}
			.store(in: &cancellables)

		store.$activeProfileId
			.receive(on: DispatchQueue.main)
			.sink { [weak self] _ in
				guard let self = self else { return }
				// Keep Hold-Layer touch alive if this change was triggered by a Hold-Layer button!
				if self.activeHoldLayerTouchId == nil {
					self.releaseAllInputs()
				}
				self.wakeGhostOverlayAndSchedule()
				self.setNeedsDisplay()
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

	// MARK: - Ghost Mode (Auto-Fade)

	private func wakeGhostOverlayAndSchedule() {
		ghostIdleTimer?.invalidate()
		ghostIdleTimer = nil

		if isGhostFaded || alpha < 0.99 {
			isGhostFaded = false
			UIView.animate(withDuration: 0.14) {
				self.alpha = 1.0
			}
		}

		let profile = store.activeProfile
		guard store.isVisible, !store.isEditing, profile.autoFadeEnabled, activeTouches.isEmpty else { return }

		let delay = max(1.0, min(12.0, profile.autoFadeDelay))
		ghostIdleTimer = Timer.scheduledTimer(withTimeInterval: delay, repeats: false) { [weak self] _ in
			guard let self = self else { return }
			guard self.store.isVisible, !self.store.isEditing, self.store.activeProfile.autoFadeEnabled, self.activeTouches.isEmpty else { return }
			self.isGhostFaded = true
			let targetAlpha = CGFloat(max(0.10, min(0.75, self.store.activeProfile.autoFadeOpacity)))
			UIView.animate(withDuration: 0.45) {
				self.alpha = targetAlpha
			}
		}
	}

	// MARK: - Hit Testing & Editor Resize Handle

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
		if activeTouches[tid] != nil || editTouchId == tid || activeHoldLayerTouchId == tid {
			return true
		}
		let pt = touch.location(in: self)
		return point(inside: pt, with: nil)
	}

	private func resizeHandleCenter(for item: VirtualControlItem) -> CGPoint {
		let f = item.frame(in: bounds).insetBy(dx: -5, dy: -5)
		return CGPoint(x: f.maxX, y: f.maxY)
	}

	private func hitResizeHandle(at point: CGPoint) -> VirtualControlItem? {
		guard store.isEditing, let sel = store.selectedControl else { return nil }
		let handleCenter = resizeHandleCenter(for: sel)
		if hypot(point.x - handleCenter.x, point.y - handleCenter.y) <= 22 {
			return sel
		}
		return nil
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
		wakeGhostOverlayAndSchedule()

		if store.isEditing {
			guard let touch = touches.first else { return }
			let pt = touch.location(in: self)
			let tid = ObjectIdentifier(touch)

			// 1. Check direct corner Resize Handle on selected control first!
			if let sel = hitResizeHandle(at: pt) {
				store.pushUndoSnapshot()
				let lockAspect: Bool
				switch sel.kind {
				case .thumbstick, .dpad, .radialMenu: lockAspect = true
				case .button: lockAspect = (sel.shape == .circle)
				case .trackpad: lockAspect = false
				}
				editTouchId = tid
				editMode = .resizing(controlId: sel.id, startPoint: pt, startW: sel.widthScale, startH: sel.heightScale, lockAspect: lockAspect)
				if store.activeProfile.hapticsEnabled { impactLight.impactOccurred() }
				setNeedsDisplay()
				return
			}

			// 2. Otherwise select & start dragging control
			if let item = hitControl(at: pt) {
				store.pushUndoSnapshot()
				store.selectedControlId = item.id
				editTouchId = tid
				let center = CGPoint(x: CGFloat(item.x) * bounds.width, y: CGFloat(item.y) * bounds.height)
				editMode = .dragging(controlId: item.id, offset: CGPoint(x: center.x - pt.x, y: center.y - pt.y))
				if store.activeProfile.hapticsEnabled {
					selectionFeedback.selectionChanged()
				}
			} else {
				store.selectedControlId = nil
				editTouchId = nil
				editMode = .none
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
						// Check Double-Tap secondary action
						if let dtAction = item.doubleTapAction,
						   let lastTap = lastTapTimeByControl[item.id],
						   (now - lastTap) <= 0.28 {
							lastTapTimeByControl[item.id] = nil
							fireMomentaryAction(dtAction)
							if haptics { impactMedium.impactOccurred() }
							activeTouches[tid] = state
							continue
						}
						lastTapTimeByControl[item.id] = now

						// Schedule Long-Press secondary action if configured
						if let lpAction = item.longPressAction {
							let delay = max(0.22, min(1.0, item.longPressDelay))
							let work = DispatchWorkItem { [weak self] in
								guard let self = self, var st = self.activeTouches[tid] else { return }
								st.didFireLongPress = true
								self.activeTouches[tid] = st
								self.fireMomentaryAction(lpAction)
								if self.store.activeProfile.hapticsEnabled {
									self.impactMedium.impactOccurred()
								}
							}
							longPressWorkItems[tid] = work
							DispatchQueue.main.asyncAfter(deadline: .now() + delay, execute: work)
						}

						// Handle special Meta / Action-Set buttons immediately
						switch action {
						case .switchProfile(let name):
							if haptics { impactMedium.impactOccurred() }
							store.switchToProfile(named: name, showToast: true)
							continue

						case .cycleNextProfile:
							if haptics { impactMedium.impactOccurred() }
							store.cycleNextProfile(showToast: true)
							continue

						case .holdProfileLayer(let name):
							state.isHoldLayerTouch = true
							activeHoldLayerTouchId = tid
							activeTouches[tid] = state
							if haptics { impactMedium.impactOccurred() }
							store.beginHoldLayer(named: name)
							continue

						case .toggleGyro:
							var p = store.activeProfile
							p.gyro.enabled.toggle()
							store.activeProfile = p
							store.showBanner(p.gyro.enabled ? L("gp.gyroOn") : "\(L("gp.gyro")) OFF", duration: 0.9)
							if haptics { impactMedium.impactOccurred() }
							activeTouches[tid] = state
							continue

						case .recenterGyro:
							motion.recenterSteering()
							store.showBanner(L("toast.gyroRecentered"), duration: 0.9)
							if haptics { impactLight.impactOccurred() }
							activeTouches[tid] = state
							continue

						case .sniperSens(let mult):
							state.isSniperTouch = true
							if item.behavior == .toggle {
								if lockedControlIds.contains(item.id) {
									lockedControlIds.remove(item.id)
									store.activeSensitivityMultiplier = 1.0
								} else {
									lockedControlIds.insert(item.id)
									store.activeSensitivityMultiplier = max(0.15, min(0.95, mult))
								}
							} else {
								store.activeSensitivityMultiplier = max(0.15, min(0.95, mult))
							}
							if haptics { impactLight.impactOccurred() }

						case .macro(let steps):
							runMacro(steps)
							if haptics { impactLight.impactOccurred() }

						default:
							if item.behavior == .toggle {
								if lockedControlIds.contains(item.id) {
									lockedControlIds.remove(item.id)
									stopTurbo(for: item.id, action: action)
									sendAction(action, pressed: false)
								} else {
									lockedControlIds.insert(item.id)
									if item.turboEnabled {
										startTurbo(for: item, action: action)
									} else {
										sendAction(action, pressed: true)
									}
								}
							} else {
								if lockedControlIds.contains(item.id) {
									lockedControlIds.remove(item.id)
									state.didSwipeLockThisTouch = true
									stopTurbo(for: item.id, action: action)
									sendAction(action, pressed: false)
								} else if item.turboEnabled {
									startTurbo(for: item, action: action)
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
					cameraOwnerTouchId = tid
					cameraEngine.begin(params: TouchCameraEngine.Params(
						mode: item.trackpadMode,
						sensitivityX: item.trackpadSensitivityX,
						sensitivityY: item.trackpadSensitivityY,
						smoothing: item.trackpadSmoothing,
						acceleration: item.trackpadAcceleration,
						deadzoneBoost: item.trackpadDeadzoneBoost,
						invertY: item.trackpadInvertY
					))

				case .radialMenu:
					let wheelRadius: CGFloat = 112
					let clampedX = max(wheelRadius + 16, min(bounds.width - wheelRadius - 16, rectCenter.x))
					let clampedY = max(wheelRadius + 16, min(bounds.height - wheelRadius - 16, rectCenter.y))
					state.radialCenter = CGPoint(x: clampedX, y: clampedY)
					if haptics { impactLight.impactOccurred() }
				}

				activeTouches[tid] = state
			} else if profile.emptyTouchMode == .rightStickAim || profile.emptyTouchMode == .directMouseLook {
				let mode: VirtualTrackpadMode = (profile.emptyTouchMode == .directMouseLook) ? .mouse : .rightStick
				let state = ActiveTouchState(
					role: .emptyTouchCamera(mode),
					startPoint: pt,
					currentPoint: pt,
					lastPoint: pt,
					startTime: now,
					lastMoveTime: now,
					stickOrigin: pt
				)
				activeTouches[tid] = state
				cameraOwnerTouchId = tid
				cameraEngine.begin(params: TouchCameraEngine.Params(
					mode: mode,
					sensitivityX: profile.emptyTouchAim.sensitivityX,
					sensitivityY: profile.emptyTouchAim.sensitivityY,
					smoothing: profile.emptyTouchAim.smoothing,
					acceleration: profile.emptyTouchAim.acceleration,
					deadzoneBoost: profile.emptyTouchAim.stickDeadzoneBoost,
					invertY: profile.emptyTouchAim.invertY
				))
			}
		}

		syncMotionGates()
		setNeedsDisplay()
	}

	override func touchesMoved(_ touches: Set<UITouch>, with event: UIEvent?) {
		guard store.isVisible else { return }

		if store.isEditing {
			guard let editTid = editTouchId,
				  let touch = touches.first(where: { ObjectIdentifier($0) == editTid }),
				  bounds.width > 0, bounds.height > 0 else { return }

			let pt = touch.location(in: self)
			switch editMode {
			case .none:
				break

			case .resizing(let controlId, let startPt, let startW, let startH, let lockAspect):
				let dx = Double(pt.x - startPt.x) / 60.0
				let dy = Double(pt.y - startPt.y) / 60.0
				if lockAspect {
					let delta = (dx + dy) * 0.5
					let uniform = max(0.45, min(2.4, startW + delta))
					store.resizeControl(id: controlId, widthScale: uniform, heightScale: uniform)
				} else {
					store.resizeControl(id: controlId, widthScale: startW + dx, heightScale: startH + dy)
				}
				activeSnapGuideX = nil
				activeSnapGuideY = nil

			case .dragging(let controlId, let offset):
				var nx = Double((pt.x + offset.x) / bounds.width)
				var ny = Double((pt.y + offset.y) / bounds.height)
				if store.activeProfile.snapToGrid {
					let step = 0.01
					nx = (nx / step).rounded() * step
					ny = (ny / step).rounded() * step
				}

				// Figma-style magnetic alignment to screen center and other controls' X/Y centers
				let snapTolerance = 0.014
				var guideX: CGFloat? = nil
				var guideY: CGFloat? = nil

				if abs(nx - 0.5) < snapTolerance {
					nx = 0.5
					guideX = bounds.width * 0.5
				}
				if abs(ny - 0.5) < snapTolerance {
					ny = 0.5
					guideY = bounds.height * 0.5
				}

				for other in store.activeProfile.controls where other.id != controlId {
					if guideX == nil && abs(nx - other.x) < snapTolerance {
						nx = other.x
						guideX = CGFloat(other.x) * bounds.width
					}
					if guideY == nil && abs(ny - other.y) < snapTolerance {
						ny = other.y
						guideY = CGFloat(other.y) * bounds.height
					}
				}

				activeSnapGuideX = guideX
				activeSnapGuideY = guideY
				store.moveControl(id: controlId, x: nx, y: ny)
			}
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
			state.lastPoint = state.currentPoint
			state.currentPoint = pt
			state.lastMoveTime = now

			switch state.role {
			case .emptyTouchCamera(let mode):
				let dx = pt.x - state.lastPoint.x
				let dy = pt.y - state.lastPoint.y
				if hypot(pt.x - state.startPoint.x, pt.y - state.startPoint.y) > 6 {
					state.didMoveTrackpad = true
				}
				if cameraOwnerTouchId == tid {
					cameraEngine.updateParams(TouchCameraEngine.Params(
						mode: mode,
						sensitivityX: profile.emptyTouchAim.sensitivityX,
						sensitivityY: profile.emptyTouchAim.sensitivityY,
						smoothing: profile.emptyTouchAim.smoothing,
						acceleration: profile.emptyTouchAim.acceleration,
						deadzoneBoost: profile.emptyTouchAim.stickDeadzoneBoost,
						invertY: profile.emptyTouchAim.invertY
					))
					cameraEngine.accumulate(dx: dx, dy: dy)
				}

			case .control(let controlId, _):
				guard let item = profile.controls.first(where: { $0.id == controlId }) else { continue }
				let rect = item.frame(in: bounds)

				switch item.kind {
				case .button:
					guard let action = item.action else { break }
					if item.behavior == .swipeLock && !state.didSwipeLockThisTouch && !lockedControlIds.contains(item.id) {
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
					if cameraOwnerTouchId == tid {
						cameraEngine.updateParams(TouchCameraEngine.Params(
							mode: item.trackpadMode,
							sensitivityX: item.trackpadSensitivityX,
							sensitivityY: item.trackpadSensitivityY,
							smoothing: item.trackpadSmoothing,
							acceleration: item.trackpadAcceleration,
							deadzoneBoost: item.trackpadDeadzoneBoost,
							invertY: item.trackpadInvertY
						))
						cameraEngine.accumulate(dx: dx, dy: dy)
					}

				case .radialMenu:
					let count = item.radialSlices.count
					guard count > 0 else { break }
					let dx = pt.x - state.radialCenter.x
					let dy = pt.y - state.radialCenter.y
					let dist = hypot(dx, dy)
					let newIdx: Int?
					if dist > 26 {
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
			for touch in touches where ObjectIdentifier(touch) == editTouchId {
				editMode = .none
				editTouchId = nil
				activeSnapGuideX = nil
				activeSnapGuideY = nil
			}
			setNeedsDisplay()
			return
		}

		let profile = store.activeProfile
		let now = CACurrentMediaTime()

		for touch in touches {
			let tid = ObjectIdentifier(touch)
			longPressWorkItems.removeValue(forKey: tid)?.cancel()

			if activeHoldLayerTouchId == tid {
				activeHoldLayerTouchId = nil
				activeTouches.removeValue(forKey: tid)
				store.endHoldLayer()
				continue
			}

			guard let state = activeTouches.removeValue(forKey: tid) else { continue }

			switch state.role {
			case .emptyTouchCamera:
				if cameraOwnerTouchId == tid {
					cameraOwnerTouchId = nil
					cameraEngine.end()
				}
				if !cancelled && !state.didMoveTrackpad && (now - state.startTime) < 0.22,
				   let tapAction = profile.emptyTouchAim.tapAction {
					fireMomentaryAction(tapAction)
				}

			case .control(let controlId, let kind):
				let item = profile.controls.first(where: { $0.id == controlId })
				switch kind {
				case .button:
					if state.isSniperTouch {
						if let item = item, !lockedControlIds.contains(item.id) {
							store.activeSensitivityMultiplier = 1.0
						}
					} else if let item = item, let action = item.action {
						if !lockedControlIds.contains(item.id) && !state.didSwipeLockThisTouch {
							let stillHeld = activeTouches.values.contains {
								if case .control(let cid, _) = $0.role { return cid == controlId }
								return false
							}
							if !stillHeld {
								stopTurbo(for: item.id, action: action)
								sendAction(action, pressed: false)
							}
						}
					}

				case .thumbstick(let mode):
					releaseStick(mode: mode, state: state)

				case .dpad(let mode):
					releaseDPad(mode: mode, directions: state.activeDirections)

				case .trackpad:
					if cameraOwnerTouchId == tid {
						cameraOwnerTouchId = nil
						cameraEngine.end()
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

		syncMotionGates()
		wakeGhostOverlayAndSchedule()
		setNeedsDisplay()
	}

	// MARK: - Sequential Timed Macro Runner

	private func runMacro(_ steps: [VirtualMacroStep]) {
		guard !steps.isEmpty else { return }
		var cursorMs: Double = 0
		for step in steps {
			let startSec = cursorMs / 1000.0
			let holdSec = Double(max(15, min(2000, step.holdMs))) / 1000.0
			let delaySec = Double(max(0, min(3000, step.delayAfterMs))) / 1000.0

			let pressWork = DispatchWorkItem { [weak self] in
				self?.sendComboAtom(step.atom, pressed: true)
			}
			let releaseWork = DispatchWorkItem { [weak self] in
				self?.sendComboAtom(step.atom, pressed: false)
			}
			macroWorkItems.append(pressWork)
			macroWorkItems.append(releaseWork)

			DispatchQueue.main.asyncAfter(deadline: .now() + startSec, execute: pressWork)
			DispatchQueue.main.asyncAfter(deadline: .now() + startSec + holdSec, execute: releaseWork)

			cursorMs += Double(max(15, step.holdMs) + max(0, step.delayAfterMs))
		}
	}

	private func cancelAllMacros() {
		for w in macroWorkItems { w.cancel() }
		macroWorkItems.removeAll()
	}

	// MARK: - Analog Trigger Helper

	private func computeAnalogTriggerValue(item: VirtualControlItem, rect: CGRect, point: CGPoint, isInitialTouch: Bool) -> Double {
		if item.shape == .pedal {
			let progress = Double((rect.maxY - point.y) / max(1, rect.height))
			return max(0.15, min(1.0, progress))
		} else {
			if isInitialTouch { return 1.0 }
			let downShift = Double(max(0, point.y - rect.midY))
			let range = Double(max(40, rect.height * 1.4))
			return max(0.15, min(1.0, 1.0 - (downShift / range)))
		}
	}

	// MARK: - Turbo / Rapid Fire Engine

	private func startTurbo(for item: VirtualControlItem, action: VirtualControlAction) {
		stopTurbo(for: item.id, action: action)
		let hz = max(3.0, min(20.0, item.turboHz))
		let halfPeriod = 0.5 / hz
		turboTogglePhase[item.id] = true
		sendAction(action, pressed: true)
		let timer = Timer.scheduledTimer(withTimeInterval: halfPeriod, repeats: true) { [weak self] _ in
			guard let self = self else { return }
			let nextDown = !(self.turboTogglePhase[item.id] ?? false)
			self.turboTogglePhase[item.id] = nextDown
			self.sendAction(action, pressed: nextDown)
		}
		turboTimers[item.id] = timer
	}

	private func stopTurbo(for id: UUID, action: VirtualControlAction? = nil) {
		turboTimers[id]?.invalidate()
		turboTimers.removeValue(forKey: id)
		turboTogglePhase.removeValue(forKey: id)
		if let action = action {
			sendAction(action, pressed: false)
		}
	}

	private func stopAllTurboTimers() {
		for (_, t) in turboTimers { t.invalidate() }
		turboTimers.removeAll()
		turboTogglePhase.removeAll()
	}

	// MARK: - Motion Gates Sync

	private func syncMotionGates() {
		motion.isLTActive = activeTriggers.contains(.lt)
		motion.isRTActive = activeTriggers.contains(.rt)
		motion.isAimTouchActive = (cameraOwnerTouchId != nil)
		motion.isLeftStickTouched = activeTouches.values.contains {
			if case .control(_, .thumbstick(.leftStick)) = $0.role { return true }
			return false
		}
		motion.isRightStickTouched = cameraEngine.isDrivingRightStick || activeTouches.values.contains {
			if case .control(_, .thumbstick(.rightStick)) = $0.role { return true }
			return false
		}
	}

	// MARK: - Input Dispatch

	func releaseAllInputs() {
		stopAllTurboTimers()
		cancelAllMacros()
		for (_, w) in longPressWorkItems { w.cancel() }
		longPressWorkItems.removeAll()
		activeHoldLayerTouchId = nil
		store.activeSensitivityMultiplier = 1.0
		cameraOwnerTouchId = nil
		cameraEngine.end()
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
		motion.resetGates()
		setNeedsDisplay()
	}

	private func fireMomentaryAction(_ action: VirtualControlAction) {
		switch action {
		case .switchProfile(let name):
			store.switchToProfile(named: name, showToast: true)
		case .cycleNextProfile:
			store.cycleNextProfile(showToast: true)
		case .holdProfileLayer(let name):
			store.switchToProfile(named: name, showToast: true)
		case .toggleGyro:
			var p = store.activeProfile
			p.gyro.enabled.toggle()
			store.activeProfile = p
			store.showBanner(p.gyro.enabled ? L("gp.gyroOn") : "\(L("gp.gyro")) OFF", duration: 0.9)
		case .recenterGyro:
			motion.recenterSteering()
			store.showBanner(L("toast.gyroRecentered"), duration: 0.9)
		case .sniperSens(let mult):
			store.activeSensitivityMultiplier = store.activeSensitivityMultiplier < 0.99 ? 1.0 : mult
		case .macro(let steps):
			runMacro(steps)
		default:
			sendAction(action, pressed: true)
			DispatchQueue.main.asyncAfter(deadline: .now() + 0.055) { [weak self] in
				self?.sendAction(action, pressed: false)
			}
		}
	}

	private func sendAnalogTrigger(_ side: VirtualTriggerSide, value: Double) {
		guard ParsecBackgroundManager.shared.hasActiveConnection else { return }
		let clamped = max(0.0, min(1.0, value))
		if clamped > 0.01 { activeTriggers.insert(side) } else { activeTriggers.remove(side) }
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
			for atom in atoms { sendComboAtom(atom, pressed: pressed) }

		case .macro, .switchProfile, .cycleNextProfile, .holdProfileLayer, .sniperSens, .toggleGyro, .recenterGyro:
			break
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
			if ny < -0.25 { desired.insert(26) }
			if ny > 0.25 { desired.insert(22) }
			if nx < -0.25 { desired.insert(4) }
			if nx > 0.25 { desired.insert(7) }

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
				if deg >= -112.5 && deg <= -67.5 { desired.insert(.up) }
				else if deg > -67.5 && deg < -22.5 { desired.insert(.up); desired.insert(.right) }
				else if deg >= -22.5 && deg <= 22.5 { desired.insert(.right) }
				else if deg > 22.5 && deg < 67.5 { desired.insert(.down); desired.insert(.right) }
				else if deg >= 67.5 && deg <= 112.5 { desired.insert(.down) }
				else if deg > 112.5 && deg < 157.5 { desired.insert(.down); desired.insert(.left) }
				else if deg >= 157.5 || deg <= -157.5 { desired.insert(.left) }
				else { desired.insert(.up); desired.insert(.left) }
			} else {
				if abs(dx) > abs(dy) { desired.insert(dx > 0 ? .right : .left) }
				else { desired.insert(dy > 0 ? .down : .up) }
			}
		}

		if desired != state.activeDirections {
			let toRelease = state.activeDirections.subtracting(desired)
			let toPress = desired.subtracting(state.activeDirections)
			for dir in toRelease { sendDPadDirection(dir, mode: mode, pressed: false) }
			for dir in toPress { sendDPadDirection(dir, mode: mode, pressed: true) }
			state.activeDirections = desired
			if haptics && !toPress.isEmpty { selectionFeedback.selectionChanged() }
		}
	}

	private func releaseDPad(mode: VirtualDPadMode, directions: Set<DPadDirection>) {
		for dir in directions { sendDPadDirection(dir, mode: mode, pressed: false) }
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
			case .up: code = 82; case .down: code = 81; case .left: code = 80; case .right: code = 79
			}
			if pressed { pressedKeyCodes.insert(code) } else { pressedKeyCodes.remove(code) }
			CParsec.sendKeyboardMessage(keyCode: code, pressed: pressed)

		case .wasd:
			let code: UInt32
			switch dir {
			case .up: code = 26; case .down: code = 22; case .left: code = 4; case .right: code = 7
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
			var isMetaActive = false
			if case .toggleGyro = item.action, profile.gyro.enabled { isMetaActive = true }
			if case .sniperSens = item.action, store.activeSensitivityMultiplier < 0.99 { isMetaActive = true }
			let isPressed = activeState != nil || isLocked || isMetaActive

			ctx.saveGState()
			ctx.setAlpha(editing ? max(0.62, effectiveAlpha) : effectiveAlpha)

			switch item.kind {
			case .button:
				drawButton(item: item, frame: frame, theme: theme, isPressed: isPressed, isLocked: isLocked || isMetaActive, analogValue: isLocked ? 1.0 : (activeState?.analogValue ?? 0.0), in: ctx)
			case .thumbstick(let mode):
				drawThumbstick(item: item, mode: mode, frame: frame, theme: theme, activeState: activeState, in: ctx)
			case .dpad:
				drawDPad(item: item, frame: frame, theme: theme, activeDirs: activeState?.activeDirections ?? [], in: ctx)
			case .trackpad:
				drawTrackpad(item: item, frame: frame, theme: theme, isActive: activeState != nil, in: ctx)
			case .radialMenu:
				drawRadialButton(item: item, frame: frame, theme: theme, isOpen: activeState != nil, in: ctx)
				if let st = activeState, !editing { openRadial = (item, st) }
			}

			ctx.restoreGState()

			if editing {
				drawEditSelection(item: item, frame: frame, isSelected: isSelected, in: ctx)
			}
		}

		// Figma Magnetic Snap Guide Lines on top of everything during drag
		if editing {
			drawMagneticSnapGuides(in: ctx)
		}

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
		ctx.setStrokeColor(Self.accentCyan.withAlphaComponent(0.20).cgColor)
		ctx.setLineDash(phase: 0, lengths: [6, 6])
		ctx.move(to: CGPoint(x: bounds.midX, y: 0))
		ctx.addLine(to: CGPoint(x: bounds.midX, y: bounds.height))
		ctx.move(to: CGPoint(x: 0, y: bounds.midY))
		ctx.addLine(to: CGPoint(x: bounds.width, y: bounds.midY))
		ctx.strokePath()
		ctx.restoreGState()
	}

	private func drawMagneticSnapGuides(in ctx: CGContext) {
		guard activeSnapGuideX != nil || activeSnapGuideY != nil else { return }
		ctx.saveGState()
		ctx.setStrokeColor(Self.accentCyan.cgColor)
		ctx.setLineWidth(1.6)
		if let gx = activeSnapGuideX {
			ctx.move(to: CGPoint(x: gx, y: 0))
			ctx.addLine(to: CGPoint(x: gx, y: bounds.height))
		}
		if let gy = activeSnapGuideY {
			ctx.move(to: CGPoint(x: 0, y: gy))
			ctx.addLine(to: CGPoint(x: bounds.width, y: gy))
		}
		ctx.strokePath()
		ctx.restoreGState()
	}

	private func drawEditSelection(item: VirtualControlItem, frame: CGRect, isSelected: Bool, in ctx: CGContext) {
		ctx.saveGState()
		let box = frame.insetBy(dx: -5, dy: -5)
		let path = UIBezierPath(roundedRect: box, cornerRadius: 10)
		if isSelected {
			ctx.setStrokeColor(Self.accentCyan.cgColor)
			ctx.setLineWidth(2.4)
			ctx.addPath(path.cgPath)
			ctx.strokePath()

			// Direct Corner Resize Handle at bottom-right
			let hc = CGPoint(x: box.maxX, y: box.maxY)
			let hr: CGFloat = 10
			let hRect = CGRect(x: hc.x - hr, y: hc.y - hr, width: hr * 2, height: hr * 2)
			ctx.setFillColor(Self.accentCyan.cgColor)
			ctx.fillEllipse(in: hRect)
			ctx.setStrokeColor(UIColor.black.cgColor)
			ctx.setLineWidth(1.5)
			ctx.strokeEllipse(in: hRect)
			drawCenteredLabel("⤡", in: hRect, fontSize: 11, color: .black, shadow: false)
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
		let customFill = UIColor.fromHex(item.fillHex)
		let customBorder = UIColor.fromHex(item.borderHex)
		let customText = UIColor.fromHex(item.textHex)
		let drawRect = isPressed ? frame.insetBy(dx: 1.5, dy: 1.5) : frame

		let cornerRadius: CGFloat
		if let overrideR = item.cornerRadiusOverride {
			cornerRadius = min(min(drawRect.width, drawRect.height) / 2, CGFloat(max(0, overrideR)))
		} else {
			switch item.shape {
			case .circle: cornerRadius = min(drawRect.width, drawRect.height) / 2
			case .pill: cornerRadius = min(drawRect.width, drawRect.height) / 2
			case .roundedRect: cornerRadius = 12
			case .pedal: cornerRadius = 14
			}
		}

		let path = UIBezierPath(roundedRect: drawRect, cornerRadius: cornerRadius)

		switch theme {
		case .glassPro:
			ctx.saveGState()
			ctx.addPath(path.cgPath)
			ctx.clip()

			let baseFill: UIColor
			if isPressed {
				baseFill = (customFill ?? accent).withAlphaComponent(0.52)
			} else if let cf = customFill {
				baseFill = cf.withAlphaComponent(0.72)
			} else {
				baseFill = UIColor(red: 0.06, green: 0.07, blue: 0.10, alpha: 0.72)
			}
			ctx.setFillColor(baseFill.cgColor)
			ctx.fill(drawRect)

			if !isPressed && customFill == nil && item.accentHex != nil {
				ctx.setFillColor(accent.withAlphaComponent(0.14).cgColor)
				ctx.fill(drawRect)
			}

			if isPressed && item.analogTriggerSlide && analogValue > 0.01 {
				let fillH = drawRect.height * CGFloat(analogValue)
				let gaugeRect = CGRect(x: drawRect.minX, y: drawRect.maxY - fillH, width: drawRect.width, height: fillH)
				ctx.setFillColor(accent.withAlphaComponent(0.45).cgColor)
				ctx.fill(gaugeRect)
			}

			let sheenRect = CGRect(x: drawRect.minX, y: drawRect.minY, width: drawRect.width, height: drawRect.height * 0.42)
			ctx.setFillColor(UIColor.white.withAlphaComponent(isPressed ? 0.16 : 0.09).cgColor)
			ctx.fill(sheenRect)
			ctx.restoreGState()

		case .classic:
			let fillColor = isPressed ? (customFill ?? accent).withAlphaComponent(0.55) : (customFill ?? UIColor(white: 0.08, alpha: 1.0)).withAlphaComponent(0.65)
			ctx.setFillColor(fillColor.cgColor)
			ctx.addPath(path.cgPath)
			ctx.fillPath()

		case .outline:
			let fillColor = isPressed ? (customFill ?? accent).withAlphaComponent(0.38) : UIColor.black.withAlphaComponent(0.14)
			ctx.setFillColor(fillColor.cgColor)
			ctx.addPath(path.cgPath)
			ctx.fillPath()
		}

		// Border stroke
		let borderColor: UIColor
		if isLocked {
			borderColor = Self.accentGreen
		} else if isPressed {
			borderColor = customBorder ?? accent
		} else if let cb = customBorder {
			borderColor = cb.withAlphaComponent(0.85)
		} else {
			borderColor = (item.accentHex != nil ? accent : UIColor.white).withAlphaComponent(theme == .outline ? 0.85 : 0.72)
		}
		let bw = CGFloat(max(0.5, min(4.5, item.borderWidth)))
		ctx.setStrokeColor(borderColor.cgColor)
		ctx.setLineWidth(isPressed || isLocked ? bw + 0.7 : bw)
		ctx.addPath(path.cgPath)
		ctx.strokePath()

		// Toggle / Swipe-Lock badge
		if item.behavior != .hold {
			let badgeW: CGFloat = isLocked ? 14 : 6
			let badgeH: CGFloat = 4
			let badgeRect = CGRect(x: drawRect.midX - badgeW / 2, y: drawRect.maxY - badgeH - 4, width: badgeW, height: badgeH)
			let badgePath = UIBezierPath(roundedRect: badgeRect, cornerRadius: 2)
			ctx.setFillColor((isLocked ? Self.accentGreen : UIColor.white.withAlphaComponent(0.45)).cgColor)
			ctx.addPath(badgePath.cgPath)
			ctx.fillPath()
		}

		// Subtle multi-action indicator dot (top-right inside button) if Long-Press / Double-Tap bound
		if item.hasSecondaryActions {
			let d: CGFloat = 5
			let dotRect = CGRect(x: drawRect.maxX - d - 6, y: drawRect.minY + 6, width: d, height: d)
			ctx.setFillColor(Self.accentCyan.withAlphaComponent(0.9).cgColor)
			ctx.fillEllipse(in: dotRect)
		}

		// Content: SF Symbol icon + optional label, OR label only
		let minDim = min(drawRect.width, drawRect.height)
		let fontScale = CGFloat(max(0.6, min(1.8, item.fontSizeScale)))
		let textColor: UIColor = customText ?? ((theme == .glassPro || isPressed) ? .white : (UIColor.fromHex(item.accentHex) ?? .white))
		let displayLabel = isLocked && item.behavior == .swipeLock ? "\(item.label) 🔒" : item.label

		if let symName = item.sfSymbol, !symName.isEmpty,
		   let rawImg = UIImage(systemName: symName) {
			let iconSize = max(12, min(30, minDim * (displayLabel.isEmpty ? 0.46 : 0.34) * fontScale))
			let cfg = UIImage.SymbolConfiguration(pointSize: iconSize, weight: .bold)
			let img = rawImg.withConfiguration(cfg).withTintColor(textColor, renderingMode: .alwaysOriginal)
			let imgSz = img.size

			if displayLabel.isEmpty {
				let pt = CGPoint(x: drawRect.midX - imgSz.width / 2, y: drawRect.midY - imgSz.height / 2)
				img.draw(at: pt)
			} else if drawRect.width > drawRect.height * 1.35 {
				// Pill / wide layout: icon left + text right
				let fSize = max(9, min(16, minDim * 0.28 * fontScale))
				let ns = displayLabel as NSString
				let attrs: [NSAttributedString.Key: Any] = [.font: UIFont.systemFont(ofSize: fSize, weight: .bold)]
				let tSz = ns.size(withAttributes: attrs)
				let spacing: CGFloat = 4
				let totalW = imgSz.width + spacing + tSz.width
				let startX = drawRect.midX - totalW / 2
				img.draw(at: CGPoint(x: startX, y: drawRect.midY - imgSz.height / 2))
				let textRect = CGRect(x: startX + imgSz.width + spacing, y: drawRect.minY, width: tSz.width + 2, height: drawRect.height)
				drawCenteredLabel(displayLabel, in: textRect, fontSize: fSize, color: textColor, shadow: true)
			} else {
				// Circle / box / pedal: icon top + compact label bottom
				let fSize = max(8, min(13, minDim * 0.19 * fontScale))
				let iconY = drawRect.midY - imgSz.height * 0.72
				img.draw(at: CGPoint(x: drawRect.midX - imgSz.width / 2, y: iconY))
				let labelRect = CGRect(x: drawRect.minX, y: drawRect.midY + 2, width: drawRect.width, height: fSize + 5)
				drawCenteredLabel(displayLabel, in: labelRect, fontSize: fSize, color: textColor, shadow: true)
			}
		} else {
			let factor: CGFloat = displayLabel.count <= 2 ? 0.37 : (displayLabel.count <= 4 ? 0.28 : 0.22)
			let fontSize = max(9, min(24, minDim * factor * fontScale))
			drawCenteredLabel(displayLabel, in: drawRect, fontSize: fontSize, color: textColor, shadow: true)
		}
	}

	private func drawThumbstick(item: VirtualControlItem, mode: VirtualStickMode, frame: CGRect, theme: VirtualGamepadTheme, activeState: ActiveTouchState?, in ctx: CGContext) {
		let radius = min(frame.width, frame.height) * 0.5
		let baseCenter = activeState?.stickOrigin ?? CGPoint(x: frame.midX, y: frame.midY)
		let baseRect = CGRect(x: baseCenter.x - radius, y: baseCenter.y - radius, width: radius * 2, height: radius * 2)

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
		drawCenteredLabel(label, in: puckRect, fontSize: max(10, puckRadius * 0.45), color: .white, shadow: true)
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
		let outerR: CGFloat = 112
		let innerR: CGFloat = 28
		let count = slices.count
		let sliceAngle = (2 * CGFloat.pi) / CGFloat(count)

		ctx.saveGState()
		let wheelRect = CGRect(x: center.x - outerR, y: center.y - outerR, width: outerR * 2, height: outerR * 2)
		ctx.setFillColor(UIColor(red: 0.05, green: 0.06, blue: 0.10, alpha: 0.88).cgColor)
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

			let labelR = (innerR + outerR) * 0.55
			let lx = center.x + cos(midAngle) * labelR
			let ly = center.y + sin(midAngle) * labelR
			let lRect = CGRect(x: lx - 38, y: ly - 12, width: 76, height: 24)
			drawCenteredLabel(slice.label, in: lRect, fontSize: isSelected ? 13 : 11, color: .white, shadow: true)
		}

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
