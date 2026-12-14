import SwiftUI

struct SettingsView: View {
	@Binding var visible: Bool
	@ObservedObject private var settings = SettingsStore.shared
	@State private var showDirectProSheet: Bool = false

	let resolutionChoices: [Choice<ParsecResolution>]

	init(visible: Binding<Bool>) {
		_visible = visible
		var tmp: [Choice<ParsecResolution>] = []
		for res in ParsecResolution.resolutions {
			tmp.append(Choice(res.desc, res))
		}
		resolutionChoices = tmp
	}

	private var theme: AppThemeStyle { settings.appTheme }
	private var accent: Color { settings.appAccent.color }

	private var wifiBitrateChoices: [Choice<Int>] {
		[Choice(L("settings.hostDefault"), 0)] + [5, 10, 15, 20, 25, 30, 40, 50].map { Choice("\($0) Mbps", $0) }
	}

	private var cellBitrateChoices: [Choice<Int>] {
		[Choice(L("settings.hostDefault"), 0)] + [3, 5, 7, 10, 15, 20, 30].map { Choice("\($0) Mbps", $0) }
	}

	private var fpsChoices: [Choice<Int>] {
		[
			Choice(L("settings.deviceMax"), 0),
			Choice("120 FPS", 120),
			Choice("60 FPS", 60),
			Choice("30 FPS", 30)
		]
	}

	var body: some View {
		ZStack {
			if visible {
				Rectangle()
					.fill(Color.black.opacity(0.68))
					.edgesIgnoringSafeArea(.all)
					.onTapGesture { saveAndExit() }
			}
		}

		ZStack {
			if visible {
				VStack(spacing: 0) {
					// Navigation header
					ZStack {
						Rectangle()
							.fill(theme.tabBackground)
							.frame(height: 52)
							.shadow(color: Color("Shading"), radius: 4, y: 4)
						ZStack {
							HStack {
								Button(action: saveAndExit, label: {
									Image(systemName: "xmark")
										.font(.system(size: 16, weight: .bold))
								})
								.padding()
								Spacer()
							}
							Text(L("settings.title"))
								.multilineTextAlignment(.center)
								.foregroundColor(theme.foreground)
								.font(.system(size: 19, weight: .bold))
						}
						.foregroundColor(accent)
					}
					.zIndex(1)

					ScrollView {
						VStack(spacing: 4) {
							appearanceSection
							hudSection
							zoomSection
							keyboardSection
							networkSection
							touchSection
							videoSection
							streamSection
							developerSection

							Text(getVersionInfo())
								.font(.system(size: 12))
								.multilineTextAlignment(.center)
								.opacity(0.5)
								.padding(.vertical, 16)
						}
						.padding(.top, 6)
					}
					.foregroundColor(theme.foreground)
				}
				.background(RoundedRectangle(cornerRadius: 14).fill(theme.pageBackground))
				.overlay(
					RoundedRectangle(cornerRadius: 14)
						.stroke(accent.opacity(0.28), lineWidth: 1)
				)
				.clipShape(RoundedRectangle(cornerRadius: 14))
				.padding()
			}
		}
		.accentColor(accent)
		.preferredColorScheme(theme.colorScheme)
		.scaleEffect(visible ? 1 : 0, anchor: .zero)
		.sheet(isPresented: $showDirectProSheet) {
			DirectConnectProSheet(isPresented: $showDirectProSheet)
		}
	}

	// MARK: - Sections

