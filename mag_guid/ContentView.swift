import UIKit
import SwiftUI

struct ContentView: View {
    @StateObject private var magnetometerManager = MagnetometerManager()
    @State private var isPresentingShare = false

    var body: some View {
        VStack {
            // ステータス
            StatusView(statusMessage: magnetometerManager.statusMessage)

            // コントロール
            ControlButtonsView(magnetometerManager: magnetometerManager)

            // 進捗表示（任意）
            Text("進捗: \(magnetometerManager.collectedCount)/\(magnetometerManager.totalCount)")
                .font(.subheadline)
                .padding(.bottom, 8)

            // グラフ
            MagneticChartView(magneticData: magnetometerManager.magneticData)

            // 現在値
            CurrentValuesView(
                x: magnetometerManager.currentX,
                y: magnetometerManager.currentY,
                z: magnetometerManager.currentZ
            )

            Spacer()
        }
        .padding()
        .sheet(isPresented: $isPresentingShare) {
            if let url = magnetometerManager.lastExportURL {
                ActivityView(activityItems: [url])
            }
        }
        // 共有URLが更新されたら自動でシートを開く（警告回避版）
        .onChange(of: magnetometerManager.lastExportURL) { newURL in
            if let _ = newURL {
                isPresentingShare = true
            }
        }
    }
}

// 既存
struct StatusView: View {
    let statusMessage: String
    var body: some View {
        Text(statusMessage).font(.headline).padding()
    }
}

struct ActivityView: UIViewControllerRepresentable {
    let activityItems: [Any]
    func makeUIViewController(context: Context) -> UIActivityViewController {
        UIActivityViewController(activityItems: activityItems, applicationActivities: nil)
    }
    func updateUIViewController(_ uiViewController: UIActivityViewController, context: Context) {}
}

// 離散ポイント採取の操作系
struct ControlButtonsView: View {
    @ObservedObject var magnetometerManager: MagnetometerManager

    var body: some View {
        VStack(spacing: 12) {
            Button("地磁気ベースライン取得") {
                magnetometerManager.startCalibration()
            }
            .padding().background(Color.blue).foregroundColor(.white)
            .cornerRadius(8)
            .disabled(magnetometerManager.isCalibrating || magnetometerManager.isMeasuring)

            Button(magnetometerManager.isMeasuring ? "測定停止" : "測定開始") {
                if magnetometerManager.isMeasuring {
                    magnetometerManager.stopMeasurement()
                } else {
                    magnetometerManager.startMeasurement()
                }
            }
            .padding()
            .background(magnetometerManager.isCalibrated ? Color.green : Color.gray)
            .foregroundColor(.white).cornerRadius(8)
            .disabled(!magnetometerManager.isCalibrated || magnetometerManager.isCalibrating)

            HStack {
                Button("ガイド初期化（0°へ）") {
                    magnetometerManager.initGuideToZero()
                }
                .padding().background(Color.purple).foregroundColor(.white).cornerRadius(8)

                Button("この角度で5秒保存（次へ）") {
                    magnetometerManager.captureThisAngleFor5Sec()
                }
                .padding().background(Color.orange).foregroundColor(.white).cornerRadius(8)
                .disabled(!magnetometerManager.isMeasuring) // 測定中のみ
            }
        }
    }
}

struct CurrentValuesView: View {
    let x: Double; let y: Double; let z: Double
    var body: some View {
        VStack(alignment: .leading) {
            Text("現在の補正済み磁場値:").font(.headline)
            Text("X: \(x, specifier: "%.2f") μT")
            Text("Y: \(y, specifier: "%.2f") μT")
            Text("Z: \(z, specifier: "%.2f") μT")
        }.padding()
    }
}
