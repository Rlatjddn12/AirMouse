// 케이스 제스처: 톡 치기(탭), 손목 비틀기.
// 판정 방식(손이 거의 멈춘 상태의 가속도 급변 = 탭, roll이 빠르게 갔다 돌아옴 = 비틀기)은
// PodMouse(MIT)의 GestureDetector를 참고해 케이스 모드만 남겨 다시 썼다. NOTICE.md 참고.
//
// [우리 쪽 변경]
// 1. 탭 확인 창: 가속도가 튄 뒤 80ms 동안 회전이 280°/s를 넘으면 탭이 아니라 비틀기 시작으로 본다.
//    PodMouse 녹화로 재 보면 탭 기준을 0.45g로 낮췄을 때 비틀기 시작이 탭으로 잡혀서 비틀기 방향이
//    틀어졌는데, 이 창으로 막힌다. (실제 탭 직후 회전 최대 241°/s, 비틀기는 80ms 안에 321°/s 이상)
// 2. 제스처가 "언제 시작됐는지"를 같이 넘긴다. 앱은 그 시점의 커서 위치에 클릭해서,
//    톡 치는 순간 커서가 살짝 밀린 만큼을 되돌린다.
import Foundation

public enum Gesture: Equatable, Sendable {
    case tap
    case twistRight
    case twistLeft
}

public struct DetectedGesture: Equatable, Sendable {
    public var gesture: Gesture
    /// 동작이 시작된 프레임 시각
    public var startedAt: TimeInterval
}

/// 가속도 급변(jolt)과 그 직전 회전 속도를 같이 보는 도우미. 탭 판정과 탭 세기 맞추기가 같이 쓴다.
struct JoltTracker: Sendable {
    struct Speed: Sendable {
        var time: TimeInterval
        var degreesPerSecond: Double
    }

    static let maxGap: TimeInterval = 0.25
    static let lookback: TimeInterval = 0.14
    static let lookbackSkip: TimeInterval = 0.03
    /// 녹화를 보면 진짜 탭은 거의 멈춘 손에서 나온다
    static let maxRateBeforeTap = 60.0

    private var previousAcceleration: Vec3?
    private var previousTime: TimeInterval?
    private var recent: [Speed] = []

    /// 이번 프레임의 jolt(g)
    mutating func push(_ frame: MotionFrame) -> Double {
        let t = frame.timestamp
        var jolt = 0.0
        if let previousAcceleration, let previousTime, t - previousTime <= Self.maxGap {
            jolt = (frame.userAcceleration - previousAcceleration).length
        }
        previousAcceleration = frame.userAcceleration
        previousTime = t
        recent.append(Speed(time: t, degreesPerSecond: frame.rotationSpeed))
        recent.removeAll { t - $0.time > Self.lookback }
        return jolt
    }

    /// 탭 자체의 흔들림이 들어간 최근 샘플은 빼고, 그 직전에 손이 거의 멈춰 있었는지
    func wasStill(before t: TimeInterval) -> Bool {
        let before = recent.filter { t - $0.time >= Self.lookbackSkip }.map(\.degreesPerSecond)
        guard !before.isEmpty else { return false }
        return before.reduce(0, +) / Double(before.count) < Self.maxRateBeforeTap
    }
}

public struct GestureDetector: Sendable {
    /// 비틀기는 빠르게 돌렸다가 돌아오기. 한 방향으로 한 번 휙은 안 셈.
    static let twistThreshold = 200.0
    static let twistReturnThreshold = 120.0
    static let twistWindow: TimeInterval = 0.6
    static let twistCooldown: TimeInterval = 0.7
    static let tapCooldown: TimeInterval = 0.35
    /// [우리] 탭 확인 창
    static let tapConfirmWindow: TimeInterval = 0.079
    static let tapCancelRate = 280.0

    /// 탭으로 셀 가속도 급변, g
    public var tapThreshold: Double
    /// 마지막 jolt. 설정 화면에서 탭 세기 막대로 보여 준다.
    public private(set) var lastJolt = 0.0

