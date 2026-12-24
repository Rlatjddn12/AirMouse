// [우리 코드] 센서 녹화. 에어팟 프로 2 케이스 데이터를 모아서 테스트 픽스처로 쓰려고 만든 기능.
// 파일: ~/Documents/AirMouse/recording-날짜.csv  (열은 MotionCSV.header)
import Foundation
import AirMouseCore

final class Recorder {
    private(set) var isRecording = false
    private(set) var fileURL: URL?
    private(set) var sampleCount = 0
    var phase = "rest"

    private var handle: FileHandle?
    private var startTime: TimeInterval?

    static var folder: URL {
        FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0].appendingPathComponent("AirMouse", isDirectory: true)
    }

    func start() throws {
        guard !isRecording else { return }
        try FileManager.default.createDirectory(at: Self.folder, withIntermediateDirectories: true)
        let formatter = DateFormatter()
        formatter.dateFormat = "yyyyMMdd-HHmmss"
        let url = Self.folder.appendingPathComponent("recording-\(formatter.string(from: Date())).csv")
        try (MotionCSV.header + "\n").write(to: url, atomically: true, encoding: .utf8)
        handle = try FileHandle(forWritingTo: url)
        handle?.seekToEndOfFile()
        fileURL = url
        startTime = nil
        sampleCount = 0
        isRecording = true
    }

    func record(_ frame: MotionFrame) {
        guard isRecording, let handle else { return }
        if startTime == nil { startTime = frame.timestamp }
        let line = MotionCSV.line(RecordedSample(phase: phase, frame: frame), startTime: startTime ?? frame.timestamp) + "\n"
        if let data = line.data(using: .utf8) { handle.write(data) }
        sampleCount += 1
    }

    func stop() {
        guard isRecording else { return }
        try? handle?.close()
        handle = nil
        isRecording = false
    }
}
