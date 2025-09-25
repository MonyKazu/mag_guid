import Foundation
import Network

/// UDPで補正済み磁場値をPCにストリーミングする簡易テレメトリ送信クライアント
final class TelemetryClient {
    private let host: NWEndpoint.Host
    private let port: NWEndpoint.Port
    private var connection: NWConnection?
    private let queue = DispatchQueue(label: "telemetry.client.queue")
    private var isStarted = false

    /// 送信の最小間隔（秒）: 既定 1/60 = 約60Hz
    var sendInterval: TimeInterval = 1.0 / 60.0
    private var lastSentAt: TimeInterval = 0

    /// 例: TelemetryClient(host: "192.168.0.12", port: 12345)
    init?(host: String, port: UInt16) {
        guard let nwPort = NWEndpoint.Port(rawValue: port) else { return nil }
        self.host = NWEndpoint.Host(host)
        self.port = nwPort
    }

    func start() {
        guard !isStarted else { return }
        let conn = NWConnection(host: host, port: port, using: .udp)
        self.connection = conn
        conn.stateUpdateHandler = { state in
            // 必要ならログなど
            // print("Telemetry state: \(state)")
        }
        conn.start(queue: queue)
        isStarted = true
    }

    func stop() {
        isStarted = false
        connection?.cancel()
        connection = nil
    }

    /// epochSeconds: Date().timeIntervalSince1970 を想定
    func send(epochSeconds: TimeInterval, x: Double, y: Double, z: Double) {
        guard isStarted, let conn = connection else { return }

        // スロットル（送信レート制御）
        let now = epochSeconds
        if now - lastSentAt < sendInterval { return }
        lastSentAt = now

        // CSV: <epoch_ms>,<x>,<y>,<z>\n
        let epochMs = Int64((epochSeconds * 1000.0).rounded())
        let line = "\(epochMs),\(x),\(y),\(z)\n"
        guard let data = line.data(using: .utf8) else { return }

        conn.send(content: data, completion: .contentProcessed { _ in
            // 失敗時のリトライ等が必要ならここで
        })
    }
}
