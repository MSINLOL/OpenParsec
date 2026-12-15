import Foundation
import UIKit
import ParsecSDK
import QuartzCore
import GameController
import os

protocol ParsecPlayground {
	init(viewController: UIViewController, updateImage: @escaping () -> Void)
	var renderView: UIView { get }
	func viewDidLoad()
	func cleanUp()
	func updateSize(width: CGFloat, height: CGFloat)
}

class ParsecViewController: UIViewController, UIScrollViewDelegate, ParsecTouchInputDelegate {
	var glkView: ParsecPlayground!
	var gamePadController: GamepadController!
	var touchController: TouchController!
	var u: UIImageView?
	var lastImg: CGImage?
    var lastMouseX: Int32 = -1
    var lastMouseY: Int32 = -1
    var lastCursorHidden: Bool = false
	var zoomEnabled = false
	var appliedRenderScale: CGFloat = 0       // last contentScaleFactor applied (avoids redundant reallocations)
	let maxRenderScale: CGFloat = 6.0         // cap on drawable density
	var clickHoldActive = false        // left button held via long-press or tap-then-drag
	var tapDragCandidate = false
	var tapDragActive = false
	var suppressSingleFingerTap = false
	var lastTapTime: CFTimeInterval?
	var lastTapScreen: CGPoint = .zero
	let tapDragInterval: CFTimeInterval = 0.3
	let tapDragRadius: CGFloat = 44.0
	// Flick-to-glide momentum (cursor glide can be disabled in Settings).
	var momentumLink: CADisplayLink?
	var cursorMomentumActive = false
	var scrollMomentumActive = false
	var edgeScrollActive = false
	var edgeScrollPoint: CGPoint = .zero
	var edgeScrollLastTick: CFTimeInterval = 0
	let edgeScrollMargin: CGFloat = 44.0
	let edgeScrollMaxSpeed: CGFloat = 900.0
	var cursorVelocity: CGPoint = .zero     // content points / sec
	var scrollVelocity: Float = 0.0         // wheel units / sec
	var lastCursorMoveTime: CFTimeInterval = 0
	var lastScrollMoveTime: CFTimeInterval = 0
	let flingMinSpeed: CGFloat = 80.0       // min release speed (content pts/sec) to start a cursor glide
	let cursorStopSpeed: CGFloat = 40.0     // end the glide below this speed (lower = gentler, less abrupt)
	let cursorDecayPerSec: Double = 0.08    // fraction of speed left after 1s (bigger = longer glide)
	let scrollStartSpeed: Float = 800.0     // min release speed (wheel units/sec) to start a scroll glide
	let scrollStopSpeed: Float = 200.0
	let scrollDecayPerSec: Double = 0.004
	// A left click fires only if the finger barely moved (else it's a cursor nudge).
	var cursorDidMoveThisTouch = false
	var singleTouchStartScreen: CGPoint = .zero
	let tapMoveSlop: CGFloat = 4.0          // finger movement (pts) above which a touch is a drag, not a tap
	let staleTouchThreshold: TimeInterval = 1.5   // a touch idle this long vs an actively-moving one is a ghost
	let staleMoveSlop: CGFloat = 24.0        // the moving finger must travel this far before a ghost is swept
	var twoFingerDidMove = false            // true once a 2-finger gesture became a pinch/scroll (suppresses right-click)

	var mouseSensitivity: Float { Float(SettingsHandler.mouseSensitivity) }
	// Two-finger scroll-wheel accumulation, kept separate from cursor movement.
	var lastScrollTranslation: CGPoint = .zero
	var accumulatedScrollY: Float = 0.0
	var scrollWheelSpeed: Float { Float(SettingsHandler.scrollSensitivity) * 2.3 }

	// Input-driven cursor + viewport state (manual touch handling via TouchOverlayView).
	var touchOverlay: TouchOverlayView!
	var virtualGamepadOverlay: VirtualGamepadOverlayView!
	var cursorContentPos: CGPoint = .zero
	var isDragging = false
	var twoFingerResidual = false       // leftover finger after a 2-finger gesture; inert until full lift
	var activeTouches: [UITouch] = []   // ordered; first two drive pinch / scroll
	var touchOrigins: [UITouch: CGPoint] = [:]   // begin location per touch, for ghost-sweep movement test

	enum TwoFingerMode { case undecided, zoom, scroll }
	var twoFingerMode: TwoFingerMode = .undecided
	var isPinchingZoom = false
	var lastPinchEndTime: CFTimeInterval = 0
	var startPinchDistance: CGFloat = 0
	var lastPinchDistance: CGFloat = 0
	var startTwoFingerMidpoint: CGPoint = .zero
	var lastTwoFingerMidpoint: CGPoint = .zero

	var keyboardAccessoriesView: UIView?
	var keyboardHeight: CGFloat = 0.0
	var keyboardVisible: Bool = false
	var pinnedToKeyboard = false
	var onKeyboardCoversPicture: (() -> Void)?
	private var panHandle: UIImageView?
	private var keyScrollView: UIScrollView?
	private var keyBarDone: UIButton?
	private var keyModeButton: UIButton?
	private var keyPasteButton: UIButton?
	private var panStartOffset: CGPoint = .zero
	private var keyboardCoversPicture: Bool { keyboardHeight > 0 && !pinnedToKeyboard }
	var onKeyboardVisibilityChanged: ((Bool) -> Void)?
	var onRequestDictationBar: (() -> Void)?
	var onThreeFingerTap: (() -> Void)?
	var onMenuEdgeSwipe: (() -> Void)?
	var onTopEdgeSwipe: (() -> Void)?
	var menuEdgeSwipe: UIScreenEdgePanGestureRecognizer?
	var menuEdgeSwipeRight: UIScreenEdgePanGestureRecognizer?
	var topEdgeSwipe: UIScreenEdgePanGestureRecognizer?
	var twoFingerDoubleTapRecognizer: UITapGestureRecognizer?
	var scrollView: UIScrollView!
	var contentView: UIView!
	var lastLaidOutWidth: CGFloat = 0
	var lastLaidOutHeight: CGFloat = 0
	var lastDisplayScale: CGFloat = 0
	var displayScale: CGFloat { max(1, view.window?.screen.nativeScale ?? view.traitCollection.displayScale) }

	override var prefersPointerLocked: Bool {
		return true
	}

	var onPointerNotCaptured: (() -> Void)?
	private var pointerHintShown = false

	override var prefersHomeIndicatorAutoHidden: Bool {
		return true
	}

	init() {
		super.init(nibName: nil, bundle: nil)

		let update: () -> Void = { [weak self] in self?.updateImage() }
		let metal = SettingsHandler.renderer == .metal ? ParsecMetalViewController(viewController: self, updateImage: update) : nil
		if let metal = metal, metal.metalRenderer != nil {
			self.glkView = metal
			CParsec.runningRenderer = .metal
			appNote("[renderer] metal")
		} else {
			CParsec.runningRenderer = .opengl
			appNote("[renderer] opengl")
			if metal != nil {
				os_log("%{public}@", log: sdkLog, type: .error, "metal could not start, using opengl")
			}
			self.glkView = ParsecGLKViewController(viewController: self, updateImage: update)
		}

		self.gamePadController = GamepadController()
		self.touchController = TouchController()
	}

	required init?(coder: NSCoder) {
		fatalError("init(coder:) has not been implemented")
	}

	func computeRenderScale() -> CGFloat {
		let nativeScale = displayScale
		guard scrollView.zoomScale > 1.01 else { return nativeScale }
		let vw = glkView.renderView.bounds.width
		let vh = glkView.renderView.bounds.height
		let sw = CGFloat(CParsec.hostWidth)
		let sh = CGFloat(CParsec.hostHeight)
		guard vw > 0, vh > 0, sw > 0, sh > 0 else { return nativeScale }
		// Match the drawable to the source so zoom stays crisp without rendering wasted pixels.
		let needed = max(sw / vw, sh / vh)
		return min(maxRenderScale, max(nativeScale, needed))
	}

	func updateRenderScale() {
		let target = computeRenderScale()
		if abs(target - appliedRenderScale) > 0.01 {
			appliedRenderScale = target
			DispatchQueue.main.async { [weak self] in
				self?.glkView.renderView.contentScaleFactor = target
			}
		}
	}

	func updateImage() {
		updateRenderScale()
        // Optimization: Snap current valus
        let currentMouseX = CParsec.mouseInfo.mouseX
        let currentMouseY = CParsec.mouseInfo.mouseY
        let currentHidden = CParsec.mouseInfo.cursorHidden
        let currentImg = CParsec.mouseInfo.cursorImg

        // Skip if nothing changed
        if currentMouseX == lastMouseX &&
           currentMouseY == lastMouseY &&
           currentHidden == lastCursorHidden &&
           currentImg == lastImg {
            return
        }

        lastMouseX = currentMouseX
        lastMouseY = currentMouseY
        lastCursorHidden = currentHidden

		if currentImg != nil && !currentHidden {
			u?.isHidden = false
			if lastImg != currentImg {
				u!.image = UIImage(cgImage: currentImg!)
				lastImg = currentImg!
			}

			// While dragging or pinching, the touch handler owns the cursor position and viewport (smooth,
			// input-driven). Never snap the viewport from host cursor echoes during or right after a pinch!
			let pinchRecent = isPinchingZoom || activeTouches.count >= 2 || (CACurrentMediaTime() - lastPinchEndTime < 0.45)
			if !isDragging && !clickHoldActive && !cursorMomentumActive && !pinchRecent {
				let fingerSet = SettingsHandler.cursorMode == .direct
					&& abs(cursorContentPos.x - CGFloat(currentMouseX)) < 1
					&& abs(cursorContentPos.y - CGFloat(currentMouseY)) < 1
				cursorContentPos = CGPoint(x: CGFloat(currentMouseX), y: CGFloat(currentMouseY))
				positionCursorOverlay()
				if scrollView.zoomScale > 1.0 {
					if !fingerSet {
						centerViewportOnCursorPos()
						positionCursorOverlay()
					}
				} else {
					// Not zoomed: keep the cursor above the on-screen keyboard.
					keepCursorAboveKeyboard()
				}
			}
		} else {
			u?.isHidden = true
		}
	}

	func applyFrameRate() {
		let fps = ConnectionOptimizer.shared.recommendedFPS()
		let effectiveFps = fps > 0 ? fps : UIScreen.main.maximumFramesPerSecond
		(glkView as? ParsecMetalViewController)?.metalView.preferredFramesPerSecond = effectiveFps
		(glkView as? ParsecGLKViewController)?.glkViewController.preferredFramesPerSecond = effectiveFps
	}

	override func viewDidLoad() {
		// ScrollView Setup
		scrollView = UIScrollView(frame: view.bounds)
		scrollView.delegate = self
		scrollView.minimumZoomScale = 1.0
		scrollView.maximumZoomScale = 5.0
		scrollView.autoresizingMask = [.flexibleWidth, .flexibleHeight]
		// The scroll view is a programmatically-driven zoom/pan container only. Every touch is
		// owned by touchOverlay (created below); the scroll view's own gestures are disabled so
		// they can never race with or swallow our cursor / pinch / scroll handling.
		scrollView.panGestureRecognizer.isEnabled = false
		scrollView.pinchGestureRecognizer?.isEnabled = false
		scrollView.isScrollEnabled = false
		scrollView.bouncesZoom = false
		view.addSubview(scrollView)

        // ContentView
		contentView = UIView(frame: view.bounds)
		scrollView.addSubview(contentView)
		scrollView.contentSize = view.bounds.size

        // Initialize GLKView
		glkView.viewDidLoad()

		// Move GLKView to ContentView
		// glkView.viewDidLoad() adds the view to 'view', we need to move it.
		glkView.renderView.removeFromSuperview()
		contentView.addSubview(glkView.renderView)

		if #available(iOS 15.0, *) {
			if SettingsHandler.enablePiP {
				if let parsecGLK = glkView as? ParsecGLKViewController, let eaglContext = parsecGLK.eaglContext {
					PictureInPictureManager.shared.setup(sourceView: view, glContext: eaglContext)
				} else if glkView is ParsecMetalViewController {
					PictureInPictureManager.shared.setup(sourceView: view, glContext: nil)
				}
			}
		}

