// [우리 코드] 화면들. 일부러 단순하게(기본 SwiftUI 컨트롤). 디자인은 나중에 다듬기.
import CoreMotion
import SwiftUI
import AirMouseCore

// MARK: - 메뉴

struct MenuView: View {
    @ObservedObject var model: AppModel
    @Environment(\.openWindow) private var openWindow

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text("AirMouse").font(.headline)
                Spacer()
                Toggle("", isOn: Binding(get: { model.isOn }, set: { model.setOn($0) }))
                    .toggleStyle(.switch)
                    .labelsHidden()
            }
            Text(model.statusText).font(.subheadline).foregroundStyle(.secondary)

            ChecklistView(model: model)

            HStack {
                Button(model.hasCalibration ? "다시 보정" : "보정하기") {
                    model.startCalibration()
                    openWindow(id: WindowID.guide)
                }
                Button("탭 세기 맞추기") {
                    model.startTapTuning()
                    openWindow(id: WindowID.guide)
                }
                .disabled(!model.hasCalibration)
                if model.isOn, model.state == .active || model.state == .paused {
                    Button(model.state == .paused ? "재개" : "일시정지") { model.togglePause() }
                }
            }

            Divider()
            SettingsSection(model: model)
            Divider()

            if let message = model.lastMessage {
                Text(message).font(.caption).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
            }
            HStack {
                Button("센서 보기") { openWindow(id: WindowID.sensors) }
                Spacer()
                Button("종료") { NSApplication.shared.terminate(nil) }
            }
            Text("⌃⌥Space 일시정지 · ⌃⌥C 커서 가운데로").font(.caption2).foregroundStyle(.tertiary)
        }
        .padding(14)
        .frame(width: 320)
        .onAppear { if !model.hasSeenSetup { openWindow(id: WindowID.guide) } }
    }
}

/// 케이스 모드가 되려면 필요한 것들. 하나라도 안 되면 모션이 안 온다.
struct ChecklistView: View {
    @ObservedObject var model: AppModel

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            row(model.hasAccessibility, "손쉬운 사용 권한", action: model.hasAccessibility ? nil : ("허용", model.openAccessibilitySettings))
            row(model.motionAuthorization == .authorized, motionText, action: nil)
            row(model.isOnAirPods, "소리 출력: \(model.outputName ?? "없음")", action: model.isOnAirPods ? nil : ("에어팟으로", model.switchSoundToAirPods))
            row(model.isReceivingMotion, model.isReceivingMotion ? "모션 들어오는 중" : "모션 안 들어옴", action: nil)
            if model.isOn, !model.isReceivingMotion {
                Text("케이스 뚜껑을 열어 두고, 블루투스 설정에서 에어팟의 '자동 귀 감지'를 꺼 주세요.")
                    .font(.caption).foregroundStyle(.orange).fixedSize(horizontal: false, vertical: true)
                Button("블루투스 설정 열기", action: model.openBluetoothSettings).font(.caption)
            }
        }
    }

    private var motionText: String {
        switch model.motionAuthorization {
        case .authorized: return "모션 권한"
        case .notDetermined: return "모션 권한 (켜면 물어봐요)"
        default: return "모션 권한 꺼짐 (시스템 설정에서 허용)"
        }
    }

    private func row(_ ok: Bool, _ title: String, action: (String, () -> Void)?) -> some View {
        HStack(spacing: 6) {
            Image(systemName: ok ? "checkmark.circle.fill" : "circle.dashed")
                .foregroundStyle(ok ? Color.green : Color.secondary)
            Text(title).font(.callout)
            Spacer()
            if let action { Button(action.0, action: action.1).controlSize(.small) }
        }
    }
}

struct SettingsSection: View {
    @ObservedObject var model: AppModel

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            LabeledContent("속도 \(String(format: "%.1f", model.settings.sensitivity))×") {
                Slider(value: $model.settings.sensitivity, in: 0.3...2.5)
            }
            LabeledContent("탭 세기 \(String(format: "%.2f", model.settings.tapThreshold))g") {
                Slider(value: $model.settings.tapThreshold, in: TapTuner.thresholdRange)
            }
            Toggle("정밀 모드 (천천히 움직일 때 떨림 줄이기)", isOn: $model.settings.precisionMode)
            Toggle("톡 치기 = 클릭", isOn: $model.settings.tapClicks)
            Toggle("오른쪽으로 비틀기 = 오른쪽 클릭", isOn: $model.settings.twistRightClicks)
            Toggle("왼쪽으로 비틀기 = 드래그 시작/끝", isOn: $model.settings.twistLeftDrags)
            HStack {
                Toggle("좌우 반전", isOn: $model.settings.invertX)
                Toggle("상하 반전", isOn: $model.settings.invertY)
            }
        }
        .font(.callout)
    }
}

// MARK: - 보정 안내

