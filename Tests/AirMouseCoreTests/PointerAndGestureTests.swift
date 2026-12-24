import XCTest
@testable import AirMouseCore

final class PointerTests: XCTestCase {
    func testDirections() {
        let mapper = PointerMapper()
        let right = mapper.velocity(for: ControlRates(yaw: 40, pitch: 0, roll: 0))
        XCTAssertGreaterThan(right.x, 0)
        XCTAssertEqual(right.y, 0)
        XCTAssertLessThan(mapper.velocity(for: ControlRates(yaw: 0, pitch: 40, roll: 0)).y, 0, "화면 y는 아래로 커진다")
    }

    func testInversion() {
        var mapper = PointerMapper()
        mapper.invertX = true
        mapper.invertY = true
        let v = mapper.velocity(for: ControlRates(yaw: 40, pitch: 40, roll: 0))
        XCTAssertLessThan(v.x, 0)
        XCTAssertGreaterThan(v.y, 0)
    }

    func testTremorAndRollDontMove() {
        let mapper = PointerMapper()
        XCTAssertEqual(mapper.velocity(for: ControlRates(yaw: 3, pitch: -3, roll: 300)), .zero)
    }

    func testSpeedGrowsSmoothlyWithoutJumps() {
        let mapper = PointerMapper()
        var previous = 0.0
        for rate in stride(from: 4.0, through: 400, by: 1) {
            let speed = mapper.axisSpeed(rate)
            XCTAssertGreaterThanOrEqual(speed, previous)
            XCTAssertLessThan(speed - previous, 80, "1°/s 차이로 커서 속도가 크게 튀면 안 됨")
            previous = speed
        }
    }

    func testSmootherStopsWhenSamplesGoStale() {
        var smoother = PointerSmoother()
        smoother.setTarget(PointerVelocity(x: 800, y: 0), at: 0)
        var now = 0.0
        for _ in 0..<10 {
            now += 1.0 / 120
            _ = smoother.step(dt: 1.0 / 120, now: now)
        }
        now = 0.5
        var moved = 0.0
        for _ in 0..<60 {
            now += 1.0 / 120
            moved += abs(smoother.step(dt: 1.0 / 120, now: now).dx)
        }
        XCTAssertLessThan(moved, 25, "샘플이 끊기면 커서는 곧 멈춰야 함 (안 끊겼으면 약 400px)")
    }

    func testPrecisionFilterLeavesFastMovesAlone() {
        var filter = PrecisionFilter(isEnabled: true)
        var t = 0.0
        for _ in 0..<10 {
            t += 0.02
            _ = filter.apply(.zero, at: t)
        }
        var out = ControlRates.zero
        for _ in 0..<4 {
            t += 0.02
            out = filter.apply(ControlRates(yaw: 200, pitch: 0, roll: 50), at: t)
        }
        XCTAssertEqual(out.yaw, 200, accuracy: 10, "빠르게 움직이기 시작하면 80ms 안에 거의 따라옴")
        XCTAssertEqual(out.roll, 50, "roll은 비틀기 판정용이라 그대로")
    }

    func testPrecisionFilterOffIsPassThrough() {
        var filter = PrecisionFilter(isEnabled: false)
        let rates = ControlRates(yaw: 12, pitch: -7, roll: 1)
        XCTAssertEqual(filter.apply(rates, at: 1), rates)
    }
}

final class GestureTests: XCTestCase {
    /// 가만히 0.5초 → t=0.52에 가속도 0.8g 한 번 → 다시 가만히
    private func tapFrames(spinAfter: Double? = nil) -> [MotionFrame] {
        (1...60).map { i -> MotionFrame in
            let t = Double(i) * 0.02
            let acceleration = i == 26 ? Vec3(0.8, 0, 0) : .zero
            let spin = (i > 26 && i <= 29) ? (spinAfter ?? 0) : 0
            return MotionFrame(timestamp: t, rotationRate: Vec3(0, spin * degree, 0), userAcceleration: acceleration)
        }
    }

