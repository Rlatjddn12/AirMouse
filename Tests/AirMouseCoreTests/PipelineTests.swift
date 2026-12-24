import XCTest
@testable import AirMouseCore

final class PipelineTests: XCTestCase {
    /// z축 = 좌우, x축 = 상하로 미리 보정된 상태
    private let flatAxes = AxisCalibration(yawAxis: Vec3(0, 0, 1), pitchAxis: Vec3(1, 0, 0))

    private func turn(_ pipeline: inout AirMousePipeline, yaw: Double, seconds: Double, from t0: Double = 0) -> (dx: Double, dy: Double) {
        var total = (dx: 0.0, dy: 0.0)
        var t = t0
        for _ in 0..<Int(seconds * 50) {
            t += 0.02
            _ = pipeline.push(MotionFrame(timestamp: t, rotationRate: Vec3(0, 0, yaw * degree)), receivedAt: t)
            for i in 1...2 {
                let step = pipeline.step(dt: 0.01, now: t + Double(i) * 0.01)
                total.dx += step.dx
                total.dy += step.dy
            }
        }
        return total
    }

    func testStartsWaitingForCalibration() {
        XCTAssertEqual(AirMousePipeline().state, .needsCalibration)
        XCTAssertEqual(AirMousePipeline(calibration: flatAxes).state, .active)
    }

    func testCalibratingThroughThePipeline() throws {
        var pipeline = AirMousePipeline()
        pipeline.startCalibration()
        var finished: AxisCalibration?
        for frame in calibrationFrames(.tumbled) where finished == nil {
            for event in pipeline.push(frame, receivedAt: frame.timestamp) {
                if case .calibrated(let axes) = event { finished = axes }
            }
        }
        XCTAssertNotNil(finished)
        XCTAssertEqual(pipeline.state, .active)
        XCTAssertEqual(pipeline.calibration, finished)
    }

    func testTurningRightMovesRight() {
        var pipeline = AirMousePipeline(calibration: flatAxes)
        let moved = turn(&pipeline, yaw: 40, seconds: 0.5)
        XCTAssertGreaterThan(moved.dx, 50)
        XCTAssertEqual(moved.dy, 0, accuracy: 0.001)
    }

    func testSensitivityScalesTheMove() {
        var slow = AirMousePipeline(calibration: flatAxes)
        var settings = PipelineSettings()
        settings.sensitivity = 2
        var fast = AirMousePipeline(settings: settings, calibration: flatAxes)
        let a = turn(&slow, yaw: 40, seconds: 0.5), b = turn(&fast, yaw: 40, seconds: 0.5)
        XCTAssertEqual(b.dx / a.dx, 2, accuracy: 0.01)
    }

    func testPausedDoesNotMoveOrClick() {
        var pipeline = AirMousePipeline(calibration: flatAxes)
        pipeline.setPaused(true)
        XCTAssertEqual(pipeline.state, .paused)
        let moved = turn(&pipeline, yaw: 60, seconds: 0.5)
        XCTAssertEqual(moved.dx, 0)
        pipeline.setPaused(false)
        XCTAssertEqual(pipeline.state, .active)
    }

    func testATapBecomesAClickThatLooksBack() throws {
        var pipeline = AirMousePipeline(calibration: flatAxes)
        var events: [PipelineEvent] = []
        for i in 1...60 {
            let t = Double(i) * 0.02
            let frame = MotionFrame(timestamp: t, rotationRate: .zero, userAcceleration: i == 26 ? Vec3(0.9, 0, 0) : .zero)
            events += pipeline.push(frame, receivedAt: t)
        }
        XCTAssertEqual(events.count, 1)
        guard case .leftClick(let lookback) = try XCTUnwrap(events.first) else { return XCTFail() }
        XCTAssertEqual(lookback, 0.08 + 0.12, accuracy: 0.001)
    }

    func testTapCanBeTurnedOff() {
        var settings = PipelineSettings()
        settings.tapClicks = false
        var pipeline = AirMousePipeline(settings: settings, calibration: flatAxes)
        var events: [PipelineEvent] = []
        for i in 1...60 {
            let t = Double(i) * 0.02
            events += pipeline.push(MotionFrame(timestamp: t, rotationRate: .zero, userAcceleration: i == 26 ? Vec3(0.9, 0, 0) : .zero), receivedAt: t)
        }
        XCTAssertEqual(events, [])
    }

    func testTapTuningUpdatesTheSettingAndReturns() {
        var pipeline = AirMousePipeline(calibration: flatAxes)
        pipeline.startTapTuning()
        XCTAssertEqual(pipeline.state, .tuningTap(taps: 0))
        var events: [PipelineEvent] = []
        for i in 1...130 {
            let t = Double(i) * 0.02
            let jolt = [30, 60, 90].contains(i) ? 1.0 : 0
            events += pipeline.push(MotionFrame(timestamp: t, rotationRate: .zero, userAcceleration: Vec3(jolt, 0, 0)), receivedAt: t)
        }
        XCTAssertEqual(events, [.tapTuned(threshold: 0.6)])
        XCTAssertEqual(pipeline.settings.tapThreshold, 0.6, accuracy: 1e-9)
        XCTAssertEqual(pipeline.state, .active)
    }

    func testCancelGoesBackWhereItWas() {
        var pipeline = AirMousePipeline()
        pipeline.startCalibration()
        pipeline.cancel()
        XCTAssertEqual(pipeline.state, .needsCalibration)
    }

    func testPointerStopsWhenFramesStop() {
        var pipeline = AirMousePipeline(calibration: flatAxes)
        _ = turn(&pipeline, yaw: 80, seconds: 0.3)
        var drift = 0.0
        var now = 0.3
        for _ in 0..<120 {
            now += 1.0 / 120
            drift += abs(pipeline.step(dt: 1.0 / 120, now: now).dx)
        }
        // 80°/s면 커서가 초당 약 2000px. 끊기고 0.12초 뒤 멈추니 300px 안팎에서 끝나야 함
        XCTAssertLessThan(drift, 450, "에어팟 연결이 끊겨도 커서가 계속 미끄러지면 안 됨")
    }
}