struct GuideView: View {
    @ObservedObject var model: AppModel
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            switch model.state {
            case .calibrating(let step, let progress, let settling):
                Text("보정").font(.title2.bold())
                Text(calibrationText(step, settling: settling)).font(.title3)
                ProgressView(value: progress)
                Button("그만두기") { model.cancelCurrentStep() }
            case .tuningTap(let taps):
                Text("탭 세기 맞추기").font(.title2.bold())
                Text("케이스를 손에 든 채 가만히 있다가, 손가락으로 케이스를 톡 쳐 주세요. 3번.").font(.title3)
                ProgressView(value: Double(taps), total: Double(TapTuner.requiredTaps))
                Button("그만두기") { model.cancelCurrentStep() }
            default:
                setupText
            }
        }
        .padding(24)
        .frame(width: 420)
    }

    private func calibrationText(_ step: Calibrator.Step, settling: Bool) -> String {
        switch step {
        case .holdStill: return "케이스를 편하게 쥐고 잠깐 가만히 있어 주세요."
        case .sweepSides: return "손목을 좌우로 천천히 세 번 흔들어 주세요. (오른쪽부터)"
        case .sweepUpDown: return settling ? "잠깐 멈춰 주세요…" : "이번엔 위아래로 세 번. (위부터)"
        case .done: return "끝!"
        }
    }

    private var setupText: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("케이스 에어마우스 준비").font(.title2.bold())
            Group {
                Text("1. 에어팟을 케이스에 넣은 채 뚜껑을 열어 두기 (닫으면 연결이 끊겨요)")
                Text("2. 시스템 설정 → 블루투스 → 에어팟 ⓘ → '자동 귀 감지' 끄기")
                Text("3. 소리 출력을 에어팟으로 (앱이 켜질 때 자동으로 바꿔요)")
                Text("4. 메뉴바에서 켜고 손쉬운 사용·모션 권한 허용")
                Text("5. '보정하기'로 내 손이 움직이는 축 맞추기")
            }
            .fixedSize(horizontal: false, vertical: true)
            Text("움직이기: 손목을 좌우·위아래로 · 클릭: 케이스를 톡 · 오른쪽 클릭: 손목을 오른쪽으로 비틀었다 돌아오기")
                .font(.callout).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
            HStack {
                Spacer()
                Button("알겠어요") {
                    model.markSetupSeen()
                    dismiss()
                }
                .keyboardShortcut(.defaultAction)
            }
        }
    }
}

// MARK: - 센서 보기 (디버그 + 녹화)

struct SensorView: View {
    @ObservedObject var model: AppModel
    @ObservedObject var live: LiveReadings

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("실측 샘플 속도").font(.headline)
            Grid(alignment: .leading, horizontalSpacing: 16, verticalSpacing: 4) {
                GridRow { Text("평균"); Text(String(format: "%.1f Hz", live.rate.hz)).monospacedDigit() }
                GridRow { Text("간격 중앙값"); Text(live.rate.medianInterval.map { String(format: "%.1f ms", $0 * 1000) } ?? "-").monospacedDigit() }
                GridRow { Text("가장 긴 끊김"); Text(String(format: "%.0f ms", live.rate.longestGap * 1000)).monospacedDigit() }
            }

            Text("회전 (°/s)").font(.headline)
            bar("좌우", live.rates.yaw, range: 300)
            bar("상하", live.rates.pitch, range: 300)
            bar("비틀기", live.rates.roll, range: 500)
            bar("가속 급변 (g)", live.jolt, range: 1.5, mark: model.settings.tapThreshold)

            Divider()
            Text("녹화").font(.headline)
            Text("구간 이름을 고르고 그 동작을 몇 초씩 해 주세요. 파일은 테스트 픽스처로 쓸 수 있어요.")
                .font(.caption).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
            Picker("구간", selection: $model.recordingPhase) {
                ForEach(MotionCSV.standardPhases, id: \.self) { Text($0).tag($0) }
            }
            HStack {
                Button(model.isRecording ? "녹화 멈추기" : "녹화 시작") { model.toggleRecording() }
                Button("폴더 열기") { model.openRecordingsFolder() }
            }
        }
        .padding(20)
        .frame(width: 380)
    }

    private func bar(_ title: String, _ value: Double, range: Double, mark: Double? = nil) -> some View {
        HStack {
            Text(title).frame(width: 90, alignment: .leading)
            GeometryReader { geo in
                let half = geo.size.width / 2
                let fraction = max(-1, min(1, value / range))
                ZStack(alignment: .leading) {
                    Rectangle().fill(.quaternary)
                    Rectangle().fill(.tint)
                        .frame(width: abs(fraction) * half)
                        .offset(x: fraction >= 0 ? half : half - abs(fraction) * half)
                    if let mark {
                        Rectangle().fill(.orange).frame(width: 2).offset(x: half + min(mark / range, 1) * half)
                    }
                }
            }
            .frame(height: 8)
            Text(String(format: "%.0f", value)).monospacedDigit().frame(width: 44, alignment: .trailing)
        }
        .font(.caption)
    }
}
