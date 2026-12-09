import SwiftUI
import UIKit

// MARK: - 120Hz Tactile Circular Jog Wheel (Timeline Scrub / Brush Size / App Zoom / Scroll / Undo)

struct WorkJogWheelRepresentable: UIViewRepresentable {
	let centerLabel: String
	let accentColor: UIColor
	let onTick: (Int) -> Void
	let onCenterTap: () -> Void

	func makeUIView(context: Context) -> WorkJogWheelUIView {
		let v = WorkJogWheelUIView()
		v.centerLabel = centerLabel
		v.accentColor = accentColor
		v.onTick = onTick
		v.onCenterTap = onCenterTap
		return v
	}

	func updateUIView(_ uiView: WorkJogWheelUIView, context: Context) {
		uiView.centerLabel = centerLabel
		uiView.accentColor = accentColor
		uiView.onTick = onTick
		uiView.onCenterTap = onCenterTap
		uiView.setNeedsDisplay()
	}
}

final class WorkJogWheelUIView: UIView {
	var centerLabel: String = "PLAY"
	var accentColor: UIColor = UIColor(red: 0.20, green: 0.78, blue: 1.0, alpha: 1.0)
	var onTick: ((Int) -> Void)?
	var onCenterTap: (() -> Void)?

	private var visualAngle: CGFloat = 0
	private var lastTouchAngle: CGFloat?
	private var accumulatedAngle: CGFloat = 0
	private var isTouchingRing: Bool = false
	private var isTouchingCenter: Bool = false
	private var lastTickDirection: Int = 0
	private let selectionFeedback = UISelectionFeedbackGenerator()
	private let tickAngleThreshold: CGFloat = 0.24 // ~13.7 deg per crisp detent tick

	override init(frame: CGRect) {
		super.init(frame: frame)
		backgroundColor = .clear
		isOpaque = false
		isMultipleTouchEnabled = false
	}

	required init?(coder: NSCoder) {
		super.init(coder: coder)
		backgroundColor = .clear
		isOpaque = false
	}

	override func touchesBegan(_ touches: Set<UITouch>, with event: UIEvent?) {
		guard let t = touches.first else { return }
		let p = t.location(in: self)
		let center = CGPoint(x: bounds.midX, y: bounds.midY)
		let outerR = min(bounds.width, bounds.height) * 0.48
		let innerR = outerR * 0.43
		let dist = hypot(p.x - center.x, p.y - center.y)

		selectionFeedback.prepare()

		if dist <= innerR {
			isTouchingCenter = true
			isTouchingRing = false
			setNeedsDisplay()
		} else if dist <= outerR + 12 {
			isTouchingRing = true
			isTouchingCenter = false
			lastTouchAngle = atan2(p.y - center.y, p.x - center.x)
			accumulatedAngle = 0
			setNeedsDisplay()
		}
	}

	override func touchesMoved(_ touches: Set<UITouch>, with event: UIEvent?) {
		guard isTouchingRing, let t = touches.first else { return }
		let p = t.location(in: self)
		let center = CGPoint(x: bounds.midX, y: bounds.midY)
		let currentAngle = atan2(p.y - center.y, p.x - center.x)

		if let prev = lastTouchAngle {
			var delta = currentAngle - prev
			while delta > .pi { delta -= 2 * .pi }
			while delta < -.pi { delta += 2 * .pi }

			visualAngle += delta
			accumulatedAngle += delta

			while accumulatedAngle >= tickAngleThreshold {
				accumulatedAngle -= tickAngleThreshold
				lastTickDirection = 1
				selectionFeedback.selectionChanged()
				onTick?(1)
			}
			while accumulatedAngle <= -tickAngleThreshold {
				accumulatedAngle += tickAngleThreshold
				lastTickDirection = -1
				selectionFeedback.selectionChanged()
				onTick?(-1)
			}
		}
		lastTouchAngle = currentAngle
		setNeedsDisplay()
	}

	override func touchesEnded(_ touches: Set<UITouch>, with event: UIEvent?) {
		if isTouchingCenter, let t = touches.first {
			let p = t.location(in: self)
			let center = CGPoint(x: bounds.midX, y: bounds.midY)
			let innerR = min(bounds.width, bounds.height) * 0.48 * 0.46
			if hypot(p.x - center.x, p.y - center.y) <= innerR + 8 {
				onCenterTap?()
			}
		}
		resetTouch()
	}

	override func touchesCancelled(_ touches: Set<UITouch>, with event: UIEvent?) {
		resetTouch()
	}

	private func resetTouch() {
		isTouchingRing = false
		isTouchingCenter = false
		lastTouchAngle = nil
		accumulatedAngle = 0
		setNeedsDisplay()
	}

