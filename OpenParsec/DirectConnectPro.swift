import Foundation
import SwiftUI
import UIKit
import QuartzCore
import Network
import Darwin

// MARK: - Real-Time Stream Route Kind (LAN / VPN / Direct P2P / Relay)

enum DirectRouteKind: String {
	case unknown
	case lanDirect
	case vpnDirect
	case p2pDirect
	case relay

	var badgeText: String {
		switch self {
		case .unknown: return "P2P"
		case .lanDirect: return "LAN DIRECT"
		case .vpnDirect: return "VPN DIRECT"
		case .p2pDirect: return "DIRECT P2P"
		case .relay: return "RELAY"
		}
	}

	var color: Color {
		switch self {
		case .unknown: return .gray
		case .lanDirect: return .green
		case .vpnDirect: return Color(red: 0.20, green: 0.78, blue: 1.0)
		case .p2pDirect: return .green
		case .relay: return .orange
		}
	}
}

// MARK: - Direct Connect Pro Manager (Route Detection + VPN Check + BSD Wake-on-LAN)

final class DirectConnectManager: ObservableObject {
	static let shared = DirectConnectManager()

	@Published var routeKind: DirectRouteKind = .unknown
	@Published var detectedEndpoint: String = ""
	@Published var isVpnActive: Bool = false
	@Published var wolStatusText: String? = nil

	private var wolClearWork: DispatchWorkItem?

	private init() {
		refreshVpnStatus()
	}

	func beginSession() {
		refreshVpnStatus()
		DispatchQueue.main.async {
			self.routeKind = self.isVpnActive ? .vpnDirect : .unknown
			self.detectedEndpoint = ""
		}
	}

	func resetSession() {
		DispatchQueue.main.async {
			self.routeKind = .unknown
			self.detectedEndpoint = ""
		}
	}

	/// Detects active WireGuard / Tailscale / IPsec VPN tunnel interfaces (utun/ipsec/ppp with IPv4) on iOS.
	func refreshVpnStatus() {
		var vpnFound = false
		var ifaddr: UnsafeMutablePointer<ifaddrs>?
		if getifaddrs(&ifaddr) == 0, let first = ifaddr {
			var ptr: UnsafeMutablePointer<ifaddrs>? = first
			while let current = ptr {
				let flags = Int32(current.pointee.ifa_flags)
				let isUp = (flags & IFF_UP) != 0 && (flags & IFF_RUNNING) != 0
				if isUp, let addr = current.pointee.ifa_addr, addr.pointee.sa_family == UInt8(AF_INET) {
					let name = String(cString: current.pointee.ifa_name)
					if name.hasPrefix("utun") || name.hasPrefix("ipsec") || name.hasPrefix("ppp") {
						var hostBuf = [CChar](repeating: 0, count: Int(NI_MAXHOST))
						if getnameinfo(addr, socklen_t(addr.pointee.sa_len), &hostBuf, socklen_t(hostBuf.count), nil, 0, NI_NUMERICHOST) == 0 {
							let ip = String(cString: hostBuf)
							if !ip.hasPrefix("127.") && !ip.hasPrefix("169.254.") && !ip.isEmpty {
								vpnFound = true
								break
							}
						}
					}
				}
				ptr = current.pointee.ifa_next
			}
			freeifaddrs(first)
		}
		DispatchQueue.main.async {
			self.isVpnActive = vpnFound
		}
	}

