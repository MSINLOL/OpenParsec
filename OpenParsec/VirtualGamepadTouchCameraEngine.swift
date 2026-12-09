import Foundation
import UIKit
import ParsecSDK

// MARK: - One-Euro Adaptive Low-Pass Filter (smooth slow aim, zero-lag fast flicks)

private struct OneEuroFilter {
	private var xPrev: Double = 0
	private var dxPrev: Double = 0
	private var initialized: Bool = false

	mutating func reset() {
		xPrev = 0
		dxPrev = 0
		initialized = false
	}

	mutating func filter(_ x: Double, dt: Double, minCutoff: Double, beta: Double, dCutoff: Double = 1.0) -> Double {
		guard dt > 0.0001 else { return x }
		if !initialized {
			initialized = true
			xPrev = x
			dxPrev = 0
			return x
		}
		let dx = (x - xPrev) / dt
		let edX = lowPass(dx, prev: dxPrev, alpha: alpha(cutoff: dCutoff, dt: dt))
		dxPrev = edX
		let cutoff = minCutoff + beta * abs(edX)
		let result = lowPass(x, prev: xPrev, alpha: alpha(cutoff: cutoff, dt: dt))
		xPrev = result
		return result
	}

	private func alpha(cutoff: Double, dt: Double) -> Double {
		let tau = 1.0 / (2.0 * Double.pi * max(0.01, cutoff))
		return 1.0 / (1.0 + tau / dt)
	}

	private func lowPass(_ x: Double, prev: Double, alpha: Double) -> Double {
		return alpha * x + (1.0 - alpha) * prev
	}
}

// MARK: - TouchCameraEngine (Fixed-Timestep 60/120Hz Translation Layer)

final class TouchCameraEngine {
	struct Params {
		var mode: VirtualTrackpadMode
		var sensitivityX: Double
		var sensitivityY: Double
		var smoothing: Double           // 0.0 (raw) ... 1.0 (ultra smooth)
		var acceleration: Double        // 0.0 (linear) ... 1.0 (fast flick boost)
		var deadzoneBoost: Double       // 0.0 ... 0.35 (overcomes PC game right-stick deadzone)
		var invertY: Bool
	}

	private let controllerId: UInt32 = 1
	private var displayLink: CADisplayLink?
	private var lastTickTime: CFTimeInterval = 0

	// Accumulated raw touch deltas between display frames (eliminates dt jitter!)
	private var pendingDX: Double = 0
	private var pendingDY: Double = 0
	private var hasPendingMove: Bool = false
	private var idleFrames: Int = 0

	// Current active parameters
	private var params = Params(mode: .rightStick, sensitivityX: 2.2, sensitivityY: 1.9, smoothing: 0.35, acceleration: 0.30, deadzoneBoost: 0.18, invertY: false)
	private var isActive: Bool = false
	private var isSendingRightStick: Bool = false

	// Filters & sub-pixel accumulators
	private var filterX = OneEuroFilter()
	private var filterY = OneEuroFilter()
	private var mouseSubX: Double = 0
	private var mouseSubY: Double = 0
	private var lastStickX: Double = 0
	private var lastStickY: Double = 0

	var isDrivingRightStick: Bool { isSendingRightStick }

	func begin(params: Params) {
		self.params = params
		self.isActive = true
		self.pendingDX = 0
		self.pendingDY = 0
		self.hasPendingMove = false
		self.idleFrames = 0
		self.mouseSubX = 0
		self.mouseSubY = 0
		self.filterX.reset()
		self.filterY.reset()
		startDisplayLink()
	}

	func updateParams(_ params: Params) {
		self.params = params
	}

	func accumulate(dx: CGFloat, dy: CGFloat) {
		pendingDX += Double(dx)
		pendingDY += Double(dy)
		hasPendingMove = true
		idleFrames = 0
	}

	func end() {
		isActive = false
		pendingDX = 0
		pendingDY = 0
		hasPendingMove = false
		mouseSubX = 0
		mouseSubY = 0
		lastStickX = 0
		lastStickY = 0
		filterX.reset()
		filterY.reset()
		stopDisplayLink()
		zeroRightStickIfNeeded()
	}