	private var appearanceSection: some View {
		VStack(spacing: 4) {
			CatTitle(L("settings.cat.appearance"))
			CatList {
				CatItem(L("settings.language")) {
					MultiPicker(selection: $settings.appLanguage, options: [
						Choice(L("lang.system"), AppLanguage.system),
						Choice("English", AppLanguage.english),
						Choice("Русский", AppLanguage.russian)
					])
				}
				CatItem(L("settings.theme")) {
					MultiPicker(selection: $settings.appTheme, options: AppThemeStyle.allCases.map { Choice($0.displayName, $0) })
				}
				VStack(alignment: .leading, spacing: 8) {
					HStack {
						Text(L("settings.accent"))
						Spacer()
						Text(settings.appAccent.displayName)
							.font(.system(size: 13, weight: .semibold))
							.foregroundColor(accent)
					}
					HStack(spacing: 10) {
						ForEach(AppAccentPreset.allCases, id: \.self) { preset in
							let selected = settings.appAccent == preset
							Button(action: {
								settings.appAccent = preset
								UIImpactFeedbackGenerator(style: .light).impactOccurred()
							}) {
								ZStack {
									Circle()
										.fill(preset.color)
										.frame(width: 28, height: 28)
									if selected {
										Circle()
											.stroke(Color.white, lineWidth: 2.5)
											.frame(width: 34, height: 34)
										Image(systemName: "checkmark")
											.font(.system(size: 11, weight: .bold))
											.foregroundColor(.black)
									}
								}
							}
							.frame(maxWidth: .infinity)
						}
					}
				}
				.padding(.horizontal)
				.padding(.vertical, 2)
			}
		}
	}

	private var hudSection: some View {
		VStack(spacing: 4) {
			CatTitle(L("settings.cat.hud"))
			CatList {
				CatItem(L("settings.hideAllStats")) {
					Toggle("", isOn: $settings.hideAllStats)
						.frame(width: 80)
				}
				CatItem(L("settings.hudSide")) {
					SegmentPicker(selection: $settings.hudSide, options: [
						Choice(L("hud.left"), HudSide.left),
						Choice(L("hud.right"), HudSide.right)
					])
					.frame(width: 165)
				}
				CatSlider(L("settings.hudSize"), value: $settings.hudButtonScale, in: 0.75...1.30, step: 0.05, suffix: "x")
				CatSlider(L("settings.hudOpacity"), value: $settings.hudOpacity, in: 0.25...1.0, step: 0.05)
				CatItem(L("settings.showMenuBtn")) {
					Toggle("", isOn: Binding(get: { !settings.noOverlay }, set: { settings.noOverlay = !$0 }))
						.frame(width: 80)
				}
				CatItem(L("settings.showKeyboardBtn")) {
					Toggle("", isOn: $settings.showKeyboardButton)
						.frame(width: 80)
				}
				CatItem(L("settings.showHudGamepad")) {
					Toggle("", isOn: $settings.showHudGamepadBtn)
						.frame(width: 80)
				}
				CatItem(L("settings.showHudWork")) {
					Toggle("", isOn: $settings.showHudWorkModeBtn)
						.frame(width: 80)
				}
				CatItem(L("settings.showHudZoom")) {
					Toggle("", isOn: $settings.showHudZoomBtn)
						.frame(width: 80)
				}
			}
		}
	}

	private var zoomSection: some View {
		VStack(spacing: 4) {
			CatTitle(L("settings.cat.zoom"))
			CatList {
				CatItem(L("settings.pinchZoom")) {
					Toggle("", isOn: $settings.zoomEnabled)
						.frame(width: 80)
				}
				CatItem(L("zoom.doubleTwoFinger")) {
					Toggle("", isOn: $settings.doubleTwoFingerTapZoom)
						.frame(width: 80)
				}
				CatSlider(L("zoom.quickLevel"), value: $settings.quickZoomLevel, in: 1.5...4.5, step: 0.1, suffix: "x")
				CatSlider(L("zoom.magLevel"), value: $settings.magnifierZoomLevel, in: 1.8...5.5, step: 0.2, suffix: "x")
				CatSlider(L("zoom.magSize"), value: $settings.magnifierSize, in: 120...220, step: 8, suffix: "pt")
				CatItem(L("settings.threeFingerAction")) {
					MultiPicker(selection: $settings.threeFingerTapAction, options: CustomGestureAction.allCases.map { Choice($0.displayName, $0) })
				}
			}
		}
	}

