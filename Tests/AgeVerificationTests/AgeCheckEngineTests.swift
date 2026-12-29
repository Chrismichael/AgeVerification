import XCTest
@testable import AgeVerification

@MainActor
final class FakeProvider: AgeProvider {
    var requirementResult: Result<AgeRequirement, Error> = .success(.required)
    var responses: [Result<AgeResponse, Error>]
    private(set) var requirementCalls = 0
    private(set) var requestCalls = 0
    var delay: UInt64 = 0
    var requirementDelay: UInt64 = 0

    init(_ responses: [Result<AgeResponse, Error>]) {
        self.responses = responses
    }

    func requirement() async throws -> AgeRequirement {
        requirementCalls += 1
        if requirementDelay > 0 { try await Task.sleep(nanoseconds: requirementDelay) }
        return try requirementResult.get()
    }

    func request() async throws -> AgeResponse {
        let index = min(requestCalls, responses.count - 1)
        requestCalls += 1
        if delay > 0 { try await Task.sleep(nanoseconds: delay) }
        return try responses[index].get()
    }
}

final class AgeCheckEngineTests: XCTestCase {
    let adult = AgeResponse.sharing(lowerBound: 18, upperBound: nil, source: .confirmed)
    let child = AgeResponse.sharing(lowerBound: nil, upperBound: 12, source: .guardianDeclared)

    @MainActor
    func testAsksOncePerLaunch() async {
        let engine = AgeCheckEngine()
        let provider = FakeProvider([.success(adult)])
        for _ in 0..<5 {
            let result = await engine.check(policy: .whenRequired, provider: provider)
            XCTAssertTrue(result.isKnownAdult)
        }
        XCTAssertEqual(provider.requestCalls, 1)
        XCTAssertEqual(engine.latest?.signal?.source, .confirmed)
    }

    @MainActor
    func testNeverAsksWhenNotRequired() async {
        let engine = AgeCheckEngine()
        let provider = FakeProvider([.success(adult)])
        provider.requirementResult = .success(.notRequired)
        let result = await engine.check(policy: .whenRequired, provider: provider)
        XCTAssertEqual(result, .notRequired)
        XCTAssertEqual(provider.requestCalls, 0)
    }

    @MainActor
    func testUnknownRequirementIsReportedNotHidden() async {
        let engine = AgeCheckEngine()
        let provider = FakeProvider([.success(adult)])
        provider.requirementResult = .success(.unknown)
        let result = await engine.check(policy: .whenRequired, provider: provider)
        XCTAssertEqual(result, .unavailable(.requirementUnknown))
        XCTAssertEqual(provider.requestCalls, 0)
    }

    @MainActor
    func testAlwaysSkipsTheRequirementLookup() async {
        let engine = AgeCheckEngine()
        let provider = FakeProvider([.success(child)])
        provider.requirementResult = .success(.notRequired)
        let result = await engine.check(policy: .always, provider: provider)
        XCTAssertEqual(result.bracket, .under13)
        XCTAssertEqual(provider.requirementCalls, 0)
    }

    @MainActor
    func testDeclinedIsNeverAskedAgain() async {
        let engine = AgeCheckEngine()
        let provider = FakeProvider([.success(.declined), .success(adult)])
        _ = await engine.check(policy: .whenRequired, provider: provider)
        let second = await engine.check(policy: .whenRequired, provider: provider)
        XCTAssertEqual(second, .declined)
        XCTAssertEqual(provider.requestCalls, 1)
    }

    @MainActor
    func testRecoversFromATemporaryFailure() async {
        let engine = AgeCheckEngine()
        let provider = FakeProvider([.failure(AgeIssue.network), .success(child)])
        let first = await engine.check(policy: .whenRequired, provider: provider)
        XCTAssertEqual(first, .unavailable(.network))
        let second = await engine.check(policy: .whenRequired, provider: provider)
        XCTAssertTrue(second.isKnownMinor)
    }

