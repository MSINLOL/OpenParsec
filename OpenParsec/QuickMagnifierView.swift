import SwiftUI
import UIKit
import MetalKit
import GLKit

// MARK: - Metal Secondary Surface View for 60/120fps GPU Magnifier Lens

final class MagnifierMetalHostView: UIView {
	override class var layerClass: AnyClass { CAMetalLayer.self }

	var metalLayer: CAMetalLayer {
		return layer as! CAMetalLayer
	}

	func configure(device: MTLDevice) {
		metalLayer.device = device
		metalLayer.pixelFormat = .bgra8Unorm
		metalLayer.framebufferOnly = true
		metalLayer.presentsWithTransaction = false
		metalLayer.contentsScale = UIScreen.main.scale
		updateDrawableSize()
	}

	override func layoutSubviews() {
		super.layoutSubviews()
		updateDrawableSize()
	}

	func updateDrawableSize() {
		let scale = UIScreen.main.scale
		let w = max(4, (bounds.width * scale).rounded())
		let h = max(4, (bounds.height * scale).rounded())
		let target = CGSize(width: w, height: h)
		if metalLayer.drawableSize != target {
			metalLayer.drawableSize = target
		}
	}
}

private struct MagnifierMetalSurface: UIViewRepresentable {
	let controller: ParsecViewController
	let targetPoint: CGPoint
	let zoom: CGFloat
	let lensDiameter: CGFloat

	func makeUIView(context: Context) -> UIView {
		if let renderer = controller.metalRenderer {
			let v = MagnifierMetalHostView(frame: CGRect(x: 0, y: 0, width: lensDiameter, height: lensDiameter))
			v.isUserInteractionEnabled = false
			v.backgroundColor = UIColor(red: 0.05, green: 0.06, blue: 0.09, alpha: 1.0)
			v.configure(device: renderer.device)
			let uv = controller.streamUVRect(forViewPoint: targetPoint, zoom: zoom, lensSize: CGSize(width: lensDiameter, height: lensDiameter))
			renderer.setMagnifier(layer: v.metalLayer, uvRect: uv)
			return v
		} else {
			// OpenGL fallback image view
			let iv = UIImageView(frame: CGRect(x: 0, y: 0, width: lensDiameter, height: lensDiameter))
			iv.isUserInteractionEnabled = false
			iv.contentMode = .scaleAspectFill
			iv.backgroundColor = UIColor(red: 0.05, green: 0.06, blue: 0.09, alpha: 1.0)
			return iv
		}
	}

	func updateUIView(_ uiView: UIView, context: Context) {
		if let metalView = uiView as? MagnifierMetalHostView, let renderer = controller.metalRenderer {
			metalView.updateDrawableSize()
			let uv = controller.streamUVRect(forViewPoint: targetPoint, zoom: zoom, lensSize: CGSize(width: lensDiameter, height: lensDiameter))
			renderer.setMagnifier(layer: metalView.metalLayer, uvRect: uv)
		} else if let iv = uiView as? UIImageView,
				  let glk = (controller.glkView as? ParsecGLKViewController)?.glkView {
			let uv = controller.streamUVRect(forViewPoint: targetPoint, zoom: zoom, lensSize: CGSize(width: lensDiameter, height: lensDiameter))
			let snap = glk.snapshot
			if let cg = snap.cgImage {
				let rw = CGFloat(cg.width)
				let rh = CGFloat(cg.height)
				let crop = CGRect(
					x: max(0, min(rw - 2, uv.origin.x * rw)),
					y: max(0, min(rh - 2, uv.origin.y * rh)),
					width: max(2, min(rw, uv.size.width * rw)),
					height: max(2, min(rh, uv.size.height * rh))
				)
				if let cropped = cg.cropping(to: crop) {
					iv.image = UIImage(cgImage: cropped)
				}
			}
		}
	}

	static func dismantleUIView(_ uiView: UIView, coordinator: ()) {
		// Weak reference on renderer guarantees cleanup; explicit nil avoids lingering redraws.
		if let mv = uiView as? MagnifierMetalHostView {
			mv.metalLayer.isHidden = true
		}
	}
}