	/// Parses live ParsecSDK log lines to classify whether the media path is LAN, VPN, Direct P2P, or Relay.
	func ingestSdkLog(_ line: String) {
		let lower = line.lowercased()

		// Extract IPv4:port if present in SDK diagnostics
		var extractedIP: String? = nil
		if let range = line.range(of: #"\b(?:\d{1,3}\.){3}\d{1,3}(?::\d{2,5})?\b"#, options: .regularExpression) {
			extractedIP = String(line[range])
		}

		var nextRoute: DirectRouteKind? = nil
		if (lower.contains("relay") && !lower.contains("cancel") && !lower.contains("no relay")) || lower.contains("turn") {
			nextRoute = .relay
		} else if let ip = extractedIP {
			if isPrivateLanIP(ip) {
				nextRoute = isVpnActive ? .vpnDirect : .lanDirect
			} else if isCgnatOrTailscaleIP(ip) {
				nextRoute = .vpnDirect
			} else if lower.contains("p2p") || lower.contains("stun") || lower.contains("bud") || lower.contains("sctp") || lower.contains("cand") {
				nextRoute = isVpnActive ? .vpnDirect : .p2pDirect
			}
		} else if lower.contains("stun_p2p") || lower.contains("p2p") {
			nextRoute = isVpnActive ? .vpnDirect : .p2pDirect
		} else if lower.contains("lan") && (lower.contains("connect") || lower.contains("cand")) {
			nextRoute = .lanDirect
		}

		if nextRoute != nil || extractedIP != nil {
			DispatchQueue.main.async {
				if let r = nextRoute {
					// Never downgrade a confirmed LAN/VPN direct route back to unknown
					if r == .relay || self.routeKind == .unknown || self.routeKind == .p2pDirect {
						self.routeKind = r
					}
				}
				if let ep = extractedIP {
					self.detectedEndpoint = ep
				}
			}
		}
	}

	private func isPrivateLanIP(_ ipPort: String) -> Bool {
		let ip = ipPort.split(separator: ":").first.map(String.init) ?? ipPort
		if ip.hasPrefix("192.168.") || ip.hasPrefix("10.") { return true }
		if ip.hasPrefix("172.") {
			let parts = ip.split(separator: ".")
			if parts.count >= 2, let second = Int(parts[1]), second >= 16 && second <= 31 {
				return true
			}
		}
		return false
	}

	private func isCgnatOrTailscaleIP(_ ipPort: String) -> Bool {
		let ip = ipPort.split(separator: ":").first.map(String.init) ?? ipPort
		if ip.hasPrefix("100.") {
			let parts = ip.split(separator: ".")
			if parts.count >= 2, let second = Int(parts[1]), second >= 64 && second <= 127 {
				return true
			}
		}
		return false
	}

	// MARK: - Wake-on-LAN (Magic Packet over Native BSD UDP Socket)

	static func parseMacBytes(_ raw: String) -> [UInt8]? {
		let cleaned = raw.trimmingCharacters(in: .whitespacesAndNewlines)
			.replacingOccurrences(of: ":", with: "")
			.replacingOccurrences(of: "-", with: "")
			.replacingOccurrences(of: ".", with: "")
			.replacingOccurrences(of: " ", with: "")
		guard cleaned.count == 12 else { return nil }
		var bytes: [UInt8] = []
		bytes.reserveCapacity(6)
		var idx = cleaned.startIndex
		for _ in 0..<6 {
			let next = cleaned.index(idx, offsetBy: 2)
			guard let b = UInt8(cleaned[idx..<next], radix: 16) else { return nil }
			bytes.append(b)
			idx = next
		}
		return bytes
	}

	static func buildMagicPacket(macBytes: [UInt8]) -> [UInt8] {
		var packet = [UInt8](repeating: 0xFF, count: 6)
		packet.reserveCapacity(102)
		for _ in 0..<16 {
			packet.append(contentsOf: macBytes)
		}
		return packet
	}

	@discardableResult
	func sendWakeOnLan(
		mac: String = SettingsHandler.wolMacAddress,
		targetHost: String = SettingsHandler.wolBroadcastHost,
		port: Int = SettingsHandler.wolPort
	) -> Bool {
		guard let macBytes = Self.parseMacBytes(mac) else {
			setWolStatus(L("direct.wol.invalidMac"))
			return false
		}
		let packet = Self.buildMagicPacket(macBytes: macBytes)
		let trimmedHost = targetHost.trimmingCharacters(in: .whitespacesAndNewlines)
		let primaryHost = trimmedHost.isEmpty ? "255.255.255.255" : trimmedHost
		let primaryPort = UInt16(max(1, min(65535, port)))

		var targets: [(String, UInt16)] = [(primaryHost, primaryPort)]
		if primaryPort != 9 { targets.append((primaryHost, 9)) }
		if primaryPort != 7 { targets.append((primaryHost, 7)) }
		if primaryHost != "255.255.255.255" {
			targets.append(("255.255.255.255", primaryPort))
		}

		DispatchQueue.global(qos: .userInitiated).async {
			var sentAny = false
			for burst in 0..<3 {
				if burst > 0 { usleep(80_000) }
				for (host, p) in targets {
					if Self.sendUdpPacket(packet, host: host, port: p) {
						sentAny = true
					}
				}
			}
			let macDisplay = macBytes.map { String(format: "%02X", $0) }.joined(separator: ":")
			DispatchQueue.main.async {
				if sentAny {
					appNote("[wol] magic packet sent to \(macDisplay) via \(primaryHost):\(primaryPort)")
					self.setWolStatus("⚡ \(L("direct.wol.sent")) \(macDisplay)")
					UINotificationFeedbackGenerator().notificationOccurred(.success)
				} else {
					self.setWolStatus(L("direct.wol.failed"))
					UINotificationFeedbackGenerator().notificationOccurred(.error)
				}
			}
		}
		return true
	}