    private func run(_ frames: [MotionFrame], _ detector: inout GestureDetector, rates: (MotionFrame) -> ControlRates = { _ in .zero }) -> [DetectedGesture] {
        frames.compactMap { detector.push($0, rates: rates($0)) }
    }

    func testTapOnAStillHand() throws {
        var detector = GestureDetector(tapThreshold: 0.5)
        let found = run(tapFrames(), &detector)
        XCTAssertEqual(found.map(\.gesture), [.tap])
        XCTAssertEqual(try XCTUnwrap(found.first).startedAt, 0.52, accuracy: 1e-9, "클릭 위치를 정하려고 시작 시각을 넘긴다")
    }

    func testTapThatTurnsIntoATwistIsNotATap() {
        var detector = GestureDetector(tapThreshold: 0.5)
        XCTAssertEqual(run(tapFrames(spinAfter: 400), &detector), [])
    }

    func testTapThatWobblesALittleIsStillATap() {
        var detector = GestureDetector(tapThreshold: 0.5)
        XCTAssertEqual(run(tapFrames(spinAfter: 200), &detector).map(\.gesture), [.tap])
    }

    func testAJoltWhileMovingIsNotATap() {
        var detector = GestureDetector(tapThreshold: 0.5)
        let frames = (1...60).map { i in
            MotionFrame(timestamp: Double(i) * 0.02, rotationRate: Vec3(0, 0, 120 * degree),
                        userAcceleration: i == 30 ? Vec3(0.9, 0, 0) : .zero)
        }
        XCTAssertEqual(run(frames, &detector), [])
    }

    func testWeakJoltIsNotATap() {
        var detector = GestureDetector(tapThreshold: 0.5)
        let frames = (1...60).map { i in
            MotionFrame(timestamp: Double(i) * 0.02, rotationRate: .zero, userAcceleration: i == 30 ? Vec3(0.2, 0, 0) : .zero)
        }
        XCTAssertEqual(run(frames, &detector), [])
    }

    func testTwistIsThereAndBack() {
        var detector = GestureDetector()
        let rolls: [Double] = [0, 0, 250, 300, 100, -150, -200, 0, 0]
        let frames = rolls.indices.map { MotionFrame(timestamp: Double($0) * 0.02, rotationRate: .zero) }
        let found = run(frames, &detector) { frame in
            ControlRates(yaw: 0, pitch: 0, roll: rolls[Int((frame.timestamp / 0.02).rounded())])
        }
        XCTAssertEqual(found.map(\.gesture), [.twistRight])
    }

    func testAOneWayJerkIsNotATwist() {
        var detector = GestureDetector()
        let rolls: [Double] = [0, 250, 300, 250, 50, 0, 0, 0]
        let frames = rolls.indices.map { MotionFrame(timestamp: Double($0) * 0.02, rotationRate: .zero) }
        let found = run(frames, &detector) { ControlRates(yaw: 0, pitch: 0, roll: rolls[Int(($0.timestamp / 0.02).rounded())]) }
        XCTAssertEqual(found, [])
    }

    func testPointingFastIsNotATwist() {
        var detector = GestureDetector()
        let rolls: [Double] = [0, 250, 300, -150, -200, 0]
        let frames = rolls.indices.map { MotionFrame(timestamp: Double($0) * 0.02, rotationRate: .zero) }
        let found = run(frames, &detector) { ControlRates(yaw: 400, pitch: 0, roll: rolls[Int(($0.timestamp / 0.02).rounded())]) }
        XCTAssertEqual(found, [])
    }
}