	private var keyboardSection: some View {
		VStack(spacing: 4) {
			CatTitle(L("settings.cat.keyboard"))
			CatList {
				CatItem(L("settings.kbdMode")) {
					MultiPicker(selection: $settings.keyboardInputMode, options: KeyboardInputMode.allCases.map { Choice($0.displayName, $0) })
				}
				CatItem(L("settings.hostLayoutKey")) {
					MultiPicker(selection: $settings.hostLayoutShortcut, options: HostLayoutShortcut.allCases.map { Choice($0.displayName, $0) })
				}
				CatItem(L("settings.optionAsCmd")) {
					Toggle("", isOn: $settings.optionAsCommand)
						.frame(width: 80)
				}
			}
		}
	}

	private var networkSection: some View {
		VStack(spacing: 4) {
			CatTitle(L("settings.cat.network"))
			CatList {
				CatItem(L("net.proto")) {
					MultiPicker(selection: $settings.transportProtocol, options: TransportProtocolMode.allCases.map { Choice($0.displayName, $0) })
				}
				CatItem(L("net.autoProfiles")) {
					Toggle("", isOn: $settings.autoNetworkProfiles)
						.frame(width: 80)
				}
				if settings.autoNetworkProfiles {
					CatItem(L("net.cellRes")) {
						MultiPicker(selection: $settings.cellularResolution, options: CellularResolutionPreset.allCases.map { Choice($0.displayName, $0) })
					}
					CatItem(L("net.wifiBitrate")) {
						MultiPicker(selection: $settings.wifiBitrateMbps, options: wifiBitrateChoices)
					}
					CatItem(L("net.cellBitrate")) {
						MultiPicker(selection: $settings.cellularBitrateMbps, options: cellBitrateChoices)
					}
					CatItem(L("net.wifiFps")) {
						MultiPicker(selection: $settings.wifiFps, options: fpsChoices)
					}
					CatItem(L("net.cellFps")) {
						MultiPicker(selection: $settings.cellularFps, options: fpsChoices)
					}
					CatItem(L("net.cellH265")) {
						Toggle("", isOn: $settings.cellularForceH265)
							.frame(width: 80)
					}
				}
			}
			CatList {
				CatItem(L("net.antiLag")) {
					Toggle("", isOn: $settings.adaptiveBitrateEnabled)
						.frame(width: 80)
				}
				CatItem(L("net.frameDrain")) {
					Toggle("", isOn: $settings.lowLatencyFrameDrain)
						.frame(width: 80)
				}
				CatSlider(L("net.failSec"), value: $settings.networkFailReconnectSec, in: 1.0...4.0, step: 0.5, suffix: "s")
				CatItem(L("net.fastTimeout")) {
					MultiPicker(selection: $settings.fastConnectTimeoutSec, options: [
						Choice("8s", 8),
						Choice("12s", 12),
						Choice("18s", 18),
						Choice("25s", 25)
					])
				}
				CatItem(L("net.smartUpnp")) {
					Toggle("", isOn: $settings.smartUpnp)
						.frame(width: 80)
				}
				CatItem(L("net.clientPort")) {
					MultiPicker(selection: $settings.customClientPort, options: [
						Choice(L("settings.auto"), 0),
						Choice("8000", 8000),
						Choice("8001", 8001),
						Choice("9000", 9000),
						Choice("12000", 12000)
					])
				}
				CatItem(L("direct.title")) {
					Button(action: { showDirectProSheet = true }) {
						Text(L("direct.openTools"))
							.font(.system(size: 13, weight: .bold))
							.foregroundColor(accent)
					}
				}
			}
		}
	}

