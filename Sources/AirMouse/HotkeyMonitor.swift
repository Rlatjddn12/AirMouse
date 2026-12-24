// [우리 코드] 전역 단축키. v0 뼈대 그대로 + 커서 가운데로.
//   ⌃⌥Space : 일시정지 / 재개
//   ⌃⌥C     : 커서를 주 화면 가운데로
// 다른 앱 위에서 키를 받으려면 손쉬운 사용 권한이 필요하다.
import AppKit

final class HotkeyMonitor {
    private var globalMonitor: Any?
    private var localMonitor: Any?

    private static let space: UInt16 = 49
    private static let c: UInt16 = 8

    func start(onPause: @escaping () -> Void, onCenter: @escaping () -> Void) {
        guard globalMonitor == nil else { return }
        let handler: (NSEvent) -> Bool = { event in
            let mods = event.modifierFlags.intersection(.deviceIndependentFlagsMask)
            guard mods == [.control, .option] else { return false }
            switch event.keyCode {
            case Self.space: onPause()
            case Self.c: onCenter()
            default: return false
            }
            return true
        }
        globalMonitor = NSEvent.addGlobalMonitorForEvents(matching: .keyDown) { _ = handler($0) }
        localMonitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { handler($0) ? nil : $0 }
    }

    deinit {
        if let globalMonitor { NSEvent.removeMonitor(globalMonitor) }
        if let localMonitor { NSEvent.removeMonitor(localMonitor) }
    }
}
