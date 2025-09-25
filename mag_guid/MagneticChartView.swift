// MagneticChartView.swift
// 磁場データのグラフ表示コンポーネント（x,y,z軸個別表示）

import SwiftUI
import Charts

struct MagneticChartView: View {
    let magneticData: [MagneticDataPoint]
    
    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 12) {
                // --- Calibrated（補正済み） ---
                Text("Calibrated（補正済み）").font(.title3).bold()
                
                // X軸グラフ
                AxisChartBox(title: "X軸磁力センサー（Calibrated）",
                             data: series(magneticData, \.x),
                             color: .red)
                
                // Y軸グラフ
                AxisChartBox(title: "Y軸磁力センサー（Calibrated）",
                             data: series(magneticData, \.y),
                             color: .green)
                
                // Z軸グラフ
                AxisChartBox(title: "Z軸磁力センサー（Calibrated）",
                             data: series(magneticData, \.z),
                             color: .blue)
            }
            .padding()
        }
    }
    
    // MARK: - データ変換関数
    /// MagneticDataPointからChartDataPointに変換する関数
    private func series(_ data: [MagneticDataPoint], _ keyPath: KeyPath<MagneticDataPoint, Double>) -> [ChartDataPoint] {
        return data.map { dataPoint in
            ChartDataPoint(
                timestamp: dataPoint.timestamp,
                value: dataPoint[keyPath: keyPath]
            )
        }
    }
}