	private var touchSection: some View {
		VStack(spacing: 4) {
			CatTitle(L("settings.cat.touch"))
			CatList {
				CatItem(L("settings.touchMode")) {
					MultiPicker(selection: $settings.cursorMode, options: [
						Choice(L("settings.cursor.touchpad"), CursorMode.touchpad),
						Choice(L("settings.cursor.direct"), CursorMode.direct)
					])
				}
				CatItem(L("settings.rightClick")) {
					MultiPicker(selection: $settings.rightClickPosition, options: [
						Choice(L("settings.rc.first"), RightClickPosition.firstFinger),
						Choice(L("settings.rc.middle"), RightClickPosition.middle),
						Choice(L("settings.rc.second"), RightClickPosition.secondFinger)
					])
				}
				CatItem(L("settings.cursorMomentum")) {
					Toggle("", isOn: $settings.cursorMomentum)
						.frame(width: 80)
				}
				CatItem(L("settings.tapToDrag")) {
					Toggle("", isOn: $settings.tapToDrag)
						.frame(width: 80)
				}
				CatSlider(L("settings.pointerSpeed"), value: $settings.mouseSensitivity, in: 0.1...4, step: 0.1)
				CatSlider(L("settings.cursorSize"), value: $settings.cursorScale, in: 0.1...4, step: 0.1)
				CatSlider(L("settings.scrollSpeed"), value: $settings.scrollSensitivity, in: 0.5...5, step: 0.5)
				CatItem(L("settings.reverseScroll")) {
					Toggle("", isOn: $settings.reverseScrollDirection)
						.frame(width: 80)
				}
			}
		}
	}

	private var videoSection: some View {
		VStack(spacing: 4) {
			CatTitle(L("settings.cat.video"))
			CatList {
				CatItem(L("settings.renderer")) {
					SegmentPicker(selection: $settings.renderer, options: [
						Choice("OpenGL", RendererType.opengl),
						Choice("Metal", RendererType.metal)
					])
					.frame(width: 165)
				}
				CatItem(L("settings.resolution")) {
					MultiPicker(selection: $settings.resolution, options: resolutionChoices)
				}
				CatItem(L("settings.bitrate")) {
					MultiPicker(selection: $settings.bitrate, options: [Choice(L("settings.hostDefault"), 0)] + ParsecResolution.bitrates.map { Choice("\($0) Mbps", $0) })
				}
				CatItem(L("settings.frameRate")) {
					MultiPicker(selection: $settings.preferredFramesPerSecond, options: fpsChoices)
				}
				CatItem(L("settings.constantFps")) {
					Toggle("", isOn: $settings.constantFps)
						.frame(width: 80)
				}
				CatItem(L("settings.codec")) {
					MultiPicker(selection: $settings.decoder, options: [
						Choice("H.264", DecoderPref.h264),
						Choice("H.265 (HEVC)", DecoderPref.h265)
					])
				}
			}
		}
	}

	private var streamSection: some View {
		VStack(spacing: 4) {
			CatTitle(L("settings.cat.stream"))
			CatList {
				CatItem(L("settings.showStats")) {
					Toggle("", isOn: $settings.alwaysShowStatus)
						.frame(width: 80)
				}
				CatItem(L("settings.showRenderStats")) {
					Toggle("", isOn: $settings.showRenderStats)
						.frame(width: 80)
				}
				CatItem(L("settings.menuEdgeSwipe")) {
					MultiPicker(selection: $settings.menuSwipeEdge, options: [
						Choice(L("settings.edge.off"), MenuSwipeEdge.off),
						Choice(L("settings.edge.left"), MenuSwipeEdge.left),
						Choice(L("settings.edge.right"), MenuSwipeEdge.right)
					])
				}
				CatItem(UIDevice.current.userInterfaceIdiom == .pad ? "Hide iPad Status Bar" : "Hide iPhone Status Bar") {
					Toggle("", isOn: $settings.hideStatusBar)
						.frame(width: 80)
				}
				CatItem(L("settings.enablePiP")) {
					Toggle("", isOn: $settings.enablePiP)
						.frame(width: 80)
				}
				CatItem(L("settings.startMuted")) {
					Toggle("", isOn: $settings.startMuted)
						.frame(width: 80)
				}
				CatItem(L("settings.syncClipboard")) {
					Toggle("", isOn: $settings.clipboardSync)
						.frame(width: 80)
				}
			}
		}
	}