// MARK: - Interactive Draggable Glass Magnifier Lens Overlay (v7)

struct QuickMagnifierOverlay: View {
	let controller: ParsecViewController
	@Binding var isPresented: Bool
	@ObservedObject var settings = SettingsStore.shared

	@State private var normalizedCenter: CGPoint = CGPoint(x: 0.5, y: 0.45)
	@State private var dragStartCenter: CGPoint? = nil
	@State private var zoomLevel: CGFloat = CGFloat(SettingsHandler.magnifierZoomLevel)
	@State private var clickFlash: Bool = false

	private var accent: Color { settings.appAccent.color }
	private var diameter: CGFloat { CGFloat(max(120, min(230, settings.magnifierSize))) }

	var body: some View {
		GeometryReader { geo in
			let w = max(1, geo.size.width)
			let h = max(1, geo.size.height)
			let cx = max(24, min(w - 24, normalizedCenter.x * w))
			let cy = max(24, min(h - 24, normalizedCenter.y * h))
			let targetPt = CGPoint(x: cx, y: cy)
			let showPillAbove = cy > h - (diameter * 0.5 + 78)

			ZStack {
				// Circular live magnified lens
				ZStack {
					MagnifierMetalSurface(
						controller: controller,
						targetPoint: targetPt,
						zoom: zoomLevel,
						lensDiameter: diameter
					)
					.frame(width: diameter, height: diameter)
					.clipShape(Circle())

					// Precision crosshair
					ZStack {
						Rectangle()
							.fill(accent.opacity(0.65))
							.frame(width: 24, height: 1)
						Rectangle()
							.fill(accent.opacity(0.65))
							.frame(width: 1, height: 24)
						Circle()
							.stroke(clickFlash ? Color.green : accent, lineWidth: clickFlash ? 2.5 : 1.5)
							.frame(width: 10, height: 10)
						Circle()
							.fill(Color.white)
							.frame(width: 2.5, height: 2.5)
					}
					.allowsHitTesting(false)

					// Subtle glass rim + live zoom badge
					Circle()
						.stroke(
							LinearGradient(
								gradient: Gradient(colors: [accent, Color.white.opacity(0.75), accent.opacity(0.55)]),
								startPoint: .topLeading,
								endPoint: .bottomTrailing
							),
							lineWidth: 3
						)
						.frame(width: diameter, height: diameter)
						.shadow(color: Color.black.opacity(0.65), radius: 12, x: 0, y: 4)

					VStack {
						Text(String(format: "%.1fx", zoomLevel))
							.font(.system(size: 10, weight: .bold, design: .monospaced))
							.foregroundColor(.white)
							.padding(.horizontal, 7)
							.padding(.vertical, 2)
							.background(Color.black.opacity(0.72))
							.clipShape(Capsule())
							.padding(.top, 8)
						Spacer()
					}
					.frame(width: diameter, height: diameter)
					.allowsHitTesting(false)
				}
				.contentShape(Circle())
				.position(x: cx, y: cy)
				.gesture(
					DragGesture(minimumDistance: 1)
						.onChanged { val in
							if dragStartCenter == nil {
								dragStartCenter = CGPoint(x: cx, y: cy)
							}
							let start = dragStartCenter ?? CGPoint(x: cx, y: cy)
							let nx = max(0.02, min(0.98, (start.x + val.translation.width) / w))
							let ny = max(0.02, min(0.98, (start.y + val.translation.height) / h))
							normalizedCenter = CGPoint(x: nx, y: ny)
							controller.magnifierHover(atViewPoint: CGPoint(x: nx * w, y: ny * h))
						}
						.onEnded { _ in
							dragStartCenter = nil
						}
				)
				.onTapGesture(count: 2) {
					performClick(at: targetPt, rightClick: false)
				}

				// Attached compact precision toolbar pill (auto-flips above when near bottom edge)
				HStack(spacing: 6) {
					Button(action: { performClick(at: targetPt, rightClick: false) }) {
						Text("LMB")
							.font(.system(size: 11, weight: .bold))
							.foregroundColor(.black)
							.padding(.horizontal, 10)
							.padding(.vertical, 6)
							.background(accent)
							.cornerRadius(8)
					}

					Button(action: { performClick(at: targetPt, rightClick: true) }) {
						Text("RMB")
							.font(.system(size: 11, weight: .bold))
							.foregroundColor(.white)
							.padding(.horizontal, 9)
							.padding(.vertical, 6)
							.background(Color.white.opacity(0.18))
							.cornerRadius(8)
					}

					Button(action: { adjustZoom(-0.5) }) {
						Image(systemName: "minus")
							.font(.system(size: 11, weight: .bold))
							.foregroundColor(.white)
							.frame(width: 26, height: 26)
							.background(Color.white.opacity(0.14))
							.cornerRadius(7)
					}

					Button(action: { adjustZoom(0.5) }) {
						Image(systemName: "plus")
							.font(.system(size: 11, weight: .bold))
							.foregroundColor(.white)
							.frame(width: 26, height: 26)
							.background(Color.white.opacity(0.14))
							.cornerRadius(7)
					}

					Button(action: {
						controller.metalRenderer?.setMagnifier(layer: nil, uvRect: nil)
						isPresented = false
					}) {
						Image(systemName: "xmark")
							.font(.system(size: 11, weight: .bold))
							.foregroundColor(.white)
							.frame(width: 26, height: 26)
							.background(Color.red.opacity(0.75))
							.cornerRadius(7)
					}
				}
				.padding(.horizontal, 8)
				.padding(.vertical, 6)
				.background(Color.black.opacity(0.84))
				.overlay(Capsule().stroke(accent.opacity(0.55), lineWidth: 1))
				.clipShape(Capsule())
				.shadow(color: Color.black.opacity(0.5), radius: 8, x: 0, y: 3)
				.position(
					x: max(125, min(w - 125, cx)),
					y: showPillAbove ? max(36, cy - diameter * 0.5 - 30) : min(h - 36, cy + diameter * 0.5 + 30)
				)
				.gesture(
					DragGesture(minimumDistance: 2)
						.onChanged { val in
							if dragStartCenter == nil {
								dragStartCenter = CGPoint(x: cx, y: cy)
							}
							let start = dragStartCenter ?? CGPoint(x: cx, y: cy)
							let nx = max(0.02, min(0.98, (start.x + val.translation.width) / w))
							let ny = max(0.02, min(0.98, (start.y + val.translation.height) / h))
							normalizedCenter = CGPoint(x: nx, y: ny)
							controller.magnifierHover(atViewPoint: CGPoint(x: nx * w, y: ny * h))
						}
						.onEnded { _ in
							dragStartCenter = nil
						}
				)
			}
			.onAppear {
				zoomLevel = CGFloat(settings.magnifierZoomLevel)
				let initPt = controller.currentCursorViewPoint()
				if w > 10 && h > 10 && initPt.x > 1 && initPt.y > 1 {
					normalizedCenter = CGPoint(
						x: max(0.15, min(0.85, initPt.x / w)),
						y: max(0.15, min(0.85, initPt.y / h))
					)
				}
			}
			.onDisappear {
				controller.metalRenderer?.setMagnifier(layer: nil, uvRect: nil)
			}
		}
		.edgesIgnoringSafeArea(.all)
	}

	private func adjustZoom(_ delta: CGFloat) {
		let next = max(1.8, min(6.0, zoomLevel + delta))
		zoomLevel = next
		settings.magnifierZoomLevel = Double(next)
		UIImpactFeedbackGenerator(style: .light).impactOccurred()
	}

	private func performClick(at point: CGPoint, rightClick: Bool) {
		controller.magnifierClick(atViewPoint: point, rightClick: rightClick)
		UIImpactFeedbackGenerator(style: .medium).impactOccurred()
		clickFlash = true
		DispatchQueue.main.asyncAfter(deadline: .now() + 0.16) {
			clickFlash = false
		}
	}
}