	private static func sendUdpPacket(_ data: [UInt8], host: String, port: UInt16) -> Bool {
		let fd = socket(AF_INET, SOCK_DGRAM, IPPROTO_UDP)
		guard fd >= 0 else { return false }
		defer { close(fd) }

		var broadcast: Int32 = 1
		setsockopt(fd, SOL_SOCKET, SO_BROADCAST, &broadcast, socklen_t(MemoryLayout<Int32>.size))

		var hints = addrinfo()
		hints.ai_family = AF_INET
		hints.ai_socktype = SOCK_DGRAM
		hints.ai_protocol = IPPROTO_UDP
		var res: UnsafeMutablePointer<addrinfo>?
		guard getaddrinfo(host, "\(port)", &hints, &res) == 0, let info = res else {
			return false
		}
		defer { freeaddrinfo(res) }

		let sent = data.withUnsafeBytes { rawBuf -> Int in
			guard let base = rawBuf.baseAddress else { return -1 }
			return sendto(fd, base, data.count, 0, info.pointee.ai_addr, info.pointee.ai_addrlen)
		}
		return sent == data.count
	}

	private func setWolStatus(_ message: String) {
		DispatchQueue.main.async {
			self.wolClearWork?.cancel()
			self.wolStatusText = message
			let work = DispatchWorkItem { [weak self] in
				self?.wolStatusText = nil
			}
			self.wolClearWork = work
			DispatchQueue.main.asyncAfter(deadline: .now() + 3.5, execute: work)
		}
	}
}

// MARK: - Live Direct-Route & Parsec Network Ping Tester

struct PingProbeResult {
	let targetName: String
	let minMs: Double
	let avgMs: Double
	let maxMs: Double
	let jitterMs: Double
	let lossPercent: Double
	let reachable: Bool
}

final class DirectPingTester: ObservableObject {
	@Published var isTesting: Bool = false
	@Published var parsecResult: PingProbeResult? = nil
	@Published var customResult: PingProbeResult? = nil
	@Published var verdictText: String = ""
	@Published var verdictColor: Color = .green

	func runTest(customTarget: String) {
		guard !isTesting else { return }
		DirectConnectManager.shared.refreshVpnStatus()
		isTesting = true
		parsecResult = nil
		customResult = nil
		verdictText = ""

		let trimmed = customTarget.trimmingCharacters(in: .whitespacesAndNewlines)

		DispatchQueue.global(qos: .userInitiated).async {
			let parsecProbe = self.probeTcpEndpoint(host: "kessel-ws.parsec.app", port: 443, label: "Parsec Signal", count: 5)
			var customProbe: PingProbeResult? = nil
			if !trimmed.isEmpty {
				let (h, p) = Self.parseHostPort(trimmed, defaultPort: 80)
				customProbe = self.probeTcpEndpoint(host: h, port: p, label: trimmed, count: 5)
			}

			DispatchQueue.main.async {
				self.parsecResult = parsecProbe
				self.customResult = customProbe
				self.computeVerdict(parsec: parsecProbe, custom: customProbe)
				self.isTesting = false
			}
		}
	}

	private static func parseHostPort(_ raw: String, defaultPort: UInt16) -> (String, UInt16) {
		let cleaned = raw
			.replacingOccurrences(of: "https://", with: "")
			.replacingOccurrences(of: "http://", with: "")
			.split(separator: "/").first.map(String.init) ?? raw
		let parts = cleaned.split(separator: ":")
		if parts.count == 2, let p = UInt16(parts[1]) {
			return (String(parts[0]), p)
		}
		return (cleaned, defaultPort)
	}