	override func draw(_ rect: CGRect) {
		guard let ctx = UIGraphicsGetCurrentContext() else { return }
		let center = CGPoint(x: rect.midX, y: rect.midY)
		let outerR = min(rect.width, rect.height) * 0.48
		let innerR = outerR * 0.43

		// Outer metallic dial ring
		let outerRect = CGRect(x: center.x - outerR, y: center.y - outerR, width: outerR * 2, height: outerR * 2)
		ctx.setFillColor(UIColor(red: 0.08, green: 0.09, blue: 0.13, alpha: 0.92).cgColor)
		ctx.fillEllipse(in: outerRect)

		// Active ring glow when spinning
		ctx.setStrokeColor((isTouchingRing ? accentColor : UIColor.white.withAlphaComponent(0.28)).cgColor)
		ctx.setLineWidth(isTouchingRing ? 2.4 : 1.4)
		ctx.strokeEllipse(in: outerRect)

		// 24 Rotating knurled ticks
		let tickCount = 24
		let tickInner = outerR * 0.78
		let tickOuter = outerR * 0.92
		for i in 0..<tickCount {
			let a = visualAngle + CGFloat(i) * (2 * .pi / CGFloat(tickCount))
			let isMajor = (i % 6 == 0)
			let p1 = CGPoint(x: center.x + cos(a) * (isMajor ? tickInner - 4 : tickInner), y: center.y + sin(a) * (isMajor ? tickInner - 4 : tickInner))
			let p2 = CGPoint(x: center.x + cos(a) * tickOuter, y: center.y + sin(a) * tickOuter)
			ctx.setStrokeColor((isMajor ? accentColor.withAlphaComponent(0.95) : UIColor.white.withAlphaComponent(0.32)).cgColor)
			ctx.setLineWidth(isMajor ? 2.4 : 1.2)
			ctx.setLineCap(.round)
			ctx.move(to: p1)
			ctx.addLine(to: p2)
			ctx.strokePath()
		}

		// Finger position thumb dimple on the dial
		let dimpleR = (innerR + outerR) * 0.50
		let dimpleCenter = CGPoint(x: center.x + cos(visualAngle - .pi / 2) * dimpleR, y: center.y + sin(visualAngle - .pi / 2) * dimpleR)
		let dRad: CGFloat = 8.5
		let dimpleRect = CGRect(x: dimpleCenter.x - dRad, y: dimpleCenter.y - dRad, width: dRad * 2, height: dRad * 2)
		ctx.setFillColor((isTouchingRing ? accentColor : accentColor.withAlphaComponent(0.55)).cgColor)
		ctx.fillEllipse(in: dimpleRect)
		ctx.setStrokeColor(UIColor.white.withAlphaComponent(0.75).cgColor)
		ctx.setLineWidth(1.2)
		ctx.strokeEllipse(in: dimpleRect)

		// Center Action Button
		let hubRect = CGRect(x: center.x - innerR, y: center.y - innerR, width: innerR * 2, height: innerR * 2)
		ctx.setFillColor((isTouchingCenter ? accentColor.withAlphaComponent(0.65) : UIColor(red: 0.14, green: 0.16, blue: 0.22, alpha: 0.96)).cgColor)
		ctx.fillEllipse(in: hubRect)
		ctx.setStrokeColor((isTouchingCenter ? UIColor.white : accentColor.withAlphaComponent(0.60)).cgColor)
		ctx.setLineWidth(1.6)
		ctx.strokeEllipse(in: hubRect)

		let pStyle = NSMutableParagraphStyle()
		pStyle.alignment = .center
		let attrs: [NSAttributedString.Key: Any] = [
			.font: UIFont.systemFont(ofSize: 11, weight: .bold),
			.foregroundColor: UIColor.white,
			.paragraphStyle: pStyle
		]
		let ns = centerLabel as NSString
		let sz = ns.size(withAttributes: attrs)
		ns.draw(at: CGPoint(x: hubRect.midX - sz.width / 2, y: hubRect.midY - sz.height / 2), withAttributes: attrs)
	}
}

// MARK: - One-Hand Smooth Scroll Pad (Drag Up/Down or Left/Right for Instant Wheel Output)

struct WorkScrollStripRepresentable: UIViewRepresentable {
	let onScroll: (Int32, Int32) -> Void

	func makeUIView(context: Context) -> WorkScrollStripUIView {
		let v = WorkScrollStripUIView()
		v.onScroll = onScroll
		return v
	}

	func updateUIView(_ uiView: WorkScrollStripUIView, context: Context) {
		uiView.onScroll = onScroll
	}
}

final class WorkScrollStripUIView: UIView {
	var onScroll: ((Int32, Int32) -> Void)?

