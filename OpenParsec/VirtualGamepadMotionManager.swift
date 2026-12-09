import Foundation
import UIKit
import CoreMotion
import ParsecSDK
import Combine

final class VirtualGamepadMotionManager: ObservableObject {
	static let shared = VirtualGamepadMotionManager()

	private let motionManager = CMMotionManager()
	private let store = VirtualGamepadStore.shared
	private var cancellables = Set<AnyCancellable>()

	var onShakeDetected: (() -> Void)?

	// Published live output (-1...1) for visual Gyro meter in Quick Tune & Options
	@Published var liveX: Double = 0
	@Published var liveY: Double = 0
	@Published var isGateCurrentlyActive: Bool = false

	// Live input gate flags updated by VirtualGamepadOverlayView
	var isLTActive: Bool = false
	var isRTActive: Bool = false
	var isAimTouchActive: Bool = false
	var isLeftStickTouched: Bool = false
	var isRightStickTouched: Bool = false

	private var isSessionActive: Bool = false
	private var gyroWasSendingRightStick: Bool = false
	private var gyroWasSendingLeftStick: Bool = false
	private let controllerId: UInt32 = 1

	// Shake filter state
	private var lastSpikeTime: CFTimeInterval = 0
	private var spikeCount: Int = 0
	private var lastShakeFireTime: CFTimeInterval = 0

	// Smoothed gyro output + mouse fractional accumulator + steering zero calibration
	private var smoothGyroX: Double = 0
	private var smoothGyroY: Double = 0
	private var mouseAccumX: Double = 0
	private var mouseAccumY: Double = 0
	private var steerZeroAngleDeg: Double = 0
	private var lastRawSteerAngleDeg: Double = 0
	private var lastLivePublishTime: CFTimeInterval = 0

	private init() {
		Publishers.CombineLatest4(store.$isVisible, store.$isEditing, store.$profiles, store.$globalSettings)
			.receive(on: DispatchQueue.main)
			.sink { [weak self] _, _, _, _ in
				self?.refreshMotionState()
			}
			.store(in: &cancellables)
	}

	func startSession() {
		isSessionActive = true
		refreshMotionState()
	}

	func stopSession() {
		isSessionActive = false
		zeroGyroOutputsIfNeeded()
		motionManager.stopDeviceMotionUpdates()
	}

	func recenterSteering() {
		steerZeroAngleDeg = lastRawSteerAngleDeg
	}

	func resetGates() {
		isLTActive = false
		isRTActive = false
		isAimTouchActive = false
		isLeftStickTouched = false
		isRightStickTouched = false
		zeroGyroOutputsIfNeeded()
	}

	private func refreshMotionState() {
		guard isSessionActive, motionManager.isDeviceMotionAvailable else {
			zeroGyroOutputsIfNeeded()
			if motionManager.isDeviceMotionActive {
				motionManager.stopDeviceMotionUpdates()
			}
			return
		}

		let wantGyro = store.isVisible && !store.isEditing && store.activeProfile.gyro.enabled
		let wantShake = store.globalSettings.shakeToToggleHUD && !store.isEditing

		if !wantGyro {
			zeroGyroOutputsIfNeeded()
		}

		guard wantGyro || wantShake else {
			if motionManager.isDeviceMotionActive {
				motionManager.stopDeviceMotionUpdates()
			}
			return
		}

		let desiredInterval: TimeInterval = wantGyro ? (1.0 / 60.0) : (1.0 / 25.0)
		if !motionManager.isDeviceMotionActive || abs(motionManager.deviceMotionUpdateInterval - desiredInterval) > 0.005 {
			motionManager.deviceMotionUpdateInterval = desiredInterval
			if !motionManager.isDeviceMotionActive {
				motionManager.startDeviceMotionUpdates(to: .main) { [weak self] motion, _ in
					guard let self = self, let motion = motion else { return }
					self.handleMotion(motion)
				}
			}
		}
	}

	private func handleMotion(_ motion: CMDeviceMotion) {
		if store.globalSettings.shakeToToggleHUD && !store.isEditing {
			processShake(motion.userAcceleration)
		}

		let gyro = store.activeProfile.gyro
		if store.isVisible && !store.isEditing && gyro.enabled {
			processGyro(motion, config: gyro)
		} else {
			zeroGyroOutputsIfNeeded()
		}
	}

