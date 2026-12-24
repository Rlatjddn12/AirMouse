// [우리 코드] 파이프라인 전체를 UI 없이 묶은 상태 머신.
//
//   MotionFrame ─┬─▶ Calibrator (보정 중)            ─▶ .calibrated
//                ├─▶ TapTuner   (탭 세기 맞추는 중)   ─▶ .tapTuned
//                └─▶ AxisCalibration → ControlRates
//                        ├─▶ GestureDetector ─▶ .leftClick / .rightClick / .toggleDrag
//                        └─▶ PrecisionFilter → PointerMapper → PointerSmoother ─▶ step() 마다 dx, dy
//
// PodMouse는 이 흐름이 앱 모델(AppModel) 안에 UI·오디오·HUD와 같이 섞여 있다.
// 여기선 순수 로직만 떼어 놔서, 맥 없이도 녹화 파일을 넣고 "커서가 얼마나 갔고 클릭이 몇 번 났는지"를
// 테스트로 확인할 수 있다. 맥 앱(AppModel)은 센서 값을 넣고 나온 이벤트를 실행만 한다.
import Foundation

public struct PipelineSettings: Equatable, Codable, Sendable {
    /// 커서 속도 배율
    public var sensitivity = 1.0
    public var invertX = false
    public var invertY = false
    /// One Euro 필터로 느린 움직임 떨림 줄이기
    public var precisionMode = true
    /// 탭으로 셀 가속도 급변, g
    public var tapThreshold = 0.5
    public var tapClicks = true
    /// 오른쪽 비틀기 = 오른쪽 클릭
    public var twistRightClicks = true
    /// 왼쪽 비틀기 = 드래그 시작/끝
    public var twistLeftDrags = false

    public init() {}
}

public enum PipelineState: Equatable, Sendable {
    case needsCalibration
    case calibrating(step: Calibrator.Step, progress: Double, settling: Bool)
    case tuningTap(taps: Int)
    case active
    case paused
}

public enum PipelineEvent: Equatable, Sendable {
    /// lookback: 몇 초 전 커서 위치에 클릭할지 (동작 시작 직전 위치)
    case leftClick(lookback: TimeInterval)
    case rightClick(lookback: TimeInterval)
    case toggleDrag
    case calibrated(AxisCalibration)
    case tapTuned(threshold: Double)
}

public struct AirMousePipeline: Sendable {
    /// 동작 시작보다 이만큼 더 앞의 위치에 클릭 (톡 치기 직전 손이 살짝 움직인 것까지 되돌림)
    static let clickLookbackMargin: TimeInterval = 0.12
    static let maxFrameGap: TimeInterval = 0.25

    public var settings: PipelineSettings {
        didSet { applySettings() }
    }
    public private(set) var calibration: AxisCalibration?
    public private(set) var state: PipelineState
    public private(set) var lastRates: ControlRates = .zero
    public private(set) var rateMeter = RateMeter()
    public var lastJolt: Double { gestures.lastJolt }

    private var calibrator = Calibrator()
    private var tapTuner = TapTuner()
    private var mapper = PointerMapper()
    private var precision = PrecisionFilter()
    private var smoother = PointerSmoother()
    private var gestures = GestureDetector()
    private var lastFrameTime: TimeInterval?
    private var stateBeforeTuning: PipelineState = .active

    public init(settings: PipelineSettings = PipelineSettings(), calibration: AxisCalibration? = nil) {
        self.settings = settings
        self.calibration = calibration
        self.state = calibration == nil ? .needsCalibration : .active
        applySettings()
    }

    // MARK: 명령

    public mutating func startCalibration() {
        calibrator = Calibrator()
        smoother.reset()
        state = .calibrating(step: calibrator.step, progress: 0, settling: false)
    }

    public mutating func startTapTuning() {
        if case .tuningTap = state { return }
        if case .calibrating = state { return }
        stateBeforeTuning = state
        tapTuner = TapTuner()
        smoother.reset()
        state = .tuningTap(taps: 0)
    }

    /// 보정이나 탭 맞추기를 그만두고 원래 상태로
    public mutating func cancel() {
        switch state {
        case .calibrating: state = calibration == nil ? .needsCalibration : .active
        case .tuningTap: state = stateBeforeTuning
        default: break
        }
    }

    public mutating func setPaused(_ paused: Bool) {
        switch (state, paused) {
        case (.active, true):
            state = .paused
            smoother.reset()
            gestures.reset()
        case (.paused, false):
            state = .active
        default:
            break
        }
    }

    /// 저장해 둔 보정값을 지울 때
    public mutating func forgetCalibration() {
        calibration = nil
        smoother.reset()
        state = .needsCalibration
    }

    // MARK: 입력

    /// 센서 값 한 번. receivedAt은 커서 틱과 같은 시계(앱에선 systemUptime).
    public mutating func push(_ frame: MotionFrame, receivedAt now: TimeInterval) -> [PipelineEvent] {
        rateMeter.record(frame.timestamp)
        if let last = lastFrameTime, frame.timestamp - last > Self.maxFrameGap || frame.timestamp < last {
            precision.reset()
            gestures.reset()
        }
        lastFrameTime = frame.timestamp

        switch state {
        case .calibrating:
            if let result = calibrator.push(frame) {
                calibration = result
                state = .active
                return [.calibrated(result)]
            }
            state = .calibrating(step: calibrator.step, progress: calibrator.progress, settling: calibrator.isSettling)
            return []

        case .tuningTap:
            if let threshold = tapTuner.push(frame) {
                settings.tapThreshold = threshold
                state = stateBeforeTuning
                return [.tapTuned(threshold: threshold)]
            }
            state = .tuningTap(taps: tapTuner.peaks.count)
            return []

        case .needsCalibration:
            return []

        case .active, .paused:
            guard let calibration else { return [] }
            let rates = calibration.rates(for: frame.rotationRate)
            lastRates = rates
            let gesture = gestures.push(frame, rates: rates)
            guard state == .active else { return [] }

            smoother.setTarget(mapper.velocity(for: precision.apply(rates, at: frame.timestamp)), at: now)
            guard let gesture, let result = event(for: gesture, at: frame.timestamp) else { return [] }
            return [result]
        }
    }

    /// 커서 틱(120Hz)마다 불러서 움직일 픽셀을 받는다.
    public mutating func step(dt: TimeInterval, now: TimeInterval) -> (dx: Double, dy: Double) {
        guard state == .active else {
            smoother.reset()
            return (0, 0)
        }
        return smoother.step(dt: dt, now: now)
    }

    // MARK: 내부

    private func event(for detected: DetectedGesture, at t: TimeInterval) -> PipelineEvent? {
        let lookback = max(0, t - detected.startedAt) + Self.clickLookbackMargin
        switch detected.gesture {
        case .tap: return settings.tapClicks ? .leftClick(lookback: lookback) : nil
        case .twistRight: return settings.twistRightClicks ? .rightClick(lookback: lookback) : nil
        case .twistLeft: return settings.twistLeftDrags ? .toggleDrag : nil
        }
    }

    private mutating func applySettings() {
        mapper.sensitivity = settings.sensitivity
        mapper.invertX = settings.invertX
        mapper.invertY = settings.invertY
        precision.isEnabled = settings.precisionMode
        gestures.tapThreshold = settings.tapThreshold
    }
}
