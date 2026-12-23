import Foundation

/// One packet from the Bluetooth Heart Rate Measurement characteristic (0x2A37).
///
/// The Polar H10, like every standard heart rate strap, sends one about once a second.
public struct HeartRateMeasurement: Equatable, Sendable {
    /// Beats per minute, as the monitor computed it.
    public let beatsPerMinute: Int
    /// Whether the strap touches the skin, or `nil` when the monitor doesn't say.
    public let hasSkinContact: Bool?

    /// Reads a packet, or returns `nil` when it is too short to hold a heart rate.
    public init?(packet: Data) {
        let bytes = [UInt8](packet)
        guard let flags = bytes.first else { return nil }

        let isSixteenBit = flags & 0b0000_0001 != 0
        if isSixteenBit {
            guard bytes.count >= 3 else { return nil }
            beatsPerMinute = Int(bytes[1]) | Int(bytes[2]) << 8
        } else {
            guard bytes.count >= 2 else { return nil }
            beatsPerMinute = Int(bytes[1])
        }

        let reportsContact = flags & 0b0000_0100 != 0
        hasSkinContact = reportsContact ? flags & 0b0000_0010 != 0 : nil
    }

    /// Whether this is a real heart rate. A strap that has lost the skin sends 0, or says so.
    public var isUsable: Bool {
        beatsPerMinute > 0 && hasSkinContact != false
    }
}
