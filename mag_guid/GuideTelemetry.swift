import Foundation
import Network

/// PC側のガイド（可視化）に対する制御：開始/停止/角度セット
final class GuideTelemetry {
    private let host: NWEndpoint.Host
    private let port: NWEndpoint.Port
    private var connection: NWConnection?
    private let queue = DispatchQueue(label: "guide.telemetry.queue")

    init?(host: String, port: UInt16) {
        guard let p = NWEndpoint.Port(rawValue: port) else { return nil }
        self.host = NWEndpoint.Host(host)
        self.port = p
    }

    func start() {
        guard connection == nil else { return }
        let conn = NWConnection(host: host, port: port, using: .udp)
        conn.start(queue: queue)
        connection = conn
    }

    func stop() {
        connection?.cancel()
        connection = nil
    }

    /// 連続ガイド開始（従来互換；必要なら使用）
    func sendStart(epochMs: Int64, periodSec: Double) {
        let payload: [String: Any] = [
            "type": "guide", "cmd": "start",
            "epoch_ms": epochMs, "period": periodSec
        ]
        send(json: payload)
    }

    /// ガイド停止
    func sendStop() {
        let payload: [String: Any] = ["type": "guide", "cmd": "stop"]
        send(json: payload)
    }

    /// ★新規：ガイド角度を明示的に指定（10°刻みで順番に移動させる）
    func sendSetAngle(angleDeg: Double) {
        let payload: [String: Any] = ["type": "guide", "cmd": "set_angle", "angle_deg": angleDeg]
        send(json: payload)
    }

    private func send(json obj: [String: Any]) {
        guard let conn = connection,
              let data = try? JSONSerialization.data(withJSONObject: obj) else { return }
        var line = data; line.append(0x0A)
        conn.send(content: line, completion: .contentProcessed { _ in })
    }
}
