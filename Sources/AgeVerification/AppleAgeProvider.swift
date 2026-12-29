#if canImport(DeclaredAgeRange) && (os(iOS) || os(macOS))
#if !compiler(>=6.3)
#error("AgeVerification needs Xcode 26.5 or later.")
#endif
@preconcurrency import DeclaredAgeRange

@available(iOS 26.4, macCatalyst 26.4, macOS 26.4, *)
struct AppleAgeProvider: AgeProvider {
    let send: @MainActor () async throws -> AgeRangeService.Response

    func requirement() async throws -> AgeRequirement {
        do {
            let features = try await AgeRangeService.shared.requiredRegulatoryFeatures
            if features.contains(.declaredAgeRangeRequired) { return .required }
            #if os(macOS)
            return .unknown
            #else
            return .notRequired
            #endif
        } catch {
            throw Self.issue(for: error)
        }
    }

    func request() async throws -> AgeResponse {
        do {
            switch try await send() {
            case .declinedSharing:
                return .declined
            case .sharing(let range):
                return .sharing(
                    lowerBound: range.lowerBound,
                    upperBound: range.upperBound,
                    source: Self.source(for: range.ageRangeDeclaration)
                )
            @unknown default:
                return .sharing(lowerBound: nil, upperBound: nil, source: .unknown)
            }
        } catch {
            #if compiler(>=6.4)
            if #available(iOS 27.0, macCatalyst 27.0, macOS 27.0, *),
               let error = error as? AgeRangeService.Error, error == .declinedOnboarding {
                return .declined
            }
            #endif
            throw Self.issue(for: error)
        }
    }

    static func source(for declaration: AgeRangeService.AgeRangeDeclaration?) -> AgeSource {
        guard let declaration else { return .unknown }
        if declaration == .selfDeclared { return .selfDeclared }
        if declaration == .guardianDeclared { return .guardianDeclared }
        if #available(iOS 26.5, macCatalyst 26.5, macOS 26.5, *), declaration == .confirmed {
            return .confirmed
        }
        return .unknown
    }

    static func issue(for error: any Error) -> AgeIssue {
        if let issue = error as? AgeIssue { return issue }
        guard let error = error as? AgeRangeService.Error else { return .unexpected }
        if error == .notAvailable { return .notAvailable }
        if error == .invalidRequest { return .invalidRequest }
        #if compiler(>=6.4)
        if #available(iOS 27.0, macCatalyst 27.0, macOS 27.0, *) {
            if error == .invalidAccount { return .invalidAccount }
            if error == .network { return .network }
        }
        #endif
        return .unexpected
    }
}
#endif
