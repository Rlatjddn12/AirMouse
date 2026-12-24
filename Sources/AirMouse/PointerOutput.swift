// [우리 코드] 커서 이동·클릭·드래그 이벤트 보내기. v0 뼈대의 CursorController를 키움.
// 손쉬운 사용(Accessibility) 권한이 있어야 다른 앱 위에서 동작한다.
import ApplicationServices
import CoreGraphics

final class PointerOutput {
    private let source = CGEventSource(stateID: .hidSystemState)
    private(set) var isDragging = false

    static func hasAccessibility(prompt: Bool) -> Bool {
        let key = kAXTrustedCheckOptionPrompt.takeUnretainedValue() as String
        return AXIsProcessTrustedWithOptions([key: prompt] as CFDictionary)
    }

    /// CG 전역 좌표(주 화면 왼쪽 위가 원점, 아래로 +y)
    var location: CGPoint { CGEvent(source: nil)?.location ?? .zero }

    func move(dx: Double, dy: Double) {
        let from = location
        let to = Self.clampedToDisplays(CGPoint(x: from.x + dx, y: from.y + dy))
        let type: CGEventType = isDragging ? .leftMouseDragged : .mouseMoved
        guard let event = CGEvent(mouseEventSource: source, mouseType: type, mouseCursorPosition: to, mouseButton: .left) else { return }
        // 게임·3D 앱처럼 델타 값을 읽는 앱도 움직이게
        event.setDoubleValueField(.mouseEventDeltaX, value: to.x - from.x)
        event.setDoubleValueField(.mouseEventDeltaY, value: to.y - from.y)
        event.post(tap: .cghidEventTap)
    }

    func warp(to point: CGPoint) {
        CGEvent(mouseEventSource: source, mouseType: .mouseMoved, mouseCursorPosition: point, mouseButton: .left)?
            .post(tap: .cghidEventTap)
    }

    func leftClick(at point: CGPoint) {
        warp(to: point)
        post(.leftMouseDown, at: point, button: .left)
        post(.leftMouseUp, at: point, button: .left)
    }

    func rightClick(at point: CGPoint) {
        warp(to: point)
        post(.rightMouseDown, at: point, button: .right)
        post(.rightMouseUp, at: point, button: .right)
    }

    func toggleDrag() {
        isDragging.toggle()
        post(isDragging ? .leftMouseDown : .leftMouseUp, at: location, button: .left)
    }

    func endDrag() {
        if isDragging { toggleDrag() }
    }

    func centerOnMainDisplay() {
        let bounds = CGDisplayBounds(CGMainDisplayID())
        warp(to: CGPoint(x: bounds.midX, y: bounds.midY))
    }

    private func post(_ type: CGEventType, at point: CGPoint, button: CGMouseButton) {
        guard let event = CGEvent(mouseEventSource: source, mouseType: type, mouseCursorPosition: point, mouseButton: button) else { return }
        event.setIntegerValueField(.mouseEventClickState, value: 1)
        event.post(tap: .cghidEventTap)
    }

    /// 화면이 여러 개일 때 "모니터를 합친 사각형"으로 자르면 모니터 사이 빈 곳에 커서가 갈 수 있어서,
    /// 가장 가까운 실제 화면 안으로 넣는다.
    private static func clampedToDisplays(_ point: CGPoint) -> CGPoint {
        var count = UInt32(0)
        guard CGGetActiveDisplayList(0, nil, &count) == .success, count > 0 else { return point }
        var displays = [CGDirectDisplayID](repeating: 0, count: Int(count))
        guard CGGetActiveDisplayList(count, &displays, &count) == .success else { return point }
        let bounds = displays.prefix(Int(count)).map(CGDisplayBounds)
        if bounds.contains(where: { $0.contains(point) }) { return point }
        let clamped = bounds.map { rect in
            CGPoint(x: min(max(point.x, rect.minX), rect.maxX - 1), y: min(max(point.y, rect.minY), rect.maxY - 1))
        }
        return clamped.min { hypot($0.x - point.x, $0.y - point.y) < hypot($1.x - point.x, $1.y - point.y) } ?? point
    }
}
