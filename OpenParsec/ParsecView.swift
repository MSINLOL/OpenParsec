import SwiftUI
import ParsecSDK
import Foundation
import AVFoundation
import Combine

struct ParsecStatusBar: View {
	@Binding var showMenu: Bool
	@State var metricInfo: String = "Loading..."
	@State var renderInfo = ""
	@Binding var showDCAlert: Bool
	@Binding var DCAlertText: String
	@Binding var isReconnecting: Bool
	@Binding var connectionLost: Bool
	@Binding var waitingForNetwork: Bool
	@Binding var waitingForStream: Bool
	@State var networkFailureSince: Date?
	@State var frameHeld = false
	@State var parsecViewController: ParsecViewController?
	@State var wasDisconnected: Bool = true
	@State var liveSince: CFTimeInterval?
	@State var seenInterfaceChanges = NetworkWatcher.shared.interfaceChanges
	@ObservedObject var settingsStore = SettingsStore.shared
	let timer = Timer.publish(every: 0.5, on: .main, in: .common).autoconnect()
	let onSilentDisconnect: () -> Void

	init(showMenu: Binding<Bool>, showDCAlert: Binding<Bool>, DCAlertText: Binding<String>, parsecViewController: ParsecViewController, isReconnecting: Binding<Bool>, connectionLost: Binding<Bool>, waitingForNetwork: Binding<Bool>, waitingForStream: Binding<Bool>, onSilentDisconnect: @escaping () -> Void) {
		_showMenu = showMenu
		_showDCAlert = showDCAlert
		_DCAlertText = DCAlertText
		_isReconnecting = isReconnecting
		_connectionLost = connectionLost
		_waitingForNetwork = waitingForNetwork
		_waitingForStream = waitingForStream
		self.parsecViewController = parsecViewController
		self.onSilentDisconnect = onSilentDisconnect
	}

	private var hudLeadingInset: CGFloat {
		let left = (UIApplication.shared.connectedScenes.first(where: { $0.activationState == .foregroundActive }) as? UIWindowScene)?
			.windows.first(where: { $0.isKeyWindow })?.safeAreaInsets.left ?? 0
		return max(10, left + 4)
	}

	private var hudTrailingInset: CGFloat {
		let right = (UIApplication.shared.connectedScenes.first(where: { $0.activationState == .foregroundActive }) as? UIWindowScene)?
			.windows.first(where: { $0.isKeyWindow })?.safeAreaInsets.right ?? 0
		return max(10, right + 4)
	}

	var body: some View {
		// Overlay elements (completely suppressed when user toggles Hide All Stats)
		if !settingsStore.hideAllStats && (showMenu || settingsStore.alwaysShowStatus) {
			VStack {
				Text(metricInfo)
					.frame(minWidth: 200, maxWidth: .infinity, maxHeight: 20)
					.multilineTextAlignment(.leading)
					.font(.system(size: 10))
					.lineSpacing(20)
					.lineLimit(nil)
				if !renderInfo.isEmpty {
					Text(renderInfo)
						.frame(minWidth: 200, maxWidth: .infinity, maxHeight: 20)
						.font(.system(size: 10))
				}
			}
			.background(Rectangle().fill(settingsStore.appTheme.promptBackground.opacity(0.78)))
			.foregroundColor(settingsStore.appTheme.foreground)
			.frame(maxHeight: .infinity, alignment: .top)
			.zIndex(1)
			.edgesIgnoringSafeArea(.all)

		}
		EmptyView()
			.onReceive(timer) { _ in
				poll()
			}
	}

	var deviceState: String {
		var state = ProcessInfo.processInfo.isLowPowerModeEnabled ? "    Low Power" : ""
		switch ProcessInfo.processInfo.thermalState {
		case .fair: state += "    Warm"
		case .serious: state += "    Hot"
		case .critical: state += "    Very Hot"
		default: break
		}
		return state
	}

	func holdFrame(_ hold: Bool) {
		var pumping = false
		if #available(iOS 15.0, *) { pumping = PictureInPictureManager.shared.isPumping }
		if hold {
			frameHeld = true
			if !pumping { ParsecBackgroundManager.shared.glkViewController?.isPaused = true }
		} else if frameHeld {
			frameHeld = false
			if !pumping { ParsecBackgroundManager.shared.glkViewController?.isPaused = false }
		}
	}

	func pictureBack() {
		guard isReconnecting, liveSince != nil else { return }
		ParsecBackgroundManager.shared.onNextFrame = nil
		liveSince = nil
		withAnimation(.easeOut(duration: 0.3)) {
			isReconnecting = false
			waitingForStream = false
		}
		appNote("[reconnect] picture back")
	}

	func poll() {
		guard UIApplication.shared.applicationState != .inactive else { return }
		if showDCAlert || ParsecBackgroundManager.shared.isPaused || ParsecBackgroundManager.shared.endedByUser {
			return
		}

		var pcs = ParsecClientStatus()
		var status = CParsec.getStatusEx(&pcs)

		var pipActive = false
		if #available(iOS 15.0, *) {
			pipActive = PictureInPictureManager.shared.isPiPActive
		}
		let offline = NetworkWatcher.shared.noNetwork

		if waitingForNetwork {
			if offline {
				holdFrame(true)
				return
			}
			waitingForNetwork = false
			ParsecBackgroundManager.shared.resumedAt = Date()
			if let peerId = ParsecBackgroundManager.shared.lastPeerId {
				let mgr = ParsecBackgroundManager.shared
				mgr.reconnectAttempts = 1
				appNote("[reconnect] network back, reconnecting")
				isReconnecting = true
				parsecViewController?.resetKeyState()
				CParsec.reconnect(peerId)
				mgr.reconnectStartTime = Date()
				return
			}
		}

		if status == PARSEC_OK && !isReconnecting && !pipActive {
			if offline {
				appNote("[stream] no network, not waiting on sdk")
				status = NETWORK_ERR_INTERRUPTED
			} else if SettingsHandler.autoReconnect && NetworkWatcher.shared.interfaceChanges != seenInterfaceChanges {
				appNote("[stream] network interface changed, reconnecting")
				status = NETWORK_ERR_INTERRUPTED
			}
		}
		seenInterfaceChanges = NetworkWatcher.shared.interfaceChanges

		if status == PARSEC_OK && pcs.networkFailure && !isReconnecting && !pipActive {
			if networkFailureSince == nil { networkFailureSince = Date() }
			let lost = Date().timeIntervalSince(networkFailureSince!)
			let justResumed = Date().timeIntervalSince(ParsecBackgroundManager.shared.resumedAt ?? .distantPast) < 10
			connectionLost = true
			if lost >= SettingsHandler.networkFailReconnectSec || justResumed {
				networkFailureSince = nil
				connectionLost = false
				ParsecBackgroundManager.shared.resumedAt = nil
				status = NETWORK_ERR_INTERRUPTED
				appNote("[stream] network failure held (\(String(format: "%.1f", lost))s), reconnecting")
			}
		} else {
			networkFailureSince = nil
			connectionLost = false
		}

