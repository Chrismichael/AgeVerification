public enum AgeBracket: String, Sendable, CaseIterable {
    case under13
    case from13to15
    case from16to17
    case adult
}

public enum AgeSource: String, Sendable {
    case selfDeclared
    case guardianDeclared
    case confirmed
    case unknown
}

public struct AgeSignal: Sendable, Equatable {
    public let lowerBound: Int?
    public let upperBound: Int?
    public let source: AgeSource

    public init?(lowerBound: Int?, upperBound: Int?, source: AgeSource = .unknown) {
        guard lowerBound != nil || upperBound != nil else { return nil }
        if let lowerBound, lowerBound < 0 { return nil }
        if let upperBound, upperBound < (lowerBound ?? 0) { return nil }
        self.lowerBound = lowerBound
        self.upperBound = upperBound
        self.source = source
    }

    public var bracket: AgeBracket? {
        let low = lowerBound ?? 0
        if low >= 18 { return .adult }
        guard let high = upperBound else { return nil }
        if high < 13 { return .under13 }
        if low >= 13, high < 16 { return .from13to15 }
        if low >= 16, high < 18 { return .from16to17 }
        return nil
    }

    public func isAtLeast(_ age: Int) -> Bool? {
        if (lowerBound ?? 0) >= age { return true }
        if let upperBound, upperBound < age { return false }
        return nil
    }
}
