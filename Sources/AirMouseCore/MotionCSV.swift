// [우리 코드] 센서 녹화 파일 읽기/쓰기.
// 열 이름은 PodMouse 녹화와 같게 맞춰서(phase,t,rx,ry,rz,ax,ay,az) 서로의 녹화를 그대로 테스트에 쓸 수 있다.
// 우리는 중력(gx,gy,gz) 열을 더 쓴다. 읽을 땐 8열, 11열 둘 다 받는다.
import Foundation

public struct RecordedSample: Equatable, Sendable {
    /// 녹화할 때 붙인 구간 이름 (예: rest, slow-yaw, taps)
    public var phase: String
    public var frame: MotionFrame

    public init(phase: String, frame: MotionFrame) {
        self.phase = phase
        self.frame = frame
    }
}

public enum MotionCSV {
    public static let header = "phase,t,rx,ry,rz,ax,ay,az,gx,gy,gz"

    /// PodMouse 녹화와 같은 구간 이름. 녹화 창에서 고를 수 있다.
    public static let standardPhases = ["rest", "slow-yaw", "slow-pitch", "fast", "taps", "twists", "ajar", "closed"]

    public enum ParseError: Error, Equatable {
        case badLine(Int)
    }

    /// t는 녹화 시작부터의 초
    public static func line(_ s: RecordedSample, startTime: TimeInterval) -> String {
        let f = s.frame
        let values = [
            f.timestamp - startTime,
            f.rotationRate.x, f.rotationRate.y, f.rotationRate.z,
            f.userAcceleration.x, f.userAcceleration.y, f.userAcceleration.z,
            f.gravity.x, f.gravity.y, f.gravity.z,
        ]
        let phase = s.phase.replacingOccurrences(of: ",", with: "_")
        return ([phase] + values.map { String(format: "%.5f", $0) }).joined(separator: ",")
    }

    public static func parse(_ text: String) throws -> [RecordedSample] {
        var result: [RecordedSample] = []
        for (index, raw) in text.split(whereSeparator: \.isNewline).enumerated() {
            let line = raw.trimmingCharacters(in: .whitespaces)
            if line.isEmpty || line.hasPrefix("phase,") { continue }
            let cells = line.split(separator: ",", omittingEmptySubsequences: false).map(String.init)
            guard cells.count == 8 || cells.count == 11 else { throw ParseError.badLine(index + 1) }
            let numbers = cells.dropFirst().compactMap { Double($0) }
            guard numbers.count == cells.count - 1 else { throw ParseError.badLine(index + 1) }
            let gravity = numbers.count == 10 ? Vec3(numbers[7], numbers[8], numbers[9]) : .zero
            result.append(RecordedSample(phase: cells[0], frame: MotionFrame(
                timestamp: numbers[0],
                rotationRate: Vec3(numbers[1], numbers[2], numbers[3]),
                userAcceleration: Vec3(numbers[4], numbers[5], numbers[6]),
                gravity: gravity
            )))
        }
        return result
    }
}
