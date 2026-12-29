public enum AgeResult: Sendable, Equatable {
    case signal(AgeSignal)
    case notRequired
    case declined
    case unavailable(AgeIssue)

    public var signal: AgeSignal? {
        if case .signal(let signal) = self { return signal }
        return nil
    }

    public var bracket: AgeBracket? { signal?.bracket }

    public var isKnownAdult: Bool { signal?.isAtLeast(18) == true }

    public var isKnownMinor: Bool { signal?.isAtLeast(18) == false }
}

public enum AgeIssue: String, Error, Sendable {
    case systemTooOld
    case unsupportedPlatform
    case requirementUnknown
    case invalidAccount
    case invalidRequest
    case notAvailable
    case network
    case timedOut
    case notReadyToPresent
    case unreadableResponse
    case unexpected

    public var isWorthRetrying: Bool {
        switch self {
        case .network, .timedOut, .notAvailable, .notReadyToPresent: return true
        default: return false
        }
    }
}

public enum AgeCheckPolicy: Sendable {
    case whenRequired
    case always
}