	private func startDisplayLink() {
		guard displayLink == nil else { return }
		lastTickTime = CACurrentMediaTime()
		let link = CADisplayLink(target: self, selector: #selector(tick))
		link.add(to: .main, forMode: .common)
		displayLink = link
	}

	private func stopDisplayLink() {
		displayLink?.invalidate()
		displayLink = nil
	}

	private func zeroRightStickIfNeeded() {
		guard isSendingRightStick else { return }
		isSendingRightStick = false
		if ParsecBackgroundManager.shared.hasActiveConnection {
			CParsec.sendGameControllerAxisMessage(controllerId: controllerId, GAMEPAD_AXIS_RX, 0)
			CParsec.sendGameControllerAxisMessage(controllerId: controllerId, GAMEPAD_AXIS_RY, 0)
		}
	}

	@objc private func tick() {
		guard isActive, ParsecBackgroundManager.shared.hasActiveConnection else {
			zeroRightStickIfNeeded()
			return
		}

		let now = CACurrentMediaTime()
		let dt = max(0.004, min(0.04, now - lastTickTime))
		lastTickTime = now

		let dx = pendingDX
		let dy = pendingDY
		pendingDX = 0
		pendingDY = 0

		switch params.mode {
		case .mouse:
			zeroRightStickIfNeeded()
			guard hasPendingMove || abs(dx) > 0.001 || abs(dy) > 0.001 else { return }
			hasPendingMove = false

			let invY = params.invertY ? -1.0 : 1.0
			let sniperMult = VirtualGamepadStore.shared.activeSensitivityMultiplier
			let rawX = dx * params.sensitivityX * sniperMult * 1.15
			let rawY = dy * params.sensitivityY * sniperMult * 1.15 * invY

			// Optional light smoothing for Mouse 1:1
			let outX: Double
			let outY: Double
			if params.smoothing > 0.05 {
				let cutoff = max(3.5, 22.0 - params.smoothing * 18.0)
				outX = filterX.filter(rawX, dt: dt, minCutoff: cutoff, beta: 0.45)
				outY = filterY.filter(rawY, dt: dt, minCutoff: cutoff, beta: 0.45)
			} else {
				outX = rawX
				outY = rawY
			}

			mouseSubX += outX
			mouseSubY += outY
			let sendX = Int32(mouseSubX.rounded(.towardZero))
			let sendY = Int32(mouseSubY.rounded(.towardZero))
			mouseSubX -= Double(sendX)
			mouseSubY -= Double(sendY)

			if sendX != 0 || sendY != 0 {
				CParsec.sendMouseDelta(sendX, sendY)
			}

		case .rightStick:
			if !hasPendingMove && abs(dx) < 0.001 && abs(dy) < 0.001 {
				idleFrames += 1
				if idleFrames >= 2 {
					lastStickX = 0
					lastStickY = 0
					filterX.reset()
					filterY.reset()
					zeroRightStickIfNeeded()
				} else if isSendingRightStick {
					// Smooth 1-frame tap-down decay so stops feel natural without overshoot
					lastStickX *= 0.35
					lastStickY *= 0.35
					let ix = Int16(max(-32767, min(32767, Int(round(lastStickX * 32767.0)))))
					let iy = Int16(max(-32767, min(32767, Int(round(lastStickY * 32767.0)))))
					CParsec.sendGameControllerAxisMessage(controllerId: controllerId, GAMEPAD_AXIS_RX, ix)
					CParsec.sendGameControllerAxisMessage(controllerId: controllerId, GAMEPAD_AXIS_RY, iy)
				}
				return
			}
			hasPendingMove = false

			// Fixed-timestep velocity (pts/sec) — completely free of irregular touch dt spikes!
			let vx = dx / dt
			let vy = (dy / dt) * (params.invertY ? -1.0 : 1.0)

			// One-Euro adaptive filter
			let minCutoff = max(2.0, 14.0 - params.smoothing * 11.5)
			let beta = 0.015 + (1.0 - params.smoothing) * 0.04
			let fx = filterX.filter(vx, dt: dt, minCutoff: minCutoff, beta: beta)
			let fy = filterY.filter(vy, dt: dt, minCutoff: minCutoff, beta: beta)

			// Responsive normalization (230 pt/s base — ~3x more responsive than v2!)
			let refSpeed = 230.0
			let sniperMult = VirtualGamepadStore.shared.activeSensitivityMultiplier
			var nx = (fx / refSpeed) * params.sensitivityX * sniperMult
			var ny = (fy / refSpeed) * params.sensitivityY * sniperMult

			let mag = hypot(nx, ny)
			if mag > 0.008 {
				// Velocity acceleration curve (pinpoint slow drags + instant fast turns)
				let accelPow = max(0.55, 1.0 - params.acceleration * 0.38)
				let curvedMag = min(1.0, pow(min(1.5, mag), accelPow))
				// Radial deadzone compensation
				let dz = max(0.0, min(0.35, params.deadzoneBoost))
				let boosted = dz + curvedMag * (1.0 - dz)
				let scale = boosted / mag
				nx *= scale
				ny *= scale
			} else {
				nx = 0
				ny = 0
			}

			lastStickX = max(-1.0, min(1.0, nx))
			lastStickY = max(-1.0, min(1.0, ny))

			let ix = Int16(max(-32767, min(32767, Int(round(lastStickX * 32767.0)))))
			let iy = Int16(max(-32767, min(32767, Int(round(lastStickY * 32767.0)))))
			CParsec.sendGameControllerAxisMessage(controllerId: controllerId, GAMEPAD_AXIS_RX, ix)
			CParsec.sendGameControllerAxisMessage(controllerId: controllerId, GAMEPAD_AXIS_RY, iy)
			isSendingRightStick = true
		}
	}
}
