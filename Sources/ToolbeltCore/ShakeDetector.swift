import CoreGraphics
import Foundation

public struct ShakeDetector {
    public var requiredReversals = 3
    public var minimumStroke: CGFloat = 35
    public var window: TimeInterval = 0.8

    private var extreme: CGFloat?
    private var direction: CGFloat = 0
    private var reversals: [TimeInterval] = []

    public init() {}

    public mutating func reset() {
        extreme = nil
        direction = 0
        reversals = []
    }

    public mutating func add(x: CGFloat, at time: TimeInterval) -> Bool {
        guard let turningPoint = extreme else {
            extreme = x
            return false
        }
        let delta = x - turningPoint
        if direction != 0, delta * direction >= 0 {
            extreme = x
            return false
        }
        guard abs(delta) >= minimumStroke else { return false }

        let isReversal = direction != 0
        direction = delta > 0 ? 1 : -1
        extreme = x
        guard isReversal else { return false }

        reversals.append(time)
        reversals.removeAll { time - $0 > window }
        guard reversals.count >= requiredReversals else { return false }
        reset()
        return true
    }
}