	// MARK: - Shake Detection

	private func processShake(_ accel: CMAcceleration) {
		let now = CACurrentMediaTime()
		guard now - lastShakeFireTime > 1.1 else { return }

		let sens = max(0.4, min(2.0, store.globalSettings.shakeSensitivity))
		let threshold = max(0.85, 2.35 - 0.80 * sens)
		let mag = sqrt(accel.x * accel.x + accel.y * accel.y + accel.z * accel.z)

		if mag >= threshold {
			if now - lastSpikeTime > 0.55 {
				spikeCount = 1
				lastSpikeTime = now
			} else if now - lastSpikeTime >= 0.07 {
				spikeCount += 1
				lastSpikeTime = now
			}

			if spikeCount >= 2 {
				spikeCount = 0
				lastShakeFireTime = now
				onShakeDetected?()
			}
		} else if now - lastSpikeTime > 0.6 {
			spikeCount = 0
		}
	}

	// MARK: - Gyro Engine (Fixed strong gain + deadzone boost + live meter)

	private func currentInterfaceOrientation() -> UIInterfaceOrientation {
		if let scene = UIApplication.shared.connectedScenes.first(where: { $0.activationState == .foregroundActive }) as? UIWindowScene {
			return scene.interfaceOrientation
		}
		return .landscapeRight
	}

	private func isGyroGateOpen(_ activation: VirtualGyroActivation) -> Bool {
		switch activation {
		case .always: return true
		case .whileLT: return isLTActive
		case .whileRT: return isRTActive
		case .whileAiming: return isAimTouchActive
		}
	}

	private func publishLive(x: Double, y: Double, active: Bool) {
		let now = CACurrentMediaTime()
		if now - lastLivePublishTime >= 0.05 { // 20Hz UI preview meter
			lastLivePublishTime = now
			if abs(liveX - x) > 0.01 || abs(liveY - y) > 0.01 || isGateCurrentlyActive != active {
				liveX = x
				liveY = y
				isGateCurrentlyActive = active
			}
		}
	}

