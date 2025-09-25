// GuideTelemetry.swift
import Foundation
import Network

/// PC側のガイド表示を開始/停止させるための超軽量UDP送信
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

    func sendStart(epochMs: Int64, periodSec: Double) {
        let payload: [String: Any] = [
            "type": "guide", "cmd": "start",
            "epoch_ms": epochMs, "period": periodSec
        ]
        send(json: payload)
    }

    func sendStop() {
        let payload: [String: Any] = ["type": "guide", "cmd": "stop"]
        send(json: payload)
    }

    private func send(json obj: [String: Any]) {
        guard let conn = connection,
              let data = try? JSONSerialization.data(withJSONObject: obj) else { return }
        var line = data; line.append(0x0A) // 改行
        conn.send(content: line, completion: .contentProcessed { _ in })
    }
}