		if status != PARSEC_OK {
			liveSince = nil
			waitingForStream = false
			ParsecBackgroundManager.shared.onNextFrame = nil
			holdFrame(true)
			if ParsecBackgroundManager.shared.isMarkedForReconnect {
				return
			}

			if offline && !pipActive {
				isReconnecting = false
				connectionLost = false
				if SettingsHandler.autoReconnect && ParsecBackgroundManager.shared.lastPeerId != nil {
					ParsecBackgroundManager.shared.reconnectAttempts = 0
					waitingForNetwork = true
					appNote("[stream] no network, waiting")
					return
				}
				appNote("[stream] ended, no network, alert")
				DCAlertText = "No network connection"
				showDCAlert = true
				return
			}

			let setupFailure = isReconnecting ? CParsec.setupError.flatMap { $0.at > ParsecBackgroundManager.shared.reconnectStartTime ? $0.line : nil } : nil

			if status == PARSEC_CONNECTING && isReconnecting && setupFailure == nil {
				if Date().timeIntervalSince(ParsecBackgroundManager.shared.reconnectStartTime) < 15 {
					return
				}
			}

			if status == CONNECT_WRN_APPROVAL && isReconnecting && setupFailure == nil {
				if Date().timeIntervalSince(ParsecBackgroundManager.shared.reconnectStartTime) < 60 {
					return
				}
			}

			// PiP: connection died (screen lock killed GPU). Kill connection+audio once,
			// subsequent polls exit via isMarkedForReconnect above.
			if pipActive {
				appNote("[stream] lost during picture in picture, status \(status.rawValue), reconnect owed")
				CParsec.disconnect()
				try? AVAudioSession.sharedInstance().setActive(false, options: .notifyOthersOnDeactivation)
				ParsecBackgroundManager.shared.connectionDidEnd()
				ParsecBackgroundManager.shared.markForReconnect()
				wasDisconnected = true
				return
			}

			if SettingsHandler.autoReconnect, !status.isPermanentFailure || (status == CONNECT_WRN_APPROVAL && setupFailure != nil), let peerId = ParsecBackgroundManager.shared.lastPeerId {
				let mgr = ParsecBackgroundManager.shared
				let maxRetries = max(1, SettingsHandler.maxAutoReconnectAttempts)
				if mgr.reconnectAttempts < maxRetries {
					let gap: TimeInterval = mgr.reconnectAttempts == 0 ? 0 : mgr.reconnectAttempts == 1 ? 1.5 : mgr.reconnectAttempts <= 3 ? 3.0 : 5.0
					if Date().timeIntervalSince(mgr.reconnectStartTime) < gap {
						return
					}
					mgr.reconnectAttempts += 1
					if mgr.reconnectAttempts >= 2 && SettingsHandler.transportProtocol == .autoBudToSctp {
						ConnectionOptimizer.shared.engageSctpFallback()
					}
					appNote("[reconnect] attempt \(mgr.reconnectAttempts)/\(maxRetries) (\(ConnectionOptimizer.shared.activeProtocolName)) after status \(status.rawValue)\(setupFailure.map { ", sdk setup failed: \($0)" } ?? "")")
					isReconnecting = true
					parsecViewController?.resetKeyState()
					CParsec.reconnect(peerId)
					mgr.reconnectStartTime = Date()
					return
				}
				mgr.reconnectAttempts = 0
			}

			isReconnecting = false
			wasDisconnected = true
			let silent = SettingsHandler.autoReconnect && !SettingsHandler.errorPrompts && !status.isPermanentFailure
			appNote("[stream] ended, status \(status.rawValue), \(silent ? "silent" : "alert")")
			if silent {
				// silent: auto-reconnect spent its retries, dont nag with an alert
				onSilentDisconnect()
			} else {
				DCAlertText = status.connectionMessage()
				showDCAlert = true
			}
			return
		}

		holdFrame(connectionLost)

		if isReconnecting {
			if liveSince == nil {
				liveSince = CACurrentMediaTime()
				withAnimation(.easeInOut(duration: 0.2)) { waitingForStream = true }
				ParsecBackgroundManager.shared.onNextFrame = { pictureBack() }
				ParsecBackgroundManager.shared.reconnectAttempts = 0
				appNote("[reconnect] live again")
				ParsecView.getHostUserData()
				// SDK forgets stream dims on reconnect, re-send them so the frame fills not corners
				if let vc = parsecViewController {
					CParsec.setFrame(vc.view.bounds.width, vc.view.bounds.height, UIScreen.main.scale)
				}
				ConnectionOptimizer.shared.applyNetworkProfileIfNeeded(force: true)
			}
			if CParsec.runningRenderer != .metal || CACurrentMediaTime() - liveSince! > 6 {
				pictureBack()
			}
		}

		// Always publish live telemetry for Mini Gaming Stats Badge & Anti-Lag v2 (Packet Loss + Jitter)
		let m = pcs.`self`.metrics.0
		let netMs = Double(m.networkLatency)
		let curMbps = Double(m.bitrate)
		StreamTelemetry.shared.networkMs = netMs
		StreamTelemetry.shared.drawFps = Int(round(CParsec.drawRate))
		StreamTelemetry.shared.bitrateMbps = curMbps
		StreamTelemetry.shared.isConnected = true

		ConnectionOptimizer.shared.ingestMetrics(
			networkMs: netMs,
			queuedFrames: m.queuedFrames,
			currentBitrateMbps: curMbps,
			packetsSent: m.packetsSent,
			fastRTs: m.fastRTs,
			slowRTs: m.slowRTs,
			codecH265: pcs.decoder.0.h265,
			networkFailure: pcs.networkFailure
		)

		if !SettingsHandler.hideAllStats && (showMenu || SettingsHandler.alwaysShowStatus) {
			let str = String.fromBuffer(&pcs.decoder.0.name.0, length: 16).trimmingCharacters(in: CharacterSet(charactersIn: "\0"))
			metricInfo = "Decode \(String(format: "%.2f", pcs.`self`.metrics.0.decodeLatency))ms    Encode \(String(format: "%.2f", pcs.`self`.metrics.0.encodeLatency))ms    Network \(String(format: "%.2f", pcs.`self`.metrics.0.networkLatency))ms \(NetworkWatcher.shared.interfaceDescription.capitalized)\(deviceState)    Bitrate \(String(format: "%.2f", pcs.`self`.metrics.0.bitrate))Mbps    Queue \(pcs.`self`.metrics.0.queuedFrames)    Draw \(String(format: "%.0f", CParsec.drawRate))fps \(CParsec.rendererName)    \(DataManager.model.encoderFPS > 0 ? "Host \(DataManager.model.encoderFPS)fps    " : "")\(pcs.decoder.0.h265 ? "H265" : "H264") \(pcs.decoder.0.width)x\(pcs.decoder.0.height) \(pcs.decoder.0.color444 ? "4:4:4" : "4:2:0") \(str)"
			renderInfo = SettingsHandler.showRenderStats && CParsec.runningRenderer == .metal ? CParsec.renderStats : ""
		}
	}


}

// CRITICAL: This class exists to PERSIST the ParsecViewController instance across SwiftUI view updates.
// Do not remove or change to a struct. If ParsecViewController is recreated, the keyboard responder chain breaks.
class ParsecSession: ObservableObject {
    let controller: ParsecViewController

    init() {
        self.controller = ParsecViewController()
    }
}

struct MenuRowsHeightKey: PreferenceKey {
	static let defaultValue: CGFloat = 0

	static func reduce(value: inout CGFloat, nextValue: () -> CGFloat) {
		value = max(value, nextValue())
	}
}

struct ParsecView: View {
	var controller: ContentView?

	@State var showDCAlert: Bool = false
	@State var DCAlertText: String = "Disconnected (reason unknown)"
	@State var metricInfo: String = "Loading..."

	@State var hideOverlay: Bool = false
	@State var hideKeyboardButton: Bool = false
	@AppStorage("keyboardHintShown") var keyboardHintShown: Bool = false
	@AppStorage("keyboardPanHintShown") var keyboardPanHintShown: Bool = false
	@State var hint: String?
	@State var showMenu: Bool = false
	@State var menuRowsHeight: CGFloat = 0
	@ScaledMetric var menuWidth: CGFloat = 230
	@AppStorage("menuSwipeHintShown") var menuSwipeHintShown: Bool = false

	@State var showKeyboard: Bool = false
	@State var showQuickTune: Bool = false
	@State var showDictationBar: Bool = false
	@State var showMagnifier: Bool = false
	@State var showGamepadOptionsSheet: Bool = false
	@State var zoomEnabled: Bool = false
	@Environment(\.verticalSizeClass) var verticalSizeClass

