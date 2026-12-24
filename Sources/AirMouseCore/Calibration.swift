// 축 보정(AxisCalibration, SweepAxis, Calibrator):
// PodMouse(MIT, © 2026 PodMouse contributors)의 Motion.swift에서 옮겨 오고 주석을 한국어로 바꿈. NOTICE.md 참고.
//
// 왜 이 방식인가
// 우리 v0 뼈대는 CMAttitude의 yaw/pitch 각도 차이를 썼는데, 케이스를 손에 들면 에어팟이 케이스 안에
// 어떤 방향으로 누워 있는지에 따라 "좌우"가 에어팟의 어느 축인지가 달라진다. 그래서 회전 속도(rotationRate)를
// 쓰고, 사용자가 직접 좌우·상하로 흔들게 해서 그 손이 실제로 쓰는 회전축을 배운다.
import Foundation

/// 화면 기준 회전 속도, deg/s. yaw > 0 오른쪽, pitch > 0 위, roll > 0 시계 방향 비틀기.
public struct ControlRates: Equatable, Sendable {
    public var yaw: Double
    public var pitch: Double
    public var roll: Double

    public init(yaw: Double, pitch: Double, roll: Double) {
        self.yaw = yaw
        self.pitch = pitch
        self.roll = roll
    }

    public static let zero = ControlRates(yaw: 0, pitch: 0, roll: 0)
}

/// 이 손이 쓰는 두 회전축(에어팟 좌표계 기준).
/// 손목의 좌우축과 상하축은 서로 수직이 아니어서, 수직이라고 가정하지 않고 둘로 나눈다.
public struct AxisCalibration: Equatable, Codable, Sendable {
    /// 이 축으로 + 회전하면 커서가 오른쪽으로
    public var yawAxis: Vec3
    /// 이 축으로 + 회전하면 커서가 위로
    public var pitchAxis: Vec3

    public init(yawAxis: Vec3, pitchAxis: Vec3) {
        self.yawAxis = yawAxis.normalized
        self.pitchAxis = pitchAxis.normalized
    }

    public func rates(for rotationRate: Vec3) -> ControlRates {
        let w = rotationRate
        let overlap = yawAxis.dot(pitchAxis)
        let alongYaw = w.dot(yawAxis), alongPitch = w.dot(pitchAxis)
        let scale = 1 / max(1 - overlap * overlap, 0.1)
        return ControlRates(
            yaw: Self.degrees((alongYaw - overlap * alongPitch) * scale),
            pitch: Self.degrees((alongPitch - overlap * alongYaw) * scale),
            roll: Self.degrees(w.dot(pitchAxis.cross(yawAxis).normalized))
        )
    }

    static func degrees(_ radians: Double) -> Double { radians * 180 / .pi }
}

/// 왔다 갔다 흔드는 동안의 주 회전축. 여러 번 흔들면 한 번 흔들 때의 흔들림이 평균으로 사라진다.
struct SweepAxis: Sendable {
    /// 이보다 느리면 흔드는 중이 아니라 멈추는 중
    static let minRate = 25.0
    /// 처음 어느 쪽으로 출발했는지 알 만큼의 각도
    static let openingAngle = 20.0

    private(set) var travel = 0.0
    private var opening = Vec3.zero
    private var openingTravel = 0.0
    private var covariance = [Double](repeating: 0, count: 9)

    mutating func add(_ w: Vec3, dt: TimeInterval) {
        guard AxisCalibration.degrees(w.length) >= Self.minRate else { return }
        travel += AxisCalibration.degrees(w.length) * dt
        if openingTravel < Self.openingAngle {
            opening = opening + w * dt
            openingTravel += AxisCalibration.degrees(w.length) * dt
        }
        let v = [w.x, w.y, w.z]
        for i in 0..<3 {
            for j in 0..<3 { covariance[i * 3 + j] += v[i] * v[j] * dt }
        }
    }

