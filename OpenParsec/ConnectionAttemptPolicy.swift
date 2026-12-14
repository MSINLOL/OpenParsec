struct ConnectionAttemptPolicy {
	private(set) var activePolls = 0
	static let timeoutPolls = 30
	var maxPolls: Int = Self.timeoutPolls

	init(maxPolls: Int = Self.timeoutPolls) {
		self.maxPolls = max(4, maxPolls)
	}

	mutating func tick(isActive: Bool) -> Bool {
		guard isActive else { return false }
		activePolls += 1
		return true
	}

	var timedOut: Bool { activePolls >= maxPolls }

	static func shouldRetry(isPeerFailure: Bool, alreadyRetried: Bool) -> Bool {
		isPeerFailure && !alreadyRetried
	}
}
