enum AgeRequirement: Sendable {
    case required
    case notRequired
    case unknown
}

enum AgeResponse: Sendable {
    case sharing(lowerBound: Int?, upperBound: Int?, source: AgeSource)
    case declined
}

@MainActor
protocol AgeProvider {
    func requirement() async throws -> AgeRequirement
    func request() async throws -> AgeResponse
}

@MainActor
final class AgeCheckEngine {
    static let shared = AgeCheckEngine()

    private let maximumAttempts: Int
    private let lookupTimeout: UInt64
    private var attempts = 0
    private var generation = 0
    private var settled: AgeResult?
    private var running: Task<AgeResult, Never>?

    init(maximumAttempts: Int = 3, lookupTimeout: UInt64 = 15_000_000_000) {
        self.maximumAttempts = maximumAttempts
        self.lookupTimeout = lookupTimeout
    }

    var latest: AgeResult? { settled }

    var needsCheck: Bool {
        guard let settled else { return true }
        guard case .unavailable(let issue) = settled else { return false }
        return issue.isWorthRetrying && attempts < maximumAttempts
    }

    func reset() {
        generation += 1
        attempts = 0
        settled = nil
        running = nil
    }

    func check(policy: AgeCheckPolicy, provider: AgeProvider) async -> AgeResult {
        if let running { return await running.value }
        if let settled, !needsCheck { return settled }
        let current = generation
        let timeout = lookupTimeout
        let task = Task { @MainActor in
            let result = await Self.evaluate(policy: policy, provider: provider, timeout: timeout)
            if current == self.generation {
                if result != .unavailable(.notReadyToPresent) { self.attempts += 1 }
                self.settled = result
                self.running = nil
            }
            return result
        }
        running = task
        return await task.value
    }

    private static func requirement(from provider: AgeProvider, timeout: UInt64) async throws -> AgeRequirement {
        let race = AgeRace()
        return try await withCheckedThrowingContinuation { continuation in
            race.continuation = continuation
            Task { @MainActor in
                do {
                    let value = try await provider.requirement()
                    race.finish(.success(value))
                } catch {
                    race.finish(.failure(error))
                }
            }
            Task { @MainActor in
                try? await Task.sleep(nanoseconds: timeout)
                race.finish(.failure(AgeIssue.timedOut))
            }
        }
    }

    private static func evaluate(
        policy: AgeCheckPolicy,
        provider: AgeProvider,
        timeout: UInt64
    ) async -> AgeResult {
        do {
            if policy == .whenRequired {
                switch try await requirement(from: provider, timeout: timeout) {
                case .required: break
                case .notRequired: return .notRequired
                case .unknown: return .unavailable(.requirementUnknown)
                }
            }
            switch try await provider.request() {
            case .declined:
                return .declined
            case .sharing(let lower, let upper, let source):
                guard let signal = AgeSignal(lowerBound: lower, upperBound: upper, source: source) else {
                    return .unavailable(.unreadableResponse)
                }
                return .signal(signal)
            }
        } catch let issue as AgeIssue {
            return .unavailable(issue)
        } catch {
            return .unavailable(.unexpected)
        }
    }
}

@MainActor
private final class AgeRace {
    var continuation: CheckedContinuation<AgeRequirement, Error>?

    func finish(_ result: Result<AgeRequirement, Error>) {
        continuation?.resume(with: result)
        continuation = nil
    }
}
