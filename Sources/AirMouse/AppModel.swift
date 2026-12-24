// [우리 코드] 앱 상태. 센서 → AirMousePipeline → 커서 이벤트를 잇고, 권한·소리 출력·연결 상태를 지켜본다.
// 판단은 전부 AirMouseCore의 파이프라인이 하고, 여기선 맥 API 호출만 한다.
import AppKit
import ApplicationServices
import Combine
import CoreMotion
import AirMouseCore

/// 저장하는 설정
struct StoredPreferences: Codable, Equatable {
    var settings = PipelineSettings()
    var calibration: AxisCalibration?
    var hasSeenSetup = false

    private static let key = "airmouse.preferences"

    static func load() -> StoredPreferences {
        guard let data = UserDefaults.standard.data(forKey: key),
              let stored = try? JSONDecoder().decode(StoredPreferences.self, from: data) else { return StoredPreferences() }
        return stored
    }

    func save() {
        if let data = try? JSONEncoder().encode(self) { UserDefaults.standard.set(data, forKey: Self.key) }
    }
}

/// 초당 50번 바뀌는 값들. 메뉴 전체가 50번 다시 그려지지 않게 따로 둔다(10Hz로 갱신).
final class LiveReadings: ObservableObject {
    @Published var rates = ControlRates.zero
    @Published var jolt = 0.0
    @Published var rate = RateSummary.empty
}

final class AppModel: ObservableObject {
    @Published private(set) var isOn = false
    @Published private(set) var state: PipelineState
    @Published private(set) var isReceivingMotion = false
    @Published private(set) var hasAccessibility = AXIsProcessTrusted()
    @Published private(set) var motionAuthorization = MotionService.authorization
    @Published private(set) var outputName: String? = AudioRoute.currentOutputName
    @Published private(set) var isRecording = false
    @Published private(set) var lastMessage: String?
    @Published var settings: PipelineSettings {
        didSet {
            guard settings != oldValue else { return }
            pipeline.settings = settings
            savePreferences()
        }
    }
    @Published var recordingPhase = "rest" {
        didSet { recorder.phase = recordingPhase }
    }

    let live = LiveReadings()

    private var pipeline: AirMousePipeline
    private var preferences: StoredPreferences
    private let motion = MotionService()
    private let audio = SilentAudio()
    private let pointer = PointerOutput()
    private let recorder = Recorder()
    private let hotkeys = HotkeyMonitor()

    private var ticker: DispatchSourceTimer?
    private var healthTimer: Timer?
    private var trail: [(time: TimeInterval, point: CGPoint)] = []
    private var lastTick: TimeInterval = 0
    private var lastFrameTime: TimeInterval = 0
    private var lastRestart: TimeInterval = 0
    private var lastLivePublish: TimeInterval = 0

    /// 이만큼 모션이 안 오면 끊긴 걸로 본다
    private static let motionTimeout: TimeInterval = 1.5
    /// 다시 살리기 시도 간격
    private static let restartBackoff: TimeInterval = 5

    init() {
        let stored = StoredPreferences.load()
        preferences = stored
        settings = stored.settings
        pipeline = AirMousePipeline(settings: stored.settings, calibration: stored.calibration)
        state = pipeline.state

        motion.onFrame = { [weak self] in self?.handle($0) }
        motion.onConnectionChange = { [weak self] in self?.handleConnection($0) }
        motion.onError = { [weak self] error in
            self?.lastMessage = "모션 오류: \(error.localizedDescription)"
            self?.refreshStatus()
        }
        hotkeys.start(onPause: { [weak self] in self?.togglePause() },
                      onCenter: { [weak self] in self?.pointer.centerOnMainDisplay() })
        healthTimer = .scheduledTimer(withTimeInterval: 1, repeats: true) { [weak self] _ in self?.refreshStatus() }
    }

    // MARK: 명령

    var hasCalibration: Bool { pipeline.calibration != nil }
    var isOnAirPods: Bool { outputName.map { $0.localizedCaseInsensitiveContains("airpods") } ?? false }
    var hasSeenSetup: Bool { preferences.hasSeenSetup }

    func setOn(_ on: Bool) {
        guard on != isOn else { return }
        on ? turnOn() : turnOff()
    }

    func togglePause() {
        guard isOn else { return }
        let pause = pipeline.state == .active
        pipeline.setPaused(pause)
        pointer.endDrag()
        syncState()
    }

    func startCalibration() {
        if !isOn { turnOn() }
        pipeline.startCalibration()
        syncState()
    }

    func startTapTuning() {
        if !isOn { turnOn() }
        pipeline.startTapTuning()
        syncState()
    }

    func cancelCurrentStep() {
        pipeline.cancel()
        syncState()
    }

    func requestAccessibility() {
        hasAccessibility = PointerOutput.hasAccessibility(prompt: true)
    }

