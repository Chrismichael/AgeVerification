#if canImport(SwiftUI)
import SwiftUI
#if canImport(DeclaredAgeRange) && (os(iOS) || os(macOS))
@preconcurrency import DeclaredAgeRange
#endif

extension View {
    public func ageCheck(
        policy: AgeCheckPolicy = .whenRequired,
        perform action: @escaping @MainActor (AgeResult) -> Void = { _ in }
    ) -> some View {
        modifier(AgeCheckModifier(policy: policy, action: action))
    }

    #if DEBUG
    public func ageCheck(
        simulating result: AgeResult,
        perform action: @escaping @MainActor (AgeResult) -> Void
    ) -> some View {
        task { @MainActor in action(result) }
    }
    #endif
}

struct AgeCheckModifier: ViewModifier {
    let policy: AgeCheckPolicy
    let action: @MainActor (AgeResult) -> Void

    @ViewBuilder
    func body(content: Content) -> some View {
        #if canImport(DeclaredAgeRange) && (os(iOS) || os(macOS))
        if #available(iOS 26.4, macCatalyst 26.4, macOS 26.4, *) {
            content.modifier(LiveAgeCheckModifier(policy: policy, action: action))
        } else {
            content.task { @MainActor in action(.unavailable(.systemTooOld)) }
        }
        #else
        content.task { @MainActor in action(.unavailable(.unsupportedPlatform)) }
        #endif
    }
}

#if canImport(DeclaredAgeRange) && (os(iOS) || os(macOS))
@available(iOS 26.4, macCatalyst 26.4, macOS 26.4, *)
struct LiveAgeCheckModifier: ViewModifier {
    let policy: AgeCheckPolicy
    let action: @MainActor (AgeResult) -> Void

    @Environment(\.requestAgeRange) private var requestAgeRange
    @Environment(\.scenePhase) private var scenePhase
    @State private var delivered: AgeResult?

    func body(content: Content) -> some View {
        content.task(id: scenePhase) { @MainActor in
            guard scenePhase == .active else { return }
            let request = requestAgeRange
            let provider = AppleAgeProvider { try await request(ageGates: 13, 16, 18) }
            let result = await AgeCheckEngine.shared.check(policy: policy, provider: provider)
            guard delivered != result else { return }
            delivered = result
            action(result)
        }
    }
}
#endif
#endif