    /// 공분산 행렬의 주축(거듭제곱법). 방향은 처음 출발한 쪽.
    var axis: Vec3 {
        var v = opening.normalized
        guard v != .zero else { return .zero }
        for _ in 0..<40 {
            v = Vec3(
                covariance[0] * v.x + covariance[1] * v.y + covariance[2] * v.z,
                covariance[3] * v.x + covariance[4] * v.y + covariance[5] * v.z,
                covariance[6] * v.x + covariance[7] * v.y + covariance[8] * v.z
            ).normalized
        }
        return v.dot(opening) < 0 ? v * -1 : v
    }
}

/// 가만히 → 좌우로 흔들기 → (잠깐 멈춤) → 위아래로 흔들기, 순서로 AxisCalibration을 배운다.
public struct Calibrator: Sendable {
    public enum Step: Int, Sendable {
        case holdStill, sweepSides, sweepUpDown, done
    }

    static let stillRate = 30.0
    static let stillDuration: TimeInterval = 0.6
    static let settleDuration: TimeInterval = 0.5
    /// 편하게 손목 흔들기 약 세 번
    static let requiredTravel = 170.0
    static let maxGap: TimeInterval = 0.25
    /// 두 축이 이만큼 비슷하면 같은 동작을 두 번 한 것
    static let maxAxisOverlap = 0.75
    /// 좌우축이 이보다 눕혀져 있으면 중력으로 방향을 정하지 않음
    static let minVerticalness = 0.5

    public private(set) var step: Step = .holdStill
    /// 현재 단계 안에서 0...1
    public private(set) var progress = 0.0
    /// 위아래 흔들기 전에 손이 한 번 멈춰야 함(좌우 흔들기 끝이 섞이지 않게)
    public private(set) var isSettling = false

    private var lastTimestamp: TimeInterval?
    private var stillTime: TimeInterval = 0
    private var gravity = Vec3.zero
    private var sides = SweepAxis()
    private var upDown = SweepAxis()

    public init() {}

    /// 마지막 흔들기가 끝나면 완성된 보정값을 돌려준다.
    public mutating func push(_ frame: MotionFrame) -> AxisCalibration? {
        defer { lastTimestamp = frame.timestamp }
        guard let last = lastTimestamp else { return nil }
        let dt = frame.timestamp - last
        guard dt > 0, dt <= Self.maxGap else { return nil }

        let w = frame.rotationRate
        switch step {
        case .holdStill:
            let isStill = AxisCalibration.degrees(w.length) < Self.stillRate
            stillTime = isStill ? stillTime + dt : 0
            gravity = isStill ? gravity + frame.gravity : .zero
            progress = min(stillTime / Self.stillDuration, 1)
            if stillTime >= Self.stillDuration { advance(to: .sweepSides) }
        case .sweepSides:
            sides.add(w, dt: dt)
            progress = min(sides.travel / Self.requiredTravel, 1)
            if sides.travel >= Self.requiredTravel {
                advance(to: .sweepUpDown)
                isSettling = true
                stillTime = 0
            }
        case .sweepUpDown:
            if isSettling {
                stillTime = AxisCalibration.degrees(w.length) < Self.stillRate ? stillTime + dt : 0
                if stillTime >= Self.settleDuration { isSettling = false }
                return nil
            }
            upDown.add(w, dt: dt)
            progress = min(upDown.travel / Self.requiredTravel, 1)
            if upDown.travel >= Self.requiredTravel {
                let yawAxis = rightward(sides.axis), pitchAxis = upDown.axis
                if abs(yawAxis.dot(pitchAxis)) > Self.maxAxisOverlap {
                    upDown = SweepAxis()
                    progress = 0
                    isSettling = true
                    stillTime = 0
                    return nil
                }
                advance(to: .done)
                return AxisCalibration(yawAxis: yawAxis, pitchAxis: pitchAxis)
            }
        case .done:
            break
        }
        return nil
    }

    /// 위에서 봤을 때 시계 방향이 "오른쪽". 처음에 어느 쪽으로 흔들었든 상관없이.
    private func rightward(_ axis: Vec3) -> Vec3 {
        let down = gravity.normalized
        return axis.dot(down) < -Self.minVerticalness ? axis * -1 : axis
    }

    private mutating func advance(to next: Step) {
        step = next
        progress = 0
    }
}
