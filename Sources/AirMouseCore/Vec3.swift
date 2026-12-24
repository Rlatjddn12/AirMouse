// Vec3, MotionFrame: PodMouse(MIT, © 2026 PodMouse contributors)의 Motion.swift에서 옮겨 옴. NOTICE.md 참고.
import Foundation

/// 3차원 벡터. 에어팟 센서값(회전 속도, 가속도, 중력)을 담는다.
public struct Vec3: Equatable, Codable, Sendable {
    public var x: Double
    public var y: Double
    public var z: Double

    public init(_ x: Double, _ y: Double, _ z: Double) {
        self.x = x
        self.y = y
        self.z = z
    }

    public static let zero = Vec3(0, 0, 0)

    public var length: Double { (x * x + y * y + z * z).squareRoot() }

    public var normalized: Vec3 {
        let l = length
        return l > 1e-9 ? self * (1 / l) : .zero
    }

    public func dot(_ o: Vec3) -> Double { x * o.x + y * o.y + z * o.z }

    public func cross(_ o: Vec3) -> Vec3 {
        Vec3(y * o.z - z * o.y, z * o.x - x * o.z, x * o.y - y * o.x)
    }

    public static func + (a: Vec3, b: Vec3) -> Vec3 { Vec3(a.x + b.x, a.y + b.y, a.z + b.z) }
    public static func - (a: Vec3, b: Vec3) -> Vec3 { Vec3(a.x - b.x, a.y - b.y, a.z - b.z) }
    public static func * (a: Vec3, s: Double) -> Vec3 { Vec3(a.x * s, a.y * s, a.z * s) }
}

/// 에어팟에서 온 측정 한 번. 값은 에어팟 자신의 좌표계 기준.
public struct MotionFrame: Equatable, Sendable {
    /// 초. CoreMotion은 부팅 후 시간을 준다.
    public var timestamp: TimeInterval
    /// rad/s
    public var rotationRate: Vec3
    /// g 단위, 중력 뺀 값
    public var userAcceleration: Vec3
    /// 땅 쪽을 가리키는 단위 벡터
    public var gravity: Vec3

    public init(timestamp: TimeInterval, rotationRate: Vec3, userAcceleration: Vec3 = .zero, gravity: Vec3 = .zero) {
        self.timestamp = timestamp
        self.rotationRate = rotationRate
        self.userAcceleration = userAcceleration
        self.gravity = gravity
    }

    /// 회전 속도 크기, deg/s
    public var rotationSpeed: Double { rotationRate.length * 180 / .pi }
}