	private var lastPoint: CGPoint?
	private var accumY: CGFloat = 0
	private var accumX: CGFloat = 0
	private var isActive: Bool = false

	override init(frame: CGRect) {
		super.init(frame: frame)
		backgroundColor = .clear
		isOpaque = false
	}

	required init?(coder: NSCoder) {
		super.init(coder: coder)
		backgroundColor = .clear
		isOpaque = false
	}

	override func touchesBegan(_ touches: Set<UITouch>, with event: UIEvent?) {
		guard let t = touches.first else { return }
		lastPoint = t.location(in: self)
		accumY = 0
		accumX = 0
		isActive = true
		setNeedsDisplay()
	}

	override func touchesMoved(_ touches: Set<UITouch>, with event: UIEvent?) {
		guard let t = touches.first, let prev = lastPoint else { return }
		let cur = t.location(in: self)
		let dx = cur.x - prev.x
		let dy = cur.y - prev.y
		lastPoint = cur

		accumY += dy
		accumX += dx

		let stepPts: CGFloat = 5.0
		var sendY: Int32 = 0
		var sendX: Int32 = 0

		while abs(accumY) >= stepPts {
			let s: CGFloat = accumY > 0 ? 1 : -1
			accumY -= s * stepPts
			// Dragging finger up scrolls page down (natural touch scroll)
			sendY += Int32(s * 65)
		}
		while abs(accumX) >= stepPts * 2.0 {
			let s: CGFloat = accumX > 0 ? 1 : -1
			accumX -= s * stepPts * 2.0
			sendX += Int32(-s * 65)
		}
		if sendX != 0 || sendY != 0 {
			onScroll?(sendX, sendY)
		}
	}

	override func touchesEnded(_ touches: Set<UITouch>, with event: UIEvent?) {
		isActive = false
		lastPoint = nil
		setNeedsDisplay()
	}

	override func touchesCancelled(_ touches: Set<UITouch>, with event: UIEvent?) {
		isActive = false
		lastPoint = nil
		setNeedsDisplay()
	}

	override func draw(_ rect: CGRect) {
		guard let ctx = UIGraphicsGetCurrentContext() else { return }
		let path = UIBezierPath(roundedRect: rect.insetBy(dx: 0.5, dy: 0.5), cornerRadius: 7)
		let cyan = UIColor(red: 0.20, green: 0.78, blue: 1.0, alpha: 1.0)
		ctx.setFillColor((isActive ? cyan.withAlphaComponent(0.32) : UIColor.white.withAlphaComponent(0.13)).cgColor)
		ctx.addPath(path.cgPath)
		ctx.fillPath()
		ctx.setStrokeColor((isActive ? cyan : UIColor.white.withAlphaComponent(0.28)).cgColor)
		ctx.setLineWidth(isActive ? 1.5 : 0.9)
		ctx.addPath(path.cgPath)
		ctx.strokePath()

		let pStyle = NSMutableParagraphStyle()
		pStyle.alignment = .center
		let attrs: [NSAttributedString.Key: Any] = [
			.font: UIFont.systemFont(ofSize: 11, weight: .bold),
			.foregroundColor: isActive ? cyan : UIColor.white.withAlphaComponent(0.90),
			.paragraphStyle: pStyle
		]
		let ns = "⇅ SCR" as NSString
		let sz = ns.size(withAttributes: attrs)
		ns.draw(at: CGPoint(x: rect.midX - sz.width / 2, y: rect.midY - sz.height / 2), withAttributes: attrs)
	}
}

// MARK: - 0ms UIKit Touch-Hold / Auto-Repeat Button (Zero SwiftUI DragGesture Scroll Conflict!)

struct WorkHoldKeyButton: UIViewRepresentable {
	let title: String
	let sfSymbol: String?
	let accentColor: UIColor
	let isActiveHighlight: Bool
	let autoRepeat: Bool
	let onDown: () -> Void
	let onUp: () -> Void

	func makeUIView(context: Context) -> WorkHoldKeyUIView {
		let v = WorkHoldKeyUIView()
		v.title = title
		v.sfSymbol = sfSymbol
		v.accentColor = accentColor
		v.isActiveHighlight = isActiveHighlight
		v.autoRepeat = autoRepeat
		v.onDown = onDown
		v.onUp = onUp
		return v
	}

	func updateUIView(_ uiView: WorkHoldKeyUIView, context: Context) {
		uiView.title = title
		uiView.sfSymbol = sfSymbol
		uiView.accentColor = accentColor
		uiView.isActiveHighlight = isActiveHighlight
		uiView.autoRepeat = autoRepeat
		uiView.onDown = onDown
		uiView.onUp = onUp
		uiView.setNeedsDisplay()
	}
}

