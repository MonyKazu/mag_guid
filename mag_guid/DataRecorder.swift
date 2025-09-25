// DataRecorder.swift
import Foundation

/// 補正済み磁場データをCSVとして記録・書き出しする軽量レコーダ
final class DataRecorder {
    private struct Row {
        let timestamp: Date
        let x: Double
        let y: Double
        let z: Double
        let angleDeg: Double
        let angleRad: Double
    }

    private var rows: [Row] = []
    private(set) var isRecording = false

    // 角度用パラメータ
    private var startedAt: Date?
    private var periodSec: Double = 10.0

    private let iso: ISO8601DateFormatter = {
        let f = ISO8601DateFormatter()
        f.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        return f
    }()

    /// 記録開始（バッファをクリア）+ 角度の基準をセット
    func start(periodSec: Double = 10.0, startedAt: Date = Date()) {
        rows.removeAll()
        self.periodSec = max(0.001, periodSec)
        self.startedAt = startedAt
        isRecording = true
    }

    /// 記録停止→CSV書き出し（tmpフォルダへ）。書き出しURLを返す
    @discardableResult
    func stopAndExportCSV() -> URL? {
        isRecording = false
        do {
            let header = "timestamp_iso,epoch_ms,x,y,z,angle_deg,angle_rad\n"
            var body = ""
            body.reserveCapacity(rows.count * 96)

            for r in rows {
                let isoStr = iso.string(from: r.timestamp)
                let epochMs = Int64((r.timestamp.timeIntervalSince1970 * 1000.0).rounded())
                body += "\(isoStr),\(epochMs),\(r.x),\(r.y),\(r.z),\(r.angleDeg),\(r.angleRad)\n"
            }

            let data = Data((header + body).utf8)
            let tmp = FileManager.default.temporaryDirectory
            let fileName = "magnetometer_\(Int(Date().timeIntervalSince1970)).csv"
            let url = tmp.appendingPathComponent(fileName)
            try data.write(to: url, options: .atomic)
            return url
        } catch {
            return nil
        }
    }

    /// 測定ループから流れてくる補正済み1サンプルを追記（角度を付与）
    func append(timestamp: Date, x: Double, y: Double, z: Double) {
        guard isRecording else { return }
        let th = computeAngleRad(at: timestamp)  // 12時=0、時計回り
        let deg = (th * 180.0 / .pi).truncatingRemainder(dividingBy: 360.0)
        rows.append(Row(timestamp: timestamp, x: x, y: y, z: z, angleDeg: deg, angleRad: th))
    }

    /// 12時=0(rad)、時計回りに増加。periodSec 周で 2π。
    private func computeAngleRad(at t: Date) -> Double {
        guard let s = startedAt else { return 0.0 }
        let dt = t.timeIntervalSince(s)
        let frac = (dt / periodSec) - floor(dt / periodSec)   // [0,1)
        return frac * 2.0 * .pi
    }
}
