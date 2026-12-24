// 커서 매핑과 120Hz 보간.
// - PointerMapper: 데드존 + 완만한 가속 공식은 AirCursor/PodMouse(둘 다 MIT)의 손 모드 값과 같게 맞춤.
//   설정값을 바꿀 수 있게 PointerTuning으로 뺀 건 우리 쪽 구조.
// - PointerSmoother: PodMouse의 PointerSmoother를 옮겨 옴. NOTICE.md 참고.
import Foundation

/// 회전 속도(deg/s) → 커서 속도(px/s) 바꾸는 값들
public struct PointerTuning: Equatable, Codable, Sendable {
    /// 이보다 느린 회전은 그 축을 안 움직임(손 떨림 컷), deg/s
    public var deadZone: Double
    /// 1도 돌릴 때 몇 px 가는지
    public var pixelsPerDegree: Double
    /// 빠르게 돌릴수록 더 멀리 가는 정도. 0이면 선형
    public var acceleration: Double

    public init(deadZone: Double, pixelsPerDegree: Double, acceleration: Double) {
        self.deadZone = deadZone
        self.pixelsPerDegree = pixelsPerDegree
        self.acceleration = acceleration
    }

    /// 케이스를 손에 든 상태. 손목은 고개보다 약 두 배 빨리 돌아서 고개 모드의 절반쯤 이득.
    public static let caseInHand = PointerTuning(deadZone: 4, pixelsPerDegree: 15, acceleration: 0.6)
}

public struct PointerVelocity: Equatable, Sendable {
    public var x: Double
    public var y: Double

    public init(x: Double, y: Double) {
        self.x = x
        self.y = y
    }

    public static let zero = PointerVelocity(x: 0, y: 0)
}

/// 상태가 없는 매핑. 상태가 없으니 커서가 들러붙거나 튀지 않는다.
public struct PointerMapper: Sendable {
    public var tuning: PointerTuning
    public var sensitivity: Double
    public var invertX = false
    public var invertY = false

    static let accelerationKnee = 60.0
    static let maxAccelerationSpan = 3.0

    public init(tuning: PointerTuning = .caseInHand, sensitivity: Double = 1) {
        self.tuning = tuning
        self.sensitivity = sensitivity
    }

    public func axisSpeed(_ rate: Double) -> Double {
        let magnitude = abs(rate)
        guard magnitude > tuning.deadZone else { return 0 }
        let effective = magnitude - tuning.deadZone
        let boost = 1 + tuning.acceleration * min(effective / Self.accelerationKnee, Self.maxAccelerationSpan)
        let speed = effective * tuning.pixelsPerDegree * sensitivity * boost
        return rate < 0 ? -speed : speed
    }

    /// 화면 y는 아래로 커지므로 pitch는 부호를 뒤집는다.
    public func velocity(for rates: ControlRates) -> PointerVelocity {
        let x = axisSpeed(rates.yaw), y = -axisSpeed(rates.pitch)
        return PointerVelocity(x: invertX ? -x : x, y: invertY ? -y : y)
    }
}

/// 모션은 약 50Hz로 오고 커서는 120Hz로 그린다. 샘플 사이를 부드럽게 잇고,
/// 샘플이 끊기면 바로 멈춰서 연결이 끊겨도 커서가 혼자 미끄러지지 않게 한다.
public struct PointerSmoother: Sendable {
    static let timeConstant: TimeInterval = 0.028
    public static let staleAfter: TimeInterval = 0.12

    private var target = PointerVelocity.zero
    private var current = PointerVelocity.zero
    private var targetTime: TimeInterval = 0

    public init() {}

    public mutating func reset() {
        target = .zero
        current = .zero
    }

    public mutating func setTarget(_ velocity: PointerVelocity, at time: TimeInterval) {
        target = velocity
        targetTime = time
    }

    /// 이번 틱에 움직일 픽셀
    public mutating func step(dt: TimeInterval, now: TimeInterval) -> (dx: Double, dy: Double) {
        let goal = now - targetTime > Self.staleAfter ? PointerVelocity.zero : target
        let blend = 1 - exp(-dt / Self.timeConstant)
        current.x += (goal.x - current.x) * blend
        current.y += (goal.y - current.y) * blend
        if abs(current.x) < 0.5, abs(current.y) < 0.5, goal == .zero { current = .zero }
        return (current.x * dt, current.y * dt)
    }
}
