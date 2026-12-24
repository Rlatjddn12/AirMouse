// 무음 재생. 에어팟은 "지금 소리를 재생해 주는 기기"에만 모션을 보낸다.
// 이 방법은 AirCursor가 찾았고 PodMouse가 다시 구현한 것을 참고해 썼다(둘 다 MIT). NOTICE.md 참고.
import AVFoundation

final class SilentAudio {
    private let engine = AVAudioEngine()
    private let player = AVAudioPlayerNode()
    private let format = AVAudioFormat(standardFormatWithSampleRate: 44_100, channels: 2)!
    private var isConfigured = false
    private var isWanted = false
    private var routeObserver: NSObjectProtocol?

    var isPlaying: Bool { engine.isRunning && player.isPlaying }

    func start() {
        isWanted = true
        if !isConfigured {
            isConfigured = true
            engine.attach(player)
            engine.connect(player, to: engine.mainMixerNode, format: format)
            // 출력 기기가 바뀌면 엔진이 멈추므로 다시 튼다
            routeObserver = NotificationCenter.default.addObserver(
                forName: .AVAudioEngineConfigurationChange, object: engine, queue: .main
            ) { [weak self] _ in self?.play() }
        }
        play()
    }

    func stop() {
        isWanted = false
        player.stop()
        engine.stop()
    }

    private func play() {
        guard isWanted, let silence = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: 44_100) else { return }
        silence.frameLength = silence.frameCapacity  // 새 버퍼는 0으로 차 있음 = 무음
        do {
            if !engine.isRunning {
                engine.prepare()
                try engine.start()
            }
            if !player.isPlaying {
                player.scheduleBuffer(silence, at: nil, options: .loops)
                player.play()
            }
        } catch {
            NSLog("AirMouse: 무음 재생 실패 \(error.localizedDescription)")
        }
    }
}