	@State var muted: Bool = false
	@State var preferH265: Bool = true
	@State var isReconnecting: Bool = false
	@State var connectionLost: Bool = false
	@State var showSettings: Bool = false
	@State var decoderAtOpen: DecoderPref = .h264
	@State var fpsAtOpen: Int = 0
	@State var pipAtOpen: Bool = false
	@State var resolutionAtOpen: ParsecResolution = .host
	@State var bitrateAtOpen: Int = 0
	@State var protocolAtOpen: TransportProtocolMode = .autoBudToSctp
	@State var autoProfilesAtOpen: Bool = true
	@State var wifiMbpsAtOpen: Int = 30
	@State var cellMbpsAtOpen: Int = 10
	@State var wifiFpsAtOpen: Int = 60
	@State var cellFpsAtOpen: Int = 60
	@State var waitingForNetwork: Bool = false
	@State var waitingForStream: Bool = false

	@State var resolutions: [ParsecResolution]
	@State var bitrates: [Int]

    // Persist the VC across view updates using StateObject.
    // CRITICAL: Changing this to @State or a simple var will break the keyboard after menu interactions.
	@StateObject var session = ParsecSession()

    // Observer shared state for updates
    @ObservedObject var dataModel = DataManager.model
	@ObservedObject var settingsStore = SettingsStore.shared
	@ObservedObject var gamepadStore = VirtualGamepadStore.shared
	@ObservedObject var workStore = WorkModeStore.shared
	@ObservedObject var optimizer = ConnectionOptimizer.shared
	@ObservedObject var direct = DirectConnectManager.shared

	private var accent: Color { settingsStore.appAccent.color }
	private var hudScale: CGFloat { CGFloat(settingsStore.hudButtonScale) }
	private var hudAlpha: Double { settingsStore.hudOpacity }

    // Computed property for convenience refactoring
    var parsecViewController: ParsecViewController {
        return session.controller
    }

	// @State var showDisplays: Bool = false

	init(_ controller: ContentView?) {
		self.controller = controller

		_muted = State(initialValue: SettingsHandler.startMuted)
		_zoomEnabled = State(initialValue: SettingsHandler.zoomEnabled)
		_resolutions = State(initialValue: ParsecResolution.resolutions)
		_bitrates = State(initialValue: ParsecResolution.bitrates)

    }

    // We need to set up the callback somewhere safer than init.
    // 'onAppear' is a good place, or inside the init of ParsecSession if possible (but it doesn't have access to binding).
    // Let's use onAppear/post.

	private var hudLeadingInset: CGFloat {
		let left = (UIApplication.shared.connectedScenes.first(where: { $0.activationState == .foregroundActive }) as? UIWindowScene)?
			.windows.first(where: { $0.isKeyWindow })?.safeAreaInsets.left ?? 0
		return max(10, left + 4)
	}

	private var hudTrailingInset: CGFloat {
		let right = (UIApplication.shared.connectedScenes.first(where: { $0.activationState == .foregroundActive }) as? UIWindowScene)?
			.windows.first(where: { $0.isKeyWindow })?.safeAreaInsets.right ?? 0
		return max(10, right + 4)
	}