final class TapTunerTests: XCTestCase {
    func testThreeTapsSetTheThresholdFromTheWeakest() throws {
        var tuner = TapTuner()
        let spikes: [Int: Double] = [30: 0.9, 60: 1.0, 90: 0.8]
        var result: Double?
        for i in 1...130 where result == nil {
            let frame = MotionFrame(timestamp: Double(i) * 0.02, rotationRate: .zero,
                                    userAcceleration: Vec3(spikes[i] ?? 0, 0, 0))
            result = tuner.push(frame)
        }
        XCTAssertEqual(try XCTUnwrap(result), 0.48, accuracy: 1e-9)
        XCTAssertEqual(tuner.peaks.count, 3)
    }

    func testVeryWeakTapsStillGetAFloor() throws {
        var tuner = TapTuner()
        var result: Double?
        for i in 1...130 where result == nil {
            let jolt = [30, 60, 90].contains(i) ? 0.4 : 0
            result = tuner.push(MotionFrame(timestamp: Double(i) * 0.02, rotationRate: .zero, userAcceleration: Vec3(jolt, 0, 0)))
        }
        XCTAssertEqual(try XCTUnwrap(result), TapTuner.thresholdRange.lowerBound)
    }

    func testIdleHandNeverFinishes() {
        var tuner = TapTuner()
        for frame in stillFrames(from: 0, seconds: 5) {
            XCTAssertNil(tuner.push(frame))
        }
        XCTAssertEqual(tuner.peaks, [])
    }
}

final class RateMeterTests: XCTestCase {
    func testMeasuresFiftyHertz() throws {
        var meter = RateMeter()
        for i in 0..<200 { meter.record(Double(i) * 0.02) }
        let summary = meter.summary
        XCTAssertEqual(summary.hz, 50, accuracy: 0.5)
        XCTAssertEqual(try XCTUnwrap(summary.medianInterval), 0.02, accuracy: 1e-6)
    }

    func testFindsTheLongestGap() {
        var meter = RateMeter()
        for t in [0.0, 0.02, 0.04, 0.34, 0.36] { meter.record(t) }
        XCTAssertEqual(meter.summary.longestGap, 0.3, accuracy: 1e-9)
    }

    func testClockGoingBackwardsStartsOver() {
        var meter = RateMeter()
        for t in [10.0, 10.02, 10.04] { meter.record(t) }
        meter.record(1)
        XCTAssertEqual(meter.summary.sampleCount, 1)
    }
}

final class MotionCSVTests: XCTestCase {
    func testRoundTrip() throws {
        let frame = MotionFrame(timestamp: 105.25, rotationRate: Vec3(0.1, -0.2, 0.3),
                                userAcceleration: Vec3(0.01, 0.02, -0.03), gravity: Vec3(0, -1, 0))
        let text = MotionCSV.header + "\n" + MotionCSV.line(RecordedSample(phase: "taps", frame: frame), startTime: 100)
        let parsed = try MotionCSV.parse(text)
        XCTAssertEqual(parsed.count, 1)
        XCTAssertEqual(parsed[0].phase, "taps")
        XCTAssertEqual(parsed[0].frame.timestamp, 5.25, accuracy: 1e-5)
        XCTAssertEqual(parsed[0].frame.rotationRate.y, -0.2, accuracy: 1e-5)
        XCTAssertEqual(parsed[0].frame.gravity.y, -1, accuracy: 1e-5)
    }

    func testReadsPodMouseEightColumnFormat() throws {
        let parsed = try MotionCSV.parse("phase,t,rx,ry,rz,ax,ay,az\nrest,0.020,0.1,0.2,0.3,0,0,0.5\n")
        XCTAssertEqual(parsed.first?.frame.userAcceleration.z, 0.5)
        XCTAssertEqual(parsed.first?.frame.gravity, .zero)
    }

    func testBadLineIsReported() {
        XCTAssertThrowsError(try MotionCSV.parse("rest,0.1,0.2\n")) { error in
            XCTAssertEqual(error as? MotionCSV.ParseError, .badLine(1))
        }
    }
}