		touchController.viewDidLoad()
		gamePadController.viewDidLoad()

		// Touch overlay: a transparent sibling ON TOP of the scroll view (and above the gamepad /
		// touch controllers) that captures every raw touch and routes it deterministically
		// (1 finger = cursor, 2 fingers = pinch / scroll). Added before the cursor image and the
		// keyboard toolbar so those stay on top of it.
		touchOverlay = TouchOverlayView(frame: view.bounds)
		touchOverlay.backgroundColor = .clear
		touchOverlay.isMultipleTouchEnabled = true
		touchOverlay.autoresizingMask = [.flexibleWidth, .flexibleHeight]
		touchOverlay.inputDelegate = self
		view.addSubview(touchOverlay)

		// Virtual on-screen gamepad overlay sits above touchOverlay; empty areas pass through to touchOverlay.
		virtualGamepadOverlay = VirtualGamepadOverlayView(frame: view.bounds)
		view.addSubview(virtualGamepadOverlay)

		// Cursor is a screen-space overlay ON TOP of everything (not inside the scroll view), so the
		// zoom transform never scales it - keeping it crisp and a constant on-screen size.
		u = UIImageView(frame: CGRect(x: 0, y: 0, width: 100, height: 100))
		u!.isUserInteractionEnabled = false
		view.addSubview(u!)

		setNeedsUpdateOfPrefersPointerLocked()

		let pointerInteraction = UIPointerInteraction(delegate: self)
		view.addInteraction(pointerInteraction)

		view.isMultipleTouchEnabled = true
		view.isUserInteractionEnabled = true

		// All gestures (cursor, pinch-zoom, two-finger scroll) are handled in the
		// ParsecTouchInputDelegate methods below, driven by touchOverlay's raw touches.

