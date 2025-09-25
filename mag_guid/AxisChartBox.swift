// AxisChartBox.swift
// 各軸の磁場データを個別に表示するチャートコンポーネント

import SwiftUI
import Charts

struct AxisChartBox: View {
    let title: String
    let data: [ChartDataPoint]
    let color: Color
    
    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(title)
                .font(.subheadline)
                .fontWeight(.medium)
            
            Chart(data) { dataPoint in
                LineMark(
                    x: .value("Time", dataPoint.timestamp),
                    y: .value("Value", dataPoint.value)
                )
                .foregroundStyle(color)
                .lineStyle(StrokeStyle(lineWidth: 2))
            }
            .frame(height: 120)
            .chartYScale(domain: .automatic)
            .chartXAxis {
                AxisMarks(preset: .aligned, position: .bottom) { _ in
                    AxisValueLabel(format: .dateTime.hour().minute().second())
                        .font(.caption2)
                }
            }
            .chartYAxis {
                AxisMarks(position: .leading) { _ in
                    AxisValueLabel()
                        .font(.caption2)
                }
            }
        }
        .padding()
        .background(Color(UIColor.systemGray6))
        .cornerRadius(12)
    }
}

// チャート用のデータポイント構造体
struct ChartDataPoint: Identifiable {
    let id = UUID()
    let timestamp: Date
    let value: Double
}