    private var jolts = JoltTracker()
    private var quietUntil: TimeInterval = 0
    private var twistStart: (time: TimeInterval, sign: Double)?
    private var pendingTap: TimeInterval?

    public init(tapThreshold: Double = 0.5) {
        self.tapThreshold = tapThreshold
    }

    public mutating func reset() {
        twistStart = nil
        pendingTap = nil
    }

    public mutating func push(_ frame: MotionFrame, rates: ControlRates) -> DetectedGesture? {
        let t = frame.timestamp
        let jolt = jolts.push(frame)
        lastJolt = jolt

        guard t >= quietUntil else { return nil }
        if let twist = detectTwist(t, rates: rates) {
            pendingTap = nil  // 비틀기 중에 잡힌 탭 후보는 버림
            return twist
        }

        if let start = pendingTap {
            if frame.rotationSpeed > Self.tapCancelRate {
                pendingTap = nil
            } else if t - start >= Self.tapConfirmWindow {
                pendingTap = nil
                quietUntil = t + Self.tapCooldown
                return DetectedGesture(gesture: .tap, startedAt: start)
            }
            return nil
        }

        guard jolt > tapThreshold, jolts.wasStill(before: t) else { return nil }
        pendingTap = t
        return nil
    }

    private mutating func detectTwist(_ t: TimeInterval, rates: ControlRates) -> DetectedGesture? {
        let pointing = max(abs(rates.yaw), abs(rates.pitch))
        if let start = twistStart, t - start.time > Self.twistWindow { twistStart = nil }

        if let start = twistStart {
            if rates.roll * start.sign < -Self.twistReturnThreshold {
                twistStart = nil
                quietUntil = t + Self.twistCooldown
                return DetectedGesture(gesture: start.sign > 0 ? .twistRight : .twistLeft, startedAt: start.time)
            }
        } else if abs(rates.roll) > Self.twistThreshold, abs(rates.roll) > 1.3 * pointing {
            twistStart = (t, rates.roll > 0 ? 1 : -1)
        }
        return nil
    }
}

/// [우리 코드] 탭 세기 자동 맞추기.
/// 케이스마다, 손마다 톡 치는 세기가 달라서 기준값을 손으로 맞추기 번거롭다.
/// 손을 가만히 둔 채 3번 톡톡 치면 그 중 가장 약한 탭의 60%를 기준값으로 정한다.
/// 멈춘 손의 잡음 jolt가 녹화에서 최대 약 0.23g라서 0.4g 아래로는 내리지 않는다.
public struct TapTuner: Sendable {
    public static let requiredTaps = 3
    static let candidateJolt = 0.35
    static let peakWindow: TimeInterval = 0.1
    static let cooldown: TimeInterval = 0.35
    static let fraction = 0.6
    public static let thresholdRange: ClosedRange<Double> = 0.4...1.5

    public private(set) var peaks: [Double] = []
    private var jolts = JoltTracker()
    private var candidate: (start: TimeInterval, peak: Double)?
    private var quietUntil: TimeInterval = 0

    public init() {}

    /// 3번 다 치면 기준값(g)을 돌려준다.
    public mutating func push(_ frame: MotionFrame) -> Double? {
        let t = frame.timestamp
        let jolt = jolts.push(frame)

        if let c = candidate {
            if frame.rotationSpeed > GestureDetector.tapCancelRate {
                candidate = nil
                return nil
            }
            if t - c.start <= Self.peakWindow {
                candidate = (c.start, max(c.peak, jolt))
                return nil
            }
            peaks.append(c.peak)
            candidate = nil
            quietUntil = c.start + Self.cooldown
            if peaks.count >= Self.requiredTaps {
                let value = Self.fraction * (peaks.min() ?? 0.5)
                return min(max(value, Self.thresholdRange.lowerBound), Self.thresholdRange.upperBound)
            }
        }

        guard t >= quietUntil, jolt >= Self.candidateJolt, jolts.wasStill(before: t) else { return nil }
        candidate = (t, jolt)
        return nil
    }
}
