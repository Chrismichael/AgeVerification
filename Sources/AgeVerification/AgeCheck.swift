#if canImport(DeclaredAgeRange) && (os(iOS) || os(macOS))
@preconcurrency import DeclaredAgeRange
#endif
#if os(iOS)
import UIKit
#elseif os(macOS)
import AppKit
#endif

@MainActor
public enum AgeCheck {
    public static var latest: AgeResult? { AgeCheckEngine.shared.latest }

    public static func reset() {
        AgeCheckEngine.shared.reset()
    }

    #if canImport(DeclaredAgeRange) && os(iOS)
    public static func check(
        in controller: UIViewController,
        policy: AgeCheckPolicy = .whenRequired
    ) async -> AgeResult {
        guard #available(iOS 26.4, macCatalyst 26.4, *) else { return .unavailable(.systemTooOld) }
        let provider = AppleAgeProvider { [weak controller] in
            guard let controller, controller.presentedViewController == nil,
                  controller.viewIfLoaded?.window?.windowScene?.activationState == .foregroundActive
            else { throw AgeIssue.notReadyToPresent }
            return try await AgeRangeService.shared.requestAgeRange(ageGates: 13, 16, 18, in: controller)
        }
        return await AgeCheckEngine.shared.check(policy: policy, provider: provider)
    }
    #elseif canImport(DeclaredAgeRange) && os(macOS)
    public static func check(
        in window: NSWindow,
        policy: AgeCheckPolicy = .whenRequired
    ) async -> AgeResult {
        guard #available(macOS 26.4, *) else { return .unavailable(.systemTooOld) }
        let provider = AppleAgeProvider { [weak window] in
            guard let window, window.isVisible, window.attachedSheet == nil
            else { throw AgeIssue.notReadyToPresent }
            return try await AgeRangeService.shared.requestAgeRange(ageGates: 13, 16, 18, in: window)
        }
        return await AgeCheckEngine.shared.check(policy: policy, provider: provider)
    }
    #endif
}