	private func processGyro(_ motion: CMDeviceMotion, config: VirtualGyroConfig) {
		let gateOpen = isGyroGateOpen(config.activation)
		guard ParsecBackgroundManager.shared.hasActiveConnection, gateOpen else {
			zeroGyroOutputsIfNeeded()
			publishLive(x: 0, y: 0, active: false)
			return
		}

		let orientation = currentInterfaceOrientation()
		let sign: Double = (orientation == .landscapeLeft) ? -1.0 : 1.0

		switch config.target {
		case .leftStickSteer:
			let clampedGY = max(-1.0, min(1.0, motion.gravity.y))
			let rawAngleDeg = (-sign * asin(clampedGY)) * 180.0 / .pi
			lastRawSteerAngleDeg = rawAngleDeg
			let angleDeg = rawAngleDeg - steerZeroAngleDeg

			let maxAngle = max(12.0, min(75.0, config.maxSteerAngleDegrees))
			var norm = max(-1.0, min(1.0, angleDeg / maxAngle))
			if abs(norm) < config.deadzone {
				norm = 0
			} else {
				let s: Double = norm >= 0 ? 1.0 : -1.0
				norm = s * ((abs(norm) - config.deadzone) / max(0.01, 1.0 - config.deadzone))
			}
			if config.invertX { norm = -norm }
			smoothGyroX = smoothGyroX * 0.25 + norm * 0.75
			publishLive(x: smoothGyroX, y: 0, active: true)

			guard !isLeftStickTouched else { return }
			let ix = Int16(max(-32767, min(32767, Int(round(smoothGyroX * 32767.0)))))
			CParsec.sendGameControllerAxisMessage(controllerId: controllerId, GAMEPAD_AXIS_LX, ix)
			gyroWasSendingLeftStick = true

		case .rightStick:
			let rate = motion.rotationRate
			var rawX: Double
			var rawY: Double
			if orientation == .portrait || orientation == .portraitUpsideDown {
				rawX = -rate.y
				rawY = -rate.x
			} else {
				// Combine yaw around device X and subtle Z roll-yaw for natural handheld aiming
				rawX = -sign * (rate.x * 0.85 + rate.z * 0.35)
				rawY = sign * rate.y
			}

			if abs(rawX) < config.deadzone { rawX = 0 }
			if abs(rawY) < config.deadzone { rawY = 0 }
			if config.invertX { rawX = -rawX }
			if config.invertY { rawY = -rawY }

			// Strong responsive gain + radial deadzone boost so PC games immediately respond
			let sniperMult = store.activeSensitivityMultiplier
			var nx = rawX * config.sensitivityX * sniperMult * 0.85
			var ny = rawY * config.sensitivityY * sniperMult * 0.85
			let mag = hypot(nx, ny)
			if mag > 0.02 {
				let clamped = min(1.0, mag)
				let dzBoost = 0.16
				let boosted = dzBoost + clamped * (1.0 - dzBoost)
				let sc = boosted / mag
				nx *= sc
				ny *= sc
			} else {
				nx = 0
				ny = 0
			}

			smoothGyroX = smoothGyroX * 0.22 + max(-1.0, min(1.0, nx)) * 0.78
			smoothGyroY = smoothGyroY * 0.22 + max(-1.0, min(1.0, ny)) * 0.78
			publishLive(x: smoothGyroX, y: smoothGyroY, active: true)

			guard !isRightStickTouched else { return }
			let ix = Int16(max(-32767, min(32767, Int(round(smoothGyroX * 32767.0)))))
			let iy = Int16(max(-32767, min(32767, Int(round(smoothGyroY * 32767.0)))))
			CParsec.sendGameControllerAxisMessage(controllerId: controllerId, GAMEPAD_AXIS_RX, ix)
			CParsec.sendGameControllerAxisMessage(controllerId: controllerId, GAMEPAD_AXIS_RY, iy)
			gyroWasSendingRightStick = true

		case .mouse:
			let rate = motion.rotationRate
			var rawX: Double
			var rawY: Double
			if orientation == .portrait || orientation == .portraitUpsideDown {
				rawX = -rate.y
				rawY = -rate.x
			} else {
				rawX = -sign * (rate.x * 0.85 + rate.z * 0.35)
				rawY = sign * rate.y
			}
			if abs(rawX) < config.deadzone { rawX = 0 }
			if abs(rawY) < config.deadzone { rawY = 0 }
			if config.invertX { rawX = -rawX }
			if config.invertY { rawY = -rawY }

			publishLive(x: max(-1, min(1, rawX * 0.5)), y: max(-1, min(1, rawY * 0.5)), active: true)

			let sniperMult = store.activeSensitivityMultiplier
			mouseAccumX += rawX * config.sensitivityX * sniperMult * 26.0
			mouseAccumY += rawY * config.sensitivityY * sniperMult * 26.0
			let dx = Int32(mouseAccumX.rounded(.towardZero))
			let dy = Int32(mouseAccumY.rounded(.towardZero))
			mouseAccumX -= Double(dx)
			mouseAccumY -= Double(dy)
			if dx != 0 || dy != 0 {
				CParsec.sendMouseDelta(dx, dy)
			}
		}
	}

	private func zeroGyroOutputsIfNeeded() {
		smoothGyroX = 0
		smoothGyroY = 0
		mouseAccumX = 0
		mouseAccumY = 0
		guard ParsecBackgroundManager.shared.hasActiveConnection else {
			gyroWasSendingRightStick = false
			gyroWasSendingLeftStick = false
			return
		}
		if gyroWasSendingRightStick {
			gyroWasSendingRightStick = false
			if !isRightStickTouched {
				CParsec.sendGameControllerAxisMessage(controllerId: controllerId, GAMEPAD_AXIS_RX, 0)
				CParsec.sendGameControllerAxisMessage(controllerId: controllerId, GAMEPAD_AXIS_RY, 0)
			}
		}
		if gyroWasSendingLeftStick {
			gyroWasSendingLeftStick = false
			if !isLeftStickTouched {
				CParsec.sendGameControllerAxisMessage(controllerId: controllerId, GAMEPAD_AXIS_LX, 0)
			}
		}
	}
}
