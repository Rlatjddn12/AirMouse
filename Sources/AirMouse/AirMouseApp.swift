// [우리 코드] 메뉴바 앱. 창: 메뉴(상태·설정), 보정 안내, 센서 보기(디버그·녹화).
import AppKit
import SwiftUI
import AirMouseCore

@main
struct AirMouseApp: App {
    @StateObject private var model = AppModel()

    var body: some Scene {
        MenuBarExtra {
            MenuView(model: model)
        } label: {
            Image(systemName: model.menuBarSymbol)
        }
        .menuBarExtraStyle(.window)

        Window("AirMouse 보정", id: WindowID.guide) {
            GuideView(model: model)
        }
        .windowResizability(.contentSize)

        Window("AirMouse 센서", id: WindowID.sensors) {
            SensorView(model: model, live: model.live)
        }
        .windowResizability(.contentSize)
    }
}

enum WindowID {
    static let guide = "guide"
    static let sensors = "sensors"
}

extension AppModel {
    var menuBarSymbol: String {
        guard isOn else { return "airpodspro" }
        switch state {
        case .paused: return "pause.circle"
        case .calibrating, .tuningTap: return "scope"
        case .needsCalibration: return "exclamationmark.circle"
        case .active: return isReceivingMotion ? "cursorarrow.motionlines" : "antenna.radiowaves.left.and.right.slash"
        }
    }

    var statusText: String {
        guard isOn else { return "꺼짐" }
        if !isReceivingMotion, state != .needsCalibration { return "에어팟 모션 기다리는 중" }
        switch state {
        case .needsCalibration: return "보정이 필요해요"
        case .calibrating: return "보정 중"
        case .tuningTap(let taps): return "탭 세기 맞추는 중 (\(taps)/\(TapTuner.requiredTaps))"
        case .active: return "작동 중"
        case .paused: return "일시정지 (⌃⌥Space)"
        }
    }
}
