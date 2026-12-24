import XCTest
@testable import AirMouseCore

let degree = Double.pi / 180

/// 세상 기준 방향(x 오른쪽, y 화면 쪽, z 위)을 에어팟 좌표로 바꾼다.
/// Pose와 calibrate()는 PodMouse(MIT) 테스트의 같은 이름 도우미를 옮겨 옴.
struct Pose {
    var toDevice: (Vec3) -> Vec3

    static let flat = Pose { $0 }
    /// x축으로 90°, 새 z축으로 35° 돌린 자세. 손에 든 케이스 안에 에어팟이 비스듬히 누운 경우.
    static let tumbled = Pose { v in
        let a = Vec3(v.x, v.z, -v.y)
        let c = cos(35 * degree), s = sin(35 * degree)
        return Vec3(c * a.x - s * a.y, s * a.x + c * a.y, a.z)
    }

    func frame(_ t: Double, worldRate: Vec3, acceleration: Vec3 = .zero) -> MotionFrame {
        MotionFrame(timestamp: t, rotationRate: toDevice(worldRate), userAcceleration: acceleration, gravity: toDevice(Vec3(0, 0, -1)))
    }
}

/// 보정 순서대로: 가만히 → 오른쪽부터 좌우 → 가만히 → 위부터 상하. 다른 축으로 약간 흔들림을 섞는다.
func calibrationFrames(_ pose: Pose, startingSide: Double = 1) -> [MotionFrame] {
    var frames: [MotionFrame] = []
    var t = 0.0
    func add(_ rate: (Double) -> Vec3, for seconds: Double) {
        for i in 0..<Int(seconds * 50) {
            t += 0.02
            frames.append(pose.frame(t, worldRate: rate(Double(i) * 0.02) * degree))
        }
    }
    add({ _ in .zero }, for: 1)
    add({ s in Vec3(8 * sin(s * 9), 0, -70 * startingSide * cos(s * 2.5)) }, for: 6)
    add({ _ in .zero }, for: 1)
    add({ s in Vec3(70 * cos(s * 2.5), 0, 8 * sin(s * 9)) }, for: 6)
    return frames
}

func calibrate(_ pose: Pose, startingSide: Double = 1) -> AxisCalibration? {
    var calibrator = Calibrator()
    for frame in calibrationFrames(pose, startingSide: startingSide) {
        if let result = calibrator.push(frame) { return result }
    }
    return nil
}

/// 가만히 있는 손에서 50Hz 프레임
func stillFrames(from t0: Double, seconds: Double) -> [MotionFrame] {
    (1...Int(seconds * 50)).map { MotionFrame(timestamp: t0 + Double($0) * 0.02, rotationRate: .zero) }
}
