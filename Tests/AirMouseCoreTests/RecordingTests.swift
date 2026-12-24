// 실제 녹화로 확인하는 테스트.
// Fixtures/podmouse-airpods4-case.csv 는 PodMouse(MIT) 저장소의 녹화 파일(에어팟 4 케이스를 손에 들고
// 구간별로 움직인 50Hz 데이터)을 그대로 가져온 것. 보정 순서와 앞의 네 테스트는 PodMouse 테스트를 따랐고,
// 정밀 모드·탭 세기 맞추기·파이프라인 테스트는 우리 기능이라 새로 썼다.
// 에어팟 프로 2로 녹화한 파일이 생기면 같은 테스트를 그 파일로도 돌리면 된다.
import XCTest
@testable import AirMouseCore

final class RecordingTests: XCTestCase {
    static let fixture = "podmouse-airpods4-case"

    private func load(_ name: String = RecordingTests.fixture) throws -> [RecordedSample] {
        let url = try XCTUnwrap(Bundle.module.url(forResource: name, withExtension: "csv", subdirectory: "Fixtures"))
        return try MotionCSV.parse(String(contentsOf: url, encoding: .utf8))
    }

    private func phase(_ samples: [RecordedSample], _ name: String, skipping: Int = 0) -> [MotionFrame] {
        Array(samples.filter { $0.phase == name }.dropFirst(skipping).map(\.frame))
    }

    /// 각 구간의 깨끗한 부분만 진짜 보정기에 넣는다.
    private func calibration(from samples: [RecordedSample]) throws -> AxisCalibration {
        var calibrator = Calibrator()
        var t = 0.0
        for _ in 0..<60 {
            t += 0.02
            _ = calibrator.push(MotionFrame(timestamp: t, rotationRate: .zero))
        }
        let sides = phase(samples, "slow-yaw", skipping: 75).map(\.rotationRate)
        let pause = [Vec3](repeating: .zero, count: 20)
        let upDown = phase(samples, "slow-pitch", skipping: 150).map(\.rotationRate)
        for rate in sides + pause + upDown {
            t += 0.02
            if let result = calibrator.push(MotionFrame(timestamp: t, rotationRate: rate)) { return result }
        }
        throw XCTSkip("녹화가 짧아서 보정을 못 끝냄")
    }

    private struct Replay {
        var pathX = 0.0, pathY = 0.0
        var gestures: [Gesture] = []
        var movingSamples = 0, frozenSamples = 0
    }

    private func replay(_ frames: [MotionFrame], _ calibration: AxisCalibration,
                        precision: Bool = true, tapThreshold: Double = 0.5) -> Replay {
        let mapper = PointerMapper()
        var filter = PrecisionFilter(isEnabled: precision)
        var smoother = PointerSmoother()
        var detector = GestureDetector(tapThreshold: tapThreshold)
        var result = Replay()
        for frame in frames {
            let rates = calibration.rates(for: frame.rotationRate)
            if let found = detector.push(frame, rates: rates) { result.gestures.append(found.gesture) }
            let velocity = mapper.velocity(for: filter.apply(rates, at: frame.timestamp))
            if hypot(rates.yaw, rates.pitch) > 20 {
                result.movingSamples += 1
                if velocity == .zero { result.frozenSamples += 1 }
            }
            smoother.setTarget(velocity, at: frame.timestamp)
            for i in 1...2 {
                let step = smoother.step(dt: 0.01, now: frame.timestamp + Double(i) * 0.01)
                result.pathX += abs(step.dx)
                result.pathY += abs(step.dy)
            }
        }
        return result
    }

    func testCalibrationFindsTheAxesThisHandUses() throws {
        let axes = try calibration(from: try load())
        XCTAssertGreaterThan(abs(axes.yawAxis.dot(Vec3(0, 0.95, -0.3).normalized)), 0.97)
        XCTAssertGreaterThan(abs(axes.pitchAxis.dot(Vec3(0.84, 0.4, 0.36).normalized)), 0.97)
    }

    func testMovesStayMostlyOnTheirAxis() throws {
        let samples = try load()
        let axes = try calibration(from: samples)
        // 각 구간의 처음 1.5초는 앞 구간에서 손이 넘어오는 중
        let sideways = replay(phase(samples, "slow-yaw", skipping: 75), axes)
        let upDown = replay(phase(samples, "slow-pitch", skipping: 75), axes)
        let fast = replay(phase(samples, "fast", skipping: 75), axes)
        XCTAssertGreaterThan(sideways.pathX, sideways.pathY * 2)
        XCTAssertGreaterThan(upDown.pathY, upDown.pathX * 2)
        XCTAssertGreaterThan(fast.pathX, fast.pathY * 4)
    }

