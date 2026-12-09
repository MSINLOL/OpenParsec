import Foundation
import UIKit
import CoreMotion
import ParsecSDK
import Combine

final class VirtualGamepadMotionManager {
	static let shared = VirtualGamepadMotionManager()

	private let motionManager = CMMotionManager()
	private let store = VirtualGamepadStore.shared
	private var cancellables = Set<AnyCancellable>()

	var onShakeDetected: (() -> Void)?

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

	// Shake filter state (2 peaks within window = intentional shake, ignores casual bumps)
	private var lastSpikeTime: CFTimeInterval = 0
	private var spikeCount: Int = 0
	private var lastShakeFireTime: CFTimeInterval = 0

	// Smoothed gyro output
	private var smoothGyroX: Double = 0
	private var smoothGyroY: Double = 0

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

	// MARK: - Gyro Engine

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

	private func processGyro(_ motion: CMDeviceMotion, config: VirtualGyroConfig) {
		guard ParsecBackgroundManager.shared.hasActiveConnection, isGyroGateOpen(config.activation) else {
			zeroGyroOutputsIfNeeded()
			return
		}

		let orientation = currentInterfaceOrientation()
		let sign: Double
		switch orientation {
		case .landscapeLeft: sign = -1.0
		case .landscapeRight: sign = 1.0
		default: sign = 1.0
		}

		switch config.target {
		case .leftStickSteer:
			guard !isLeftStickTouched else { return }
			// Steering wheel tilt via gravity.y — zero gimbal lock, zero drift
			let clampedGY = max(-1.0, min(1.0, motion.gravity.y))
			let angleDeg = (-sign * asin(clampedGY)) * 180.0 / .pi
			let maxAngle = max(12.0, min(75.0, config.maxSteerAngleDegrees))
			var norm = max(-1.0, min(1.0, angleDeg / maxAngle))
			if abs(norm) < config.deadzone {
				norm = 0
			} else {
				let s: Double = norm >= 0 ? 1.0 : -1.0
				norm = s * ((abs(norm) - config.deadzone) / max(0.01, 1.0 - config.deadzone))
			}
			if config.invertX { norm = -norm }
			smoothGyroX = smoothGyroX * 0.35 + norm * 0.65
			let ix = Int16(max(-32767, min(32767, Int(round(smoothGyroX * 32767.0)))))
			CParsec.sendGameControllerAxisMessage(controllerId: controllerId, GAMEPAD_AXIS_LX, ix)
			gyroWasSendingLeftStick = true

		case .rightStick:
			guard !isRightStickTouched else { return }
			let rate = motion.rotationRate
			var rawX: Double
			var rawY: Double
			if orientation == .portrait || orientation == .portraitUpsideDown {
				rawX = -rate.y
				rawY = -rate.x
			} else {
				rawX = -sign * rate.x
				rawY = sign * rate.y
			}

			if abs(rawX) < config.deadzone { rawX = 0 }
			if abs(rawY) < config.deadzone { rawY = 0 }
			if config.invertX { rawX = -rawX }
			if config.invertY { rawY = -rawY }

			let nx = max(-1.0, min(1.0, rawX * config.sensitivityX * 0.38))
			let ny = max(-1.0, min(1.0, rawY * config.sensitivityY * 0.38))
			smoothGyroX = smoothGyroX * 0.3 + nx * 0.7
			smoothGyroY = smoothGyroY * 0.3 + ny * 0.7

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
				rawX = -sign * rate.x
				rawY = sign * rate.y
			}
			if abs(rawX) < config.deadzone { rawX = 0 }
			if abs(rawY) < config.deadzone { rawY = 0 }
			if config.invertX { rawX = -rawX }
			if config.invertY { rawY = -rawY }

			let dx = Int32(round(rawX * config.sensitivityX * 12.0))
			let dy = Int32(round(rawY * config.sensitivityY * 12.0))
			if dx != 0 || dy != 0 {
				CParsec.sendMouseDelta(dx, dy)
			}
		}
	}

	private func zeroGyroOutputsIfNeeded() {
		smoothGyroX = 0
		smoothGyroY = 0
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
