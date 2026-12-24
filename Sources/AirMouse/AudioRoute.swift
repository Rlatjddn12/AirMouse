// 맥 소리 출력 읽고 바꾸기(CoreAudio). 출력이 에어팟이어야 에어팟이 맥에 모션을 보낸다.
// PodMouse(MIT)의 AudioRoute.swift를 옮겨 오고, 에어팟 프로를 먼저 고르게 바꿈. NOTICE.md 참고.
import CoreAudio
import Foundation

enum AudioRoute {
    static var currentOutputName: String? {
        defaultOutput.flatMap(name(of:))
    }

    static var isOnAirPods: Bool {
        currentOutputName.map(looksLikeAirPods) ?? false
    }

    /// 연결된 에어팟으로 출력을 바꾼다. 여러 개면 이름에 "Pro"가 들어간 걸 먼저.
    @discardableResult
    static func switchToAirPods() -> Bool {
        let candidates = allDevices.filter { hasOutput($0) && (name(of: $0).map(looksLikeAirPods) ?? false) }
        let preferred = candidates.first { name(of: $0)?.localizedCaseInsensitiveContains("pro") == true } ?? candidates.first
        guard var device = preferred else { return false }
        var address = systemAddress(kAudioHardwarePropertyDefaultOutputDevice)
        let size = UInt32(MemoryLayout<AudioDeviceID>.size)
        return AudioObjectSetPropertyData(AudioObjectID(kAudioObjectSystemObject), &address, 0, nil, size, &device) == noErr
    }

    private static func looksLikeAirPods(_ name: String) -> Bool {
        name.localizedCaseInsensitiveContains("airpods") || name.localizedCaseInsensitiveContains("beats")
    }

    private static func systemAddress(_ selector: AudioObjectPropertySelector) -> AudioObjectPropertyAddress {
        AudioObjectPropertyAddress(mSelector: selector, mScope: kAudioObjectPropertyScopeGlobal, mElement: kAudioObjectPropertyElementMain)
    }

    private static var defaultOutput: AudioDeviceID? {
        var address = systemAddress(kAudioHardwarePropertyDefaultOutputDevice)
        var device = AudioDeviceID(0)
        var size = UInt32(MemoryLayout<AudioDeviceID>.size)
        let status = AudioObjectGetPropertyData(AudioObjectID(kAudioObjectSystemObject), &address, 0, nil, &size, &device)
        return status == noErr ? device : nil
    }

    private static var allDevices: [AudioDeviceID] {
        var address = systemAddress(kAudioHardwarePropertyDevices)
        var size = UInt32(0)
        guard AudioObjectGetPropertyDataSize(AudioObjectID(kAudioObjectSystemObject), &address, 0, nil, &size) == noErr else { return [] }
        var devices = [AudioDeviceID](repeating: 0, count: Int(size) / MemoryLayout<AudioDeviceID>.size)
        guard AudioObjectGetPropertyData(AudioObjectID(kAudioObjectSystemObject), &address, 0, nil, &size, &devices) == noErr else { return [] }
        return devices
    }

    private static func name(of device: AudioDeviceID) -> String? {
        var address = systemAddress(kAudioObjectPropertyName)
        var name: Unmanaged<CFString>?
        var size = UInt32(MemoryLayout<Unmanaged<CFString>?>.size)
        let status = withUnsafeMutablePointer(to: &name) {
            AudioObjectGetPropertyData(device, &address, 0, nil, &size, $0)
        }
        guard status == noErr else { return nil }
        return name?.takeRetainedValue() as String?
    }

    private static func hasOutput(_ device: AudioDeviceID) -> Bool {
        var address = AudioObjectPropertyAddress(
            mSelector: kAudioDevicePropertyStreams,
            mScope: kAudioDevicePropertyScopeOutput,
            mElement: kAudioObjectPropertyElementMain
        )
        var size = UInt32(0)
        return AudioObjectGetPropertyDataSize(device, &address, 0, nil, &size) == noErr && size > 0
    }
}