	private func probeTcpEndpoint(host: String, port: UInt16, label: String, count: Int) -> PingProbeResult {
		var samples: [Double] = []
		var failures = 0
		let q = DispatchQueue(label: "direct.ping.probe")

		for i in 0..<count {
			if i > 0 { usleep(90_000) }
			guard let nwPort = NWEndpoint.Port(rawValue: port) else {
				failures += 1
				continue
			}
			let conn = NWConnection(host: NWEndpoint.Host(host), port: nwPort, using: .tcp)
			let sem = DispatchSemaphore(value: 0)
			let start = CACurrentMediaTime()
			var done = false
			var elapsedMs: Double? = nil

			conn.stateUpdateHandler = { state in
				switch state {
				case .ready:
					if !done {
						done = true
						elapsedMs = (CACurrentMediaTime() - start) * 1000.0
						conn.cancel()
						sem.signal()
					}
				case .failed, .cancelled:
					if !done {
						done = true
						sem.signal()
					}
				default:
					break
				}
			}
			conn.start(queue: q)
			let waitRes = sem.wait(timeout: .now() + 2.2)
			if waitRes == .timedOut && !done {
				done = true
				conn.cancel()
			}
			if let ms = elapsedMs {
				samples.append(ms)
			} else {
				failures += 1
			}
		}

		guard !samples.isEmpty else {
			return PingProbeResult(targetName: label, minMs: 0, avgMs: 0, maxMs: 0, jitterMs: 0, lossPercent: 100, reachable: false)
		}
		let mn = samples.min() ?? 0
		let mx = samples.max() ?? 0
		let avg = samples.reduce(0, +) / Double(samples.count)
		var jitterSum = 0.0
		if samples.count > 1 {
			for i in 1..<samples.count {
				jitterSum += abs(samples[i] - samples[i - 1])
			}
		}
		let jitter = samples.count > 1 ? jitterSum / Double(samples.count - 1) : 0
		let loss = Double(failures) / Double(count) * 100.0
		return PingProbeResult(targetName: label, minMs: mn, avgMs: avg, maxMs: mx, jitterMs: jitter, lossPercent: loss, reachable: true)
	}

	private func computeVerdict(parsec: PingProbeResult, custom: PingProbeResult?) {
		let primary = custom ?? parsec
		if !primary.reachable {
			verdictText = L("direct.verdict.offline")
			verdictColor = .red
		} else if primary.lossPercent >= 20 || primary.jitterMs >= 35 || primary.avgMs >= 130 {
			verdictText = L("direct.verdict.bad")
			verdictColor = .red
		} else if primary.jitterMs >= 15 || primary.avgMs >= 65 {
			verdictText = L("direct.verdict.fair")
			verdictColor = .yellow
		} else {
			verdictText = L("direct.verdict.great")
			verdictColor = .green
		}
	}
}

// MARK: - Direct Connect Pro Sheet (Wake-on-LAN + Live Route Ping Test + Custom STUN/Address)

struct DirectConnectProSheet: View {
	@Binding var isPresented: Bool
	@ObservedObject private var settings = SettingsStore.shared
	@ObservedObject private var direct = DirectConnectManager.shared
	@ObservedObject private var optimizer = ConnectionOptimizer.shared
	@StateObject private var pingTester = DirectPingTester()

	@State private var macInput: String = SettingsHandler.wolMacAddress
	@State private var wolHostInput: String = SettingsHandler.wolBroadcastHost
	@State private var wolPortInput: String = "\(SettingsHandler.wolPort)"
	@State private var pingHostInput: String = SettingsHandler.directPingHost
	@State private var customAddrInput: String = SettingsHandler.customParsecAddress
	@State private var customStunInput: String = SettingsHandler.customStunAddress

	private var theme: AppThemeStyle { settings.appTheme }
	private var accent: Color { settings.appAccent.color }

	var body: some View {
		NavigationView {
			ScrollView {
				VStack(spacing: 14) {
					networkOverviewCard
					wakeOnLanCard
					pingTestCard
					advancedSdkCard
				}
				.padding()
			}
			.background(theme.pageBackground.edgesIgnoringSafeArea(.all))
			.foregroundColor(theme.foreground)
			.navigationBarTitle(L("direct.title"), displayMode: .inline)
			.navigationBarItems(trailing: Button(L("gp.done")) {
				saveFields()
				isPresented = false
			}.foregroundColor(accent))
		}
		.accentColor(accent)
		.preferredColorScheme(theme.colorScheme)
		.onAppear {
			direct.refreshVpnStatus()
		}
	}