final class WorkHoldKeyUIView: UIView {
	var title: String = ""
	var sfSymbol: String? = nil
	var accentColor: UIColor = UIColor(red: 0.20, green: 0.78, blue: 1.0, alpha: 1.0)
	var isActiveHighlight: Bool = false
	var autoRepeat: Bool = false
	var onDown: (() -> Void)?
	var onUp: (() -> Void)?

	private var isPressed: Bool = false
	private var repeatDelayWork: DispatchWorkItem?
	private var repeatTimer: Timer?

	override init(frame: CGRect) {
		super.init(frame: frame)
		backgroundColor = .clear
		isOpaque = false
	}

	required init?(coder: NSCoder) {
		super.init(coder: coder)
		backgroundColor = .clear
		isOpaque = false
	}

	deinit {
		stopRepeat()
	}

	override func touchesBegan(_ touches: Set<UITouch>, with event: UIEvent?) {
		guard !isPressed else { return }
		isPressed = true
		UIImpactFeedbackGenerator(style: .light).impactOccurred()
		onDown?()
		setNeedsDisplay()

		if autoRepeat {
			let work = DispatchWorkItem { [weak self] in
				guard let self = self, self.isPressed else { return }
				self.repeatTimer?.invalidate()
				self.repeatTimer = Timer.scheduledTimer(withTimeInterval: 0.068, repeats: true) { [weak self] _ in
					guard let self = self, self.isPressed else { return }
					self.onDown?()
				}
			}
			repeatDelayWork = work
			DispatchQueue.main.asyncAfter(deadline: .now() + 0.32, execute: work)
		}
	}

	override func touchesEnded(_ touches: Set<UITouch>, with event: UIEvent?) {
		releaseIfPressed()
	}

	override func touchesCancelled(_ touches: Set<UITouch>, with event: UIEvent?) {
		releaseIfPressed()
	}

	private func releaseIfPressed() {
		stopRepeat()
		guard isPressed else { return }
		isPressed = false
		onUp?()
		setNeedsDisplay()
	}

	private func stopRepeat() {
		repeatDelayWork?.cancel()
		repeatDelayWork = nil
		repeatTimer?.invalidate()
		repeatTimer = nil
	}

	override func draw(_ rect: CGRect) {
		guard let ctx = UIGraphicsGetCurrentContext() else { return }
		let lit = isPressed || isActiveHighlight
		let path = UIBezierPath(roundedRect: rect.insetBy(dx: 0.5, dy: 0.5), cornerRadius: 7)
		ctx.setFillColor((lit ? accentColor.withAlphaComponent(0.75) : UIColor.white.withAlphaComponent(0.14)).cgColor)
		ctx.addPath(path.cgPath)
		ctx.fillPath()

		ctx.setStrokeColor((lit ? accentColor : UIColor.white.withAlphaComponent(0.24)).cgColor)
		ctx.setLineWidth(lit ? 1.5 : 0.8)
		ctx.addPath(path.cgPath)
		ctx.strokePath()

		let textCol: UIColor = lit ? .black : .white
		if let sym = sfSymbol, !sym.isEmpty, let raw = UIImage(systemName: sym) {
			let img = raw.withConfiguration(UIImage.SymbolConfiguration(pointSize: title.isEmpty ? 13 : 11, weight: .bold))
				.withTintColor(textCol, renderingMode: .alwaysOriginal)
			if title.isEmpty {
				img.draw(at: CGPoint(x: rect.midX - img.size.width / 2, y: rect.midY - img.size.height / 2))
				return
			}
			let tAttrs: [NSAttributedString.Key: Any] = [
				.font: UIFont.systemFont(ofSize: 10, weight: .bold),
				.foregroundColor: textCol
			]
			let tSz = (title as NSString).size(withAttributes: tAttrs)
			let totalW = img.size.width + 3 + tSz.width
			let sx = rect.midX - totalW / 2
			img.draw(at: CGPoint(x: sx, y: rect.midY - img.size.height / 2))
			(title as NSString).draw(at: CGPoint(x: sx + img.size.width + 3, y: rect.midY - tSz.height / 2), withAttributes: tAttrs)
		} else {
			let pStyle = NSMutableParagraphStyle()
			pStyle.alignment = .center
			let attrs: [NSAttributedString.Key: Any] = [
				.font: UIFont.systemFont(ofSize: title.count > 4 ? 10 : 11, weight: .bold),
				.foregroundColor: textCol,
				.paragraphStyle: pStyle
			]
			let ns = title as NSString
			let sz = ns.size(withAttributes: attrs)
			ns.draw(at: CGPoint(x: rect.midX - sz.width / 2, y: rect.midY - sz.height / 2), withAttributes: attrs)
		}
	}
}
