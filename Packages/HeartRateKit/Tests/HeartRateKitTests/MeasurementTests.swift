import Foundation
import HeartRateKit
import Testing

@Suite struct MeasurementTests {
    @Test("Reads the heart rate and skin contact", arguments: [
        ([0x00, 72], 72, nil),
        ([0x10, 72, 0x40, 0x03], 72, nil),        // with a beat-to-beat interval, as the H10 sends
        ([0x01, 0x2C, 0x01], 300, nil),           // two-byte heart rate
        ([0x06, 95], 95, true),
        ([0x04, 95], 95, false),
        ([0x16, 60, 0xE8, 0x03, 0xE8, 0x03], 60, true),
    ] as [([UInt8], Int, Bool?)])
    func reads(bytes: [UInt8], beats: Int, contact: Bool?) throws {
        let measurement = try #require(HeartRateMeasurement(packet: Data(bytes)))
        #expect(measurement.beatsPerMinute == beats)
        #expect(measurement.hasSkinContact == contact)
    }

    @Test("Refuses a packet that is cut short", arguments: [[], [0x00], [0x01, 72]] as [[UInt8]])
    func refusesShort(bytes: [UInt8]) {
        #expect(HeartRateMeasurement(packet: Data(bytes)) == nil)
    }

    @Test("Reads a packet that is a slice of a longer one")
    func readsSlice() {
        let slice = Data([0xFF, 0xFF, 0x00, 72]).dropFirst(2)
        #expect(HeartRateMeasurement(packet: slice)?.beatsPerMinute == 72)
    }

    @Test("Only a real heart rate is usable", arguments: [
        ([0x00, 72], true), ([0x00, 0], false), ([0x04, 72], false), ([0x06, 72], true),
    ] as [([UInt8], Bool)])
    func usable(bytes: [UInt8], isUsable: Bool) throws {
        #expect(try #require(HeartRateMeasurement(packet: Data(bytes))).isUsable == isUsable)
    }
}

@Suite struct TargetRangeTests {
    @Test("Both ends count as within", arguments: [
        (89, .below), (90, .within), (100, .within), (110, .within), (111, .above),
    ] as [(Int, TargetStatus)])
    func status(beats: Int, expected: TargetStatus) {
        #expect(TargetRange(low: 90, high: 110).status(of: beats) == expected)
    }

    @Test("A range is always possible", arguments: [
        (100, 80, 100, 105), (0, 500, 40, 220), (219, 220, 215, 220), (90, 92, 90, 95),
    ])
    func corrects(low: Int, high: Int, expectedLow: Int, expectedHigh: Int) {
        let range = TargetRange(low: low, high: high)
        #expect(range.low == expectedLow)
        #expect(range.high == expectedHigh)
    }
}

@Suite struct TargetChoiceTests {
    @Test("Raising the lowest and lowering it again gives back the highest that was chosen")
    func givesBackHighest() {
        var choice = TargetChoice(TargetRange(low: 90, high: 110))
        choice.setLow(120)
        #expect(choice.range == TargetRange(low: 120, high: 125))
        choice.setHigh(125)  // the wheel reporting where it was pushed
        choice.setLow(90)
        #expect(choice.range == TargetRange(low: 90, high: 110))
    }

    @Test("A highest that is chosen stays")
    func keepsChosenHighest() {
        var choice = TargetChoice(TargetRange(low: 90, high: 110))
        choice.setLow(120)
        choice.setHigh(130)
        choice.setLow(90)
        #expect(choice.range == TargetRange(low: 90, high: 130))
    }
}
