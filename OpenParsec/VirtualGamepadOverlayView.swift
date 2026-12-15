import UIKit
import ParsecSDK
import Combine

// MARK: - Shared Vector Geometry for All 8 Button Shapes (Used by Overlay + Live Tune Preview)

enum VirtualButtonGeometry {
	static func bezierPath(shape: VirtualButtonShape, in rect: CGRect, cornerRadiusOverride: Double?) -> UIBezierPath {
		switch shape {
		case .circle:
			return UIBezierPath(ovalIn: rect)

		case .ring:
			return UIBezierPath(ovalIn: rect)

		case .pill:
			let r = cornerRadiusOverride.map { min(min(rect.width, rect.height) / 2, CGFloat(max(0, $0))) } ?? (min(rect.width, rect.height) / 2)
			return UIBezierPath(roundedRect: rect, cornerRadius: r)

		case .roundedRect:
			let r = cornerRadiusOverride.map { min(min(rect.width, rect.height) / 2, CGFloat(max(0, $0))) } ?? 12.0
			return UIBezierPath(roundedRect: rect, cornerRadius: r)

		case .pedal:
			let r = cornerRadiusOverride.map { min(min(rect.width, rect.height) / 2, CGFloat(max(0, $0))) } ?? 14.0
			return UIBezierPath(roundedRect: rect, cornerRadius: r)

		case .diamond:
			let p = UIBezierPath()
			let cx = rect.midX, cy = rect.midY
			let rx = rect.width * 0.5, ry = rect.height * 0.5
			p.move(to: CGPoint(x: cx, y: cy - ry))
			p.addLine(to: CGPoint(x: cx + rx, y: cy))
			p.addLine(to: CGPoint(x: cx, y: cy + ry))
			p.addLine(to: CGPoint(x: cx - rx, y: cy))
			p.close()
			return p

		case .hexagon:
			let p = UIBezierPath()
			let cx = rect.midX, cy = rect.midY
			let rx = rect.width * 0.5, ry = rect.height * 0.5
			for i in 0..<6 {
				let a = CGFloat(i) * (.pi / 3.0)
				let pt = CGPoint(x: cx + cos(a) * rx, y: cy + sin(a) * ry)
				if i == 0 { p.move(to: pt) } else { p.addLine(to: pt) }
			}
			p.close()
			return p

		case .arcSector:
			// Curved thumb-friendly arc sector pointing upward (rotate freely via rotationDegrees!)
			let p = UIBezierPath()
			let cx = rect.midX
			let outerR = max(rect.width, rect.height) * 0.92
			let innerR = max(12, outerR - rect.height * 0.78)
			let arcCenter = CGPoint(x: cx, y: rect.maxY + innerR * 0.55)
			let halfSpan: CGFloat = 0.50 // ~57 deg wide curved sector
			let startA = -CGFloat.pi / 2 - halfSpan
			let endA = -CGFloat.pi / 2 + halfSpan
			p.addArc(withCenter: arcCenter, radius: outerR, startAngle: startA, endAngle: endA, clockwise: true)
			p.addArc(withCenter: arcCenter, radius: innerR, startAngle: endA, endAngle: startA, clockwise: false)
			p.close()
			return p
		}
	}
}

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
		var analogValue: Double = 0.0 // 0...1 for single trigger; -1...+1 for dualGasBrake
		var isDualPedal: Bool = false
		var isRampTrigger: Bool = false
		var lastDetentBucket: Int = 0
		var didSwipeLockThisTouch: Bool = false
		var didFireLongPress: Bool = false
		var isHoldLayerTouch: Bool = false
		var isSniperTouch: Bool = false
		var isScopeTouch: Bool = false
		var radialSelectedIndex: Int? = nil
		var radialCenterHeld: Bool = false
		var radialCenter: CGPoint = .zero
		// Live hold progress ring for Auto-Lock / Long-Press visual feedback
		var holdProgressTarget: Double = 0 // seconds (> 0 means animate progress ring)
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
	private var lockedAnalogValues: [UUID: Double] = [:]

	// Multi-action timers (Long-Press, Auto-Hold-Lock, Double-Tap) + Timed Macros
	private var longPressWorkItems: [ObjectIdentifier: DispatchWorkItem] = [:]
	private var autoLockWorkItems: [ObjectIdentifier: DispatchWorkItem] = [:]
	private var lastTapTimeByControl: [UUID: CFTimeInterval] = [:]
	private var macroWorkItems: [DispatchWorkItem] = []

	// Progress ring animation link (active ONLY while holding a long-press or auto-lock button)
	private var progressDisplayLink: CADisplayLink?

	// Hold-layer touch tracking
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

	// Pro Editor state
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
		stopProgressLink()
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

	// MARK: - Progress Ring Link

	private func startProgressLinkIfNeeded() {
		guard progressDisplayLink == nil else { return }
		let link = CADisplayLink(target: self, selector: #selector(onProgressTick))
		if #available(iOS 15.0, *) {
			link.preferredFrameRateRange = CAFrameRateRange(minimum: 24, maximum: 60, preferred: 30)
		}
		link.add(to: .main, forMode: .common)
		progressDisplayLink = link
	}

	private func stopProgressLink() {
		progressDisplayLink?.invalidate()
		progressDisplayLink = nil
	}

	@objc private func onProgressTick() {
		let now = CACurrentMediaTime()
		let profile = store.activeProfile
		var needsContinue = false

		for (tid, var st) in activeTouches {
			if st.holdProgressTarget > 0 && !st.didFireLongPress && !st.didSwipeLockThisTouch {
				needsContinue = true
			}
			if st.isRampTrigger,
			   case .control(let cid, _) = st.role,
			   !lockedControlIds.contains(cid),
			   let item = profile.controls.first(where: { $0.id == cid }),
			   case .gamepadTrigger(let side) = item.action {
				let duration = max(0.20, min(3.0, item.triggerRampSeconds))
				let linearProgress = max(0.0, min(1.0, (now - st.startTime) / duration))
				let curved = item.triggerCurve.apply(to: linearProgress)
				st.analogValue = curved
				applyPedalHapticDetents(item: item, level: curved, state: &st, haptics: profile.hapticsEnabled)
				activeTouches[tid] = st
				sendAnalogTrigger(side, value: curved)
				if linearProgress < 1.0 {
					needsContinue = true
				}
			}
		}

		if !needsContinue {
			stopProgressLink()
		}
		setNeedsDisplay()
	}

	// MARK: - Ghost Mode (Auto-Fade)

	private func wakeGhostOverlayAndSchedule() {
		ghostIdleTimer?.invalidate()
		ghostIdleTimer = nil

		if isGhostFaded || alpha < 0.99 {
			isGhostFaded = false
			UIView.animate(withDuration: 0.14) { self.alpha = 1.0 }
		}

		let profile = store.activeProfile
		guard store.isVisible, !store.isEditing, profile.autoFadeEnabled, activeTouches.isEmpty else { return }

		let delay = max(1.0, min(12.0, profile.autoFadeDelay))
		ghostIdleTimer = Timer.scheduledTimer(withTimeInterval: delay, repeats: false) { [weak self] _ in
			guard let self = self else { return }
			guard self.store.isVisible, !self.store.isEditing, self.store.activeProfile.autoFadeEnabled, self.activeTouches.isEmpty else { return }
			self.isGhostFaded = true
			let targetAlpha = CGFloat(max(0.10, min(0.75, self.store.activeProfile.autoFadeOpacity)))
			UIView.animate(withDuration: 0.45) { self.alpha = targetAlpha }
		}
	}

	// MARK: - Hit Testing (Rotation-Aware!) & Editor Resize Handle

	override func point(inside point: CGPoint, with event: UIEvent?) -> Bool {
		guard store.isVisible, !isHidden else { return false }
		if store.isEditing { return bounds.contains(point) }
		if store.activeProfile.emptyTouchMode != .passThroughMouse { return bounds.contains(point) }
		return hitControl(at: point) != nil
	}

	func shouldCaptureTouch(_ touch: UITouch) -> Bool {
		guard store.isVisible, !isHidden else { return false }
		let tid = ObjectIdentifier(touch)
		if activeTouches[tid] != nil || editTouchId == tid || activeHoldLayerTouchId == tid { return true }
		return point(inside: touch.location(in: self), with: nil)
	}

	private func unrotatePoint(_ point: CGPoint, around center: CGPoint, degrees: Double) -> CGPoint {
		guard abs(degrees) > 0.1 else { return point }
		let rad = CGFloat(-degrees * Double.pi / 180.0)
		let dx = point.x - center.x
		let dy = point.y - center.y
		let c = cos(rad)
		let s = sin(rad)
		return CGPoint(x: center.x + dx * c - dy * s, y: center.y + dx * s + dy * c)
	}

	private func controlFrame(_ item: VirtualControlItem) -> CGRect {
		return item.frame(in: bounds, masterScale: store.activeProfile.masterScale)
	}

	private func resizeHandleCenter(for item: VirtualControlItem) -> CGPoint {
		let f = controlFrame(item).insetBy(dx: -5, dy: -5)
		return CGPoint(x: f.maxX, y: f.maxY)
	}

	private func hitResizeHandle(at point: CGPoint) -> VirtualControlItem? {
		guard store.isEditing, let sel = store.selectedControl, !sel.isPositionLocked else { return nil }
		let handleCenter = resizeHandleCenter(for: sel)
		if hypot(point.x - handleCenter.x, point.y - handleCenter.y) <= 24 {
			return sel
		}
		return nil
	}

	private func hitControl(at point: CGPoint) -> VirtualControlItem? {
		let controls = store.activeProfile.controls
		for item in controls.reversed() {
			let rect = controlFrame(item)
			let center = CGPoint(x: rect.midX, y: rect.midY)
			let localPt = unrotatePoint(point, around: center, degrees: item.rotationDegrees)

			let pad: CGFloat
			switch item.kind {
			case .button: pad = store.isEditing ? 10 : 7
			case .thumbstick: pad = store.isEditing ? 10 : 12
			case .dpad: pad = store.isEditing ? 10 : 8
			case .trackpad: pad = store.isEditing ? 8 : 0
			case .radialMenu:
				if item.radialAlwaysOpen {
					let r = min(rect.width, rect.height) * 0.5 + (store.isEditing ? 8 : 4)
					if hypot(localPt.x - center.x, localPt.y - center.y) <= r {
						return item
					}
					continue
				}
				pad = store.isEditing ? 10 : 8
			}
			if rect.insetBy(dx: -pad, dy: -pad).contains(localPt) {
				return item
			}
		}
		return nil
	}

	private func radialSliceIndex(at point: CGPoint, center: CGPoint, innerR: CGFloat, count: Int) -> Int? {
		guard count > 0 else { return nil }
		let dx = point.x - center.x
		let dy = point.y - center.y
		let dist = hypot(dx, dy)
		guard dist > innerR else { return nil }
		var angle = atan2(dy, dx) + (.pi / 2)
		if angle < 0 { angle += 2 * .pi }
		let sliceAngle = (2 * .pi) / CGFloat(count)
		let shifted = (angle + sliceAngle / 2).truncatingRemainder(dividingBy: 2 * .pi)
		return Int(shifted / sliceAngle) % count
	}

	// MARK: - Touches

	override func touchesBegan(_ touches: Set<UITouch>, with event: UIEvent?) {
		guard store.isVisible else { return }
		wakeGhostOverlayAndSchedule()

		if store.isEditing {
			guard let touch = touches.first else { return }
			let pt = touch.location(in: self)
			let tid = ObjectIdentifier(touch)

			if let sel = hitResizeHandle(at: pt) {
				store.pushUndoSnapshot()
				let lockAspect: Bool
				switch sel.kind {
				case .thumbstick, .dpad, .radialMenu: lockAspect = true
				case .button: lockAspect = (sel.shape == .circle || sel.shape == .ring)
				case .trackpad: lockAspect = false
				}
				editTouchId = tid
				editMode = .resizing(controlId: sel.id, startPoint: pt, startW: sel.widthScale, startH: sel.heightScale, lockAspect: lockAspect)
				if store.activeProfile.hapticsEnabled { impactLight.impactOccurred() }
				setNeedsDisplay()
				return
			}

			if let item = hitControl(at: pt) {
				store.selectedControlId = item.id
				if item.isPositionLocked {
					// Select it so user can unlock it, but block dragging!
					editTouchId = nil
					editMode = .none
					if store.activeProfile.hapticsEnabled { impactLight.impactOccurred() }
				} else {
					store.pushUndoSnapshot()
					editTouchId = tid
					let center = CGPoint(x: CGFloat(item.x) * bounds.width, y: CGFloat(item.y) * bounds.height)
					editMode = .dragging(controlId: item.id, offset: CGPoint(x: center.x - pt.x, y: center.y - pt.y))
					if store.activeProfile.hapticsEnabled { selectionFeedback.selectionChanged() }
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
				let rect = controlFrame(item)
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
						// Double-Tap secondary action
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

						// Schedule Long-Press secondary action
						if let lpAction = item.longPressAction {
							let delay = max(0.22, min(1.0, item.longPressDelay))
							state.holdProgressTarget = delay
							let work = DispatchWorkItem { [weak self] in
								guard let self = self, var st = self.activeTouches[tid] else { return }
								st.didFireLongPress = true
								self.activeTouches[tid] = st
								self.fireMomentaryAction(lpAction)
								if self.store.activeProfile.hapticsEnabled { self.impactMedium.impactOccurred() }
								self.setNeedsDisplay()
							}
							longPressWorkItems[tid] = work
							DispatchQueue.main.asyncAfter(deadline: .now() + delay, execute: work)
							startProgressLinkIfNeeded()
						}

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

						case .sniperSens:
							state.isSniperTouch = true
							if item.behavior == .toggle {
								if lockedControlIds.contains(item.id) { lockedControlIds.remove(item.id) }
								else { lockedControlIds.insert(item.id) }
							}
							if haptics { impactLight.impactOccurred() }

						case .scopeZoom:
							state.isScopeTouch = true
							if item.behavior == .toggle {
								if lockedControlIds.contains(item.id) { lockedControlIds.remove(item.id) }
								else { lockedControlIds.insert(item.id) }
							}
							if haptics { impactLight.impactOccurred() }

						case .macro(let steps):
							runMacro(steps)
							if haptics { impactLight.impactOccurred() }

						default:
							if item.scopeZoomOnHold {
								state.isScopeTouch = true
							}
							let isAnalogPedal: Bool = {
								if !item.analogTriggerSlide { return false }
								if case .gamepadTrigger = action { return true }
								return item.triggerTravelMode == .dualGasBrake
							}()

							if item.behavior == .toggle {
								if lockedControlIds.contains(item.id) {
									lockedControlIds.remove(item.id)
									lockedAnalogValues.removeValue(forKey: item.id)
									stopTurbo(for: item.id, action: action)
									if isAnalogPedal && item.triggerTravelMode == .dualGasBrake {
										sendAnalogTrigger(.lt, value: 0)
										sendAnalogTrigger(.rt, value: 0)
									} else {
										sendAction(action, pressed: false)
									}
								} else {
									lockedControlIds.insert(item.id)
									if isAnalogPedal {
										let val = computeAnalogTriggerValue(item: item, rect: rect, point: pt, isInitialTouch: true)
										state.analogValue = val
										lockedAnalogValues[item.id] = val
										dispatchAnalogPedal(item: item, action: action, signedValue: val)
									} else if item.turboEnabled {
										startTurbo(for: item, action: action)
									} else {
										sendAction(action, pressed: true)
									}
								}
							} else {
								if lockedControlIds.contains(item.id) {
									lockedControlIds.remove(item.id)
									lockedAnalogValues.removeValue(forKey: item.id)
									state.didSwipeLockThisTouch = true
									stopTurbo(for: item.id, action: action)
									if isAnalogPedal && item.triggerTravelMode == .dualGasBrake {
										sendAnalogTrigger(.lt, value: 0)
										sendAnalogTrigger(.rt, value: 0)
									} else {
										sendAction(action, pressed: false)
									}
								} else {
									if item.turboEnabled {
										startTurbo(for: item, action: action)
									} else if isAnalogPedal {
										state.isDualPedal = (item.triggerTravelMode == .dualGasBrake)
										if item.triggerTravelMode == .smoothRamp {
											state.isRampTrigger = true
											state.analogValue = 0.02
											dispatchAnalogPedal(item: item, action: action, signedValue: 0.02)
											startProgressLinkIfNeeded()
										} else {
											let val = computeAnalogTriggerValue(item: item, rect: rect, point: pt, isInitialTouch: true)
											state.analogValue = val
											applyPedalHapticDetents(item: item, level: abs(val), state: &state, haptics: haptics)
											dispatchAnalogPedal(item: item, action: action, signedValue: val)
										}
									} else {
										sendAction(action, pressed: true)
									}

									// Gameplay Auto-Hold-Lock (hold for autoLockSeconds -> locks ON at current pedal %!)
									if item.behavior == .autoHoldLock {
										let lockSec = max(0.45, min(3.0, item.autoLockSeconds))
										state.holdProgressTarget = lockSec
										let lockWork = DispatchWorkItem { [weak self] in
											guard let self = self, var st = self.activeTouches[tid] else { return }
											self.lockedControlIds.insert(item.id)
											if isAnalogPedal {
												let cruiseVal = abs(st.analogValue) < 0.05 ? 0.20 : st.analogValue
												st.analogValue = cruiseVal
												self.lockedAnalogValues[item.id] = cruiseVal
												self.dispatchAnalogPedal(item: item, action: action, signedValue: cruiseVal)
												self.store.showBanner("🔒 \(item.label) \(Int(round(abs(cruiseVal) * 100)))%", duration: 0.85)
											} else {
												self.store.showBanner("🔒 \(item.label) Locked", duration: 0.75)
											}
											st.didSwipeLockThisTouch = true
											self.activeTouches[tid] = st
											if self.store.activeProfile.hapticsEnabled { self.impactMedium.impactOccurred() }
											self.setNeedsDisplay()
										}
										autoLockWorkItems[tid] = lockWork
										DispatchQueue.main.asyncAfter(deadline: .now() + lockSec, execute: lockWork)
										startProgressLinkIfNeeded()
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
					if item.radialAlwaysOpen {
						// Always-Open Circular Ring Pad: immediately press whichever wedge (or center hub) was tapped!
						let outerR = min(rect.width, rect.height) * 0.5
						let innerR = outerR * 0.34
						state.radialCenter = rectCenter
						if let idx = radialSliceIndex(at: pt, center: rectCenter, innerR: innerR, count: item.radialSlices.count) {
							state.radialSelectedIndex = idx
							let sliceAction = item.radialSlices[idx].action
							if isDirectHoldAction(sliceAction) {
								sendAction(sliceAction, pressed: true)
							} else {
								fireMomentaryAction(sliceAction)
							}
							if haptics { impactLight.impactOccurred() }
						} else if let centerAction = item.radialCenterAction {
							state.radialCenterHeld = true
							if isDirectHoldAction(centerAction) {
								sendAction(centerAction, pressed: true)
							} else {
								fireMomentaryAction(centerAction)
							}
							if haptics { impactLight.impactOccurred() }
						}
					} else {
						let wheelRadius = CGFloat(112.0 * max(0.7, min(1.6, item.radialRadiusScale)))
						let clampedX = max(wheelRadius + 16, min(bounds.width - wheelRadius - 16, rectCenter.x))
						let clampedY = max(wheelRadius + 16, min(bounds.height - wheelRadius - 16, rectCenter.y))
						state.radialCenter = CGPoint(x: clampedX, y: clampedY)
						if haptics { impactLight.impactOccurred() }
					}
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

	private func isDirectHoldAction(_ action: VirtualControlAction) -> Bool {
		switch action {
		case .gamepadButton, .gamepadTrigger, .keyboardKey, .mouseButton, .combo: return true
		default: return false
		}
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

				let snapTolerance = 0.014
				var guideX: CGFloat? = nil
				var guideY: CGFloat? = nil

				if abs(nx - 0.5) < snapTolerance { nx = 0.5; guideX = bounds.width * 0.5 }
				if abs(ny - 0.5) < snapTolerance { ny = 0.5; guideY = bounds.height * 0.5 }

				for other in store.activeProfile.controls where other.id != controlId {
					if guideX == nil && abs(nx - other.x) < snapTolerance {
						nx = other.x; guideX = CGFloat(other.x) * bounds.width
					}
					if guideY == nil && abs(ny - other.y) < snapTolerance {
						ny = other.y; guideY = CGFloat(other.y) * bounds.height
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
				let rect = controlFrame(item)

				switch item.kind {
				case .button:
					guard let action = item.action else { break }
					let isAnalogPedal: Bool = {
						if !item.analogTriggerSlide { return false }
						if case .gamepadTrigger = action { return true }
						return item.triggerTravelMode == .dualGasBrake
					}()

					if !lockedControlIds.contains(item.id),
					   isAnalogPedal,
					   item.triggerTravelMode != .smoothRamp {
						let val = computeAnalogTriggerValue(item: item, rect: rect, point: pt, isInitialTouch: false)
						state.analogValue = val
						applyPedalHapticDetents(item: item, level: abs(val), state: &state, haptics: haptics)
						dispatchAnalogPedal(item: item, action: action, signedValue: val)
					}

					if item.behavior == .swipeLock && !state.didSwipeLockThisTouch && !lockedControlIds.contains(item.id) {
						let shouldLock: Bool
						if isAnalogPedal && item.triggerTravelMode != .smoothRamp {
							// On analog slider pedals, swipe SIDEWAYS (>34pt) or past top edge to cruise-lock at CURRENT %!
							shouldLock = abs(pt.x - state.startPoint.x) >= 34 || (rect.minY - pt.y) >= 24
						} else {
							shouldLock = (state.startPoint.y - pt.y) >= 30
						}

						if shouldLock {
							lockedControlIds.insert(item.id)
							state.didSwipeLockThisTouch = true
							if isAnalogPedal {
								let cruiseVal = abs(state.analogValue) < 0.05 ? 0.25 : state.analogValue
								state.analogValue = cruiseVal
								lockedAnalogValues[item.id] = cruiseVal
								dispatchAnalogPedal(item: item, action: action, signedValue: cruiseVal)
								store.showBanner("🔒 \(item.label) \(Int(round(abs(cruiseVal) * 100)))%", duration: 0.85)
							} else if case .gamepadTrigger(let side) = action {
								state.analogValue = 1.0
								sendAnalogTrigger(side, value: 1.0)
							} else {
								sendAction(action, pressed: true)
							}
							if haptics { impactMedium.impactOccurred() }
						}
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
					let innerR: CGFloat = item.radialAlwaysOpen ? (min(rect.width, rect.height) * 0.5 * 0.34) : 26
					let newIdx = radialSliceIndex(at: pt, center: state.radialCenter, innerR: innerR, count: count)

					if item.radialAlwaysOpen {
						// Live slide between wedges on Always-Open Circular Ring Pad!
						if newIdx != state.radialSelectedIndex {
							if let oldIdx = state.radialSelectedIndex, oldIdx < count {
								let oldAct = item.radialSlices[oldIdx].action
								if isDirectHoldAction(oldAct) { sendAction(oldAct, pressed: false) }
							}
							if let nIdx = newIdx, nIdx < count {
								let newAct = item.radialSlices[nIdx].action
								if isDirectHoldAction(newAct) { sendAction(newAct, pressed: true) }
								else { fireMomentaryAction(newAct) }
								if haptics { selectionFeedback.selectionChanged() }
							}
							state.radialSelectedIndex = newIdx
						}
					} else {
						if newIdx != state.radialSelectedIndex {
							state.radialSelectedIndex = newIdx
							if haptics && newIdx != nil { selectionFeedback.selectionChanged() }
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
			autoLockWorkItems.removeValue(forKey: tid)?.cancel()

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
					if let item = item, let action = item.action {
						if !lockedControlIds.contains(item.id) && !state.didSwipeLockThisTouch {
							let stillHeld = activeTouches.values.contains {
								if case .control(let cid, _) = $0.role { return cid == controlId }
								return false
							}
							if !stillHeld {
								stopTurbo(for: item.id, action: action)
								if state.isDualPedal {
									sendAnalogTrigger(.lt, value: 0.0)
									sendAnalogTrigger(.rt, value: 0.0)
								} else if !state.isSniperTouch && !(caseScopeZoom(action)) {
									sendAction(action, pressed: false)
								}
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
					guard let item = item else { break }
					if item.radialAlwaysOpen {
						if let idx = state.radialSelectedIndex, idx < item.radialSlices.count {
							let act = item.radialSlices[idx].action
							if isDirectHoldAction(act) { sendAction(act, pressed: false) }
						}
						if state.radialCenterHeld, let cAct = item.radialCenterAction, isDirectHoldAction(cAct) {
							sendAction(cAct, pressed: false)
						}
					} else if !cancelled,
							  let idx = state.radialSelectedIndex,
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

	// MARK: - Analog Trigger & Pedal Physics Engine (v6)

	private func caseScopeZoom(_ action: VirtualControlAction) -> Bool {
		if case .scopeZoom = action { return true }
		return false
	}

	private func computeAnalogTriggerValue(item: VirtualControlItem, rect: CGRect, point: CGPoint, isInitialTouch: Bool) -> Double {
		let center = CGPoint(x: rect.midX, y: rect.midY)
		let localPt = unrotatePoint(point, around: center, degrees: item.rotationDegrees)

		if item.triggerTravelMode == .dualGasBrake {
			// Center deadzone = 0%; slide UP = +0...1 (RT Gas), slide DOWN = -0...-1 (LT Brake)
			let halfH = max(12.0, rect.height * 0.44)
			let rawSigned = Double((center.y - localPt.y) / halfH)
			let dz = 0.11
			let mag = abs(rawSigned)
			if mag <= dz { return 0.0 }
			let rescaled = min(1.0, (mag - dz) / (1.0 - dz))
			let curved = item.triggerCurve.apply(to: rescaled)
			return rawSigned >= 0 ? curved : -curved
		}

		if item.shape == .pedal {
			// Full 0%..100% linear travel from bottom of pedal to top (with clean 6% bottom/top snap zones)
			let raw = Double((rect.maxY - localPt.y) / max(1, rect.height))
			let normalized = max(0.0, min(1.0, (raw - 0.06) / 0.88))
			return item.triggerCurve.apply(to: normalized)
		} else {
			if isInitialTouch {
				if rect.height >= 72 {
					let raw = Double((rect.maxY - localPt.y) / max(1, rect.height))
					let normalized = max(0.0, min(1.0, (raw - 0.06) / 0.88))
					return item.triggerCurve.apply(to: normalized)
				}
				return 1.0
			}
			let downShift = Double(max(0, localPt.y - rect.midY))
			let range = Double(max(44, rect.height * 1.6))
			let raw = max(0.0, min(1.0, 1.0 - (downShift / range)))
			return item.triggerCurve.apply(to: raw)
		}
	}

	private func dispatchAnalogPedal(item: VirtualControlItem, action: VirtualControlAction, signedValue: Double) {
		if item.triggerTravelMode == .dualGasBrake {
			if signedValue >= 0 {
				sendAnalogTrigger(.lt, value: 0.0)
				sendAnalogTrigger(.rt, value: signedValue)
			} else {
				sendAnalogTrigger(.rt, value: 0.0)
				sendAnalogTrigger(.lt, value: -signedValue)
			}
		} else if case .gamepadTrigger(let side) = action {
			sendAnalogTrigger(side, value: max(0.0, signedValue))
		}
	}

	private func applyPedalHapticDetents(item: VirtualControlItem, level: Double, state: inout ActiveTouchState, haptics: Bool) {
		guard haptics && item.triggerHapticDetents else { return }
		let bucket: Int
		if level >= 0.97 {
			bucket = 2 // Kickdown 100%!
		} else if level >= 0.50 {
			bucket = 1 // Mid detent 50%
		} else {
			bucket = 0
		}
		if bucket != state.lastDetentBucket {
			if bucket == 2 {
				impactMedium.impactOccurred()
			} else if bucket == 1 || (bucket == 0 && state.lastDetentBucket == 2) {
				selectionFeedback.selectionChanged()
			}
			state.lastDetentBucket = bucket
		}
	}

	private func syncScopeAndSniperState() {
		let profile = store.activeProfile
		var targetZoom: Double = 1.0
		var targetSens: Double = 1.0
		var showReticle: Bool = false

		func inspectItem(_ item: VirtualControlItem) {
			if let act = item.action {
				switch act {
				case .scopeZoom(let z, let s):
					targetZoom = max(targetZoom, max(1.3, min(3.8, z)))
					targetSens = min(targetSens, max(0.15, min(0.95, s)))
					if item.scopeShowReticle { showReticle = true }
				case .sniperSens(let mult):
					targetSens = min(targetSens, max(0.15, min(0.95, mult)))
				default:
					if item.scopeZoomOnHold {
						targetZoom = max(targetZoom, max(1.3, min(3.8, item.scopeZoomScale)))
						targetSens = min(targetSens, max(0.15, min(0.95, item.scopeSensMultiplier)))
						if item.scopeShowReticle { showReticle = true }
					}
				}
			}
		}

		for st in activeTouches.values {
			if case .control(let cid, .button) = st.role,
			   let item = profile.controls.first(where: { $0.id == cid }) {
				inspectItem(item)
			}
		}
		for cid in lockedControlIds {
			if let item = profile.controls.first(where: { $0.id == cid }) {
				inspectItem(item)
			}
		}

		if abs(store.activeSensitivityMultiplier - targetSens) > 0.005 {
			store.activeSensitivityMultiplier = targetSens
		}
		let zoomChanged = abs(store.activeScopeZoom - targetZoom) > 0.02
		if zoomChanged {
			store.activeScopeZoom = targetZoom
			store.onScopeZoomChanged?(targetZoom)
		}
		if store.activeScopeReticle != (showReticle && targetZoom > 1.05) {
			store.activeScopeReticle = showReticle && targetZoom > 1.05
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
		if let action = action { sendAction(action, pressed: false) }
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
		syncScopeAndSniperState()
	}

	// MARK: - Input Dispatch

	func releaseAllInputs() {
		stopAllTurboTimers()
		cancelAllMacros()
		stopProgressLink()
		for (_, w) in longPressWorkItems { w.cancel() }
		longPressWorkItems.removeAll()
		for (_, w) in autoLockWorkItems { w.cancel() }
		autoLockWorkItems.removeAll()
		activeHoldLayerTouchId = nil
		store.activeSensitivityMultiplier = 1.0
		if store.activeScopeZoom > 1.01 {
			store.activeScopeZoom = 1.0
			store.activeScopeReticle = false
			store.onScopeZoomChanged?(1.0)
		}
		cameraOwnerTouchId = nil
		cameraEngine.end()
		activeTouches.removeAll()
		lockedControlIds.removeAll()
		lockedAnalogValues.removeAll()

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
		case .scopeZoom(let z, let s):
			let nextZoom = store.activeScopeZoom > 1.05 ? 1.0 : z
			store.activeScopeZoom = nextZoom
			store.activeSensitivityMultiplier = nextZoom > 1.05 ? s : 1.0
			store.activeScopeReticle = nextZoom > 1.05
			store.onScopeZoomChanged?(nextZoom)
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
			// Press keyboard modifiers (Ctrl/Shift/Alt/Win) slightly before regular keys,
			// and release regular keys before modifiers so Windows/games never miss shortcuts!
			let isModAtom: (VirtualComboAtom) -> Bool = { atom in
				if case .keyboardKey(let code, _) = atom {
					return code >= 224 && code <= 231
				}
				return false
			}
			let modAtoms = atoms.filter(isModAtom)
			let nonModAtoms = atoms.filter { !isModAtom($0) }
			if modAtoms.isEmpty || nonModAtoms.isEmpty {
				let ordered = pressed ? atoms : Array(atoms.reversed())
				for atom in ordered { sendComboAtom(atom, pressed: pressed) }
			} else if pressed {
				for m in modAtoms { sendComboAtom(m, pressed: true) }
				DispatchQueue.main.asyncAfter(deadline: .now() + 0.012) { [weak self] in
					guard let self = self else { return }
					for k in nonModAtoms { self.sendComboAtom(k, pressed: true) }
				}
			} else {
				for k in nonModAtoms.reversed() { sendComboAtom(k, pressed: false) }
				DispatchQueue.main.asyncAfter(deadline: .now() + 0.012) { [weak self] in
					guard let self = self else { return }
					for m in modAtoms.reversed() { self.sendComboAtom(m, pressed: false) }
				}
			}

		case .macro, .switchProfile, .cycleNextProfile, .holdProfileLayer, .sniperSens, .scopeZoom, .toggleGyro, .recenterGyro:
			break
		}
	}

	private func updateStick(mode: VirtualStickMode, item: VirtualControlItem, state: inout ActiveTouchState, haptics: Bool) {
		let rect = controlFrame(item)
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
		let now = CACurrentMediaTime()

		if editing {
			drawEditGridAndSafeArea(in: ctx)
		}

		var openPopOutRadial: (VirtualControlItem, ActiveTouchState)?

		for item in profile.controls {
			let frame = controlFrame(item)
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
			if case .scopeZoom = item.action, store.activeScopeZoom > 1.05 { isMetaActive = true }
			let isPressed = activeState != nil || isLocked || isMetaActive
			let liveAnalog: Double = isLocked
				? (lockedAnalogValues[item.id] ?? 1.0)
				: (activeState?.analogValue ?? 0.0)

			// Compute hold progress (0...1) for Auto-Lock / Long-Press progress ring
			var holdProgress: CGFloat = 0
			if let st = activeState, st.holdProgressTarget > 0, !st.didFireLongPress, !st.didSwipeLockThisTouch {
				holdProgress = CGFloat(max(0, min(1.0, (now - st.startTime) / st.holdProgressTarget)))
			}

			ctx.saveGState()
			ctx.setAlpha(editing ? max(0.62, effectiveAlpha) : effectiveAlpha)

			// Apply free rotation around control center
			if abs(item.rotationDegrees) > 0.1 {
				let center = CGPoint(x: frame.midX, y: frame.midY)
				ctx.translateBy(x: center.x, y: center.y)
				ctx.rotate(by: CGFloat(item.rotationDegrees * Double.pi / 180.0))
				ctx.translateBy(x: -center.x, y: -center.y)
			}

			switch item.kind {
			case .button:
				drawButton(item: item, frame: frame, theme: theme, isPressed: isPressed, isLocked: isLocked || isMetaActive, analogValue: liveAnalog, holdProgress: holdProgress, in: ctx)
			case .thumbstick(let mode):
				drawThumbstick(item: item, mode: mode, frame: frame, theme: theme, activeState: activeState, in: ctx)
			case .dpad:
				drawDPad(item: item, frame: frame, theme: theme, activeDirs: activeState?.activeDirections ?? [], in: ctx)
			case .trackpad:
				drawTrackpad(item: item, frame: frame, theme: theme, isActive: activeState != nil, in: ctx)
			case .radialMenu:
				if item.radialAlwaysOpen {
					drawPermanentRingPad(item: item, frame: frame, selectedIndex: activeState?.radialSelectedIndex, centerHeld: activeState?.radialCenterHeld ?? false, in: ctx)
				} else {
					drawRadialButton(item: item, frame: frame, theme: theme, isOpen: activeState != nil, in: ctx)
					if let st = activeState, !editing { openPopOutRadial = (item, st) }
				}
			}

			ctx.restoreGState()

			if editing {
				drawEditSelection(item: item, frame: frame, isSelected: isSelected, in: ctx)
			}
		}

		if editing {
			drawMagneticSnapGuides(in: ctx)
		}

		if let (radialItem, radialState) = openPopOutRadial {
			drawExpandedRadialWheel(item: radialItem, state: radialState, in: ctx)
		}
	}

	private func drawEditGridAndSafeArea(in ctx: CGContext) {
		ctx.saveGState()
		ctx.setFillColor(UIColor.black.withAlphaComponent(0.24).cgColor)
		ctx.fill(bounds)

		// Grid
		ctx.setStrokeColor(UIColor.white.withAlphaComponent(0.08).cgColor)
		ctx.setLineWidth(1)
		let stepX = bounds.width * 0.05
		let stepY = bounds.height * 0.05
		if stepX > 4 && stepY > 4 {
			var x = stepX
			while x < bounds.width {
				ctx.move(to: CGPoint(x: x, y: 0)); ctx.addLine(to: CGPoint(x: x, y: bounds.height)); x += stepX
			}
			var y = stepY
			while y < bounds.height {
				ctx.move(to: CGPoint(x: 0, y: y)); ctx.addLine(to: CGPoint(x: bounds.width, y: y)); y += stepY
			}
			ctx.strokePath()
		}

		// Safe-Area boundary guide (shows Dynamic Island & Home Indicator edges!)
		let inset = safeAreaInsets
		if inset.left > 0 || inset.right > 0 || inset.bottom > 0 || inset.top > 0 {
			let safeRect = bounds.inset(by: inset)
			ctx.setStrokeColor(Self.accentAmber.withAlphaComponent(0.42).cgColor)
			ctx.setLineWidth(1.2)
			ctx.setLineDash(phase: 0, lengths: [6, 5])
			ctx.stroke(safeRect)
			let tagRect = CGRect(x: safeRect.minX + 6, y: safeRect.minY + 4, width: 72, height: 14)
			drawCenteredLabel("SAFE AREA", in: tagRect, fontSize: 9, color: Self.accentAmber.withAlphaComponent(0.75), shadow: false)
		}

		// Center crosshairs
		ctx.setStrokeColor(Self.accentCyan.withAlphaComponent(0.20).cgColor)
		ctx.setLineDash(phase: 0, lengths: [6, 6])
		ctx.move(to: CGPoint(x: bounds.midX, y: 0)); ctx.addLine(to: CGPoint(x: bounds.midX, y: bounds.height))
		ctx.move(to: CGPoint(x: 0, y: bounds.midY)); ctx.addLine(to: CGPoint(x: bounds.width, y: bounds.midY))
		ctx.strokePath()
		ctx.restoreGState()
	}

	private func drawMagneticSnapGuides(in ctx: CGContext) {
		guard activeSnapGuideX != nil || activeSnapGuideY != nil else { return }
		ctx.saveGState()
		ctx.setStrokeColor(Self.accentCyan.cgColor)
		ctx.setLineWidth(1.6)
		if let gx = activeSnapGuideX { ctx.move(to: CGPoint(x: gx, y: 0)); ctx.addLine(to: CGPoint(x: gx, y: bounds.height)) }
		if let gy = activeSnapGuideY { ctx.move(to: CGPoint(x: 0, y: gy)); ctx.addLine(to: CGPoint(x: bounds.width, y: gy)) }
		ctx.strokePath()
		ctx.restoreGState()
	}

	private func drawEditSelection(item: VirtualControlItem, frame: CGRect, isSelected: Bool, in ctx: CGContext) {
		ctx.saveGState()
		let box = frame.insetBy(dx: -5, dy: -5)
		let path = UIBezierPath(roundedRect: box, cornerRadius: 10)
		if item.isPositionLocked {
			ctx.setStrokeColor(Self.accentAmber.withAlphaComponent(isSelected ? 1.0 : 0.65).cgColor)
			ctx.setLineWidth(isSelected ? 2.4 : 1.4)
			ctx.setLineDash(phase: 0, lengths: [5, 3])
			ctx.addPath(path.cgPath)
			ctx.strokePath()

			let badgeRect = CGRect(x: box.maxX - 10, y: box.minY - 8, width: 18, height: 18)
			ctx.setFillColor(Self.accentAmber.cgColor)
			ctx.fillEllipse(in: badgeRect)
			drawCenteredLabel("🔒", in: badgeRect, fontSize: 10, color: .black, shadow: false)
		} else if isSelected {
			ctx.setStrokeColor(Self.accentCyan.cgColor)
			ctx.setLineWidth(2.4)
			ctx.addPath(path.cgPath)
			ctx.strokePath()

			let hc = CGPoint(x: box.maxX, y: box.maxY)
			let hr: CGFloat = 11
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

	private func drawButton(item: VirtualControlItem, frame: CGRect, theme: VirtualGamepadTheme, isPressed: Bool, isLocked: Bool, analogValue: Double, holdProgress: CGFloat, in ctx: CGContext) {
		let accent = UIColor.fromHex(item.accentHex) ?? UIColor.white
		let customFill = UIColor.fromHex(item.fillHex)
		let customBorder = UIColor.fromHex(item.borderHex)
		let customText = UIColor.fromHex(item.textHex)
		let drawRect = isPressed ? frame.insetBy(dx: 1.5, dy: 1.5) : frame
		let path = VirtualButtonGeometry.bezierPath(shape: item.shape, in: drawRect, cornerRadiusOverride: item.cornerRadiusOverride)

		let isAnalogGauge: Bool = {
			guard item.analogTriggerSlide else { return false }
			if item.triggerTravelMode == .dualGasBrake { return true }
			if case .gamepadTrigger = item.action { return true }
			return false
		}()
		let isBrakeTrigger: Bool = {
			if case .gamepadTrigger(.lt) = item.action { return true }
			return false
		}()

		// Ring shape renders as a sleek hollow luminous ring!
		if item.shape == .ring {
			let fillCol = isPressed ? (customFill ?? accent).withAlphaComponent(0.35) : UIColor.black.withAlphaComponent(0.22)
			ctx.setFillColor(fillCol.cgColor)
			ctx.addPath(path.cgPath)
			ctx.fillPath()

			let ringColor = isLocked ? Self.accentGreen : (customBorder ?? accent)
			ctx.setStrokeColor(ringColor.withAlphaComponent(isPressed || isLocked ? 1.0 : 0.85).cgColor)
			ctx.setLineWidth(CGFloat(max(3.2, item.borderWidth * 2.2)))
			ctx.addPath(path.cgPath)
			ctx.strokePath()
		} else {
			ctx.saveGState()
			ctx.addPath(path.cgPath)
			ctx.clip()

			if isAnalogGauge {
				// Sleek dark pedal shaft so the live 0-100% travel gauge pops crisply in EVERY theme!
				let shaftFill = customFill?.withAlphaComponent(0.65) ?? UIColor(red: 0.05, green: 0.06, blue: 0.09, alpha: theme == .outline ? 0.35 : 0.78)
				ctx.setFillColor(shaftFill.cgColor)
				ctx.fill(drawRect)

				// Horizontal graduation scale lines (25%, 50%, 75%)
				ctx.setStrokeColor(UIColor.white.withAlphaComponent(0.18).cgColor)
				ctx.setLineWidth(1.0)
				for step in [0.25, 0.50, 0.75] {
					let y = drawRect.maxY - drawRect.height * CGFloat(step)
					let isMid = abs(step - 0.50) < 0.01
					let insetX: CGFloat = isMid ? 4 : drawRect.width * 0.22
					ctx.move(to: CGPoint(x: drawRect.minX + insetX, y: y))
					ctx.addLine(to: CGPoint(x: drawRect.maxX - insetX, y: y))
				}
				ctx.strokePath()

				let mag = abs(analogValue)
				if isPressed && mag > 0.01 {
					let isGasUp = (item.triggerTravelMode == .dualGasBrake) ? (analogValue >= 0) : !isBrakeTrigger
					let gaugeColor: UIColor
					if isGasUp {
						if mag < 0.55 {
							gaugeColor = UIColor(red: 0.20, green: 0.82, blue: 0.42, alpha: 0.82) // Green
						} else if mag < 0.85 {
							gaugeColor = UIColor(red: 1.0, green: 0.78, blue: 0.08, alpha: 0.86) // Amber/Yellow
						} else {
							gaugeColor = UIColor(red: 1.0, green: 0.27, blue: 0.23, alpha: 0.90) // Redline!
						}
					} else {
						gaugeColor = mag < 0.60
							? UIColor(red: 1.0, green: 0.56, blue: 0.08, alpha: 0.82)
							: UIColor(red: 1.0, green: 0.24, blue: 0.22, alpha: 0.90)
					}

					if item.triggerTravelMode == .dualGasBrake {
						let halfH = drawRect.height * 0.5
						let barH = halfH * CGFloat(mag)
						let barRect = analogValue >= 0
							? CGRect(x: drawRect.minX, y: drawRect.midY - barH, width: drawRect.width, height: barH)
							: CGRect(x: drawRect.minX, y: drawRect.midY, width: drawRect.width, height: barH)
						ctx.setFillColor(gaugeColor.cgColor)
						ctx.fill(barRect)

						// Glowing moving piston bar
						let pistonY = analogValue >= 0 ? barRect.minY : barRect.maxY - 3.5
						ctx.setFillColor(UIColor.white.withAlphaComponent(0.95).cgColor)
						ctx.fill(CGRect(x: drawRect.minX + 3, y: pistonY, width: drawRect.width - 6, height: 3.5))
					} else {
						let barH = drawRect.height * CGFloat(mag)
						let barRect = CGRect(x: drawRect.minX, y: drawRect.maxY - barH, width: drawRect.width, height: barH)
						ctx.setFillColor(gaugeColor.cgColor)
						ctx.fill(barRect)

						// Glowing moving piston head
						ctx.setFillColor(UIColor.white.withAlphaComponent(0.95).cgColor)
						ctx.fill(CGRect(x: drawRect.minX + 3, y: max(drawRect.minY, barRect.minY), width: drawRect.width - 6, height: 3.5))
					}
				}
			} else {
				switch theme {
				case .glassPro:
					let baseFill: UIColor
					if isPressed { baseFill = (customFill ?? accent).withAlphaComponent(0.52) }
					else if let cf = customFill { baseFill = cf.withAlphaComponent(0.72) }
					else { baseFill = UIColor(red: 0.06, green: 0.07, blue: 0.10, alpha: 0.72) }
					ctx.setFillColor(baseFill.cgColor)
					ctx.fill(drawRect)

					if !isPressed && customFill == nil && item.accentHex != nil {
						ctx.setFillColor(accent.withAlphaComponent(0.14).cgColor)
						ctx.fill(drawRect)
					}

					let sheenRect = CGRect(x: drawRect.minX, y: drawRect.minY, width: drawRect.width, height: drawRect.height * 0.42)
					ctx.setFillColor(UIColor.white.withAlphaComponent(isPressed ? 0.16 : 0.09).cgColor)
					ctx.fill(sheenRect)

				case .classic:
					let fillColor = isPressed ? (customFill ?? accent).withAlphaComponent(0.55) : (customFill ?? UIColor(white: 0.08, alpha: 1.0)).withAlphaComponent(0.65)
					ctx.setFillColor(fillColor.cgColor)
					ctx.fill(drawRect)

				case .outline:
					let fillColor = isPressed ? (customFill ?? accent).withAlphaComponent(0.38) : UIColor.black.withAlphaComponent(0.14)
					ctx.setFillColor(fillColor.cgColor)
					ctx.fill(drawRect)
				}
			}
			ctx.restoreGState()

			let borderColor: UIColor
			if isLocked { borderColor = Self.accentGreen }
			else if isPressed { borderColor = customBorder ?? accent }
			else if let cb = customBorder { borderColor = cb.withAlphaComponent(0.85) }
			else { borderColor = (item.accentHex != nil ? accent : UIColor.white).withAlphaComponent(theme == .outline ? 0.85 : 0.72) }

			let bw = CGFloat(max(0.5, min(4.5, item.borderWidth)))
			ctx.setStrokeColor(borderColor.cgColor)
			ctx.setLineWidth(isPressed || isLocked ? bw + 0.7 : bw)
			ctx.addPath(path.cgPath)
			ctx.strokePath()
		}

		// Live Pedal Percentage Readout (e.g. "64%" or "38% 🔒")
		if isAnalogGauge && isPressed && drawRect.height >= 42 {
			let pct = Int(round(abs(analogValue) * 100.0))
			let prefix = (item.triggerTravelMode == .dualGasBrake && analogValue < -0.02) ? "-" : ""
			let pctText = isLocked ? "\(prefix)\(pct)% 🔒" : "\(prefix)\(pct)%"
			let topRect = CGRect(x: drawRect.minX + 2, y: drawRect.minY + 4, width: drawRect.width - 4, height: 16)
			drawCenteredLabel(pctText, in: topRect, fontSize: max(9, min(13, drawRect.width * 0.20)), color: .white, shadow: true)
		}

		// Circular Progress Arc during Auto-Lock or Long-Press countdown!
		if holdProgress > 0.02 {
			ctx.saveGState()
			let pCenter = CGPoint(x: drawRect.midX, y: drawRect.midY)
			let pRadius = max(drawRect.width, drawRect.height) * 0.5 + 3.0
			let startA = -CGFloat.pi / 2
			let endA = startA + (2 * CGFloat.pi * holdProgress)
			ctx.setStrokeColor(Self.accentCyan.cgColor)
			ctx.setLineWidth(3.0)
			ctx.setLineCap(.round)
			ctx.addArc(center: pCenter, radius: pRadius, startAngle: startA, endAngle: endA, clockwise: false)
			ctx.strokePath()
			ctx.restoreGState()
		}

		// Behavior indicator pill
		if item.behavior != .hold {
			let badgeW: CGFloat = isLocked ? 14 : 6
			let badgeH: CGFloat = 4
			let badgeRect = CGRect(x: drawRect.midX - badgeW / 2, y: drawRect.maxY - badgeH - 4, width: badgeW, height: badgeH)
			let badgePath = UIBezierPath(roundedRect: badgeRect, cornerRadius: 2)
			ctx.setFillColor((isLocked ? Self.accentGreen : UIColor.white.withAlphaComponent(0.45)).cgColor)
			ctx.addPath(badgePath.cgPath)
			ctx.fillPath()
		}

		// Multi-action indicator dot
		if item.hasSecondaryActions {
			let d: CGFloat = 5
			let dotRect = CGRect(x: drawRect.maxX - d - 6, y: drawRect.minY + 6, width: d, height: d)
			ctx.setFillColor(Self.accentCyan.withAlphaComponent(0.9).cgColor)
			ctx.fillEllipse(in: dotRect)
		}

		// Label / SF Icon (counter-rotate text slightly only? No, let icon+text rotate with button cleanly!)
		let minDim = min(drawRect.width, drawRect.height)
		let fontScale = CGFloat(max(0.6, min(1.8, item.fontSizeScale)))
		let textColor: UIColor = customText ?? ((theme == .glassPro || isPressed) ? .white : (UIColor.fromHex(item.accentHex) ?? .white))
		let displayLabel = isLocked && (item.behavior == .swipeLock || item.behavior == .autoHoldLock) ? "\(item.label) 🔒" : item.label

		if let symName = item.sfSymbol, !symName.isEmpty, let rawImg = UIImage(systemName: symName) {
			let iconSize = max(12, min(30, minDim * (displayLabel.isEmpty ? 0.46 : 0.34) * fontScale))
			let cfg = UIImage.SymbolConfiguration(pointSize: iconSize, weight: .bold)
			let img = rawImg.withConfiguration(cfg).withTintColor(textColor, renderingMode: .alwaysOriginal)
			let imgSz = img.size

			if displayLabel.isEmpty {
				img.draw(at: CGPoint(x: drawRect.midX - imgSz.width / 2, y: drawRect.midY - imgSz.height / 2))
			} else if drawRect.width > drawRect.height * 1.35 {
				let fSize = max(9, min(16, minDim * 0.28 * fontScale))
				let tSz = (displayLabel as NSString).size(withAttributes: [.font: UIFont.systemFont(ofSize: fSize, weight: .bold)])
				let spacing: CGFloat = 4
				let totalW = imgSz.width + spacing + tSz.width
				let startX = drawRect.midX - totalW / 2
				img.draw(at: CGPoint(x: startX, y: drawRect.midY - imgSz.height / 2))
				drawCenteredLabel(displayLabel, in: CGRect(x: startX + imgSz.width + spacing, y: drawRect.minY, width: tSz.width + 2, height: drawRect.height), fontSize: fSize, color: textColor, shadow: true)
			} else {
				let fSize = max(8, min(13, minDim * 0.19 * fontScale))
				img.draw(at: CGPoint(x: drawRect.midX - imgSz.width / 2, y: drawRect.midY - imgSz.height * 0.72))
				drawCenteredLabel(displayLabel, in: CGRect(x: drawRect.minX, y: drawRect.midY + 2, width: drawRect.width, height: fSize + 5), fontSize: fSize, color: textColor, shadow: true)
			}
		} else {
			let factor: CGFloat = displayLabel.count <= 2 ? 0.37 : (displayLabel.count <= 4 ? 0.28 : 0.22)
			let fontSize = max(9, min(24, minDim * factor * fontScale))
			drawCenteredLabel(displayLabel, in: drawRect, fontSize: fontSize, color: textColor, shadow: true)
		}
	}

	private func drawPermanentRingPad(item: VirtualControlItem, frame: CGRect, selectedIndex: Int?, centerHeld: Bool, in ctx: CGContext) {
		let slices = item.radialSlices
		let center = CGPoint(x: frame.midX, y: frame.midY)
		let outerR = min(frame.width, frame.height) * 0.5
		let innerR = outerR * 0.34
		let count = max(1, slices.count)
		let sliceAngle = (2 * CGFloat.pi) / CGFloat(count)

		ctx.saveGState()
		let wheelRect = CGRect(x: center.x - outerR, y: center.y - outerR, width: outerR * 2, height: outerR * 2)
		ctx.setFillColor(UIColor(red: 0.05, green: 0.06, blue: 0.10, alpha: 0.64).cgColor)
		ctx.fillEllipse(in: wheelRect)

		for i in 0..<slices.count {
			let slice = slices[i]
			let midAngle = -CGFloat.pi / 2 + CGFloat(i) * sliceAngle
			let startAngle = midAngle - sliceAngle / 2
			let endAngle = midAngle + sliceAngle / 2
			let isSelected = selectedIndex == i
			let accent = UIColor.fromHex(slice.accentHex) ?? Self.accentCyan

			let wedge = UIBezierPath()
			wedge.addArc(withCenter: center, radius: outerR, startAngle: startAngle, endAngle: endAngle, clockwise: true)
			wedge.addArc(withCenter: center, radius: innerR, startAngle: endAngle, endAngle: startAngle, clockwise: false)
			wedge.close()

			if isSelected {
				ctx.setFillColor(accent.withAlphaComponent(0.58).cgColor)
				ctx.addPath(wedge.cgPath)
				ctx.fillPath()
			} else if slice.accentHex != nil {
				ctx.setFillColor(accent.withAlphaComponent(0.14).cgColor)
				ctx.addPath(wedge.cgPath)
				ctx.fillPath()
			}

			ctx.setStrokeColor((isSelected ? accent : UIColor.white.withAlphaComponent(0.32)).cgColor)
			ctx.setLineWidth(isSelected ? 2.2 : 1.1)
			ctx.addPath(wedge.cgPath)
			ctx.strokePath()

			let labelR = (innerR + outerR) * 0.53
			let lx = center.x + cos(midAngle) * labelR
			let ly = center.y + sin(midAngle) * labelR
			let fSize = max(9, min(14, outerR * 0.16))
			drawCenteredLabel(slice.label, in: CGRect(x: lx - 34, y: ly - 11, width: 68, height: 22), fontSize: isSelected ? fSize + 1 : fSize, color: .white, shadow: true)
		}

		// Center Hub
		let hubRect = CGRect(x: center.x - innerR, y: center.y - innerR, width: innerR * 2, height: innerR * 2)
		ctx.setFillColor((centerHeld ? Self.accentCyan.withAlphaComponent(0.55) : UIColor(white: 0.10, alpha: 0.84)).cgColor)
		ctx.fillEllipse(in: hubRect)
		ctx.setStrokeColor(UIColor.white.withAlphaComponent(0.55).cgColor)
		ctx.setLineWidth(1.5)
		ctx.strokeEllipse(in: hubRect)
		drawCenteredLabel(item.label.isEmpty ? "RING" : item.label, in: hubRect, fontSize: max(8, innerR * 0.38), color: .white, shadow: true)
		ctx.restoreGState()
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
			ctx.move(to: p1); ctx.addLine(to: p2)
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
		let cx = frame.midX, cy = frame.midY
		let armW = size * 0.34, armL = size * 0.34, halfW = armW / 2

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
			let fill: UIColor = pressed ? Self.accentCyan.withAlphaComponent(0.62) : (theme == .outline ? UIColor.black.withAlphaComponent(0.18) : UIColor(red: 0.08, green: 0.09, blue: 0.13, alpha: 0.78))
			ctx.setFillColor(fill.cgColor)
			ctx.addPath(path.cgPath); ctx.fillPath()
			ctx.setStrokeColor((pressed ? Self.accentCyan : UIColor.white.withAlphaComponent(0.68)).cgColor)
			ctx.setLineWidth(pressed ? 2.2 : 1.5)
			ctx.addPath(path.cgPath); ctx.strokePath()
			drawCenteredLabel(glyph, in: armRect, fontSize: max(11, armW * 0.38), color: .white, shadow: true)
		}

		ctx.setFillColor(UIColor(white: 0.12, alpha: theme == .outline ? 0.35 : 0.85).cgColor)
		ctx.fill(CGRect(x: cx - halfW, y: cy - halfW, width: armW, height: armW))
	}

	private func drawTrackpad(item: VirtualControlItem, frame: CGRect, theme: VirtualGamepadTheme, isActive: Bool, in ctx: CGContext) {
		let path = UIBezierPath(roundedRect: frame, cornerRadius: 18)
		let baseAlpha: CGFloat = theme == .outline ? 0.10 : 0.34
		ctx.setFillColor((isActive ? Self.accentCyan.withAlphaComponent(0.20) : UIColor(red: 0.06, green: 0.08, blue: 0.12, alpha: baseAlpha)).cgColor)
		ctx.addPath(path.cgPath); ctx.fillPath()
		ctx.setStrokeColor((isActive ? Self.accentCyan.withAlphaComponent(0.90) : UIColor.white.withAlphaComponent(0.45)).cgColor)
		ctx.setLineWidth(isActive ? 2.2 : 1.4)
		ctx.addPath(path.cgPath); ctx.strokePath()

		ctx.setFillColor(UIColor.white.withAlphaComponent(0.20).cgColor)
		let cols = 5, rows = 4
		for r in 1...rows {
			for c in 1...cols {
				let x = frame.minX + frame.width * CGFloat(c) / CGFloat(cols + 1)
				let y = frame.minY + frame.height * CGFloat(r) / CGFloat(rows + 1)
				ctx.fillEllipse(in: CGRect(x: x - 1.5, y: y - 1.5, width: 3, height: 3))
			}
		}

		let badge = item.label.isEmpty ? (item.trackpadMode == .rightStick ? "TOUCH AIM" : "MOUSE PAD") : item.label
		drawCenteredLabel(badge, in: CGRect(x: frame.minX, y: frame.minY + 6, width: frame.width, height: 18), fontSize: 11, color: UIColor.white.withAlphaComponent(0.85), shadow: true)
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
		let outerR = CGFloat(112.0 * max(0.7, min(1.6, item.radialRadiusScale)))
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
				ctx.addPath(wedge.cgPath); ctx.fillPath()
			}

			ctx.setStrokeColor(UIColor.white.withAlphaComponent(isSelected ? 0.95 : 0.25).cgColor)
			ctx.setLineWidth(isSelected ? 2.2 : 1.0)
			ctx.addPath(wedge.cgPath); ctx.strokePath()

			let labelR = (innerR + outerR) * 0.55
			let lx = center.x + cos(midAngle) * labelR
			let ly = center.y + sin(midAngle) * labelR
			drawCenteredLabel(slice.label, in: CGRect(x: lx - 38, y: ly - 12, width: 76, height: 24), fontSize: isSelected ? 13 : 11, color: .white, shadow: true)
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
