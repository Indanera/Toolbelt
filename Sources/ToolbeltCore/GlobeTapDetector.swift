import Foundation

public struct GlobeTapDetector {
    public enum Input: Equatable {
        case globeDown(otherModifiers: Bool)
        case globeUp
        case other
    }

    public var maximumDuration: TimeInterval = 0.8

    private var pressedAt: TimeInterval?

    public init() {}

    public mutating func reset() { pressedAt = nil }

    public mutating func handle(_ input: Input, at time: TimeInterval) -> Bool {
        switch input {
        case .globeDown(let otherModifiers):
            pressedAt = otherModifiers ? nil : time
            return false
        case .other:
            pressedAt = nil
            return false
        case .globeUp:
            defer { pressedAt = nil }
            guard let pressedAt else { return false }
            return time - pressedAt <= maximumDuration
        }
    }
}