    func testThePointerKeepsMovingWhileTheHandDoes() throws {
        let samples = try load()
        let axes = try calibration(from: samples)
        for precision in [false, true] {
            for name in ["slow-yaw", "slow-pitch", "fast"] {
                let r = replay(phase(samples, name), axes, precision: precision)
                XCTAssertLessThan(Double(r.frozenSamples), Double(r.movingSamples) * 0.02, "\(name) 정밀 모드 \(precision)")
            }
        }
    }

    func testRealTapsAndTwistsAreFoundAndPointingNeverClicks() throws {
        let samples = try load()
        let axes = try calibration(from: samples)
        for name in ["rest", "slow-yaw", "slow-pitch", "fast"] {
            XCTAssertEqual(replay(phase(samples, name), axes).gestures, [], name)
        }
        XCTAssertEqual(replay(phase(samples, "taps"), axes).gestures, [.tap, .tap, .tap])
        XCTAssertEqual(replay(phase(samples, "twists"), axes).gestures, [.twistRight, .twistLeft, .twistRight])
    }

    // MARK: 우리 기능

    /// 정밀 모드를 켜면 다른 축으로 새는 커서 이동이 줄어든다.
    func testPrecisionModeCutsCrossAxisDrift() throws {
        let samples = try load()
        let axes = try calibration(from: samples)
        let yawOff = replay(phase(samples, "slow-yaw", skipping: 75), axes, precision: false)
        let yawOn = replay(phase(samples, "slow-yaw", skipping: 75), axes, precision: true)
        let pitchOff = replay(phase(samples, "slow-pitch", skipping: 75), axes, precision: false)
        let pitchOn = replay(phase(samples, "slow-pitch", skipping: 75), axes, precision: true)
        let fastOff = replay(phase(samples, "fast", skipping: 75), axes, precision: false)
        let fastOn = replay(phase(samples, "fast", skipping: 75), axes, precision: true)
        XCTAssertLessThan(yawOn.pathY, yawOff.pathY)
        XCTAssertLessThan(pitchOn.pathX, pitchOff.pathX)
        XCTAssertLessThan(fastOn.pathY, fastOff.pathY)
        // 원래 가려던 방향은 거의 그대로
        XCTAssertEqual(yawOn.pathX, yawOff.pathX, accuracy: yawOff.pathX * 0.05)
    }

    /// 탭 구간을 탭 세기 맞추기에 넣으면 쓸 만한 기준값이 나오고, 그 값으로도 다른 동작은 클릭이 안 된다.
    func testTapTunerLearnsAThresholdThatStillIgnoresPointing() throws {
        let samples = try load()
        let axes = try calibration(from: samples)
        var tuner = TapTuner()
        var learned: Double?
        for frame in phase(samples, "taps") where learned == nil { learned = tuner.push(frame) }
        let threshold = try XCTUnwrap(learned)
        XCTAssertTrue((0.4...0.6).contains(threshold), "\(threshold)")

        for name in ["rest", "slow-yaw", "slow-pitch", "fast"] {
            XCTAssertEqual(replay(phase(samples, name), axes, tapThreshold: threshold).gestures, [], name)
        }
        XCTAssertEqual(replay(phase(samples, "taps"), axes, tapThreshold: threshold).gestures, [.tap, .tap, .tap])
        XCTAssertEqual(replay(phase(samples, "twists"), axes, tapThreshold: threshold).gestures, [.twistRight, .twistLeft, .twistRight],
                       "탭 확인 창이 없으면 여기서 비틀기 시작이 탭으로 잡힌다")
    }

    /// 앱이 쓰는 파이프라인 그대로 넣어서 나오는 이벤트 확인
    func testPipelineTurnsTheRecordingIntoClicks() throws {
        let samples = try load()
        let axes = try calibration(from: samples)

        func events(_ name: String) -> [PipelineEvent] {
            var pipeline = AirMousePipeline(calibration: axes)
            var all: [PipelineEvent] = []
            for frame in phase(samples, name) {
                all += pipeline.push(frame, receivedAt: frame.timestamp)
                _ = pipeline.step(dt: 0.01, now: frame.timestamp + 0.01)
            }
            return all
        }

        let taps = events("taps")
        XCTAssertEqual(taps.count, 3)
        for event in taps {
            guard case .leftClick(let lookback) = event else { return XCTFail("\(event)") }
            XCTAssertTrue((0.18...0.26).contains(lookback), "\(lookback)")
        }
        // 기본 설정: 오른쪽 비틀기 = 오른쪽 클릭, 왼쪽 비틀기 = 아무것도 안 함
        XCTAssertEqual(events("twists").filter { if case .rightClick = $0 { return true } else { return false } }.count, 2)
        XCTAssertEqual(events("slow-yaw"), [])
    }

    func testTheRecordingIsFiftyHertz() throws {
        var meter = RateMeter()
        for frame in phase(try load(), "rest") { meter.record(frame.timestamp) }
        XCTAssertEqual(meter.summary.hz, 50, accuracy: 2)
    }
}
