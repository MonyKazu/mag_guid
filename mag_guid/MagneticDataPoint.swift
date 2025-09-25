// MagneticDataPoint.swift
// 磁場データのモデル定義

import Foundation

struct MagneticDataPoint: Identifiable {
    let id = UUID()
    let timestamp: Date  // 時刻
    let x: Double       // X軸の補正済み磁場値（μT）
    let y: Double       // Y軸の補正済み磁場値（μT）
    let z: Double       // Z軸の補正済み磁場値（μT）
}