	private var networkOverviewCard: some View {
		VStack(alignment: .leading, spacing: 8) {
			HStack(spacing: 8) {
				Image(systemName: direct.isVpnActive ? "lock.shield.fill" : (optimizer.isOnCellular ? "antenna.radiowaves.left.and.right" : "wifi"))
					.foregroundColor(accent)
				Text(direct.isVpnActive ? "\(optimizer.isOnCellular ? "4G/5G" : "Wi-Fi") + VPN" : (optimizer.isOnCellular ? "4G/5G" : "Wi-Fi"))
					.font(.system(size: 14, weight: .bold))
				Spacer()
				Text(settings.transportProtocol.shortLabel)
					.font(.system(size: 11, weight: .bold))
					.foregroundColor(.black)
					.padding(.horizontal, 8)
					.padding(.vertical, 3)
					.background(accent)
					.cornerRadius(6)
			}
			Text(direct.isVpnActive ? L("direct.vpnHint") : L("direct.routeHint"))
				.font(.system(size: 12))
				.opacity(0.72)
		}
		.padding(12)
		.background(RoundedRectangle(cornerRadius: 12).fill(theme.cardBackground))
		.overlay(RoundedRectangle(cornerRadius: 12).stroke(accent.opacity(0.32), lineWidth: 1))
	}

	private var wakeOnLanCard: some View {
		VStack(alignment: .leading, spacing: 10) {
			HStack {
				Image(systemName: "bolt.circle.fill")
					.foregroundColor(accent)
				Text(L("direct.wol.title"))
					.font(.system(size: 15, weight: .bold))
				Spacer()
			}

			VStack(alignment: .leading, spacing: 4) {
				Text(L("direct.wol.mac"))
					.font(.system(size: 11, weight: .semibold))
					.opacity(0.68)
				TextField("30:56:0F:3A:1A:F7", text: $macInput)
					.textFieldStyle(RoundedBorderTextFieldStyle())
					.autocapitalization(.allCharacters)
					.disableAutocorrection(true)
			}

			HStack(spacing: 8) {
				VStack(alignment: .leading, spacing: 4) {
					Text(L("direct.wol.target"))
						.font(.system(size: 11, weight: .semibold))
						.opacity(0.68)
					TextField("255.255.255.255", text: $wolHostInput)
						.textFieldStyle(RoundedBorderTextFieldStyle())
						.disableAutocorrection(true)
				}
				VStack(alignment: .leading, spacing: 4) {
					Text(L("direct.wol.port"))
						.font(.system(size: 11, weight: .semibold))
						.opacity(0.68)
					TextField("9", text: $wolPortInput)
						.textFieldStyle(RoundedBorderTextFieldStyle())
						.keyboardType(.numberPad)
						.frame(width: 72)
				}
			}

			Button(action: {
				saveFields()
				direct.sendWakeOnLan()
			}) {
				HStack {
					Image(systemName: "power")
					Text(L("direct.wol.btn"))
						.fontWeight(.bold)
				}
				.foregroundColor(.black)
				.frame(maxWidth: .infinity)
				.padding(.vertical, 10)
				.background(accent)
				.cornerRadius(10)
			}

			if let status = direct.wolStatusText {
				Text(status)
					.font(.system(size: 12, weight: .semibold))
					.foregroundColor(accent)
			}
		}
		.padding(12)
		.background(RoundedRectangle(cornerRadius: 12).fill(theme.cardBackground))
	}