		// Add tap gesture recognizer for single-finger touch
		let singleFingerTapGestureRecognizer = UITapGestureRecognizer(target: self, action: #selector(handleSingleFingerTap(_:)))
		singleFingerTapGestureRecognizer.numberOfTouchesRequired = 1
		singleFingerTapGestureRecognizer.allowedTouchTypes = [0, 2]
		// Let the overlay see the real touch end so no phantom finger lingers.
		singleFingerTapGestureRecognizer.cancelsTouchesInView = false
		singleFingerTapGestureRecognizer.delaysTouchesEnded = false
		singleFingerTapGestureRecognizer.delegate = self
		view.addGestureRecognizer(singleFingerTapGestureRecognizer)

		// Add tap gesture recognizer for two-finger touch (Right Click)
		let twoFingerTapGestureRecognizer = UITapGestureRecognizer(target: self, action: #selector(handleTwoFingerTap(_:)))
		twoFingerTapGestureRecognizer.numberOfTouchesRequired = 2
		twoFingerTapGestureRecognizer.allowedTouchTypes = [0]
		twoFingerTapGestureRecognizer.cancelsTouchesInView = false
		twoFingerTapGestureRecognizer.delaysTouchesEnded = false
		twoFingerTapGestureRecognizer.delegate = self
		view.addGestureRecognizer(twoFingerTapGestureRecognizer)

		// Add two-finger double-tap gesture recognizer for instant Quick Zoom
		let twoFingerDoubleTap = UITapGestureRecognizer(target: self, action: #selector(handleTwoFingerDoubleTap(_:)))
		twoFingerDoubleTap.numberOfTouchesRequired = 2
		twoFingerDoubleTap.numberOfTapsRequired = 2
		twoFingerDoubleTap.allowedTouchTypes = [0]
		twoFingerDoubleTap.cancelsTouchesInView = false
		twoFingerDoubleTap.delaysTouchesEnded = false
		twoFingerDoubleTap.delegate = self
		view.addGestureRecognizer(twoFingerDoubleTap)
		twoFingerTapGestureRecognizer.require(toFail: twoFingerDoubleTap)
		twoFingerDoubleTapRecognizer = twoFingerDoubleTap
		//		view.frame = CGRect(x: 0, y: 0, width: UIScreen.main.bounds.width, height: UIScreen.main.bounds.height)
		//		view.backgroundColor = UIColor(red: 0x66, green: 0xcc, blue: 0xff, alpha: 1.0)

		let threeFingerTapGestureRecognizer = UITapGestureRecognizer(target: self, action: #selector(handleThreeFinderTap(_:)))
		threeFingerTapGestureRecognizer.numberOfTouchesRequired = 3
		threeFingerTapGestureRecognizer.allowedTouchTypes = [0]
		threeFingerTapGestureRecognizer.cancelsTouchesInView = false
		threeFingerTapGestureRecognizer.delaysTouchesEnded = false
		threeFingerTapGestureRecognizer.delegate = self
		view.addGestureRecognizer(threeFingerTapGestureRecognizer)

		let longPressGestureRecognizer = UILongPressGestureRecognizer(target: self, action: #selector(handleLongPress(_:)))
		longPressGestureRecognizer.numberOfTouchesRequired = 1
		longPressGestureRecognizer.allowedTouchTypes = [0, 2]
		longPressGestureRecognizer.allowableMovement = 40
		// Don't cancel the overlay's touch, so the click-hold button can be released on lift.
		longPressGestureRecognizer.cancelsTouchesInView = false
		longPressGestureRecognizer.delegate = self
		view.addGestureRecognizer(longPressGestureRecognizer)

		menuEdgeSwipe = addMenuEdgeSwipe(.left)
		menuEdgeSwipeRight = addMenuEdgeSwipe(.right)
		let topSwipe = UIScreenEdgePanGestureRecognizer(target: self, action: #selector(handleTopEdgeSwipe(_:)))
		topSwipe.edges = .top
		topSwipe.maximumNumberOfTouches = 1
		topSwipe.allowedTouchTypes = [0]
		topSwipe.isEnabled = VirtualGamepadStore.shared.globalSettings.topEdgeSwipeForHUD
		view.addGestureRecognizer(topSwipe)
		topEdgeSwipe = topSwipe

		NotificationCenter.default.addObserver(
			self,
			selector: #selector(keyboardWillShow),
			name: UIResponder.keyboardWillShowNotification,
			object: nil
		)
		NotificationCenter.default.addObserver(
			self,
			selector: #selector(inputWasReleased),
			name: NSNotification.Name("ParsecInputReleased"),
			object: nil
		)

		NotificationCenter.default.addObserver(
			self,
			selector: #selector(keyboardWillHide),
			name: UIResponder.keyboardWillHideNotification,
			object: nil
		)

		// Backgrounding / Control Center / system alerts can orphan touches; flush on resign.
		NotificationCenter.default.addObserver(
			self,
			selector: #selector(appWillResignActive),
			name: UIApplication.willResignActiveNotification,
			object: nil
		)

	}

	override func viewWillTransition(to size: CGSize, with coordinator: UIViewControllerTransitionCoordinator) {
		super.viewWillTransition(to: size, with: coordinator)
		coordinator.animate(alongsideTransition: { [weak self] _ in
			self?.view.setNeedsLayout()
		}, completion: { [weak self] _ in
			self?.view.setNeedsLayout()
		})
	}

	override func viewDidLayoutSubviews() {
		super.viewDidLayoutSubviews()
		guard scrollView != nil else { return }
		let size = view.bounds.size
		let scale = displayScale
		guard size.width > 0, size.height > 0,
			size.width != lastLaidOutWidth || size.height != lastLaidOutHeight || scale != lastDisplayScale else { return }
		// Folding and window resizing can change the viewport while it is zoomed.
		// Release input and reset the old transform before fitting the new bounds.
		flushAllTouches()
		scrollView.setZoomScale(1, animated: false)
		scrollView.contentOffset = .zero
		lastLaidOutWidth = size.width
		lastLaidOutHeight = size.height
		lastDisplayScale = scale
		glkView.updateSize(width: size.width, height: size.height)
		contentView.frame = CGRect(origin: .zero, size: size)
		scrollView.contentSize = size
		updateRenderScale()
		CParsec.setFrame(size.width, size.height, scale)
		virtualGamepadOverlay?.frame = CGRect(origin: .zero, size: size)
		virtualGamepadOverlay?.setNeedsDisplay()
		positionCursorOverlay()
		clearToolbarModifiers(sendToHost: true)
		keyboardAccessoriesView = nil
		if keyboardVisible { reloadInputViews() }
	}

	override func viewDidAppear(_ animated: Bool) {
		super.viewDidAppear(animated)
		UIApplication.shared.isIdleTimerDisabled = true
		if let parent = parent {
			parent.setChildForHomeIndicatorAutoHidden(self)
			parent.setChildViewControllerForPointerLock(self)
		}
		NotificationCenter.default.addObserver(self, selector: #selector(pointerLockMayChange), name: UIPointerLockState.didChangeNotification, object: nil)
		NotificationCenter.default.addObserver(self, selector: #selector(pointerLockMayChange), name: .GCMouseDidConnect, object: nil)
		pointerLockMayChange()
		if keyboardVisible {
			becomeFirstResponder()
		}
		// (Pinch-to-zoom is driven manually via touchOverlay; the scroll view's pinch stays off.)
		if SettingsHandler.clipboardSync {
			ClipboardSync.shared.start()
		}
		VirtualGamepadMotionManager.shared.startSession()
	}

	override func viewWillDisappear(_ animated: Bool) {
		super.viewWillDisappear(animated)
		SmartTextDispatcher.reset()
		metalRenderer?.setMagnifier(layer: nil, uvRect: nil)
		VirtualGamepadMotionManager.shared.stopSession()
		UIApplication.shared.isIdleTimerDisabled = false
		flushAllTouches()
		ClipboardSync.shared.stop()
		if let parent = parent {
			parent.setChildForHomeIndicatorAutoHidden(nil)
			parent.setChildViewControllerForPointerLock(nil)
		}
		NotificationCenter.default.removeObserver(self, name: UIResponder.keyboardWillShowNotification, object: nil)
		NotificationCenter.default.removeObserver(self, name: UIResponder.keyboardWillHideNotification, object: nil)
		NotificationCenter.default.removeObserver(self, name: UIApplication.willResignActiveNotification, object: nil)
		NotificationCenter.default.removeObserver(self, name: UIPointerLockState.didChangeNotification, object: nil)
		NotificationCenter.default.removeObserver(self, name: .GCMouseDidConnect, object: nil)
	}
	
	
	private var repeatTimer: Timer?
	private var repeatKeyCode: Int = -1
	private var optCmdRemapActive = false
	private var altKeyHeld = false

	override func pressesBegan(_ presses: Set<UIPress>, with event: UIPressesEvent?) {
		for press in presses {
			guard let key = press.key else { continue }

			if key.keyCode == .keyboardLeftAlt || key.keyCode == .keyboardRightAlt {
				altKeyHeld = true
			}

			if SettingsHandler.optionAsCommand && !isModifierKey(key.keyCode) && (altKeyHeld || key.modifierFlags.contains(.alternate)) {
				if !optCmdRemapActive {
					CParsec.sendKeyboardMessage(keyCode: 226, pressed: false)
					CParsec.sendKeyboardMessage(keyCode: 230, pressed: false)
					CParsec.sendKeyboardMessage(keyCode: 227, pressed: true)
					optCmdRemapActive = true
				}
				let code = KeyCodeTranslators.uiKeyCodeToInt(key: key.keyCode)
				CParsec.sendKeyboardMessage(keyCode: UInt32(code), pressed: true)
				startKeyRepeat(keyCode: code)
				continue
			}

			CParsec.sendKeyboardMessage(event:KeyBoardKeyEvent(input: press.key, isPressBegin: true))

			if !isModifierKey(key.keyCode) {
				startKeyRepeat(keyCode: KeyCodeTranslators.uiKeyCodeToInt(key: key.keyCode))
			}
		}
	}

	override func pressesEnded(_ presses: Set<UIPress>, with event: UIPressesEvent?) {
		for press in presses {
			guard let key = press.key else { continue }

			if optCmdRemapActive {
				if key.keyCode == .keyboardLeftAlt || key.keyCode == .keyboardRightAlt {
					altKeyHeld = false
					CParsec.sendKeyboardMessage(keyCode: 227, pressed: false)
					optCmdRemapActive = false
					continue
				}
				if !isModifierKey(key.keyCode) {
					let code = KeyCodeTranslators.uiKeyCodeToInt(key: key.keyCode)
					CParsec.sendKeyboardMessage(keyCode: UInt32(code), pressed: false)
					if code == repeatKeyCode { stopKeyRepeat() }
					continue
				}
			}

			if key.keyCode == .keyboardLeftAlt || key.keyCode == .keyboardRightAlt {
				altKeyHeld = false
			}

			CParsec.sendKeyboardMessage(event:KeyBoardKeyEvent(input: press.key, isPressBegin: false))

			let code = KeyCodeTranslators.uiKeyCodeToInt(key: key.keyCode)
			if code == repeatKeyCode {
				stopKeyRepeat()
			}
		}
	}

	override func pressesCancelled(_ presses: Set<UIPress>, with event: UIPressesEvent?) {
		// iOS sends this instead of pressesEnded when a press is interrupted (e.g. backgrounding
		// mid-hold) — without cleanup the host keeps keys held (stuck paste, stuck modifier).
		CParsec.sendReleaseMessage()
		resetKeyState()
	}

	private func startKeyRepeat(keyCode: Int) {
		stopKeyRepeat()
		repeatKeyCode = keyCode

		repeatTimer = Timer.scheduledTimer(withTimeInterval: 0.4, repeats: false) { [weak self] _ in
			MainActor.assumeIsolated {
				guard let self = self else { return }
				self.repeatTimer = Timer.scheduledTimer(withTimeInterval: 0.033, repeats: true) { [weak self] _ in
					MainActor.assumeIsolated {
						guard let self = self else { return }
						CParsec.sendKeyboardMessage(keyCode: UInt32(self.repeatKeyCode), pressed: false)
						CParsec.sendKeyboardMessage(keyCode: UInt32(self.repeatKeyCode), pressed: true)
					}
				}
			}
		}
	}

	private func stopKeyRepeat() {
		repeatTimer?.invalidate()
		repeatTimer = nil
		repeatKeyCode = -1
	}

	func resetKeyState() {
		stopKeyRepeat()
		optCmdRemapActive = false
		altKeyHeld = false
		WorkModeStore.shared.releaseAllHeldInputs()
	}

	private func isModifierKey(_ keyCode: UIKeyboardHIDUsage) -> Bool {
		switch keyCode {
		case .keyboardLeftControl, .keyboardLeftShift, .keyboardLeftAlt, .keyboardLeftGUI,
			 .keyboardRightControl, .keyboardRightShift, .keyboardRightAlt, .keyboardRightGUI,
			 .keyboardCapsLock:
			return true
		default:
			return false
		}
	}

	@objc func keyboardWillShow(notification: NSNotification) {
		if let keyboardFrame = (notification.userInfo?[UIResponder.keyboardFrameEndUserInfoKey] as? NSValue)?.cgRectValue {
			let keyboardFrameInView = view.convert(keyboardFrame, from: (view.window?.screen ?? UIScreen.main).coordinateSpace)
			let scrollFrameInView = scrollView.convert(scrollView.bounds, to: view)
			let intersection = scrollFrameInView.intersection(keyboardFrameInView)
			let coversBottomEdge = !intersection.isNull && intersection.maxY >= scrollFrameInView.maxY - 1
			let height = coversBottomEdge ? intersection.height : 0
			keyboardHeight = height
            keyboardVisible = true

            // Allow scrolling past current bottom to see hidden content
            scrollView.contentInset.bottom = height

			if scrollView.zoomScale <= 1.0, let shift = pictureShiftAboveKeyboard(height - accessoryClearBand) {
				pinnedToKeyboard = true
				updatePanHandle()
				scrollView.contentInset.top = max(0, -shift)
				scrollView.setContentOffset(CGPoint(x: scrollView.contentOffset.x, y: shift), animated: true)
				onKeyboardVisibilityChanged?(true)
				return
			}
			var baseY = scrollView.contentOffset.y
			if pinnedToKeyboard {
				pinnedToKeyboard = false
				scrollView.contentInset.top = 0
				baseY = 0
			}
			updatePanHandle()
			if height > 0 && SettingsHandler.cursorMode == .direct {
				onKeyboardCoversPicture?()
			}
			if SettingsHandler.cursorMode == .direct {
				let bottomY = max(0, scrollView.contentSize.height - scrollView.bounds.height + height)
				scrollView.setContentOffset(CGPoint(x: scrollView.contentOffset.x, y: bottomY), animated: true)
				onKeyboardVisibilityChanged?(true)
				return
			}

            // Automatic scroll up only if mouse is in the bottom half of the screen
            let mouseY = CGFloat(CParsec.mouseInfo.mouseY)
            let screenMidY = view.bounds.height / 2.1

            if mouseY > screenMidY {
                 let maxOffsetY = max(0, scrollView.contentSize.height - scrollView.bounds.height + height)
                 let newOffsetY = min(maxOffsetY, baseY + height / 1.25)

                 scrollView.setContentOffset(CGPoint(x: scrollView.contentOffset.x, y: newOffsetY), animated: true)

            } else if baseY != scrollView.contentOffset.y {
				scrollView.setContentOffset(CGPoint(x: scrollView.contentOffset.x, y: baseY), animated: true)
			}
		}
		onKeyboardVisibilityChanged?(true)
	}

	var accessoryClearBand: CGFloat {
		keyboardAccessoriesView?.subviews.first?.frame.minY ?? 0
	}

	func pictureShiftAboveKeyboard(_ keyboard: CGFloat) -> CGFloat? {
		let w = view.bounds.width, h = view.bounds.height
		guard keyboard > 0, CParsec.hostWidth > 0, CParsec.hostHeight > 0 else { return nil }
		let picture = min(h, w * CGFloat(CParsec.hostHeight / CParsec.hostWidth))
		guard picture <= h - keyboard else { return nil }
		return keyboard - (h - picture) / 2
	}

	func updatePanHandle() {
		setPanHandleVisible(keyboardCoversPicture && SettingsHandler.cursorMode == .direct)
	}

	func setPanHandleVisible(_ visible: Bool) {
		guard let handle = panHandle else { return }
		handle.isHidden = !visible
		setPanHandleAxes()
		layoutKeyBar()
	}

	func setPanHandleAxes() {
		guard let handle = panHandle, !handle.isHidden else { return }
		let zoomed = scrollView.zoomScale > 1.01
		let label = zoomed ? "Move screen in any direction" : "Move screen up or down"
		guard handle.accessibilityLabel != label else { return }
		handle.image = UIImage(systemName: zoomed ? "arrow.up.and.down.and.arrow.left.and.right" : "arrow.up.and.down")
		handle.accessibilityLabel = label
	}

	func layoutKeyBar() {
		guard let handle = panHandle, let keys = keyScrollView, let bar = keys.superview else { return }
		let inset = bar.safeAreaInsets
		handle.frame.origin.x = 4 + inset.left
		let left = (handle.isHidden ? 8 : 48) + inset.left
		keys.frame = CGRect(x: left, y: 0, width: bar.bounds.width - 72 - left - inset.right, height: 44)
		keyBarDone?.frame.origin.x = bar.bounds.width - 70 - inset.right
	}

	@objc func handlePanHandle(_ gesture: UIPanGestureRecognizer) {
		if gesture.state == .began {
			panStartOffset = scrollView.contentOffset
		}
		let t = gesture.translation(in: view)
		let maxX = max(0, scrollView.contentSize.width - scrollView.bounds.width)
		let maxY = max(0, scrollView.contentSize.height - scrollView.bounds.height + scrollView.contentInset.bottom)
		let x = min(max(0, panStartOffset.x - t.x), maxX)
		let y = min(max(-scrollView.contentInset.top, panStartOffset.y - t.y), maxY)
		scrollView.setContentOffset(CGPoint(x: x, y: y), animated: false)
		positionCursorOverlay()
	}

	@objc func handlePanHandleDoubleTap(_ gesture: UITapGestureRecognizer) {
		let maxY = max(0, scrollView.contentSize.height - scrollView.bounds.height + scrollView.contentInset.bottom)
		let y: CGFloat = scrollView.contentOffset.y < maxY / 2 ? maxY : 0
		scrollView.setContentOffset(CGPoint(x: scrollView.contentOffset.x, y: y), animated: true)
	}

	@objc func keyboardWillHide(notification: NSNotification) {
		let shownHeight = keyboardHeight
		keyboardHeight = 0.0
        keyboardVisible = false
		setPanHandleVisible(false)
		if pinnedToKeyboard {
			pinnedToKeyboard = false
			scrollView.contentInset = .zero
			scrollView.setContentOffset(CGPoint(x: scrollView.contentOffset.x, y: 0), animated: true)
			onKeyboardVisibilityChanged?(false)
			return
		}

        // Restore inset
        scrollView.contentInset.bottom = 0

        // Transform cleanup (just in case)
        view.transform = .identity

        // Automatic scroll down in landscape mode (reverse of show)
        if view.bounds.width > view.bounds.height {
             // We subtract, but clamp to 0 (or valid range)
			let newOffsetY = max(0, scrollView.contentOffset.y - shownHeight)
             // Or maybe just clamp to valid range without forcing a subtract?
             // User said "bajar la altura", implying a reverse scroll.
             scrollView.setContentOffset(CGPoint(x: scrollView.contentOffset.x, y: newOffsetY), animated: true)
        }
		onKeyboardVisibilityChanged?(false)
	}

}

extension ParsecViewController: UIGestureRecognizerDelegate {

	func gestureRecognizer(_ gestureRecognizer: UIGestureRecognizer, shouldRecognizeSimultaneouslyWith otherGestureRecognizer: UIGestureRecognizer) -> Bool {
		return true
	}

	func gestureRecognizer(_ gestureRecognizer: UIGestureRecognizer, shouldReceive touch: UITouch) -> Bool {
		if gestureRecognizer === twoFingerDoubleTapRecognizer {
			if !SettingsHandler.doubleTwoFingerTapZoom { return false }
			if VirtualGamepadStore.shared.isVisible && VirtualGamepadStore.shared.activeProfile.emptyTouchMode != .passThroughMouse {
				return false
			}
		}
		if gestureRecognizer !== menuEdgeSwipe && gestureRecognizer !== menuEdgeSwipeRight && gestureRecognizer !== topEdgeSwipe,
		   let gp = virtualGamepadOverlay, gp.shouldCaptureTouch(touch) {
			return false
		}
		return true
	}

	// the delay stops a direct mode swipe from clicking at the edge first
	private func addMenuEdgeSwipe(_ edge: UIRectEdge) -> UIScreenEdgePanGestureRecognizer {
		let edgeSwipe = UIScreenEdgePanGestureRecognizer(target: self, action: #selector(handleMenuEdgeSwipe(_:)))
		edgeSwipe.edges = edge
		edgeSwipe.maximumNumberOfTouches = 1
		edgeSwipe.allowedTouchTypes = [0]
		edgeSwipe.delaysTouchesBegan = true
		edgeSwipe.isEnabled = false
		view.addGestureRecognizer(edgeSwipe)
		return edgeSwipe
	}

	// left brings back a hidden menu button, slide over owns the right edge
	func updateMenuEdgeSwipe(menuHidden: Bool) {
		menuEdgeSwipe?.isEnabled = menuHidden || SettingsHandler.menuSwipeEdge == .left
		menuEdgeSwipeRight?.isEnabled = SettingsHandler.menuSwipeEdge == .right
		topEdgeSwipe?.isEnabled = VirtualGamepadStore.shared.globalSettings.topEdgeSwipeForHUD
	}

	@objc private func handleTopEdgeSwipe(_ gestureRecognizer: UIScreenEdgePanGestureRecognizer) {
		if gestureRecognizer.state == .began {
			flushAllTouches()
			onTopEdgeSwipe?()
		}
	}

	// switching it off mid swipe would hand the held touch to the stream
	@objc private func handleMenuEdgeSwipe(_ gestureRecognizer: UIScreenEdgePanGestureRecognizer) {
		switch gestureRecognizer.state {
		case .began:
			flushAllTouches()
			onMenuEdgeSwipe?()
		case .ended, .cancelled, .failed:
			updateMenuEdgeSwipe(menuHidden: false)
		default:
			break
		}
	}

	@objc func handlePinchGesture(_ gestureRecognizer: UIPinchGestureRecognizer) {
		// Pinch is handled by UIScrollView
	}

	// MARK: - Manual touch handling (ParsecTouchInputDelegate)
	// touchOverlay delivers raw touches here. One finger drives the mouse cursor; two fingers are
	// classified once per gesture into either pinch-zoom or host scroll-wheel (never both), so the
	// gestures never fight. No UIScrollView gesture recognizer is in the loop.

	func parsecTouchesUpdated(_ touches: Set<UITouch>, moved: Bool) {
		let oldCount = activeTouches.count
		// Rebuild from the event each time (keeping order) so a cancelled touch can't leave a stale one.
		var ordered = activeTouches.filter { touches.contains($0) }
		for t in touches where !ordered.contains(t) {
			ordered.append(t)
			touchOrigins[t] = t.location(in: view)
		}
		// Sweep a ghost (an OS-dropped lift lingering as .stationary) only while another finger actively
		// moves - a resting or just-tapped finger is never swept, so taps and held fingers stay safe.
		var sweptGhost = false
		if ordered.count >= 2 && !clickHoldActive,
		   let newest = ordered.max(by: { $0.timestamp < $1.timestamp }) {
			let origin = touchOrigins[newest] ?? newest.location(in: view)
			let here = newest.location(in: view)
			if hypot(here.x - origin.x, here.y - origin.y) > staleMoveSlop {
				let fresh = ordered.filter { newest.timestamp - $0.timestamp < staleTouchThreshold }
				if fresh.count < ordered.count { ordered = fresh; sweptGhost = true }
			}
		}
		activeTouches = ordered
		touchOrigins = touchOrigins.filter { activeTouches.contains($0.key) }
		if sweptGhost && activeTouches.count == 1 {
			// Recover the surviving finger as a live cursor instead of inert two-finger residual.
			stopMomentum()
			twoFingerResidual = false
			twoFingerMode = .undecided
			startCursor()
		} else if activeTouches.count != oldCount {
			handleTouchCountChange(old: oldCount, new: activeTouches.count)
		}
		if moved { handleActiveTouchesMoved() }
	}

	private func handleTouchCountChange(old: Int, new: Int) {
		edgeScrollActive = false
		if new > old { stopMomentum() }   // any new finger cancels an in-progress glide
		if new == 0 {
			let flingCursor = (old == 1) && isDragging && !twoFingerResidual && !clickHoldActive && !suppressSingleFingerTap
			let flingScroll = (old >= 2) && (twoFingerMode == .scroll)
			let endedZoom = (old >= 2) && (twoFingerMode == .zoom || isPinchingZoom)
			releaseClickHoldIfNeeded()   // defensive: the left button must never stay stuck down
			endCursorIfNeeded()
			isDragging = false
			twoFingerResidual = false
			twoFingerMode = .undecided
			if endedZoom { finishPinchZoom() }
			if flingCursor { startCursorMomentum() }
			if flingScroll { startScrollMomentum() }
		} else if new == 1 {
			if old >= 2 {
				// Leftover finger after a two-finger gesture: stay inert until full lift so it
				// doesn't jump the cursor.
				if twoFingerMode == .scroll { startScrollMomentum() }
				if twoFingerMode == .zoom || isPinchingZoom { finishPinchZoom() }
				twoFingerResidual = true
				twoFingerMode = .undecided
			} else if old == 0 {
				startCursor()
			}
		} else if new >= 2 {
			lastTapTime = nil
			tapDragCandidate = false
			suppressSingleFingerTap = true
			releaseClickHoldIfNeeded()   // can't keep the button held during a two-finger gesture
			if isDragging { endCursorIfNeeded(); isDragging = false }
			beginTwoFinger()
		}
	}

	private func beginClickHold() {
		guard !clickHoldActive else { return }
		stopMomentum()
		suppressSingleFingerTap = true
		lastTapTime = nil
		clickHoldActive = true
		CParsec.sendMouseClickMessage(ParsecMouseButton.init(rawValue: 1), true)
	}

	private func releaseClickHoldIfNeeded() {
		tapDragCandidate = false
		tapDragActive = false
		if clickHoldActive {
			CParsec.sendMouseClickMessage(ParsecMouseButton.init(rawValue: 1), false)
			clickHoldActive = false
		}
	}

	@objc private func appWillResignActive() { flushAllTouches() }

	// Drop all touch state and release any held button so nothing sticks when backgrounded.
	private func flushAllTouches() {
		virtualGamepadOverlay?.releaseAllInputs()
		WorkModeStore.shared.releaseAllHeldInputs()
		stopMomentum()
		releaseClickHoldIfNeeded()
		endCursorIfNeeded()
		isDragging = false
		isPinchingZoom = false
		twoFingerResidual = false
		twoFingerMode = .undecided
		activeTouches = []
		touchOrigins = [:]
		lastTapTime = nil
		suppressSingleFingerTap = true
	}

	func parsecTouchesCancelled() { flushAllTouches() }

	private func startCursor() {
		isDragging = true
		twoFingerResidual = false
		cursorDidMoveThisTouch = false
		singleTouchStartScreen = activeTouches.first?.location(in: view) ?? .zero
		suppressSingleFingerTap = false
		// Only a real preceding click arms the second touch. A second stationary tap
		// still clicks normally; movement turns it into a held-button drag.
		tapDragCandidate = SettingsHandler.tapToDrag && SettingsHandler.cursorMode == .touchpad && lastTapTime.map {
			CACurrentMediaTime() - $0 <= tapDragInterval
				&& hypot(singleTouchStartScreen.x - lastTapScreen.x,
						 singleTouchStartScreen.y - lastTapScreen.y) <= tapDragRadius
		} == true
		lastTapTime = nil
		if SettingsHandler.cursorMode == .direct {
			if let t = activeTouches.first {
				cursorContentPos = clampToContent(contentView.convert(t.location(in: view), from: view))
				CParsec.sendMousePosition(Int32(cursorContentPos.x), Int32(cursorContentPos.y))
				positionCursorOverlay()
			}
			if !WorkModeStore.shared.dragLockActive {
				CParsec.sendMouseClickMessage(ParsecMouseButton.init(rawValue: 1), true)
			}
		}
	}

	private func endCursorIfNeeded() {
		if isDragging && SettingsHandler.cursorMode == .direct && !WorkModeStore.shared.dragLockActive {
			CParsec.sendMouseClickMessage(ParsecMouseButton.init(rawValue: 1), false)
			if WorkModeStore.shared.anyStickyModifierActive {
				DispatchQueue.main.asyncAfter(deadline: .now() + 0.04) {
					WorkModeStore.shared.consumeOneShotModifiers()
				}
			}
		}
	}

	private func beginTwoFinger() {
		twoFingerMode = .undecided
		isPinchingZoom = false
		twoFingerDidMove = false
		accumulatedScrollY = 0.0
		let d = twoFingerDistanceAndMidpoint()
		startPinchDistance = d.distance
		lastPinchDistance = d.distance
		startTwoFingerMidpoint = d.midpoint
		lastTwoFingerMidpoint = d.midpoint
	}

	private func twoFingerDistanceAndMidpoint() -> (distance: CGFloat, midpoint: CGPoint) {
		let pts = activeTouches.prefix(2).map { $0.location(in: view) }
		guard pts.count == 2 else { return (0, pts.first ?? .zero) }
		let dx = pts[1].x - pts[0].x
		let dy = pts[1].y - pts[0].y
		let mid = CGPoint(x: (pts[0].x + pts[1].x) / 2, y: (pts[0].y + pts[1].y) / 2)
		return (hypot(dx, dy), mid)
	}

	private func handleActiveTouchesMoved() {
		if (isDragging || clickHoldActive), !twoFingerResidual, activeTouches.count == 1, let t = activeTouches.first {
			moveCursor(with: t)
		} else if activeTouches.count >= 2 {
			handleTwoFinger()
		}
	}

	private func moveCursor(with t: UITouch) {
		let zoom = scrollView.zoomScale
		let loc = t.location(in: view)
		let prev = t.previousLocation(in: view)
		if hypot(loc.x - singleTouchStartScreen.x, loc.y - singleTouchStartScreen.y) > tapMoveSlop {
			cursorDidMoveThisTouch = true
			if tapDragCandidate && SettingsHandler.cursorMode == .touchpad {
				tapDragCandidate = false
				tapDragActive = true
				beginClickHold() // button-down must precede the first drag movement
			}
		}

		if CParsec.mouseInfo.mousePositionRelative {
			// Host has captured the pointer (e.g. a game): send true relative motion instead.
			let s = CGFloat(mouseSensitivity) / zoom
			CParsec.sendMouseDelta(Int32((loc.x - prev.x) * s), Int32((loc.y - prev.y) * s))
			return
		}

		if SettingsHandler.cursorMode == .direct {
			cursorContentPos = clampToContent(contentView.convert(loc, from: view))
		} else {
			// Relative finger movement, predicted locally; sensitivity scales down with zoom so the
			// cursor tracks the visible finger.
			let s = CGFloat(mouseSensitivity) / zoom
			let dcx = (loc.x - prev.x) * s
			let dcy = (loc.y - prev.y) * s
			cursorContentPos = clampToContent(CGPoint(x: cursorContentPos.x + dcx, y: cursorContentPos.y + dcy))
			// Smoothed velocity so a quick flick keeps gliding after the finger lifts.
			let now = CACurrentMediaTime()
			let dt = CGFloat(now - lastCursorMoveTime)
			if dt > 0.0005 && dt < 0.1 {
				cursorVelocity = CGPoint(x: cursorVelocity.x * 0.4 + (dcx / dt) * 0.6,
										 y: cursorVelocity.y * 0.4 + (dcy / dt) * 0.6)
			}
			lastCursorMoveTime = now
		}
		// Command the host to the ABSOLUTE predicted position (not a delta) so the host cursor can't
		// crawl behind network round-trips - clicks always land where the cursor is drawn.
		CParsec.sendMousePosition(Int32(cursorContentPos.x), Int32(cursorContentPos.y))
		if SettingsHandler.cursorMode == .direct {
			edgeScrollPoint = loc
			if cursorDidMoveThisTouch && edgeScrollVelocity(at: loc) != .zero {
				if !edgeScrollActive { edgeScrollLastTick = 0 }
				edgeScrollActive = true
				ensureMomentumLink()
			}
		} else {
			centerViewportOnCursorPos()
			positionCursorOverlay()
			keepCursorAboveKeyboard()
		}
		positionCursorOverlay()
	}

	private func handleTwoFinger() {
		let d = twoFingerDistanceAndMidpoint()
		if twoFingerMode == .undecided {
			let distDelta = abs(d.distance - startPinchDistance)
			let dx = abs(d.midpoint.x - startTwoFingerMidpoint.x)
			let dy = abs(d.midpoint.y - startTwoFingerMidpoint.y)
			let midDelta = hypot(dx, dy)

			if zoomEnabled && distDelta > 8.0 && distDelta >= midDelta * 0.65 {
				twoFingerMode = .zoom
				isPinchingZoom = true
				twoFingerDidMove = true
				lastPinchDistance = d.distance
				lastTwoFingerMidpoint = d.midpoint
				return
			} else if zoomEnabled && scrollView.zoomScale > 1.05 && midDelta > 10.0 && dx > dy * 1.15 {
				// While zoomed in, horizontal/diagonal 2-finger drag pans smoothly instead of hijacking scroll wheel
				twoFingerMode = .zoom
				isPinchingZoom = true
				twoFingerDidMove = true
				lastPinchDistance = d.distance
				lastTwoFingerMidpoint = d.midpoint
				return
			} else if midDelta > 12.0 {
				twoFingerMode = .scroll
				twoFingerDidMove = true
			}
		} else if twoFingerMode == .scroll && zoomEnabled && abs(d.distance - startPinchDistance) > 34.0 {
			// User clearly spread/pinched fingers after starting a slight move -> switch cleanly into zoom
			twoFingerMode = .zoom
			isPinchingZoom = true
			accumulatedScrollY = 0.0
			scrollVelocity = 0.0
			lastPinchDistance = d.distance
			lastTwoFingerMidpoint = d.midpoint
			return
		}

		switch twoFingerMode {
		case .zoom:
			if lastPinchDistance >= 12.0 && d.distance >= 12.0 {
				let rawRatio = d.distance / lastPinchDistance
				let clampedRatio = min(max(rawRatio, 0.75), 1.35)
				applyZoom(
					to: scrollView.zoomScale * clampedRatio,
					fromAnchor: lastTwoFingerMidpoint,
					toAnchor: d.midpoint
				)
			}
		case .scroll:
			let deltaY = Float(d.midpoint.y - lastTwoFingerMidpoint.y)
			let direction: Float = SettingsHandler.reverseScrollDirection ? -1.0 : 1.0
			let contribution = deltaY * scrollWheelSpeed * direction
			accumulatedScrollY += contribution
			let intScrollY = Int32(accumulatedScrollY)
			if intScrollY != 0 {
				CParsec.sendWheelMsg(x: 0, y: intScrollY)
				accumulatedScrollY -= Float(intScrollY)
			}
			// Track scroll velocity for a little post-flick momentum.
			let snow = CACurrentMediaTime()
			let sdt = Float(snow - lastScrollMoveTime)
			if sdt > 0.0005 && sdt < 0.1 {
				scrollVelocity = scrollVelocity * 0.4 + (contribution / sdt) * 0.6
			}
			lastScrollMoveTime = snow
		case .undecided:
			break
		}
		lastPinchDistance = d.distance
		lastTwoFingerMidpoint = d.midpoint
	}

	private func finishPinchZoom() {
		isPinchingZoom = false
		lastPinchEndTime = CACurrentMediaTime()
		if scrollView.zoomScale < 1.06 {
			UIView.animate(withDuration: 0.16, animations: {
				self.scrollView.zoomScale = 1.0
				self.scrollView.contentOffset = .zero
			}, completion: { _ in
				self.updateRenderScale()
				self.positionCursorOverlay()
				WorkModeStore.shared.currentZoomScale = 1.0
			})
			return
		}
		updateRenderScale()
		WorkModeStore.shared.currentZoomScale = Double(scrollView.zoomScale)
		// In touchpad mode, gently park cursor at viewport center ONCE after pinch completes so the next
		// 1-finger drag starts smoothly from where the user zoomed in without snapping back.
		if SettingsHandler.cursorMode == .touchpad && !CParsec.mouseInfo.mousePositionRelative {
			let bottomInset = keyboardVisible ? keyboardHeight : 0.0
			let z = scrollView.zoomScale
			let cx = (scrollView.bounds.width * 0.5 + scrollView.contentOffset.x) / z
			let cy = ((scrollView.bounds.height - bottomInset) * 0.5 + scrollView.contentOffset.y) / z
			cursorContentPos = clampToContent(CGPoint(x: cx, y: cy))
			CParsec.sendMousePosition(Int32(cursorContentPos.x), Int32(cursorContentPos.y))
		}
		positionCursorOverlay()
	}

	private func startCursorMomentum() {
		guard !clickHoldActive, SettingsHandler.cursorMomentum, SettingsHandler.cursorMode == .touchpad, !CParsec.mouseInfo.mousePositionRelative else { return }
		guard CACurrentMediaTime() - lastCursorMoveTime < 0.06 else { return }   // finger was still moving at release
		guard hypot(cursorVelocity.x, cursorVelocity.y) > flingMinSpeed else { return }
		// Less glide when zoomed out: at 1x the cursor crosses the screen instead of panning the view.
		let glideScale = min(1.0, 0.3 + 0.7 * (scrollView.zoomScale - 1.0))
		cursorVelocity.x *= glideScale
		cursorVelocity.y *= glideScale
		cursorMomentumActive = true
		ensureMomentumLink()
	}

	private func startScrollMomentum() {
		guard CACurrentMediaTime() - lastScrollMoveTime < 0.06 else { return }
		guard abs(scrollVelocity) > scrollStartSpeed else { return }
		scrollMomentumActive = true
		ensureMomentumLink()
	}

	private func ensureMomentumLink() {
		if momentumLink == nil {
			let link = CADisplayLink(target: self, selector: #selector(momentumTick(_:)))
			link.add(to: .main, forMode: .common)
			momentumLink = link
		}
	}

	func stopMomentum() {
		cursorMomentumActive = false
		scrollMomentumActive = false
		edgeScrollActive = false
		cursorVelocity = .zero
		scrollVelocity = 0
		momentumLink?.invalidate()
		momentumLink = nil
	}

	@objc func momentumTick(_ link: CADisplayLink) {
		let dt = CGFloat(link.targetTimestamp - link.timestamp)
		if dt <= 0 { return }
		var stillActive = false

		// Stop an existing cursor glide too if the setting changes mid-flight.
		if !SettingsHandler.cursorMomentum || clickHoldActive {
			cursorMomentumActive = false
			cursorVelocity = .zero
		}
		if cursorMomentumActive {
			let decay = CGFloat(pow(cursorDecayPerSec, Double(dt)))
			cursorVelocity.x *= decay
			cursorVelocity.y *= decay
			let before = cursorContentPos
			cursorContentPos = clampToContent(CGPoint(x: cursorContentPos.x + cursorVelocity.x * dt,
													  y: cursorContentPos.y + cursorVelocity.y * dt))
			if !CParsec.mouseInfo.mousePositionRelative {
				CParsec.sendMousePosition(Int32(cursorContentPos.x), Int32(cursorContentPos.y))
			}
			centerViewportOnCursorPos()
			positionCursorOverlay()
			let stalled = abs(cursorContentPos.x - before.x) < 0.05 && abs(cursorContentPos.y - before.y) < 0.05
			if hypot(cursorVelocity.x, cursorVelocity.y) < cursorStopSpeed || stalled {
				cursorMomentumActive = false
			} else {
				stillActive = true
			}
		}

		if scrollMomentumActive {
			scrollVelocity *= Float(pow(scrollDecayPerSec, Double(dt)))
			accumulatedScrollY += scrollVelocity * Float(dt)
			let i = Int32(accumulatedScrollY)
			if i != 0 {
				CParsec.sendWheelMsg(x: 0, y: i)
				accumulatedScrollY -= Float(i)
			}
			if abs(scrollVelocity) < scrollStopSpeed {
				scrollMomentumActive = false
			} else {
				stillActive = true
			}
		}

		if edgeScrollActive {
			let elapsed = edgeScrollLastTick > 0 ? min(CGFloat(link.timestamp - edgeScrollLastTick), 0.1) : dt
			edgeScrollLastTick = link.timestamp
			if stepEdgeScroll(elapsed) {
				stillActive = true
			} else {
				edgeScrollActive = false
			}
		}

		if !stillActive { stopMomentum() }
	}

	// Manually zoom and pan the scroll view around the live two-finger midpoint (simultaneous pinch + pan).
	private func applyZoom(to targetScale: CGFloat, fromAnchor prevAnchor: CGPoint, toAnchor newAnchor: CGPoint) {
		let oldZoom = scrollView.zoomScale
		let newZoom = min(max(targetScale, scrollView.minimumZoomScale), scrollView.maximumZoomScale)
		let moved = hypot(newAnchor.x - prevAnchor.x, newAnchor.y - prevAnchor.y) > 0.1
		guard abs(newZoom - oldZoom) > 0.0001 || moved else { return }

		let off = scrollView.contentOffset
		let contentX = (prevAnchor.x + off.x) / oldZoom
		let contentY = (prevAnchor.y + off.y) / oldZoom

		if abs(newZoom - oldZoom) > 0.0001 {
			scrollView.zoomScale = newZoom
			setPanHandleAxes()
			if pinnedToKeyboard {
				pinnedToKeyboard = false
				scrollView.contentInset.top = 0
				updatePanHandle()
			}
		}

		let bottomInset = keyboardVisible ? keyboardHeight : 0.0
		let maxX = max(0, view.bounds.width * newZoom - scrollView.bounds.width)
		let maxY = max(0, view.bounds.height * newZoom - scrollView.bounds.height + bottomInset)
		let newOff = CGPoint(
			x: min(max(0, contentX * newZoom - newAnchor.x), maxX),
			y: min(max(0, contentY * newZoom - newAnchor.y), maxY)
		)
		scrollView.setContentOffset(newOff, animated: false)
		positionCursorOverlay()
	}

	@objc private func pointerLockMayChange() {
		DispatchQueue.main.asyncAfter(deadline: .now() + 1) { [weak self] in self?.checkPointerLock() }
	}

	private func checkPointerLock() {
		guard !pointerHintShown, UIDevice.current.userInterfaceIdiom == .pad, GCMouse.current != nil,
			  let scene = view.window?.windowScene, scene.activationState == .foregroundActive,
			  view.window?.rootViewController?.presentedViewController == nil,
			  scene.pointerLockState?.isLocked != true else { return }
		pointerHintShown = true
		appNote("[input] mouse connected, pointer not locked")
		onPointerNotCaptured?()
	}

	private func clampToContent(_ p: CGPoint) -> CGPoint {
		let w = view.bounds.width
		let h = view.bounds.height
		return CGPoint(x: min(max(0, p.x), w), y: min(max(0, p.y), h))
	}

	// Places the cursor overlay at the cursor's content position projected into screen space,
	// drawn at full Cursor Scale (no zoom division) so it stays crisp and constant-sized.
	func positionCursorOverlay() {
		guard let u = u else { return }
		let zoom = scrollView.zoomScale
		let off = scrollView.contentOffset
		let screenX = cursorContentPos.x * zoom - off.x
		let screenY = cursorContentPos.y * zoom - off.y
		let cs = CGFloat(SettingsHandler.cursorScale)
		let hotX = CGFloat(CParsec.mouseInfo.cursorHotX) * cs
		let hotY = CGFloat(CParsec.mouseInfo.cursorHotY) * cs
		let w = CGFloat(CParsec.mouseInfo.cursorWidth) * cs
		let h = CGFloat(CParsec.mouseInfo.cursorHeight) * cs
		u.frame = CGRect(x: screenX - hotX, y: screenY - hotY, width: w, height: h)
	}

	@objc func handleSingleFingerTap(_ gestureRecognizer: UITapGestureRecognizer) {
		// Only click if the finger stayed put; a moved finger was a cursor nudge, not a tap.
		if cursorDidMoveThisTouch || suppressSingleFingerTap || clickHoldActive || WorkModeStore.shared.dragLockActive { return }
		if SettingsHandler.cursorMode == .direct { return }
		let location = gestureRecognizer.location(in: gestureRecognizer.view)
		let adjustedLocation = contentView.convert(location, from: view)
		touchController.onTap(typeOfTap: 1, location: adjustedLocation)
		if WorkModeStore.shared.anyStickyModifierActive {
			DispatchQueue.main.asyncAfter(deadline: .now() + 0.05) {
				WorkModeStore.shared.consumeOneShotModifiers()
			}
		}
		lastTapTime = CACurrentMediaTime()
		lastTapScreen = gestureRecognizer.location(in: view)
	}

	@objc func handleTwoFingerTap(_ gestureRecognizer: UITapGestureRecognizer) {
		// A two-finger TAP is a right click; if the fingers moved (pinch/scroll) it wasn't a tap.
		if twoFingerDidMove { return }
		// dont leak a right-click to the host while backgrounding (app switch) or after a disconnect
		guard UIApplication.shared.applicationState == .active,
			  ParsecBackgroundManager.shared.hasActiveConnection else { return }

		let location: CGPoint
		switch SettingsHandler.rightClickPosition {
		case .firstFinger:
			location = gestureRecognizer.location(ofTouch: 0, in: gestureRecognizer.view)
			case .secondFinger:
			location = gestureRecognizer.location(ofTouch: 1, in: gestureRecognizer.view)
		default:
			location = gestureRecognizer.location(in: gestureRecognizer.view)
		}

		let adjustedLocation = contentView.convert(location, from: view)
		touchController.onTap(typeOfTap: 3, location: adjustedLocation)
		if WorkModeStore.shared.anyStickyModifierActive {
			DispatchQueue.main.asyncAfter(deadline: .now() + 0.05) {
				WorkModeStore.shared.consumeOneShotModifiers()
			}
		}
	}

	@objc func handleTwoFingerDoubleTap(_ gestureRecognizer: UITapGestureRecognizer) {
		guard SettingsHandler.doubleTwoFingerTapZoom, !twoFingerDidMove else { return }
		let loc = gestureRecognizer.location(in: view)
		toggleQuickZoom(atViewPoint: loc)
	}

	@objc func handleThreeFinderTap(_ gestureRecognizer: UITapGestureRecognizer) {
		if let onThreeFingerTap = onThreeFingerTap {
			onThreeFingerTap()
		} else {
			setKeyboardVisible(!keyboardVisible)
		}
	}

	@objc func handleLongPress(_ gestureRecognizer: UIGestureRecognizer) {
		if SettingsHandler.cursorMode != .touchpad {
			return
		}
		switch gestureRecognizer.state {
		case .began:
			// Click-and-hold (file drag): hold the left button; the overlay keeps moving the cursor.
			guard activeTouches.count == 1, !twoFingerResidual else { return }
			beginClickHold()
		case .ended, .cancelled, .failed:
			// A long-press recognizer can fail when a quick tap-drag moves beyond
			// its slop. Only the raw touch lift/cancel owns that drag's release.
			if !tapDragActive && clickHoldActive { releaseClickHoldIfNeeded() }
		default:
			break
		}
	}

    // UIScrollViewDelegate
	func viewForZooming(in scrollView: UIScrollView) -> UIView? {
		return contentView
	}

	func scrollViewDidScroll(_ scrollView: UIScrollView) {
		positionCursorOverlay()
	}

	func scrollViewDidZoom(_ scrollView: UIScrollView) {
		// Centering is handled on cursor movement (updateImage) and at the end of a pinch.
		let z = Double(scrollView.zoomScale)
		if abs(WorkModeStore.shared.currentZoomScale - z) > 0.02 {
			WorkModeStore.shared.currentZoomScale = z
		}
	}

	func scrollViewDidEndZooming(_ scrollView: UIScrollView, with view: UIView?, atScale scale: CGFloat) {
		updateRenderScale()
		positionCursorOverlay()
	}

	func keepCursorAboveKeyboard() {
		guard scrollView.zoomScale <= 1.0, keyboardVisible, scrollView.contentInset.bottom > 0, !pinnedToKeyboard,
			  SettingsHandler.cursorMode != .direct, let cursor = u, !cursor.isHidden else { return }
		let visibleBottom = view.bounds.height - keyboardHeight
		let margin = min(50, max(0, (visibleBottom - cursor.frame.height) / 2 - 1))
		let maxOffsetY = max(0, scrollView.contentSize.height - scrollView.bounds.height + scrollView.contentInset.bottom)
		var target = scrollView.contentOffset.y
		if cursor.frame.maxY > visibleBottom - margin {
			target += cursor.frame.maxY - (visibleBottom - margin)
		} else if cursor.frame.minY < margin {
			target -= margin - cursor.frame.minY
		}
		target = min(max(0, target), maxOffsetY)
		guard target != scrollView.contentOffset.y else { return }
		scrollView.setContentOffset(CGPoint(x: scrollView.contentOffset.x, y: target), animated: false)
		positionCursorOverlay()
	}

	// Slides the viewport so the host cursor stays centered on screen while zoomed in,
	// clamped so the cursor can still reach the true edges of the host screen.
	func centerViewportOnCursorPos() {
		guard scrollView.zoomScale > 1.0 else { return }
		let zoom = scrollView.zoomScale
		let workDockInset: CGFloat = (WorkModeStore.shared.isActive && !WorkModeStore.shared.isCollapsed && WorkModeStore.shared.dockEdge == .bottom) ? 88.0 : 0.0
		let bottomInset = max(keyboardVisible ? keyboardHeight : 0.0, workDockInset)
		let visibleWidth = view.bounds.width
		let visibleHeight = view.bounds.height - bottomInset
		let cursorX = cursorContentPos.x * zoom
		let cursorY = cursorContentPos.y * zoom
		var targetX = cursorX - visibleWidth / 2
		var targetY = cursorY - visibleHeight / 2
		let maxX = max(0, scrollView.contentSize.width - scrollView.bounds.width)
		let maxY = max(0, scrollView.contentSize.height - scrollView.bounds.height + bottomInset)
		targetX = min(max(0, targetX), maxX)
		targetY = min(max(0, targetY), maxY)
		scrollView.setContentOffset(CGPoint(x: targetX, y: targetY), animated: false)
	}

	private func edgeScrollVelocity(at p: CGPoint) -> CGPoint {
		guard scrollView.zoomScale > 1.0 else { return .zero }
		let visibleHeight = view.bounds.height - (keyboardVisible ? keyboardHeight : 0.0)
		func axis(_ v: CGFloat, _ length: CGFloat) -> CGFloat {
			if v < edgeScrollMargin {
				return -min(1, (edgeScrollMargin - v) / edgeScrollMargin) * edgeScrollMaxSpeed
			}
			if v > length - edgeScrollMargin {
				return min(1, (v - (length - edgeScrollMargin)) / edgeScrollMargin) * edgeScrollMaxSpeed
			}
			return 0
		}
		return CGPoint(x: axis(p.x, view.bounds.width), y: axis(p.y, visibleHeight))
	}

	private func stepEdgeScroll(_ dt: CGFloat) -> Bool {
		let v = edgeScrollVelocity(at: edgeScrollPoint)
		guard v != .zero, !CParsec.mouseInfo.mousePositionRelative else { return false }
		let bottomInset = keyboardVisible ? keyboardHeight : 0.0
		let maxX = max(0, scrollView.contentSize.width - scrollView.bounds.width)
		let maxY = max(0, scrollView.contentSize.height - scrollView.bounds.height + bottomInset)
		let off = scrollView.contentOffset
		let next = CGPoint(x: min(max(0, off.x + v.x * dt), maxX), y: min(max(0, off.y + v.y * dt), maxY))
		guard next != off else { return false }
		scrollView.setContentOffset(next, animated: false)
		cursorContentPos = clampToContent(contentView.convert(edgeScrollPoint, from: view))
		CParsec.sendMousePosition(Int32(cursorContentPos.x), Int32(cursorContentPos.y))
		positionCursorOverlay()
		return true
	}

	func setZoomEnabled(_ enabled: Bool) {
		// Pinch is driven manually in touchOverlay; just gate it with this flag.
		zoomEnabled = enabled
		guard !enabled, scrollView.zoomScale > 1.0 else { return }
		UIView.animate(withDuration: 0.25, animations: {
			self.scrollView.zoomScale = 1.0
			self.scrollView.contentOffset = .zero
		}, completion: { _ in
			self.positionCursorOverlay()
			WorkModeStore.shared.currentZoomScale = 1.0
		})
	}

	// Smart 1-Tap Quick Zoom: 1.0x -> quickZoomLevel -> 4.0x -> 1.0x
	func cycleSmartZoom() {
		let cur = scrollView.zoomScale
		let first = CGFloat(max(1.5, min(4.5, SettingsHandler.quickZoomLevel)))
		let second = min(5.0, max(first + 1.2, 4.0))
		let next: CGFloat
		if cur < 1.25 {
			next = first
		} else if cur < second - 0.35 {
			next = second
		} else {
			next = 1.0
		}
		applySmartZoom(next)
	}

	// Instant toggle zoom (1.0x <-> quickZoomLevel) centered right on the tapped point!
	func toggleQuickZoom(atViewPoint anchor: CGPoint?) {
		if scrollView.zoomScale > 1.15 {
			applySmartZoom(1.0)
			return
		}
		let target = CGFloat(max(1.5, min(4.5, SettingsHandler.quickZoomLevel)))
		zoomEnabled = true
		guard let anchor = anchor else {
			applySmartZoom(target)
			return
		}
		let contentPt = clampToContent(contentView.convert(anchor, from: view))
		cursorContentPos = contentPt
		if !CParsec.mouseInfo.mousePositionRelative {
			CParsec.sendMousePosition(Int32(contentPt.x), Int32(contentPt.y))
		}
		UIView.animate(withDuration: 0.22, animations: {
			self.scrollView.zoomScale = target
			let targetX = contentPt.x * target - self.view.bounds.width * 0.5
			let targetY = contentPt.y * target - self.view.bounds.height * 0.5
			let maxX = max(0, self.scrollView.contentSize.width - self.scrollView.bounds.width)
			let maxY = max(0, self.scrollView.contentSize.height - self.scrollView.bounds.height)
			self.scrollView.contentOffset = CGPoint(
				x: min(max(0, targetX), maxX),
				y: min(max(0, targetY), maxY)
			)
		}, completion: { _ in
			self.updateRenderScale()
			self.positionCursorOverlay()
			WorkModeStore.shared.currentZoomScale = Double(self.scrollView.zoomScale)
		})
		UIImpactFeedbackGenerator(style: .light).impactOccurred()
	}

	// MARK: - Live GPU Magnifier Lens Helpers (v7)

	var metalRenderer: ParsecMetalRenderer? {
		(glkView as? ParsecMetalViewController)?.metalRenderer
	}

	func currentCursorViewPoint() -> CGPoint {
		guard scrollView != nil else { return CGPoint(x: view.bounds.midX, y: view.bounds.midY) }
		let zoom = scrollView.zoomScale
		let off = scrollView.contentOffset
		return CGPoint(x: cursorContentPos.x * zoom - off.x, y: cursorContentPos.y * zoom - off.y)
	}

	func streamUVRect(forViewPoint viewPt: CGPoint, zoom: CGFloat, lensSize: CGSize) -> CGRect {
		guard contentView != nil, glkView != nil else { return CGRect(x: 0.25, y: 0.25, width: 0.5, height: 0.5) }
		let contentPt = contentView.convert(viewPt, from: view)
		let rw = max(1, glkView.renderView.bounds.width)
		let rh = max(1, glkView.renderView.bounds.height)
		let rendererSize = metalRenderer?.currentFrameSize ?? .zero
		let fw = rendererSize.width > 0 ? rendererSize.width : max(1, CGFloat(CParsec.hostWidth))
		let fh = rendererSize.height > 0 ? rendererSize.height : max(1, CGFloat(CParsec.hostHeight))

		let fitScale = min(rw / fw, rh / fh)
		let picW = max(1, fw * fitScale)
		let picH = max(1, fh * fitScale)
		let picX = (rw - picW) * 0.5
		let picY = (rh - picH) * 0.5

		let u = (contentPt.x - picX) / picW
		let v = (contentPt.y - picY) / picH

		let effectiveZoom = max(1.2, zoom * scrollView.zoomScale)
		let spanContentW = lensSize.width / effectiveZoom
		let spanContentH = lensSize.height / effectiveZoom
		let uvW = spanContentW / picW
		let uvH = spanContentH / picH
		return CGRect(x: u - uvW * 0.5, y: v - uvH * 0.5, width: uvW, height: uvH)
	}

	func magnifierHover(atViewPoint viewPt: CGPoint) {
		guard contentView != nil else { return }
		let contentPt = clampToContent(contentView.convert(viewPt, from: view))
		cursorContentPos = contentPt
		if !CParsec.mouseInfo.mousePositionRelative {
			CParsec.sendMousePosition(Int32(contentPt.x), Int32(contentPt.y))
		}
		positionCursorOverlay()
	}

	func magnifierClick(atViewPoint viewPt: CGPoint, rightClick: Bool) {
		guard contentView != nil else { return }
		let contentPt = clampToContent(contentView.convert(viewPt, from: view))
		cursorContentPos = contentPt
		CParsec.sendMousePosition(Int32(contentPt.x), Int32(contentPt.y))
		positionCursorOverlay()
		let btn = ParsecMouseButton(rawValue: rightClick ? 3 : 1)
		DispatchQueue.main.asyncAfter(deadline: .now() + 0.016) {
			CParsec.sendMouseClickMessage(btn, true)
			DispatchQueue.main.asyncAfter(deadline: .now() + 0.036) {
				CParsec.sendMouseClickMessage(btn, false)
			}
		}
	}

	func applySmartZoom(_ targetScale: CGFloat) {
		let clamped = max(scrollView.minimumZoomScale, min(scrollView.maximumZoomScale, targetScale))
		if clamped > 1.05 {
			zoomEnabled = true
		}
		UIView.animate(withDuration: 0.22, animations: {
			self.scrollView.zoomScale = clamped
			if clamped <= 1.01 {
				self.scrollView.contentOffset = .zero
			} else {
				self.centerViewportOnCursorPos()
			}
		}, completion: { _ in
			self.updateRenderScale()
			self.positionCursorOverlay()
			WorkModeStore.shared.currentZoomScale = Double(self.scrollView.zoomScale)
		})
		UIImpactFeedbackGenerator(style: .light).impactOccurred()
	}

	// Optical Scope Zoom for Gaming: smoothly zooms dead-center of the screen while held!
	func setScopeZoom(_ targetScale: CGFloat) {
		let clamped = max(scrollView.minimumZoomScale, min(scrollView.maximumZoomScale, targetScale))
		UIView.animate(withDuration: 0.14, delay: 0, options: [.beginFromCurrentState, .curveEaseOut], animations: {
			self.scrollView.zoomScale = clamped
			if clamped <= 1.01 {
				self.scrollView.contentOffset = .zero
			} else {
				let maxX = max(0, self.scrollView.contentSize.width - self.scrollView.bounds.width)
				let maxY = max(0, self.scrollView.contentSize.height - self.scrollView.bounds.height)
				self.scrollView.contentOffset = CGPoint(x: maxX * 0.5, y: maxY * 0.5)
			}
		}, completion: { _ in
			self.updateRenderScale()
			self.positionCursorOverlay()
		})
	}

}

extension ParsecViewController: UIPointerInteractionDelegate {
	func pointerInteraction(_ interaction: UIPointerInteraction, styleFor region: UIPointerRegion) -> UIPointerStyle? {
		return UIPointerStyle.hidden()
	}

	func pointerInteraction(_ inter: UIPointerInteraction, regionFor request: UIPointerRegionRequest, defaultRegion: UIPointerRegion) -> UIPointerRegion? {
		let loc = request.location
		if let iv = view!.hitTest(loc, with: nil) {
			let rect = view!.convert(iv.bounds, from: iv)
			let region = UIPointerRegion(rect: rect, identifier: iv.tag)
			return region
		}
		return nil
	}

}

class KeyboardButton: UIButton {
	let keyText: String
	let isToggleable: Bool
	var isOn = false

	required init(keyText: String, isToggleable: Bool) {
		self.keyText = keyText
		self.isToggleable = isToggleable
		super.init(frame: .zero)
		addTarget(self, action: #selector(handleTouchDown), for: .touchDown)
		addTarget(self, action: #selector(handleTouchUp), for: [.touchUpInside, .touchDragExit, .touchCancel])

	}

	required init?(coder: NSCoder) {
		fatalError("init(coder:) has not been implemented")
	}

	// Add a press-down animation for feedback
	@objc private func handleTouchDown() {
		self.alpha = 0.5
	}

	// Restore to normal state when touch ends
	@objc private func handleTouchUp() {
		UIView.animate(withDuration: 0.2) {
			self.alpha = 1.0
		}
	}
}

// MARK: - Virtual Keyboard
extension ParsecViewController: UIKeyInput, UITextInputTraits {
	var hasText: Bool {
		return true
	}

	var keyboardType: UIKeyboardType {
		get {
			// Use .default so iOS exposes the Globe (RU/EN language switcher) and Microphone Dictation key!
			return .default
		}
		set {

		}
	}

	// passthrough keyboard: send raw input, dont let iOS autocorrect / smart-substitute / inject text
	var autocorrectionType: UITextAutocorrectionType {
		get { .no }
		set { }
	}
	var spellCheckingType: UITextSpellCheckingType {
		get { .no }
		set { }
	}
	var smartQuotesType: UITextSmartQuotesType {
		get { .no }
		set { }
	}
	var smartDashesType: UITextSmartDashesType {
		get { .no }
		set { }
	}
	var smartInsertDeleteType: UITextSmartInsertDeleteType {
		get { .no }
		set { }
	}
	var autocapitalizationType: UITextAutocapitalizationType {
		get { .none }
		set { }
	}

	override var canBecomeFirstResponder: Bool {
		return true
	}

	@discardableResult
	override func resignFirstResponder() -> Bool {
		let resigned = super.resignFirstResponder()
		if resigned {
			clearToolbarModifiers(sendToHost: ParsecBackgroundManager.shared.hasActiveConnection)
		}
		return resigned
	}

	func insertText(_ text: String) {
		let hasShortcut = hasActiveShortcutModifier()
		SmartTextDispatcher.sendText(text, hasShortcutModifier: hasShortcut)
		if hasShortcut {
			DispatchQueue.main.asyncAfter(deadline: .now() + 0.065) { [weak self] in
				self?.clearToolbarModifiers(sendToHost: true)
			}
		}
	}

	func deleteBackward() {
		SmartTextDispatcher.sendBackspace()
	}

	private func hasActiveShortcutModifier() -> Bool {
		guard let bar = keyboardAccessoriesView else { return false }
		for b in toolbarButtons(in: bar) where b.isOn {
			if b.keyText == "CONTROL" || b.keyText == "LALT" || b.keyText == "LGUI" {
				return true
			}
		}
		return false
	}

	override var inputAccessoryView: UIView? {
		if let keyboardAccessoriesView {
			refreshKeyboardModeButtonStyle()
			return keyboardAccessoriesView
		}
		let accent = SettingsHandler.appAccent.uiColor
		let containerView = AccessoryContainerView(frame: CGRect(x: 0, y: 0, width: self.view.bounds.width, height: 94))
		containerView.autoresizingMask = [.flexibleWidth]
		containerView.backgroundColor = .clear

		let toolbarBackground = UIView(frame: CGRect(x: 0, y: 50, width: containerView.bounds.width, height: 44))
		toolbarBackground.autoresizingMask = [.flexibleWidth, .flexibleTopMargin]
		toolbarBackground.backgroundColor = UIColor(red: 0.08, green: 0.09, blue: 0.12, alpha: 0.96)

		let topLine = UIView(frame: CGRect(x: 0, y: 0, width: toolbarBackground.bounds.width, height: 0.6))
		topLine.autoresizingMask = [.flexibleWidth]
		topLine.backgroundColor = UIColor.white.withAlphaComponent(0.16)
		toolbarBackground.addSubview(topLine)

		let scrollView = UIScrollView(frame: CGRect(x: 8, y: 0, width: toolbarBackground.bounds.width - 80, height: 44))
		scrollView.autoresizingMask = [.flexibleWidth]
		scrollView.showsHorizontalScrollIndicator = false

		let buttonStackView = UIStackView()
		buttonStackView.axis = .horizontal
		buttonStackView.distribution = .equalSpacing
		buttonStackView.alignment = .center
		buttonStackView.spacing = 6
		buttonStackView.translatesAutoresizingMaskIntoConstraints = false

		// 1. Live UNI / HID Keyboard Mode pill
		let modeBtn = UIButton(type: .system)
		modeBtn.titleLabel?.font = UIFont.systemFont(ofSize: 11, weight: .bold)
		modeBtn.layer.cornerRadius = 8
		modeBtn.layer.borderWidth = 1
		modeBtn.contentEdgeInsets = UIEdgeInsets(top: 6, left: 9, bottom: 6, right: 9)
		modeBtn.addTarget(self, action: #selector(toggleKeyboardModeTapped), for: .touchUpInside)
		keyModeButton = modeBtn

		// 2. Draft & Voice Dictation Bar button
		let dictateBtn = UIButton(type: .system)
		dictateBtn.setTitle("🎤 ✎", for: .normal)
		dictateBtn.titleLabel?.font = UIFont.systemFont(ofSize: 13, weight: .semibold)
		dictateBtn.setTitleColor(.white, for: .normal)
		dictateBtn.backgroundColor = accent.withAlphaComponent(0.28)
		dictateBtn.layer.cornerRadius = 8
		dictateBtn.layer.borderWidth = 0.8
		dictateBtn.layer.borderColor = accent.withAlphaComponent(0.6).cgColor
		dictateBtn.contentEdgeInsets = UIEdgeInsets(top: 5, left: 9, bottom: 5, right: 9)
		dictateBtn.addTarget(self, action: #selector(dictateTapped), for: .touchUpInside)

		// 3. PC Language Switcher button
		let langSwitchBtn = UIButton(type: .system)
		langSwitchBtn.setTitle("🌐", for: .normal)
		langSwitchBtn.titleLabel?.font = UIFont.systemFont(ofSize: 14, weight: .semibold)
		langSwitchBtn.setTitleColor(.white, for: .normal)
		langSwitchBtn.backgroundColor = UIColor.white.withAlphaComponent(0.12)
		langSwitchBtn.layer.cornerRadius = 8
		langSwitchBtn.contentEdgeInsets = UIEdgeInsets(top: 5, left: 9, bottom: 5, right: 9)
		langSwitchBtn.addTarget(self, action: #selector(switchHostLanguageTapped), for: .touchUpInside)

		// 4. 1-Tap Paste iPhone Clipboard button
		let pasteBtn = UIButton(type: .system)
		pasteBtn.setTitle("📋", for: .normal)
		pasteBtn.titleLabel?.font = UIFont.systemFont(ofSize: 14, weight: .semibold)
		pasteBtn.setTitleColor(.white, for: .normal)
		pasteBtn.backgroundColor = UIColor.white.withAlphaComponent(0.12)
		pasteBtn.layer.cornerRadius = 8
		pasteBtn.contentEdgeInsets = UIEdgeInsets(top: 5, left: 9, bottom: 5, right: 9)
		pasteBtn.addTarget(self, action: #selector(pasteClipboardTapped), for: .touchUpInside)
		keyPasteButton = pasteBtn

		let controlBarButton = createKeyboardButton(displayText: "Ctrl", keyText: "CONTROL", isToggleable: true)
		let shiftBarButton = createKeyboardButton(displayText: "⇧", keyText: "SHIFT", isToggleable: true)
		let altBarButton = createKeyboardButton(displayText: "Alt", keyText: "LALT", isToggleable: true)
		let windowsBarButton = createKeyboardButton(displayText: "Win", keyText: "LGUI", isToggleable: true)
		let escapeBarButton = createKeyboardButton(displayText: "Esc", keyText: "UIKeyInputEscape", isToggleable: false)
		let tabBarButton = createKeyboardButton(displayText: "Tab", keyText: "TAB", isToggleable: false)
		let deleteBarButton = createKeyboardButton(displayText: "Del", keyText: "DELETE", isToggleable: false)
		let leftButton = createKeyboardButton(displayText: "←", keyText: "LEFT", isToggleable: false)
		let upButton = createKeyboardButton(displayText: "↑", keyText: "UP", isToggleable: false)
		let downButton = createKeyboardButton(displayText: "↓", keyText: "DOWN", isToggleable: false)
		let rightButton = createKeyboardButton(displayText: "→", keyText: "RIGHT", isToggleable: false)
		let f1Button = createKeyboardButton(displayText: "F1", keyText: "F1", isToggleable: false)
		let f2Button = createKeyboardButton(displayText: "F2", keyText: "F2", isToggleable: false)
		let f3Button = createKeyboardButton(displayText: "F3", keyText: "F3", isToggleable: false)
		let f4Button = createKeyboardButton(displayText: "F4", keyText: "F4", isToggleable: false)
		let f5Button = createKeyboardButton(displayText: "F5", keyText: "F5", isToggleable: false)
		let f6Button = createKeyboardButton(displayText: "F6", keyText: "F6", isToggleable: false)
		let f7Button = createKeyboardButton(displayText: "F7", keyText: "F7", isToggleable: false)
		let f8Button = createKeyboardButton(displayText: "F8", keyText: "F8", isToggleable: false)
		let f9Button = createKeyboardButton(displayText: "F9", keyText: "F9", isToggleable: false)
		let f10Button = createKeyboardButton(displayText: "F10", keyText: "F10", isToggleable: false)
		let f11Button = createKeyboardButton(displayText: "F11", keyText: "F11", isToggleable: false)
		let f12Button = createKeyboardButton(displayText: "F12", keyText: "F12", isToggleable: false)

		let buttons: [UIView] = [
			modeBtn, dictateBtn, langSwitchBtn, pasteBtn,
			controlBarButton, shiftBarButton, altBarButton, windowsBarButton,
			escapeBarButton, tabBarButton, deleteBarButton,
			leftButton, upButton, downButton, rightButton,
			f1Button, f2Button, f3Button, f4Button, f5Button, f6Button,
			f7Button, f8Button, f9Button, f10Button, f11Button, f12Button
		]

		for button in buttons {
			buttonStackView.addArrangedSubview(button)
		}

		scrollView.addSubview(buttonStackView)

		NSLayoutConstraint.activate([
			buttonStackView.leadingAnchor.constraint(equalTo: scrollView.contentLayoutGuide.leadingAnchor),
			buttonStackView.trailingAnchor.constraint(equalTo: scrollView.contentLayoutGuide.trailingAnchor),
			buttonStackView.topAnchor.constraint(equalTo: scrollView.contentLayoutGuide.topAnchor),
			buttonStackView.bottomAnchor.constraint(equalTo: scrollView.contentLayoutGuide.bottomAnchor),
			buttonStackView.heightAnchor.constraint(equalTo: scrollView.frameLayoutGuide.heightAnchor)
		])

		let doneButton = UIButton(type: .system)
		doneButton.frame = CGRect(x: toolbarBackground.bounds.width - 70, y: 5, width: 64, height: 34)
		doneButton.autoresizingMask = [.flexibleLeftMargin]
		doneButton.setTitle(L("kbd.toolbar.done"), for: .normal)
		doneButton.titleLabel?.font = UIFont.systemFont(ofSize: 13, weight: .bold)
		doneButton.setTitleColor(.black, for: .normal)
		doneButton.backgroundColor = accent
		doneButton.layer.cornerRadius = 8
		doneButton.addTarget(self, action: #selector(doneTapped), for: .touchUpInside)

		let handle = UIImageView(image: UIImage(systemName: "arrow.up.and.down"))
		handle.frame = CGRect(x: 4, y: 0, width: 40, height: 44)
		handle.contentMode = .center
		handle.tintColor = .white
		handle.isUserInteractionEnabled = true
		handle.isHidden = true
		handle.isAccessibilityElement = true
		handle.accessibilityLabel = "Move screen up or down"
		handle.addGestureRecognizer(UIPanGestureRecognizer(target: self, action: #selector(handlePanHandle(_:))))
		let handleDoubleTap = UITapGestureRecognizer(target: self, action: #selector(handlePanHandleDoubleTap(_:)))
		handleDoubleTap.numberOfTapsRequired = 2
		handle.addGestureRecognizer(handleDoubleTap)
		panHandle = handle
		keyScrollView = scrollView
		keyBarDone = doneButton
		containerView.onLayout = { [weak self] in self?.layoutKeyBar() }

		toolbarBackground.addSubview(scrollView)
		toolbarBackground.addSubview(handle)
		toolbarBackground.addSubview(doneButton)

		containerView.addSubview(toolbarBackground)

		keyboardAccessoriesView = containerView
		refreshKeyboardModeButtonStyle()
		return containerView
	}

	func createKeyboardButton(displayText: String, keyText: String, isToggleable: Bool) -> UIButton {
		let button = KeyboardButton(keyText: keyText, isToggleable: isToggleable)
		button.setTitle(displayText, for: .normal)
		button.titleLabel?.font = .systemFont(ofSize: 12, weight: .semibold)
		button.setTitleColor(.white, for: .normal)
		button.backgroundColor = UIColor.white.withAlphaComponent(0.14)
		button.layer.cornerRadius = 8.0
		button.contentEdgeInsets = UIEdgeInsets(top: 6, left: 10, bottom: 6, right: 10)
		button.addTarget(self, action: #selector(toolbarButtonClicked(_:)), for: .touchUpInside)
		return button
	}

	private func refreshKeyboardModeButtonStyle() {
		guard let btn = keyModeButton else { return }
		let accent = SettingsHandler.appAccent.uiColor
		let isHid = SettingsHandler.keyboardInputMode == .hidScancodes
		btn.setTitle(isHid ? "HID" : "UNI", for: .normal)
		if isHid {
			btn.setTitleColor(.black, for: .normal)
			btn.backgroundColor = UIColor.systemOrange
			btn.layer.borderColor = UIColor.systemOrange.cgColor
		} else {
			btn.setTitleColor(.black, for: .normal)
			btn.backgroundColor = accent
			btn.layer.borderColor = accent.cgColor
		}
	}

	@objc private func toggleKeyboardModeTapped() {
		if SettingsHandler.keyboardInputMode == .hidScancodes {
			SettingsHandler.keyboardInputMode = .smartUnicode
		} else {
			SettingsHandler.keyboardInputMode = .hidScancodes
		}
		refreshKeyboardModeButtonStyle()
		UIImpactFeedbackGenerator(style: .light).impactOccurred()
	}

	@objc private func pasteClipboardTapped() {
		if SmartTextDispatcher.pastePhoneClipboard() {
			UIImpactFeedbackGenerator(style: .light).impactOccurred()
			if let btn = keyPasteButton {
				btn.backgroundColor = UIColor.systemGreen.withAlphaComponent(0.75)
				DispatchQueue.main.asyncAfter(deadline: .now() + 0.55) {
					btn.backgroundColor = UIColor.white.withAlphaComponent(0.12)
				}
			}
		}
	}

	@objc private func inputWasReleased() {
		SmartTextDispatcher.reset()
		flushAllTouches()
		clearToolbarModifiers(sendToHost: false)
	}

	private func clearToolbarModifiers(sendToHost: Bool) {
		guard let bar = keyboardAccessoriesView else { return }
		for button in toolbarButtons(in: bar) where button.isOn {
			button.isOn = false
			button.backgroundColor = UIColor.white.withAlphaComponent(0.14)
			button.setTitleColor(.white, for: .normal)
			if sendToHost {
				CParsec.sendVirtualKeyboardInput(text: button.keyText, isOn: false)
			}
		}
	}

	private func toolbarButtons(in view: UIView) -> [KeyboardButton] {
		let own = (view as? KeyboardButton).map { [$0] } ?? []
		return own + view.subviews.flatMap { toolbarButtons(in: $0) }
	}

	@objc func toolbarButtonClicked(_ sender: KeyboardButton) {
		let isToggleable = sender.isToggleable
		var isOn = sender.isOn
		let accent = SettingsHandler.appAccent.uiColor

		if isToggleable {
			isOn.toggle()
			if isOn {
				sender.backgroundColor = accent
				sender.setTitleColor(.black, for: .normal)
			} else {
				sender.backgroundColor = UIColor.white.withAlphaComponent(0.14)
				sender.setTitleColor(.white, for: .normal)
			}
		}

		sender.isOn = isOn
		let keyText = sender.keyText

		if isToggleable {
			CParsec.sendVirtualKeyboardInput(text: keyText, isOn: isOn)
		} else {
			CParsec.sendVirtualKeyboardInput(text: keyText)
		}
		UIImpactFeedbackGenerator(style: .light).impactOccurred()
	}

	@objc func switchHostLanguageTapped() {
		SettingsHandler.hostLayoutShortcut.sendToHost()
		UIImpactFeedbackGenerator(style: .light).impactOccurred()
	}

	@objc func dictateTapped() {
		resignFirstResponder()
		onRequestDictationBar?()
	}

	@objc func doneTapped() {
		resignFirstResponder()
	}

	// CRITICAL: This is the robust way to show the keyboard.
	func setKeyboardVisible(_ visible: Bool) {
		if visible && SettingsHandler.keyboardInputMode == .draftBar {
			keyboardVisible = false
			resignFirstResponder()
			onRequestDictationBar?()
			return
		}
		keyboardVisible = visible
		if visible {
			keyboardAccessoriesView = nil // Rebuild with current theme accent & localized labels
			DispatchQueue.main.async {
				self.reloadInputViews()
				_ = self.becomeFirstResponder()
			}
		} else {
			resignFirstResponder()
		}
	}

}

protocol ParsecTouchInputDelegate: AnyObject {
	// Called on every touch change with the authoritative set of currently-active touches.
	func parsecTouchesUpdated(_ activeTouches: Set<UITouch>, moved: Bool)
	func parsecTouchesCancelled()
}

// A transparent overlay that owns every raw touch and forwards it to the controller. Sitting on
// top of (not inside) the scroll view, it gives deterministic, unfiltered touch delivery with no
// UIScrollView gesture races - the controller decides 1-finger cursor vs 2-finger pinch / scroll.
class TouchOverlayView: UIView {
	weak var inputDelegate: ParsecTouchInputDelegate?

	// Forward the live touch set (excluding ended/cancelled) on every event. External mouse /
	// trackpad input arrives as indirect-pointer touches but is handled entirely by GCMouse, so it's
	// dropped here — otherwise it warps the direct-mode cursor and fights touchpad-mode drags.
	private func forward(_ event: UIEvent?, moved: Bool) {
		let active = (event?.allTouches ?? []).filter { touch in
			guard touch.view === self else { return false }
			guard touch.phase != .ended && touch.phase != .cancelled else { return false }
			if #available(iOS 13.4, *), touch.type == .indirectPointer { return false }
			return true
		}
		inputDelegate?.parsecTouchesUpdated(active, moved: moved)
	}
	override func touchesBegan(_ touches: Set<UITouch>, with event: UIEvent?) { forward(event, moved: false) }
	override func touchesMoved(_ touches: Set<UITouch>, with event: UIEvent?) { forward(event, moved: true) }
	override func touchesEnded(_ touches: Set<UITouch>, with event: UIEvent?) { forward(event, moved: false) }
	override func touchesCancelled(_ touches: Set<UITouch>, with event: UIEvent?) { inputDelegate?.parsecTouchesCancelled() }
}

final class AccessoryContainerView: UIView {
	var onLayout: (() -> Void)?

	override func layoutSubviews() {
		super.layoutSubviews()
		onLayout?()
	}

	override func safeAreaInsetsDidChange() {
		super.safeAreaInsetsDidChange()
		setNeedsLayout()
	}

	override func point(inside point: CGPoint, with event: UIEvent?) -> Bool {
		subviews.contains { $0.frame.contains(point) }
	}
}
