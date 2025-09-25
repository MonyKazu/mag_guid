// ContentView.swift
// メインのユーザーインターフェース
import UIKit
import SwiftUI

struct ContentView: View {
    @StateObject private var magnetometerManager = MagnetometerManager()
    
    var body: some View {
        VStack {
            // MARK: - ステータス表示セクション
            StatusView(statusMessage: magnetometerManager.statusMessage)
            
            // MARK: - コントロールボタンセクション
            ControlButtonsView(magnetometerManager: magnetometerManager)
            
            // MARK: - グラフ表示セクション
            MagneticChartView(magneticData: magnetometerManager.magneticData)
            
            // MARK: - 現在値表示セクション
            CurrentValuesView(
                x: magnetometerManager.currentX,
                y: magnetometerManager.currentY,
                z: magnetometerManager.currentZ
            )
            
            Spacer()
        }
        .padding()
    }
}

// MARK: - ステータス表示ビュー
struct StatusView: View {
    let statusMessage: String
    
    var body: some View {
        Text(statusMessage)
            .font(.headline)
            .padding()
    }
}

// MARK: - 共有シート（UIKitブリッジ）
struct ActivityView: UIViewControllerRepresentable {
    let activityItems: [Any]
    func makeUIViewController(context: Context) -> UIActivityViewController {
        UIActivityViewController(activityItems: activityItems, applicationActivities: nil)
    }
    func updateUIViewController(_ uiViewController: UIActivityViewController, context: Context) {}
}

// MARK: - コントロールボタンビュー
struct ControlButtonsView: View {
    @ObservedObject var magnetometerManager: MagnetometerManager
    
    // 共有シート表示用の状態
    @State private var shareURL: URL?
    @State private var isPresentingShare = false
    
    
    var body: some View {
        VStack(spacing: 15) {
            // キャリブレーションボタン
            Button("地磁気ベースライン取得") {
                magnetometerManager.startCalibration()
            }
            .padding()
            .background(Color.blue)
            .foregroundColor(.white)
            .cornerRadius(8)
            .disabled(magnetometerManager.isCalibrating || magnetometerManager.isMeasuring)
            
            // 測定開始/停止ボタン
            Button(magnetometerManager.isMeasuring ? "測定停止" : "測定開始") {
                if magnetometerManager.isMeasuring {
                    magnetometerManager.stopMeasurement()
                } else {
                    magnetometerManager.startMeasurement()
                }
            }
            .padding()
            .background(magnetometerManager.isCalibrated ? Color.green : Color.gray)
            .foregroundColor(.white)
            .cornerRadius(8)
            .disabled(!magnetometerManager.isCalibrated || magnetometerManager.isCalibrating)
            
            // 保存開始／保存停止＆共有（トグル）
            Button(magnetometerManager.isRecording ? "保存停止＆共有" : "保存開始") {
                if magnetometerManager.isRecording {
                    if let url = magnetometerManager.stopRecordingAndExport() {
                        shareURL = url
                        isPresentingShare = true
                    }
                } else {
                    magnetometerManager.startRecording()
                }
            }
            .padding()
            .background(magnetometerManager.isMeasuring ? Color.orange : Color.gray)
            .foregroundColor(.white)
            .cornerRadius(8)
            .disabled(!magnetometerManager.isMeasuring) // 測定中のみ記録可（任意）
        }
        .sheet(isPresented: $isPresentingShare) {
            if let url = shareURL {
                ActivityView(activityItems: [url])
            }
        }
    }
}

// MARK: - 現在値表示ビュー
struct CurrentValuesView: View {
    let x: Double
    let y: Double
    let z: Double
    
    var body: some View {
        VStack(alignment: .leading) {
            Text("現在の補正済み磁場値:")
                .font(.headline)
            Text("X: \(x, specifier: "%.2f") μT")
            Text("Y: \(y, specifier: "%.2f") μT")
            Text("Z: \(z, specifier: "%.2f") μT")
        }
        .padding()
    }
}