	private var pingTestCard: some View {
		VStack(alignment: .leading, spacing: 10) {
			HStack {
				Image(systemName: "waveform.path.ecg")
					.foregroundColor(accent)
				Text(L("direct.ping.title"))
					.font(.system(size: 15, weight: .bold))
				Spacer()
			}

			VStack(alignment: .leading, spacing: 4) {
				Text(L("direct.ping.customHost"))
					.font(.system(size: 11, weight: .semibold))
					.opacity(0.68)
				TextField("192.168.1.1:80", text: $pingHostInput)
					.textFieldStyle(RoundedBorderTextFieldStyle())
					.disableAutocorrection(true)
			}

			Button(action: {
				saveFields()
				pingTester.runTest(customTarget: pingHostInput)
			}) {
				HStack {
					if pingTester.isTesting {
						ActivityIndicator(isAnimating: .constant(true), style: .medium, tint: .black)
							.frame(width: 18, height: 18)
					} else {
						Image(systemName: "play.fill")
					}
					Text(pingTester.isTesting ? L("direct.ping.running") : L("direct.ping.run"))
						.fontWeight(.bold)
				}
				.foregroundColor(.black)
				.frame(maxWidth: .infinity)
				.padding(.vertical, 10)
				.background(pingTester.isTesting ? Color.gray : accent)
				.cornerRadius(10)
			}
			.disabled(pingTester.isTesting)

			if let res = pingTester.parsecResult {
				probeRow(res)
			}
			if let custom = pingTester.customResult {
				probeRow(custom)
			}
			if !pingTester.verdictText.isEmpty {
				Text(pingTester.verdictText)
					.font(.system(size: 12, weight: .bold))
					.foregroundColor(pingTester.verdictColor)
					.padding(.top, 2)
			}
		}
		.padding(12)
		.background(RoundedRectangle(cornerRadius: 12).fill(theme.cardBackground))
	}

	private func probeRow(_ r: PingProbeResult) -> some View {
		VStack(alignment: .leading, spacing: 4) {
			HStack {
				Text(r.targetName)
					.font(.system(size: 12, weight: .bold))
				Spacer()
				if r.reachable {
					Text(String(format: "%.0f ms", r.avgMs))
						.font(.system(size: 12, weight: .bold, design: .monospaced))
						.foregroundColor(r.avgMs < 65 ? .green : (r.avgMs < 120 ? .yellow : .red))
				} else {
					Text("Timeout")
						.font(.system(size: 12, weight: .bold))
						.foregroundColor(.red)
				}
			}
			if r.reachable {
				Text(String(format: "Min %.0fms • Max %.0fms • Jitter %.0fms • Loss %.0f%%", r.minMs, r.maxMs, r.jitterMs, r.lossPercent))
					.font(.system(size: 11, design: .monospaced))
					.opacity(0.75)
			}
		}
		.padding(8)
		.background(Color.black.opacity(0.22))
		.cornerRadius(8)
	}

	private var advancedSdkCard: some View {
		VStack(alignment: .leading, spacing: 10) {
			HStack {
				Image(systemName: "slider.horizontal.below.rectangle")
					.foregroundColor(accent)
				Text(L("direct.adv.title"))
					.font(.system(size: 15, weight: .bold))
				Spacer()
			}
			Text(L("direct.adv.hint"))
				.font(.system(size: 11))
				.opacity(0.68)

			VStack(alignment: .leading, spacing: 4) {
				Text("Custom Address (customAddress)")
					.font(.system(size: 11, weight: .semibold))
					.opacity(0.7)
				TextField(L("settings.auto"), text: $customAddrInput)
					.textFieldStyle(RoundedBorderTextFieldStyle())
					.disableAutocorrection(true)
			}

			VStack(alignment: .leading, spacing: 4) {
				Text("Custom STUN (stunAddress)")
					.font(.system(size: 11, weight: .semibold))
					.opacity(0.7)
				TextField(L("settings.auto"), text: $customStunInput)
					.textFieldStyle(RoundedBorderTextFieldStyle())
					.disableAutocorrection(true)
			}
		}
		.padding(12)
		.background(RoundedRectangle(cornerRadius: 12).fill(theme.cardBackground))
	}

	private func saveFields() {
		settings.wolMacAddress = macInput.trimmingCharacters(in: .whitespacesAndNewlines)
		settings.wolBroadcastHost = wolHostInput.trimmingCharacters(in: .whitespacesAndNewlines)
		settings.wolPort = Int(wolPortInput) ?? 9
		settings.directPingHost = pingHostInput.trimmingCharacters(in: .whitespacesAndNewlines)
		settings.customParsecAddress = customAddrInput.trimmingCharacters(in: .whitespacesAndNewlines)
		settings.customStunAddress = customStunInput.trimmingCharacters(in: .whitespacesAndNewlines)
	}
}