	private var developerSection: some View {
		VStack(spacing: 4) {
			CatTitle(L("settings.cat.dev"))
			CatList {
				CatItem(L("settings.autoReconnect")) {
					Toggle("", isOn: $settings.autoReconnect)
						.frame(width: 80)
				}
				if settings.autoReconnect {
					CatItem(L("net.maxReconnect")) {
						MultiPicker(selection: $settings.maxAutoReconnectAttempts, options: [
							Choice("3", 3),
							Choice("5", 5),
							Choice("8", 8),
							Choice("12", 12),
							Choice("20", 20)
						])
					}
					CatItem(L("settings.reconnectErrors")) {
						Toggle("", isOn: $settings.errorPrompts)
							.frame(width: 80)
					}
				}
				CatItem(L("settings.connLog")) {
					Toggle("", isOn: $settings.showConnectionLog)
						.frame(width: 80)
				}
				CatItem(L("settings.connLog")) {
					Button(action: shareConnectionLog) {
						Text(L("settings.shareLog"))
							.fontWeight(.semibold)
							.foregroundColor(accent)
					}
				}
			}
		}
	}

	func saveAndExit() {
		withAnimation(.easeInOut(duration: 0.24)) {
			visible = false
		}
	}

	func shareConnectionLog() {
		let stamp = DateFormatter()
		stamp.locale = Locale(identifier: "en_US_POSIX")
		stamp.dateFormat = "yyyy-MM-dd HH:mm:ss xxx"
		let name = DateFormatter()
		name.locale = Locale(identifier: "en_US_POSIX")
		name.dateFormat = "yyyy-MM-dd-HHmmss"
		let device = UIDevice.current
		let reports = DiagnosticReports.shared.files
		let header = "OpenParsec \(getVersionInfo()), \(device.model) on \(device.systemName) \(device.systemVersion), \(stamp.string(from: Date()))" + (reports.isEmpty ? "" : ", \(reports.count) crash or hang reports attached")
		let url = FileManager.default.temporaryDirectory.appendingPathComponent("OpenParsec-\(name.string(from: Date())).log")
		guard (try? ConnectionLog.shared.export(header: header).write(to: url, atomically: true, encoding: .utf8)) != nil,
			  var top = UIApplication.shared.connectedScenes.compactMap({ $0 as? UIWindowScene }).flatMap({ $0.windows }).first(where: { $0.isKeyWindow })?.rootViewController else { return }
		while let presented = top.presentedViewController { top = presented }
		let sheet = UIActivityViewController(activityItems: [url] + reports, applicationActivities: nil)
		sheet.popoverPresentationController?.sourceView = top.view
		sheet.popoverPresentationController?.sourceRect = CGRect(x: top.view.bounds.midX, y: top.view.bounds.midY, width: 0, height: 0)
		sheet.popoverPresentationController?.permittedArrowDirections = []
		top.present(sheet, animated: true)
	}

	func getVersionInfo() -> String {
		let info = Bundle.main.infoDictionary
		let version = info?["CFBundleShortVersionString"] as? String ?? "Unknown version"
		let commit = info?["GitCommitInfo"] as? String ?? "Unknown commit"
		return "OpenParsec Ultimate v8 Direct Connect Pro (\(version)-\(commit))"
	}
}

struct SettingsView_Previews: PreviewProvider {
	@State static var value: Bool = true

	static var previews: some View {
		SettingsView(visible: $value)
	}
}
