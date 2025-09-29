import Foundation

/// 10°刻みの各ポイントで「5秒取得→平均→行を蓄積」
/// すべて揃ったら exportAllRowsCSV() で一括CSV出力
final class DataRecorder {

    struct AveragedRow {
        let timestamp: Date          // 平均算出終了時刻
        let angleDeg: Double         // そのポイントの目標角度（例：0, 10, 20, ...）
        let meanX: Double
        let meanY: Double
        let meanZ: Double
        let nSamples: Int
    }

    private(set) var allRows: [AveragedRow] = []

    // 収集中バッファ
    private var bufX: [Double] = []
    private var bufY: [Double] = []
    private var bufZ: [Double] = []
    private var currentAngleDeg: Double?
    private var isCapturing: Bool = false

    func resetAll() {
        allRows.removeAll()
        bufX.removeAll(); bufY.removeAll(); bufZ.removeAll()
        currentAngleDeg = nil
        isCapturing = false
    }

    // 5秒の計測制御は MagnetometerManager 側で行う想定
    func beginPointCapture(angleDeg: Double) {
        currentAngleDeg = angleDeg
        bufX.removeAll(); bufY.removeAll(); bufZ.removeAll()
        isCapturing = true
    }

    func appendIfCapturing(x: Double, y: Double, z: Double) {
        guard isCapturing else { return }
        bufX.append(x); bufY.append(y); bufZ.append(z)
    }

    /// 5秒経過後に呼び出して平均1行を確定（配列に蓄積）
    func endPointCaptureAndCommit() -> AveragedRow? {
        guard isCapturing, let ang = currentAngleDeg else { return nil }
        isCapturing = false
        guard !bufX.isEmpty else {
            return nil
        }
        let meanX = bufX.reduce(0, +) / Double(bufX.count)
        let meanY = bufY.reduce(0, +) / Double(bufY.count)
        let meanZ = bufZ.reduce(0, +) / Double(bufZ.count)
        let row = AveragedRow(timestamp: Date(), angleDeg: ang,
                              meanX: meanX, meanY: meanY, meanZ: meanZ,
                              nSamples: bufX.count)
        allRows.append(row)
        return row
    }

    /// 全行まとめCSV（36ポイント揃ったら呼び出し）
    @discardableResult
    func exportAllRowsCSV() -> URL? {
        do {
            let header = "timestamp_iso,epoch_ms,angle_deg,mean_x,mean_y,mean_z,n_samples\n"
            var body = ""
            let iso = ISO8601DateFormatter()
            iso.formatOptions = [.withInternetDateTime, .withFractionalSeconds]

            for r in allRows {
                let isoStr = iso.string(from: r.timestamp)
                let epochMs = Int64((r.timestamp.timeIntervalSince1970 * 1000.0).rounded())
                body += "\(isoStr),\(epochMs),\(r.angleDeg),\(r.meanX),\(r.meanY),\(r.meanZ),\(r.nSamples)\n"
            }
            let data = Data((header + body).utf8)
            let tmp = FileManager.default.temporaryDirectory
            let fileName = "mag_all_points_\(Int(Date().timeIntervalSince1970)).csv"
            let url = tmp.appendingPathComponent(fileName)
            try data.write(to: url, options: .atomic)
            return url
        } catch {
            return nil
        }
    }
}
