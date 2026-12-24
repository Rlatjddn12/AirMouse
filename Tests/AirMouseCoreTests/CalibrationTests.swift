// 앞의 다섯 테스트는 PodMouse(MIT) CalibrationTests를 옮겨 옴.
import XCTest
@testable import AirMouseCore

final class CalibrationTests: XCTestCase {
    func testRecoversAxesWhateverTheOrientation() throws {
        for pose in [Pose.flat, Pose.tumbled] {
            let calibration = try XCTUnwrap(calibrate(pose))

            let right = calibration.rates(for: pose.toDevice(Vec3(0, 0, -30 * degree)))
            XCTAssertEqual(right.yaw, 30, accuracy: 2)
            XCTAssertEqual(right.pitch, 0, accuracy: 2)

            let up = calibration.rates(for: pose.toDevice(Vec3(30 * degree, 0, 0)))
            XCTAssertEqual(up.pitch, 30, accuracy: 2)
            XCTAssertEqual(up.yaw, 0, accuracy: 2)

            let twist = calibration.rates(for: pose.toDevice(Vec3(0, 200 * degree, 0)))
            XCTAssertEqual(twist.roll, 200, accuracy: 5)
        }
    }

    func testRightIsRightEvenIfTheSweepStartsLeft() throws {
        let calibration = try XCTUnwrap(calibrate(.tumbled, startingSide: -1))
        let right = calibration.rates(for: Pose.tumbled.toDevice(Vec3(0, 0, -30 * degree)))
        XCTAssertEqual(right.yaw, 30, accuracy: 2)
    }

    func testAxesThatArentPerpendicularStillSeparate() {
        let yawAxis = Vec3(0, 1, 0), pitchAxis = Vec3(sin(74 * degree), cos(74 * degree), 0)
        let calibration = AxisCalibration(yawAxis: yawAxis, pitchAxis: pitchAxis)

        let sideways = calibration.rates(for: yawAxis * (40 * degree))
        XCTAssertEqual(sideways.yaw, 40, accuracy: 0.01)
        XCTAssertEqual(sideways.pitch, 0, accuracy: 0.01)

        let upward = calibration.rates(for: pitchAxis * (40 * degree))
        XCTAssertEqual(upward.pitch, 40, accuracy: 0.01)
        XCTAssertEqual(upward.yaw, 0, accuracy: 0.01)
    }

    func testMovingDuringHoldStillRestartsIt() {
        var calibrator = Calibrator()
        var t = 0.0
        for _ in 0..<100 {
            t += 0.02
            XCTAssertNil(calibrator.push(Pose.flat.frame(t, worldRate: Vec3(0, 0, 60 * degree))))
        }
        XCTAssertEqual(calibrator.step, .holdStill)
        XCTAssertEqual(calibrator.progress, 0)
    }

    func testSameMoveTwiceIsRefused() {
        var calibrator = Calibrator()
        var t = 0.0
        var result: AxisCalibration?
        for i in 0..<1500 where result == nil {
            t += 0.02
            let rate = i < 50 ? 0 : 80 * cos(Double(i) * 0.05)
            result = calibrator.push(Pose.flat.frame(t, worldRate: Vec3(0, 0, rate * degree)))
        }
        XCTAssertNil(result)
    }

    func testCalibrationSurvivesSaving() throws {
        let calibration = try XCTUnwrap(calibrate(.tumbled))
        let data = try JSONEncoder().encode(calibration)
        let loaded = try JSONDecoder().decode(AxisCalibration.self, from: data)
        XCTAssertEqual(loaded.yawAxis.dot(calibration.yawAxis), 1, accuracy: 1e-9)
        XCTAssertEqual(loaded.pitchAxis.dot(calibration.pitchAxis), 1, accuracy: 1e-9)
    }
}
