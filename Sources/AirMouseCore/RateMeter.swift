// [우리 코드] 실측 샘플 속도.
// 맥에서 에어팟 모션이 몇 Hz로 오는지는 애플 문서에 없고, 사람마다 25/50/100Hz로 다르게 보고한다.
// 그래서 직접 잰다. 에어팟 프로 2를 케이스에 넣었을 때의 값을 앱 화면과 녹화 파일로 남기는 게 목표.
import Foundation

public struct RateSummary: Equatable, Sendable {
    /// 최근 구간의 평균 샘플 수/초
    public var hz: Double
    /// 샘플 사이 간격의 중앙값, 초
    public var medianInterval: TimeInterval?
    /// 최근 구간에서 가장 길게 끊긴 간격, 초
    public var longestGap: TimeInterval
    public var sampleCount: Int

    public static let empty = RateSummary(hz: 0, medianInterval: nil, longestGap: 0, sampleCount: 0)
}

public struct RateMeter: Sendable {
    public var window: TimeInterval
    private var times: [TimeInterval] = []

    public init(window: TimeInterval = 2) {
        self.window = window
    }

    public mutating func record(_ timestamp: TimeInterval) {
        if let last = times.last, timestamp < last { times.removeAll() }
        times.append(timestamp)
        times.removeAll { timestamp - $0 > window }
    }

    public mutating func reset() { times.removeAll() }

    public var summary: RateSummary {
        guard times.count >= 2, let first = times.first, let last = times.last, last > first else {
            return RateSummary(hz: 0, medianInterval: nil, longestGap: 0, sampleCount: times.count)
        }
        let intervals = zip(times, times.dropFirst()).map { $1 - $0 }.sorted()
        return RateSummary(
            hz: Double(times.count - 1) / (last - first),
            medianInterval: intervals[intervals.count / 2],
            longestGap: intervals.last ?? 0,
            sampleCount: times.count
        )
    }
}
