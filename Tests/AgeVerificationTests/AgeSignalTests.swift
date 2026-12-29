import XCTest
@testable import AgeVerification

final class AgeSignalTests: XCTestCase {
    func testAppleSandboxRanges() {
        XCTAssertEqual(AgeSignal(lowerBound: nil, upperBound: 12)?.bracket, .under13)
        XCTAssertEqual(AgeSignal(lowerBound: 13, upperBound: 15)?.bracket, .from13to15)
        XCTAssertEqual(AgeSignal(lowerBound: 16, upperBound: 17)?.bracket, .from16to17)
        XCTAssertEqual(AgeSignal(lowerBound: 18, upperBound: nil)?.bracket, .adult)
    }

    func testMissingOrBrokenBoundsAreRejected() {
        XCTAssertNil(AgeSignal(lowerBound: nil, upperBound: nil))
        XCTAssertNil(AgeSignal(lowerBound: 18, upperBound: 13))
        XCTAssertNil(AgeSignal(lowerBound: -1, upperBound: 12))
        XCTAssertNil(AgeSignal(lowerBound: nil, upperBound: -1))
    }

    func testRangesThatCrossABracketStayUnknown() {
        XCTAssertNil(AgeSignal(lowerBound: 13, upperBound: 17)?.bracket)
        XCTAssertNil(AgeSignal(lowerBound: 16, upperBound: nil)?.bracket)
        XCTAssertNil(AgeSignal(lowerBound: 15, upperBound: 20)?.isAtLeast(18))
    }

    func testEveryAgeLandsInTheRightBracket() {
        for age in 0...110 {
            let expected: AgeBracket = age < 13 ? .under13 : age < 16 ? .from13to15 : age < 18 ? .from16to17 : .adult
            let signal = AgeSignal(lowerBound: age, upperBound: age)
            XCTAssertEqual(signal?.bracket, expected)
            XCTAssertEqual(signal?.isAtLeast(18), age >= 18)
        }
    }

    func testOnlyARealSignalCountsAsAdultOrMinor() {
        let others: [AgeResult] = [.notRequired, .declined, .unavailable(.network), .unavailable(.systemTooOld)]
        for result in others {
            XCTAssertFalse(result.isKnownAdult)
            XCTAssertFalse(result.isKnownMinor)
            XCTAssertNil(result.bracket)
        }
    }
}