    func openAccessibilitySettings() {
        NSWorkspace.shared.open(URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility")!)
    }

    func openBluetoothSettings() {
        NSWorkspace.shared.open(URL(string: "x-apple.systempreferences:com.apple.BluetoothSettings")!)
    }

    func switchSoundToAirPods() {
        if !AudioRoute.switchToAirPods() { lastMessage = "연결된 에어팟을 못 찾았어요. 블루투스 연결을 확인하세요." }
        refreshStatus()
        if isOn { motion.restart() }
    }

    func markSetupSeen() {
        preferences.hasSeenSetup = true
        savePreferences()
    }

    func toggleRecording() {
        if recorder.isRecording {
            recorder.stop()
            lastMessage = "녹화 저장: \(recorder.fileURL?.lastPathComponent ?? "") (\(recorder.sampleCount)개)"
        } else {
            do {
                try recorder.start()
                lastMessage = "녹화 중… 구간 이름을 바꿔 가며 움직여 보세요"
            } catch {
                lastMessage = "녹화 시작 실패: \(error.localizedDescription)"
            }
        }
        isRecording = recorder.isRecording
    }

    func openRecordingsFolder() {
        try? FileManager.default.createDirectory(at: Recorder.folder, withIntermediateDirectories: true)
        NSWorkspace.shared.open(Recorder.folder)
    }

    // MARK: 켜고 끄기

    private func turnOn() {
        requestAccessibility()
        isOn = true
        pipeline.setPaused(false)
        if !AudioRoute.isOnAirPods { AudioRoute.switchToAirPods() }
        audio.start()
        motion.start()
        startTicking()
        refreshStatus()
        syncState()
    }

    private func turnOff() {
        isOn = false
        isReceivingMotion = false
        pipeline.cancel()
        pointer.endDrag()
        stopTicking()
        motion.stop()
        audio.stop()
        if recorder.isRecording { toggleRecording() }
        syncState()
    }

    private func startTicking() {
        guard ticker == nil else { return }
        lastTick = ProcessInfo.processInfo.systemUptime
        let timer = DispatchSource.makeTimerSource(queue: .main)
        timer.schedule(deadline: .now(), repeating: 1.0 / 120)
        timer.setEventHandler { [weak self] in self?.tick() }
        timer.resume()
        ticker = timer
    }

    private func stopTicking() {
        ticker?.cancel()
        ticker = nil
    }

    // MARK: 모션

    private func handle(_ frame: MotionFrame) {
        let now = ProcessInfo.processInfo.systemUptime
        lastFrameTime = now
        if !isReceivingMotion { isReceivingMotion = true }
        recorder.record(frame)

        for event in pipeline.push(frame, receivedAt: now) { perform(event) }
        syncState()

        if now - lastLivePublish > 0.1 {
            lastLivePublish = now
            live.rates = pipeline.lastRates
            live.jolt = pipeline.lastJolt
            live.rate = pipeline.rateMeter.summary
        }
    }

    private func perform(_ event: PipelineEvent) {
        switch event {
        case .leftClick(let lookback):
            pointer.leftClick(at: position(ago: lookback))
        case .rightClick(let lookback):
            pointer.rightClick(at: position(ago: lookback))
        case .toggleDrag:
            pointer.toggleDrag()
        case .calibrated(let axes):
            preferences.calibration = axes
            savePreferences()
            lastMessage = "보정 끝! 짧고 부드럽게 손목을 움직이면 제일 잘 돼요"
        case .tapTuned(let threshold):
            settings = pipeline.settings
            lastMessage = String(format: "탭 세기를 %.2fg로 맞췄어요", threshold)
        }
    }

    /// 톡 치는 순간 커서가 밀리기 전 위치
    private func position(ago seconds: TimeInterval) -> CGPoint {
        let time = ProcessInfo.processInfo.systemUptime - seconds
        return trail.first { $0.time >= time }?.point ?? pointer.location
    }

    private func tick() {
        let now = ProcessInfo.processInfo.systemUptime
        let dt = now - lastTick
        lastTick = now
        let step = pipeline.step(dt: dt, now: now)
        if step.dx != 0 || step.dy != 0 { pointer.move(dx: step.dx, dy: step.dy) }
        trail.append((now, pointer.location))
        trail.removeAll { now - $0.time > 0.6 }
    }

    // MARK: 상태

    private func syncState() {
        if state != pipeline.state { state = pipeline.state }
    }

    private func handleConnection(_ connected: Bool) {
        if !connected {
            isReceivingMotion = false
            pointer.endDrag()
            lastMessage = "에어팟 연결이 끊겼어요. 케이스 뚜껑이 열려 있는지 확인하세요."
        }
        refreshStatus()
    }

    /// 1초마다: 권한·출력 확인, 모션이 끊겼으면 출력 다시 잡고 스트림 재시작
    private func refreshStatus() {
        hasAccessibility = AXIsProcessTrusted()
        motionAuthorization = MotionService.authorization
        let name = AudioRoute.currentOutputName
        if outputName != name { outputName = name }
        guard isOn else { return }

        let now = ProcessInfo.processInfo.systemUptime
        if now - lastFrameTime > Self.motionTimeout {
            if isReceivingMotion { isReceivingMotion = false }
            live.rate = .empty
            if now - lastRestart > Self.restartBackoff {
                lastRestart = now
                AudioRoute.switchToAirPods()
                audio.start()
                motion.restart()
            }
        }
    }

    private func savePreferences() {
        preferences.settings = settings
        preferences.calibration = pipeline.calibration
        preferences.save()
    }
}
