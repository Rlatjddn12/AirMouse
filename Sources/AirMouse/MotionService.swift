// [우리 코드] 에어팟 모션 받기. v0 뼈대의 HeadphoneMotionSource를 바꿈:
// 각도(attitude) 대신 회전 속도·가속도·중력을 넘긴다(케이스 방향과 상관없이 쓰려고).
import CoreMotion
import AirMouseCore

/// CMHeadphoneMotionManager가 에어팟 센서를 읽는 유일한 공개 방법.
/// 처음 start()를 부르면 시스템이 모션 권한을 묻는다(Info.plist의 NSMotionUsageDescription 필요).
final class MotionService: NSObject, CMHeadphoneMotionManagerDelegate {
    private let manager = CMHeadphoneMotionManager()

    var onFrame: ((MotionFrame) -> Void)?
    var onConnectionChange: ((Bool) -> Void)?
    var onError: ((Error) -> Void)?

    static var authorization: CMAuthorizationStatus { CMHeadphoneMotionManager.authorizationStatus() }
    var isAvailable: Bool { manager.isDeviceMotionAvailable }

    override init() {
        super.init()
        manager.delegate = self
    }

    func start() {
        guard !manager.isDeviceMotionActive else { return }
        manager.startDeviceMotionUpdates(to: .main) { [weak self] motion, error in
            guard let self else { return }
            if let error {
                self.onError?(error)
                return
            }
            guard let motion else { return }
            let r = motion.rotationRate, a = motion.userAcceleration, g = motion.gravity
            self.onFrame?(MotionFrame(
                timestamp: motion.timestamp,
                rotationRate: Vec3(r.x, r.y, r.z),
                userAcceleration: Vec3(a.x, a.y, a.z),
                gravity: Vec3(g.x, g.y, g.z)
            ))
        }
    }

    func stop() {
        manager.stopDeviceMotionUpdates()
    }

    /// 소리 출력이 바뀐 뒤 멈춘 스트림을 다시 살린다.
    func restart() {
        stop()
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.3) { [weak self] in self?.start() }
    }

    func headphoneMotionManagerDidConnect(_ manager: CMHeadphoneMotionManager) {
        DispatchQueue.main.async { self.onConnectionChange?(true) }
    }

    func headphoneMotionManagerDidDisconnect(_ manager: CMHeadphoneMotionManager) {
        DispatchQueue.main.async { self.onConnectionChange?(false) }
    }
}
