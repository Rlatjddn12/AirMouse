// [우리 코드] 정밀 모드 — One Euro 필터를 회전 속도에 건다.
// v0 뼈대에서 쓰던 OneEuroFilter를 struct로 바꾸고, 각도가 아니라 deg/s에 맞게 값을 다시 잡았다.
// PodMouse는 데드존만 쓰는데, 정밀 모드를 켜면 천천히 움직일 때의 손 떨림이 더 줄어든다.
// (PodMouse 녹화 파일로 재 보면, 다른 축으로 새는 커서 이동이 좌우 흔들기 약 9%, 위아래 약 6%,
//  빠른 움직임 약 17% 줄고, 움직이는 중에 커서가 멈추는 샘플은 그대로 0개. Tests/RecordingTests 참고.
//  이 숫자는 같은 로직을 파이썬으로 옮겨 잰 값이고, Swift 테스트는 맥에서 아직 안 돌려 봤다.)
import Foundation

/// One Euro 필터 (Casiez, Roussel, Vogel 2012).
/// 느릴 땐 강하게 걸러서 떨림을 없애고, 빠를 땐 약하게 걸러서 반응이 늦어지지 않게 한다.
public struct OneEuroFilter: Sendable {
    /// 낮출수록 정지 상태 떨림이 줄지만 반응이 느려짐 (Hz)
    public var minCutoff: Double
    /// 높일수록 빠른 움직임에서 지연이 줄어듦
    public var beta: Double
    /// 미분값을 거를 때 쓰는 컷오프 (Hz)
    public var derivativeCutoff: Double

    private var previous: Double?
    private var previousDerivative = 0.0
    private var previousTime: TimeInterval?

    public init(minCutoff: Double = 1, beta: Double = 0.05, derivativeCutoff: Double = 1) {
        self.minCutoff = minCutoff
        self.beta = beta
        self.derivativeCutoff = derivativeCutoff
    }

    public mutating func filter(_ x: Double, at t: TimeInterval) -> Double {
        guard let xp = previous, let tp = previousTime, t > tp else {
            previous = x
            previousTime = t
            return x
        }
        let dt = t - tp
        let derivative = (x - xp) / dt
        let aD = Self.alpha(cutoff: derivativeCutoff, dt: dt)
        let smoothedDerivative = aD * derivative + (1 - aD) * previousDerivative
        let cutoff = minCutoff + beta * abs(smoothedDerivative)
        let a = Self.alpha(cutoff: cutoff, dt: dt)
        let result = a * x + (1 - a) * xp

        previous = result
        previousDerivative = smoothedDerivative
        previousTime = t
        return result
    }

    public mutating func reset() {
        previous = nil
        previousDerivative = 0
        previousTime = nil
    }

    static func alpha(cutoff: Double, dt: Double) -> Double {
        let tau = 1.0 / (2 * .pi * cutoff)
        return 1.0 / (1.0 + tau / dt)
    }
}

/// yaw/pitch 회전 속도에 One Euro를 건다. roll은 비틀기 제스처가 써야 해서 건드리지 않는다.
public struct PrecisionFilter: Sendable {
    /// 50Hz deg/s 기준으로 PodMouse 녹화에 맞춰 고른 값
    public static let minCutoff = 2.0
    public static let beta = 0.01

    public var isEnabled: Bool
    private var yaw = OneEuroFilter(minCutoff: PrecisionFilter.minCutoff, beta: PrecisionFilter.beta)
    private var pitch = OneEuroFilter(minCutoff: PrecisionFilter.minCutoff, beta: PrecisionFilter.beta)

    public init(isEnabled: Bool = true) {
        self.isEnabled = isEnabled
    }

    public mutating func apply(_ rates: ControlRates, at t: TimeInterval) -> ControlRates {
        guard isEnabled else { return rates }
        return ControlRates(yaw: yaw.filter(rates.yaw, at: t), pitch: pitch.filter(rates.pitch, at: t), roll: rates.roll)
    }

    public mutating func reset() {
        yaw.reset()
        pitch.reset()
    }
}