	var body: some View {
		ZStack {

			UIViewControllerWrapper(self.parsecViewController)
				.zIndex(1)
				.prefersPersistentSystemOverlaysHidden()

			ParsecStatusBar(showMenu: $showMenu, showDCAlert: $showDCAlert, DCAlertText: $DCAlertText, parsecViewController: parsecViewController, isReconnecting: $isReconnecting, connectionLost: $connectionLost, waitingForNetwork: $waitingForNetwork, waitingForStream: $waitingForStream, onSilentDisconnect: { disconnect() })

			if isReconnecting || connectionLost || waitingForNetwork {
				VStack(spacing: 12) {
					VStack(spacing: 12) {
						if waitingForNetwork {
							Image(systemName: "wifi.slash")
								.font(.system(size: 34, weight: .medium))
								.foregroundColor(.white)
						} else {
							ActivityIndicator(isAnimating: .constant(true), style: .large, tint: .white)
						}
						Text(overlayTitle)
							.font(.system(size: 16, weight: .medium))
							.foregroundColor(.white)
							.id(waitingForStream)
							.transition(.opacity)
						if waitingForNetwork {
							Text("OpenParsec will reconnect when you're back online")
								.font(.system(size: 13))
								.foregroundColor(.white)
								.opacity(0.7)
						}
						Button(action: { disconnect() }) {
							Text("Close")
								.font(.system(size: 15, weight: .semibold))
								.foregroundColor(.white)
								.padding(.horizontal, 20)
								.frame(minHeight: 44)
								.background(Color.white.opacity(0.2))
								.cornerRadius(8)
						}
						.padding(.top, 4)
					}
					.padding(.horizontal, 24)
					.padding(.vertical, 20)
					.background(RoundedRectangle(cornerRadius: 14).fill(Color.black.opacity(0.75)))
					if settingsStore.showConnectionLog {
						ConnectionLogPanel()
					}
				}
				.frame(maxWidth: .infinity, maxHeight: .infinity)
				.background(Color.black.opacity(0.6))
				.transition(.asymmetric(insertion: .identity, removal: .opacity))
				.zIndex(10)
			}

			if dataModel.isBlocked {
				Text("Host is using the machine")
					.foregroundColor(.white)
					.padding(.horizontal, 16)
					.padding(.vertical, 10)
					.background(Color("BackgroundPrompt").opacity(0.85))
					.cornerRadius(8)
					.zIndex(3)
			}

			if let hint = hint {
				Text(hint)
					.multilineTextAlignment(.center)
					.foregroundColor(.white)
					.padding(.horizontal, 16)
					.padding(.vertical, 10)
					.background(Color("BackgroundPrompt").opacity(0.85))
					.cornerRadius(8)
					.padding(.top, showKeyboard ? 100 : 0)
					.frame(maxHeight: .infinity, alignment: showKeyboard ? .top : .center)
					.allowsHitTesting(false)
					.zIndex(3)
			}

			if gamepadStore.isEditing {
				VirtualGamepadEditorHUD()
					.zIndex(4)
			}

			if workStore.isActive && !gamepadStore.isEditing {
				WorkModeHUD()
					.zIndex(4)
			}

			if showQuickTune && !gamepadStore.isEditing {
				QuickTunePanel(
					isPresented: $showQuickTune,
					onOpenEditLayout: {
						gamepadStore.isVisible = true
						showMenu = false
						gamepadStore.isEditing = true
					},
					onOpenAllOptions: {
						showGamepadOptionsSheet = true
					}
				)
				.zIndex(5)
			}

			if showDictationBar {
				VoiceDictationBar(isPresented: $showDictationBar)
					.zIndex(6)
			}

			if showMagnifier && !gamepadStore.isEditing {
				QuickMagnifierOverlay(controller: parsecViewController, isPresented: $showMagnifier)
					.zIndex(6)
			}

			if let netNotice = optimizer.statusNotice {
				VStack {
					Text(netNotice)
						.font(.system(size: 12, weight: .bold))
						.foregroundColor(.white)
						.padding(.horizontal, 12)
						.padding(.vertical, 6)
						.background(Color.black.opacity(0.8))
						.overlay(Capsule().stroke(accent.opacity(0.65), lineWidth: 1))
						.clipShape(Capsule())
						.padding(.top, 14)
					Spacer()
				}
				.allowsHitTesting(false)
				.zIndex(7)
			}

			MiniGamingStatsBadge()
				.zIndex(3)

			// Optical Scope Reticle Overlay (appears only while holding a Scope Zoom button!)
			if gamepadStore.activeScopeReticle && gamepadStore.activeScopeZoom > 1.05 && !gamepadStore.isEditing {
				ZStack {
					Circle()
						.stroke(accent.opacity(0.45), lineWidth: 1.2)
						.frame(width: 156, height: 156)
					Rectangle()
						.fill(accent.opacity(0.35))
						.frame(width: 34, height: 1)
						.offset(x: -36)
					Rectangle()
						.fill(accent.opacity(0.35))
						.frame(width: 34, height: 1)
						.offset(x: 36)
					Rectangle()
						.fill(accent.opacity(0.35))
						.frame(width: 1, height: 34)
						.offset(y: -36)
					Rectangle()
						.fill(accent.opacity(0.35))
						.frame(width: 1, height: 34)
						.offset(y: 36)
					Circle()
						.fill(Color.red.opacity(0.92))
						.frame(width: 4, height: 4)
					Text(String(format: "%.1fx", gamepadStore.activeScopeZoom))
						.font(.system(size: 10, weight: .bold, design: .monospaced))
						.foregroundColor(accent)
						.padding(.horizontal, 6)
						.padding(.vertical, 2)
						.background(Color.black.opacity(0.55))
						.cornerRadius(4)
						.offset(y: 92)
				}
				.allowsHitTesting(false)
				.zIndex(3)
			}

			ProfileSwitchToastBanner()
				.zIndex(7)

			if !gamepadStore.isEditing {
				HStack(alignment: .top, spacing: 0) {
					if settingsStore.hudSide == .right {
						Spacer()
						if showMenu && verticalSizeClass == .compact {
							menuPanel
								.padding(.top, 8)
						}
					}

					hudColumn
						.fixedSize(horizontal: showMenu && verticalSizeClass == .compact, vertical: false)

					if settingsStore.hudSide == .left {
						if showMenu && verticalSizeClass == .compact {
							menuPanel
								.padding(.top, 8)
						}
						Spacer()
					}
				}
				.zIndex(2)
			}
		}
		.statusBarHidden(SettingsHandler.hideStatusBar)
		.alert(isPresented: $showDCAlert) {
			Alert(title: Text(DCAlertText),
				  message: DCAlertText == "No network connection" ? Text("Reconnect once you're back online") : nil,
				  primaryButton: .default(Text("Reconnect"), action: {
					guard let peerId = ParsecBackgroundManager.shared.lastPeerId else {
						disconnect()
						return
					}
					if NetworkWatcher.shared.noNetwork {
						DispatchQueue.main.async {
							DCAlertText = "No network connection"
							showDCAlert = true
						}
						return
					}
					showDCAlert = false
					reconnectTo(peerId)
				  }),
				  secondaryButton: .cancel(Text("Close"), action: {disconnect()}))
		}
		.onChange(of: showSettings) { open in
			if !open { applyStreamSettings() }
		}
		.onChange(of: isReconnecting) { reconnecting in
			if !reconnecting {
				CParsec.setMuted(muted)
				if muted { CParsec.pause(video: false, audio: true) }
			}
		}
		.onChange(of: gamepadStore.isVisible) { visible in
			if visible && gamepadStore.globalSettings.autoHideHUDWhenGamepadOn {
				hideOverlay = true
				hideKeyboardButton = true
				showMenu = false
				parsecViewController.updateMenuEdgeSwipe(menuHidden: true)
				showToast(L("toast.hudHidden"), duration: 3.2)
			} else if !visible {
				hideOverlay = SettingsHandler.noOverlay
				hideKeyboardButton = !SettingsHandler.showKeyboardButton
				parsecViewController.updateMenuEdgeSwipe(menuHidden: hideOverlay)
			}
		}
		.onChange(of: gamepadStore.globalSettings) { _ in
			parsecViewController.updateMenuEdgeSwipe(menuHidden: hideOverlay)
		}
		.onChange(of: gamepadStore.isEditing) { editing in
			if editing && showMagnifier {
				showMagnifier = false
				parsecViewController.metalRenderer?.setMagnifier(layer: nil, uvRect: nil)
			}
		}
		.onAppear(perform: post)
		.onReceive(NotificationCenter.default.publisher(for: NSNotification.Name("ParsecBackgroundDisconnect"))) { _ in
			if #available(iOS 15.0, *) {
				if PictureInPictureManager.shared.isPiPActive {
					return
				}
			}
			disconnect(isBackgroundDisconnect: true)
		}
		.edgesIgnoringSafeArea(.all)
		.overlay(SettingsView(visible: $showSettings))
		.sheet(isPresented: $showGamepadOptionsSheet) {
			GamepadProfileOptionsSheet(isPresented: $showGamepadOptionsSheet)
		}

	}

	var hudColumn: some View {
		let isRight = settingsStore.hudSide == .right
		let sidePad = isRight ? hudTrailingInset : hudLeadingInset
		let btnBox = 44.0 * hudScale
		let iconLarge = 26.0 * hudScale
		let iconMed = 23.0 * hudScale
		let bgBase = settingsStore.appTheme.promptBackground
		let fgBase = settingsStore.appTheme.foreground

		return VStack(alignment: isRight ? .trailing : .leading, spacing: 6 * hudScale) {
			if !hideOverlay {
				Button(action: {
					if showMenu {
						showMenu = false
					} else {
						showMenu = true
						ParsecView.getHostUserData()
					}
				}) {
					Image("IconTransparent")
						.resizable()
						.aspectRatio(contentMode: .fit)
						.frame(width: btnBox, height: btnBox)
						.background(Rectangle().fill(bgBase.opacity(showMenu ? 0.85 : hudAlpha)))
						.cornerRadius(10 * hudScale)
						.opacity(showMenu ? 1.0 : max(0.30, hudAlpha * 0.72))
				}
				.padding(.top, 10)
				.padding(isRight ? .trailing : .leading, sidePad)
			}
			if !hideKeyboardButton {
				Button(action: toggleKeyboard) {
					Image(systemName: "keyboard")
						.resizable()
						.aspectRatio(contentMode: .fit)
						.frame(width: iconLarge, height: iconLarge)
						.foregroundColor(showKeyboard ? accent : fgBase)
						.frame(width: btnBox, height: btnBox)
						.background(Rectangle().fill(bgBase.opacity(showKeyboard ? 0.85 : hudAlpha * 0.72)))
						.cornerRadius(10 * hudScale)
				}
				.padding(isRight ? .trailing : .leading, sidePad)
			}
			if !hideOverlay && settingsStore.showHudGamepadBtn {
				Button(action: {
					gamepadStore.isVisible.toggle()
				}) {
					Image(systemName: gamepadStore.isVisible ? "gamecontroller.fill" : "gamecontroller")
						.resizable()
						.aspectRatio(contentMode: .fit)
						.frame(width: iconLarge, height: iconLarge)
						.foregroundColor(gamepadStore.isVisible ? Color.green : fgBase)
						.frame(width: btnBox, height: btnBox)
						.background(Rectangle().fill(bgBase.opacity(gamepadStore.isVisible ? 0.85 : hudAlpha * 0.65)))
						.cornerRadius(10 * hudScale)
				}
				.padding(isRight ? .trailing : .leading, sidePad)
			}
			if !hideOverlay && settingsStore.showHudWorkModeBtn {
				Button(action: {
					workStore.isActive.toggle()
					if workStore.isActive {
						showQuickTune = false
						showMenu = false
					}
				}) {
					Image(systemName: workStore.isActive ? "briefcase.fill" : "briefcase")
						.resizable()
						.aspectRatio(contentMode: .fit)
						.frame(width: iconMed, height: iconMed)
						.foregroundColor(workStore.isActive ? accent : fgBase)
						.frame(width: btnBox, height: btnBox)
						.background(Rectangle().fill(bgBase.opacity(workStore.isActive ? 0.85 : hudAlpha * 0.65)))
						.cornerRadius(10 * hudScale)
				}
				.padding(isRight ? .trailing : .leading, sidePad)
			}
			if !hideOverlay && settingsStore.showHudZoomBtn {
				let zoomActive = showMagnifier || workStore.currentZoomScale > 1.05
				Image(systemName: showMagnifier ? "magnifyingglass.circle.fill" : "plus.magnifyingglass")
					.resizable()
					.aspectRatio(contentMode: .fit)
					.frame(width: iconMed, height: iconMed)
					.foregroundColor(zoomActive ? accent : fgBase)
					.frame(width: btnBox, height: btnBox)
					.background(Rectangle().fill(bgBase.opacity(zoomActive ? 0.88 : hudAlpha * 0.65)))
					.overlay(
						RoundedRectangle(cornerRadius: 10 * hudScale)
							.stroke(showMagnifier ? accent : Color.clear, lineWidth: 1.5)
					)
					.cornerRadius(10 * hudScale)
					.contentShape(RoundedRectangle(cornerRadius: 10 * hudScale))
					.onTapGesture {
						parsecViewController.cycleSmartZoom()
					}
					.onLongPressGesture(minimumDuration: 0.35) {
						showMagnifier.toggle()
						showMenu = false
						UIImpactFeedbackGenerator(style: .medium).impactOccurred()
					}
					.padding(isRight ? .trailing : .leading, sidePad)
			}
			if !hideOverlay && gamepadStore.isVisible {
				Button(action: {
					showQuickTune.toggle()
					showMenu = false
				}) {
					Image(systemName: "slider.horizontal.3")
						.resizable()
						.aspectRatio(contentMode: .fit)
						.frame(width: iconMed, height: iconMed)
						.foregroundColor(showQuickTune ? accent : fgBase)
						.frame(width: btnBox, height: btnBox)
						.background(Rectangle().fill(bgBase.opacity(showQuickTune ? 0.88 : hudAlpha * 0.65)))
						.cornerRadius(10 * hudScale)
				}
				.padding(isRight ? .trailing : .leading, sidePad)
			}
			if showMenu && verticalSizeClass != .compact {
				menuPanel
					.layoutPriority(1)
			}
			Spacer()
		}
	}

	var menuPanel: some View {
		VStack(spacing: 3) {
			if !settingsStore.hideAllStats {
				networkDiagnosticsCard
			}
			ScrollView {
				VStack(spacing: 3) {
					Group {
						Button(action: disableOverlay) {
							Text(L("menu.hideButtons"))
								.padding(8)
								.frame(maxWidth: .infinity)
								.multilineTextAlignment(.center)
						}
						Button(action: toggleMute) {
							Text("\(L("menu.sound")): \(muted ? "OFF" : "ON")")
								.padding(8)
								.frame(maxWidth: .infinity)
								.multilineTextAlignment(.center)
						}
						Button(action: {
							settingsStore.hideAllStats.toggle()
							UIImpactFeedbackGenerator(style: .light).impactOccurred()
						}) {
							Text("📊 \(L("menu.stats")): \(settingsStore.hideAllStats ? L("menu.statsHidden") : L("menu.statsOn"))")
								.padding(8)
								.frame(maxWidth: .infinity)
								.multilineTextAlignment(.center)
						}
						Button(action: {
							showMenu = false
							showMagnifier.toggle()
						}) {
							Text("🔍 \(L("menu.magnifier")): \(showMagnifier ? "ON" : "OFF")")
								.padding(8)
								.frame(maxWidth: .infinity)
								.multilineTextAlignment(.center)
						}
						Menu {
							ForEach(resolutions, id: \.self) { resolution in
								Button(action: {
									changeResolution(res: resolution)
								}) {
									if resolution.width == dataModel.resolutionX && resolution.height == dataModel.resolutionY {
										Label(resolution.desc, systemImage: "checkmark")
									} else {
										Text(resolution.desc)
									}
								}
							}
						} label: {
							Text(L("menu.resolution"))
								.padding(8)
								.frame(maxWidth: .infinity)
								.multilineTextAlignment(.center)
						}
						Menu {
							Button(action: {
								changeBitRate(bitrate: 0)
							}) {
								if settingsStore.bitrate == 0 {
									Label(L("settings.hostDefault"), systemImage: "checkmark")
								} else {
									Text(L("settings.hostDefault"))
								}
							}
							ForEach(bitrates, id: \.self) { bitrate in
								Button(action: {
									changeBitRate(bitrate: bitrate)
								}) {
									if bitrate == settingsStore.bitrate {
										Label("\(bitrate) Mbps", systemImage: "checkmark")
									} else {
										Text("\(bitrate) Mbps")
									}
								}
							}
						} label: {
							Text(L("menu.bitrate"))
								.padding(8)
								.frame(maxWidth: .infinity)
								.multilineTextAlignment(.center)
						}
						if DataManager.model.displayConfigs.count > 1 {
							Menu {
								Button(L("settings.auto")) {
									changeDisplay(displayId: "none")
								}
								ForEach(DataManager.model.displayConfigs, id: \.self) { config in
									Button("\(config.name) \(config.adapterName)") {
										changeDisplay(displayId: config.id)
									}
								}
							} label: {
								Text(L("menu.switchDisplay"))
									.padding(8)
									.frame(maxWidth: .infinity)
									.multilineTextAlignment(.center)
							}
						}
					}

					Group {
						Button(action: toggleConstantFps) {
							Text("\(L("menu.constantFps")): \(dataModel.constantFps ? "ON" : "OFF")")
								.padding(8)
								.frame(maxWidth: .infinity)
								.multilineTextAlignment(.center)
						}
						Button(action: toggleZoom) {
							Text("\(L("menu.pinchZoom")): \(zoomEnabled ? "ON" : "OFF")")
								.padding(8)
								.frame(maxWidth: .infinity)
								.multilineTextAlignment(.center)
						}
						Button(action: toggleTouchMode) {
							Text("\(L("menu.touchMode")): \(settingsStore.cursorMode == .direct ? L("settings.cursor.direct") : L("settings.cursor.touchpad"))")
								.padding(8)
								.frame(maxWidth: .infinity)
								.multilineTextAlignment(.center)
						}
						Button(action: {
							showMenu = false
							showQuickTune = true
						}) {
							Text("🎮 \(L("menu.gamepadHub"))")
								.padding(8)
								.frame(maxWidth: .infinity)
								.multilineTextAlignment(.center)
						}
						Button(action: {
							showMenu = false
							showQuickTune = false
							workStore.isActive.toggle()
						}) {
							Text("💼 \(L("menu.workMode")): \(workStore.isActive ? "ON" : "OFF")")
								.padding(8)
								.frame(maxWidth: .infinity)
								.multilineTextAlignment(.center)
						}
						Button(action: {
							showMenu = false
							if showKeyboard { toggleKeyboard() }
							showDictationBar = true
						}) {
							Text("🎤 \(L("menu.dictate"))")
								.padding(8)
								.frame(maxWidth: .infinity)
								.multilineTextAlignment(.center)
						}
						Button(action: {
							showMenu = false
							switchTransportProtocolAndReconnect()
						}) {
							Text("📡 \(L("net.switchProto")): \(optimizer.activeProtocolName) → \(optimizer.effectiveProtocol == 2 ? "BUD" : "SCTP")")
								.font(.system(size: 13, weight: .semibold))
								.foregroundColor(accent)
								.padding(8)
								.frame(maxWidth: .infinity)
								.multilineTextAlignment(.center)
						}
						Button(action: {
							showMenu = false
							reconnectToApply()
						}) {
							Text("⚡ \(L("menu.reconnect"))")
								.foregroundColor(accent)
								.padding(8)
								.frame(maxWidth: .infinity)
								.multilineTextAlignment(.center)
						}
						Button(action: openSettings) {
							Text(L("menu.settings"))
								.padding(8)
								.frame(maxWidth: .infinity)
								.multilineTextAlignment(.center)
						}
					}
				}
				.background(GeometryReader { proxy in
					Color.clear.preference(key: MenuRowsHeightKey.self, value: proxy.size.height)
				})
			}
			.frame(maxHeight: menuRowsHeight)
			.onPreferenceChange(MenuRowsHeightKey.self) { menuRowsHeight = $0 }
			Rectangle()
				.fill(settingsStore.appTheme.foreground)
				.opacity(0.25)
				.frame(height: 1)
			Button(action: { disconnect()}) {
				Text(L("menu.disconnect"))
					.fontWeight(.semibold)
					.foregroundColor(.red)
					.padding(8)
					.frame(maxWidth: .infinity)
					.multilineTextAlignment(.center)
			}
		}
		.background(Rectangle().fill(settingsStore.appTheme.promptBackground))
		.overlay(
			RoundedRectangle(cornerRadius: 10)
				.stroke(accent.opacity(0.32), lineWidth: 1)
		)
		.foregroundColor(settingsStore.appTheme.foreground)
		.frame(maxWidth: menuWidth)
		.cornerRadius(10)
		.padding(.horizontal)
	}

	var overlayTitle: String {
		if waitingForNetwork {
			return "No network connection"
		}
		if !isReconnecting {
			return "Connection lost..."
		}
		if waitingForStream {
			return "Reconnected, waiting for the stream..."
		}
		return ParsecBackgroundManager.shared.lastHostname.map { "Reconnecting to \($0)..." } ?? "Reconnecting..."
	}

	func post() {
		ParsecBackgroundManager.shared.onShouldDisconnect = {
			NotificationCenter.default.post(name: NSNotification.Name("ParsecBackgroundDisconnect"), object: nil)
		}
		ParsecBackgroundManager.shared.onEndedInBackground = { [self] in
			ParsecBackgroundManager.shared.onNextFrame = nil
			waitingForStream = false
			if showDCAlert || waitingForNetwork { return }
			isReconnecting = true
		}
		ParsecBackgroundManager.shared.onResumeEndedSession = { [self] in
			if showDCAlert || waitingForNetwork { return }
			guard let peerId = ParsecBackgroundManager.shared.lastPeerId else { return }
			appNote("[reconnect] back from the background, reconnecting")
			reconnectTo(peerId)
			ParsecBackgroundManager.shared.reconnectAttempts = 1
		}
		if #available(iOS 15.0, *) {
			PictureInPictureManager.shared.onPiPStopped = { [self] in
				if UIApplication.shared.applicationState != .active {
					ParsecBackgroundManager.shared.glkViewController?.isPaused = true
					CParsec.sendReleaseMessage()
					CParsec.pause()
					ParsecBackgroundManager.shared.isPaused = true
					if UIApplication.shared.applicationState == .background {
						ParsecBackgroundManager.shared.holdSessionInBackground()
					}
				} else {
					if ParsecBackgroundManager.shared.isReconnecting {
						return
					}
					// Check actual Parsec status — timers don't reliably fire in background
					var pcs = ParsecClientStatus()
					let currentStatus = CParsec.getStatusEx(&pcs)
					if currentStatus != PARSEC_OK || ParsecBackgroundManager.shared.isMarkedForReconnect {
						CParsec.disconnect()
						try? AVAudioSession.sharedInstance().setActive(false, options: .notifyOthersOnDeactivation)
						ParsecBackgroundManager.shared.markForReconnect()
						DispatchQueue.main.async {
							self.disconnect(isBackgroundDisconnect: true)
						}
					}
				}
			}
			PictureInPictureManager.shared.onPiPStartFailed = {
				if UIApplication.shared.applicationState != .active {
					ParsecBackgroundManager.shared.glkViewController?.isPaused = true
					CParsec.sendReleaseMessage()
					CParsec.pause()
					ParsecBackgroundManager.shared.isPaused = true
					if UIApplication.shared.applicationState == .background {
						ParsecBackgroundManager.shared.holdSessionInBackground()
					}
				}
			}
		}

		CParsec.applyConfig()
		CParsec.setMuted(muted)
		if muted { CParsec.pause(video: false, audio: true) }
		parsecViewController.setZoomEnabled(zoomEnabled)

		DataManager.model.constantFps = SettingsHandler.constantFps

		let screenSize: CGSize = self.parsecViewController.view.frame.size
		let scaleFactor = UIScreen.main.nativeScale
		ParsecResolution.updateClientResolution(width: Int(screenSize.width * scaleFactor), height: Int(screenSize.height * scaleFactor))

		ParsecView.getHostUserData()

		hideOverlay = SettingsHandler.noOverlay || (gamepadStore.isVisible && gamepadStore.globalSettings.autoHideHUDWhenGamepadOn)
		hideKeyboardButton = !SettingsHandler.showKeyboardButton || (gamepadStore.isVisible && gamepadStore.globalSettings.autoHideHUDWhenGamepadOn)
		parsecViewController.updateMenuEdgeSwipe(menuHidden: hideOverlay)
		if gamepadStore.isVisible && gamepadStore.globalSettings.autoHideHUDWhenGamepadOn {
			showToast(L("toast.gpActive"), duration: 3.5)
		} else {
			offerHint()
		}

		let overlayHidden = $hideOverlay
		let keyboardButtonHidden = $hideKeyboardButton
		let menuShown = $showMenu
		let hintBinding = $hint
		let vc = parsecViewController
		parsecViewController.onMenuEdgeSwipe = {
			overlayHidden.wrappedValue = false
			keyboardButtonHidden.wrappedValue = !SettingsHandler.showKeyboardButton
			menuShown.wrappedValue = true
			ParsecView.getHostUserData()
		}
		parsecViewController.onTopEdgeSwipe = {
			overlayHidden.wrappedValue = false
			keyboardButtonHidden.wrappedValue = !SettingsHandler.showKeyboardButton
			vc.updateMenuEdgeSwipe(menuHidden: false)
		}
		VirtualGamepadMotionManager.shared.onShakeDetected = {
			UIImpactFeedbackGenerator(style: .medium).impactOccurred()
			if overlayHidden.wrappedValue {
				overlayHidden.wrappedValue = false
				keyboardButtonHidden.wrappedValue = !SettingsHandler.showKeyboardButton
				vc.updateMenuEdgeSwipe(menuHidden: false)
				withAnimation { hintBinding.wrappedValue = L("toast.hudShown") }
			} else {
				overlayHidden.wrappedValue = true
				keyboardButtonHidden.wrappedValue = true
				menuShown.wrappedValue = false
				vc.updateMenuEdgeSwipe(menuHidden: true)
				withAnimation { hintBinding.wrappedValue = L("toast.hudHidden") }
			}
			DispatchQueue.main.asyncAfter(deadline: .now() + 2.4) {
				withAnimation { hintBinding.wrappedValue = nil }
			}
		}

		let dictationShown = $showDictationBar
		let magnifierShown = $showMagnifier
		parsecViewController.onRequestDictationBar = {
			dictationShown.wrappedValue = true
		}

		let keyboardShown = $showKeyboard
		parsecViewController.onThreeFingerTap = {
			switch SettingsHandler.threeFingerTapAction {
			case .toggleKeyboard:
				let next = !keyboardShown.wrappedValue
				keyboardShown.wrappedValue = next
				vc.setKeyboardVisible(next)
			case .toggleQuickZoom:
				vc.cycleSmartZoom()
			case .toggleMagnifier:
				magnifierShown.wrappedValue.toggle()
				UIImpactFeedbackGenerator(style: .medium).impactOccurred()
			case .toggleWorkMode:
				WorkModeStore.shared.isActive.toggle()
			case .toggleGamepad:
				VirtualGamepadStore.shared.isVisible.toggle()
			case .toggleHUD:
				let nextHide = !overlayHidden.wrappedValue
				overlayHidden.wrappedValue = nextHide
				keyboardButtonHidden.wrappedValue = nextHide ? true : !SettingsHandler.showKeyboardButton
				if nextHide { menuShown.wrappedValue = false }
				vc.updateMenuEdgeSwipe(menuHidden: nextHide)
			case .openDictation:
				dictationShown.wrappedValue = true
			case .none:
				break
			}
		}

		ConnectionOptimizer.shared.onRecommendedFPSChanged = {
			vc.applyFrameRate()
		}
		DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) {
			ConnectionOptimizer.shared.syncInitialNetworkState()
		}

		let mutedBinding = $muted
		WorkModeStore.shared.isStreamMuted = muted
		WorkModeStore.shared.currentBitrateMbps = settingsStore.bitrate

		let panicRelease: () -> Void = {
			vc.virtualGamepadOverlay?.releaseAllInputs()
			WorkModeStore.shared.releaseAllHeldInputs()
			vc.resetKeyState()
			vc.setScopeZoom(1.0)
			SmartTextDispatcher.reset()
			CParsec.sendReleaseMessage()
		}

		VirtualGamepadStore.shared.onScopeZoomChanged = { z in
			vc.setScopeZoom(CGFloat(z))
		}
		VirtualGamepadStore.shared.onRequestPanicRelease = panicRelease

		WorkModeStore.shared.onRequestToggleZoom = {
			vc.cycleSmartZoom()
		}
		WorkModeStore.shared.onRequestResetZoom = {
			vc.applySmartZoom(1.0)
		}
		WorkModeStore.shared.onRequestDictation = {
			dictationShown.wrappedValue = true
		}
		WorkModeStore.shared.onRequestToggleTouchMode = {
			DispatchQueue.main.async {
				SettingsHandler.cursorMode = SettingsHandler.cursorMode == .direct ? .touchpad : .direct
				vc.updatePanHandle()
			}
		}
		WorkModeStore.shared.onRequestToggleMute = {
			let nextMuted = !mutedBinding.wrappedValue
			mutedBinding.wrappedValue = nextMuted
			WorkModeStore.shared.isStreamMuted = nextMuted
			CParsec.setMuted(nextMuted)
			if nextMuted {
				CParsec.pause(video: false, audio: true)
			} else {
				CParsec.resume()
			}
		}
		WorkModeStore.shared.onRequestChangeBitrate = { mbps in
			SettingsHandler.bitrate = mbps
			WorkModeStore.shared.currentBitrateMbps = mbps
			ConnectionOptimizer.shared.setManualSessionBitrate(mbps)
			let target = mbps > 0 ? mbps : DataManager.model.hostDefaultBitrate
			if target > 0 {
				DataManager.model.bitrate = target
				CParsec.updateHostVideoConfig()
			}
		}
		WorkModeStore.shared.onRequestPanicRelease = panicRelease

        parsecViewController.onKeyboardVisibilityChanged = { visible in
            keyboardShown.wrappedValue = visible
        }
		let hint = $hint
		let panHintShown = $keyboardPanHintShown
		parsecViewController.onKeyboardCoversPicture = {
			guard !panHintShown.wrappedValue else { return }
			panHintShown.wrappedValue = true
			withAnimation { hint.wrappedValue = "Part of the screen is under the keyboard\nDrag ↕\u{FE0E} to move it into view" }
			DispatchQueue.main.asyncAfter(deadline: .now() + 5) {
				withAnimation { hint.wrappedValue = nil }
			}
		}

		parsecViewController.onPointerNotCaptured = {
			withAnimation { hint.wrappedValue = "The mouse is not captured\nUse the app full screen, with no app in Slide Over" }
			DispatchQueue.main.asyncAfter(deadline: .now() + 5) {
				withAnimation { hint.wrappedValue = nil }
			}
		}

		parsecViewController.setKeyboardVisible(showKeyboard)
	}

	var networkDiagnosticsCard: some View {
		let qColor: Color = optimizer.connectionQuality == 2 ? .green : (optimizer.connectionQuality == 1 ? .yellow : .red)
		let qLabel: String = optimizer.connectionQuality == 2 ? L("net.diag.good") : (optimizer.connectionQuality == 1 ? L("net.diag.fair") : L("net.diag.bad"))
		return VStack(spacing: 4) {
			HStack(spacing: 5) {
				Circle()
					.fill(qColor)
					.frame(width: 7, height: 7)
				Text("\(optimizer.activeProfileTag) • \(optimizer.activeProtocolName) • \(optimizer.currentCodecTag)")
					.font(.system(size: 10, weight: .bold))
					.lineLimit(1)
				Spacer()
				Text(direct.routeKind.badgeText)
					.font(.system(size: 8.5, weight: .bold))
					.foregroundColor(.black)
					.padding(.horizontal, 5)
					.padding(.vertical, 1.5)
					.background(direct.routeKind.color)
					.cornerRadius(4)
			}
			HStack(spacing: 5) {
				Text("\(Int(round(optimizer.currentPingMs)))ms")
				Text("•").opacity(0.4)
				Text("\(L("net.diag.jitter")) \(Int(round(optimizer.jitterMs)))ms")
				Text("•").opacity(0.4)
				Text("\(L("net.diag.loss")) \(String(format: "%.1f%%", optimizer.packetLossPercent))")
					.foregroundColor(optimizer.packetLossPercent >= 2.0 ? .red : (optimizer.packetLossPercent >= 0.8 ? .yellow : settingsStore.appTheme.foreground))
				Spacer()
				Text(qLabel)
					.font(.system(size: 9, weight: .bold))
					.foregroundColor(qColor)
			}
			.font(.system(size: 9.5, weight: .medium, design: .monospaced))
			.frame(maxWidth: .infinity, alignment: .leading)
		}
		.padding(.horizontal, 10)
		.padding(.vertical, 7)
		.background(Color.black.opacity(0.28))
		.overlay(
			Rectangle()
				.fill(accent.opacity(0.22))
				.frame(height: 0.8),
			alignment: .bottom
		)
	}

	func switchTransportProtocolAndReconnect() {
		if optimizer.effectiveProtocol == 2 {
			SettingsHandler.transportProtocol = .bud
			ConnectionOptimizer.shared.clearSctpFallback()
		} else {
			SettingsHandler.transportProtocol = .sctp
		}
		reconnectToApply()
	}

	func openSettings() {
		decoderAtOpen = SettingsHandler.decoder
		fpsAtOpen = SettingsHandler.preferredFramesPerSecond
		pipAtOpen = SettingsHandler.enablePiP
		resolutionAtOpen = SettingsHandler.resolution
		bitrateAtOpen = SettingsHandler.bitrate
		protocolAtOpen = SettingsHandler.transportProtocol
		autoProfilesAtOpen = SettingsHandler.autoNetworkProfiles
		wifiMbpsAtOpen = SettingsHandler.wifiBitrateMbps
		cellMbpsAtOpen = SettingsHandler.cellularBitrateMbps
		wifiFpsAtOpen = SettingsHandler.wifiFps
		cellFpsAtOpen = SettingsHandler.cellularFps
		showMenu = false
		if showKeyboard { toggleKeyboard() }
		withAnimation(.easeInOut(duration: 0.24)) { showSettings = true }
	}

	func applyStreamSettings() {
		zoomEnabled = SettingsHandler.zoomEnabled
		parsecViewController.setZoomEnabled(zoomEnabled)
		parsecViewController.updatePanHandle()
		parsecViewController.positionCursorOverlay()
		let gamepadHidesHud = gamepadStore.isVisible && gamepadStore.globalSettings.autoHideHUDWhenGamepadOn
		hideOverlay = SettingsHandler.noOverlay || gamepadHidesHud
		hideKeyboardButton = !SettingsHandler.showKeyboardButton || gamepadHidesHud
		parsecViewController.updateMenuEdgeSwipe(menuHidden: hideOverlay)
		offerHint()
		if SettingsHandler.clipboardSync { ClipboardSync.shared.start() } else { ClipboardSync.shared.stop() }

		var hostConfigChanged = false
		if SettingsHandler.resolution != resolutionAtOpen {
			DataManager.model.resolutionX = SettingsHandler.resolution.width
			DataManager.model.resolutionY = SettingsHandler.resolution.height
			hostConfigChanged = true
		}
		if SettingsHandler.constantFps != DataManager.model.constantFps {
			DataManager.model.constantFps = SettingsHandler.constantFps
			hostConfigChanged = true
		}
		if SettingsHandler.preferredFramesPerSecond != fpsAtOpen {
			hostConfigChanged = true
		}
		let netProfileChanged = (SettingsHandler.autoNetworkProfiles != autoProfilesAtOpen) ||
			(SettingsHandler.wifiBitrateMbps != wifiMbpsAtOpen) ||
			(SettingsHandler.cellularBitrateMbps != cellMbpsAtOpen) ||
			(SettingsHandler.wifiFps != wifiFpsAtOpen) ||
			(SettingsHandler.cellularFps != cellFpsAtOpen)
		if hostConfigChanged { CParsec.updateHostVideoConfig() }
		if SettingsHandler.bitrate != bitrateAtOpen {
			ConnectionOptimizer.shared.setManualSessionBitrate(SettingsHandler.bitrate)
			applyBitrate()
		} else if netProfileChanged {
			ConnectionOptimizer.shared.applyNetworkProfileIfNeeded(force: true)
		}
		if SettingsHandler.preferredFramesPerSecond != fpsAtOpen || netProfileChanged {
			parsecViewController.applyFrameRate()
		}
		if SettingsHandler.enablePiP != pipAtOpen {
			ParsecBackgroundManager.shared.reconnectPending = true
			disconnect()
		} else if SettingsHandler.decoder != decoderAtOpen || SettingsHandler.transportProtocol != protocolAtOpen {
			if SettingsHandler.transportProtocol != .autoBudToSctp {
				ConnectionOptimizer.shared.clearSctpFallback()
			}
			reconnectToApply()
		}
	}

	func reconnectToApply() {
		guard let peerId = ParsecBackgroundManager.shared.lastPeerId else { return }
		appNote("[reconnect] to apply settings")
		reconnectTo(peerId)
	}

	func reconnectTo(_ peerId: String) {
		isReconnecting = true
		ParsecBackgroundManager.shared.reconnectAttempts = 0
		parsecViewController.resetKeyState()
		CParsec.reconnect(peerId)
		ParsecBackgroundManager.shared.reconnectStartTime = Date()
	}

	func disableOverlay() {
		hideOverlay = true
		hideKeyboardButton = true
		showMenu = false
		parsecViewController.updateMenuEdgeSwipe(menuHidden: true)
		offerHint(always: true)
	}

	func showToast(_ message: String, duration: Double = 3.0) {
		withAnimation { hint = message }
		DispatchQueue.main.asyncAfter(deadline: .now() + duration) {
			if hint == message {
				withAnimation { hint = nil }
			}
		}
	}

	func offerHint(always: Bool = false) {
		let menu = hideOverlay && (always || !menuSwipeHintShown)
		let keyboard = hideKeyboardButton && (always || !keyboardHintShown)
		guard menu || keyboard else { return }
		if menu { menuSwipeHintShown = true }
		if keyboard { keyboardHintShown = true }
		let text = [menu ? "Swipe from the left edge for the menu" : nil, keyboard ? "Tap with three fingers to show or hide the keyboard" : nil].compactMap { $0 }.joined(separator: "\n")
		withAnimation { hint = text }
		DispatchQueue.main.asyncAfter(deadline: .now() + (menu && keyboard ? 6 : 4)) {
			withAnimation { hint = nil }
		}
	}

	func toggleMute() {
		muted.toggle()
		WorkModeStore.shared.isStreamMuted = muted
		CParsec.setMuted(muted)
		if muted {
			CParsec.pause(video: false, audio: true)
		} else {
			CParsec.resume()
		}
	}

		/*func genDisplaySheet() -> ActionSheet
	{
		let len:Int = 16
		var outputs = [ParsecOutput?](repeating:nil, count:len)
		ParsecGetOutputs(&outputs, UInt32(len))
		print("Listing \(outputs.count) displays")

		func getDeviceName(_ output:ParsecOutput) -> String
		{
			return withUnsafePointer(to:output.device)
			{
				$0.withMemoryRebound(to: UInt8.self, capacity:MemoryLayout.size(ofValue:$0))
				{
					String(cString:$0)
				}
			}
		}

		let buttons = outputs.enumerated().map
		{ i, output in
			Alert.Button.default(Text("\(i) - \(getDeviceName(output))"), action:{print("Selected device \(i)")})
		}
		return ActionSheet(title: Text("Select a Display:"), buttons:buttons + [Alert.Button.cancel()])
	}*/

	func disconnect(isBackgroundDisconnect: Bool = false) {
		appNote("[stream] disconnect\(isBackgroundDisconnect ? " in the background" : "")")
		if !isBackgroundDisconnect {
			ParsecBackgroundManager.shared.endSession()
		}
		ParsecBackgroundManager.shared.onResumeEndedSession = nil
		ParsecBackgroundManager.shared.onEndedInBackground = nil
		ParsecBackgroundManager.shared.onNextFrame = nil
		ParsecBackgroundManager.shared.glkViewController?.isPaused = true

		if #available(iOS 15.0, *) {
			PictureInPictureManager.shared.teardown()
		}

		showMagnifier = false
		parsecViewController.metalRenderer?.setMagnifier(layer: nil, uvRect: nil)
		SmartTextDispatcher.reset()
		ConnectionOptimizer.shared.onRecommendedFPSChanged = nil
		ConnectionOptimizer.shared.resetSession()
		DirectConnectManager.shared.resetSession()
		CParsec.sendReleaseMessage()
		parsecViewController.virtualGamepadOverlay?.releaseAllInputs()
		VirtualGamepadStore.shared.onScopeZoomChanged = nil
		VirtualGamepadStore.shared.onRequestPanicRelease = nil
		WorkModeStore.shared.releaseAllHeldInputs()
		WorkModeStore.shared.onRequestToggleZoom = nil
		WorkModeStore.shared.onRequestResetZoom = nil
		WorkModeStore.shared.onRequestDictation = nil
		WorkModeStore.shared.onRequestToggleTouchMode = nil
		WorkModeStore.shared.onRequestToggleMute = nil
		WorkModeStore.shared.onRequestChangeBitrate = nil
		WorkModeStore.shared.onRequestPanicRelease = nil
		VirtualGamepadMotionManager.shared.onShakeDetected = nil
		VirtualGamepadMotionManager.shared.stopSession()
		gamepadStore.isEditing = false
		CParsec.disconnect()
		DataManager.model.output = "none"
		self.parsecViewController.glkView.cleanUp()
		DispatchQueue.main.async {
			CParsec.drawRate = 0
			CParsec.renderStats = ""
		}

		parsecViewController.scrollView.zoomScale = 1.0
		parsecViewController.scrollView.contentOffset = .zero

		if let c = controller {
			c.setView(.main)
		}
	}

	func changeResolution(res: ParsecResolution) {
        SettingsHandler.resolution = res
		DispatchQueue.main.async {
			DataManager.model.resolutionX = res.width
			DataManager.model.resolutionY = res.height
			CParsec.updateHostVideoConfig()
		}
	}

	func changeBitRate(bitrate: Int) {
		SettingsHandler.bitrate = bitrate
		WorkModeStore.shared.currentBitrateMbps = bitrate
		ConnectionOptimizer.shared.setManualSessionBitrate(bitrate)
		applyBitrate()
	}

	func applyBitrate() {
		let target = SettingsHandler.bitrate > 0 ? SettingsHandler.bitrate : DataManager.model.hostDefaultBitrate
		guard target > 0, target != DataManager.model.bitrate else { return }
		DataManager.model.bitrate = target
		CParsec.updateHostVideoConfig()
	}

	func toggleConstantFps() {
		DispatchQueue.main.async {
			DataManager.model.constantFps.toggle()
			CParsec.updateHostVideoConfig()
			SettingsHandler.constantFps = DataManager.model.constantFps
		}
	}

	func toggleKeyboard() {
		DispatchQueue.main.async {
			showKeyboard.toggle()
			parsecViewController.setKeyboardVisible(showKeyboard)
		}
	}

	func toggleZoom() {
		DispatchQueue.main.async {
			zoomEnabled.toggle()
			parsecViewController.setZoomEnabled(zoomEnabled)
			SettingsHandler.zoomEnabled = zoomEnabled
		}
	}

	func toggleTouchMode() {
		DispatchQueue.main.async {
			SettingsHandler.cursorMode = SettingsHandler.cursorMode == .direct ? .touchpad : .direct
			parsecViewController.updatePanHandle()
		}
	}

	func changeDisplay(displayId: String) {
		DispatchQueue.main.async {
			DataManager.model.output = displayId
			CParsec.updateHostVideoConfig()
		}
	}

	static func getHostUserData() {
		let data = Data()
		CParsec.sendUserData(type: .getVideoConfig, message: data)
		CParsec.sendUserData(type: .getAdapterInfo, message: data)
	}

}

// from https://github.com/utmapp/UTM/blob/117e3a962f2f46f7d847632d65fa7a85a2bb0cfa/Platform/iOS/VMWindowView.swift#L314
private extension View {
	func prefersPersistentSystemOverlaysHidden() -> some View {
		if #available(iOS 16, *) {
			return self.persistentSystemOverlays(.hidden)
		} else {
			return self
		}
	}
}