    @MainActor
    func testStopsRetryingAfterThreeFailures() async {
        let engine = AgeCheckEngine()
        let provider = FakeProvider([.failure(AgeIssue.notAvailable)])
        for _ in 0..<10 { _ = await engine.check(policy: .whenRequired, provider: provider) }
        XCTAssertEqual(provider.requestCalls, 3)
    }

    @MainActor
    func testPermanentFailuresAreNotRetried() async {
        let engine = AgeCheckEngine()
        let provider = FakeProvider([.failure(AgeIssue.invalidRequest)])
        for _ in 0..<4 { _ = await engine.check(policy: .whenRequired, provider: provider) }
        XCTAssertEqual(provider.requestCalls, 1)
    }

    @MainActor
    func testBusyScreenDoesNotUseUpAttempts() async {
        let engine = AgeCheckEngine()
        let busy = Array(repeating: Result<AgeResponse, Error>.failure(AgeIssue.notReadyToPresent), count: 6)
        let provider = FakeProvider(busy + [.success(adult)])
        var result = AgeResult.notRequired
        for _ in 0..<7 { result = await engine.check(policy: .whenRequired, provider: provider) }
        XCTAssertTrue(result.isKnownAdult)
    }

    @MainActor
    func testManyWindowsShareOneRequest() async {
        let engine = AgeCheckEngine()
        let provider = FakeProvider([.success(adult)])
        provider.delay = 50_000_000
        let tasks = (0..<20).map { _ in
            Task { @MainActor in await engine.check(policy: .whenRequired, provider: provider) }
        }
        for task in tasks {
            let result = await task.value
            XCTAssertTrue(result.isKnownAdult)
        }
        XCTAssertEqual(provider.requestCalls, 1)
    }

    @MainActor
    func testCancellingOneCallerKeepsTheAnswer() async {
        let engine = AgeCheckEngine()
        let provider = FakeProvider([.success(child)])
        provider.delay = 50_000_000
        let first = Task { @MainActor in await engine.check(policy: .whenRequired, provider: provider) }
        await Task.yield()
        first.cancel()
        let second = await engine.check(policy: .whenRequired, provider: provider)
        XCTAssertTrue(second.isKnownMinor)
        XCTAssertEqual(provider.requestCalls, 1)
    }

    @MainActor
    func testResetDropsAnAnswerStillInFlight() async {
        let engine = AgeCheckEngine()
        let old = FakeProvider([.success(adult)])
        old.delay = 50_000_000
        let first = Task { @MainActor in await engine.check(policy: .whenRequired, provider: old) }
        while old.requestCalls == 0 { await Task.yield() }
        engine.reset()
        let fresh = FakeProvider([.success(child)])
        let result = await engine.check(policy: .whenRequired, provider: fresh)
        _ = await first.value
        XCTAssertTrue(result.isKnownMinor)
        XCTAssertEqual(engine.latest?.isKnownMinor, true)
    }

    @MainActor
    func testEmptyAnswerIsNeverTreatedAsAdult() async {
        let engine = AgeCheckEngine()
        let provider = FakeProvider([.success(.sharing(lowerBound: nil, upperBound: nil, source: .unknown))])
        let result = await engine.check(policy: .whenRequired, provider: provider)
        XCTAssertEqual(result, .unavailable(.unreadableResponse))
        XCTAssertFalse(result.isKnownAdult)
    }

    @MainActor
    func testAppleNeverAnsweringDoesNotHangTheApp() async {
        let engine = AgeCheckEngine(lookupTimeout: 50_000_000)
        let provider = FakeProvider([.success(adult)])
        provider.requirementDelay = 300_000_000
        let result = await engine.check(policy: .whenRequired, provider: provider)
        XCTAssertEqual(result, .unavailable(.timedOut))
        XCTAssertEqual(provider.requestCalls, 0)
        provider.requirementDelay = 0
        let second = await engine.check(policy: .whenRequired, provider: provider)
        XCTAssertTrue(second.isKnownAdult)
        try? await Task.sleep(nanoseconds: 350_000_000)
        XCTAssertEqual(engine.latest, second)
    }
}
