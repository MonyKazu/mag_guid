// MagnetometerManager.swift
// 磁力計の制御と地磁気補正処理を管理（取得/計算/通信は既存ロジックを維持）
// 変更点：保存開始時に「角度ガイド」を同期開始し、保存CSVに角度が入るよう
// DataRecorder.start(periodSec:startedAt:) を呼ぶのみ（測定ループは非変更）。

import SwiftUI
import CoreMotion

// 既存のテレメトリ送信先（PCのIP/ポート）
private let TELEMETRY_HOST = "172.20.10.3"   // ←あなたのPCのIPに合わせてください
private let TELEMETRY_PORT: UInt16 = 12345

// 追加：ガイド制御用（保存ボタンでスタート/ストップを通知）
private let GUIDE_HOST = TELEMETRY_HOST      // 同じPCで受けるならそのまま
private let GUIDE_PORT: UInt16 = 12349       // ガイド制御用の別ポート
private let GUIDE_PERIOD_SEC: Double = 10.0  // 1周10秒

class MagnetometerManager: ObservableObject {
    private let motionManager = CMMotionManager()
    
    // MARK: - UI公開プロパティ
    @Published var magneticData: [MagneticDataPoint] = []
    @Published var statusMessage = "準備完了"
    @Published var isCalibrating = false
    @Published var isMeasuring = false
    @Published var isCalibrated = false
    @Published var currentX: Double = 0.0
    @Published var currentY: Double = 0.0
    @Published var currentZ: Double = 0.0
    @Published var isRecording = false
    
    // MARK: - ベースライン
    private var baselineX: Double = 0.0
    private var baselineY: Double = 0.0
    private var baselineZ: Double = 0.0
    
    // MARK: - キャリブレーション一時配列
    private var calibrationDataX: [Double] = []
    private var calibrationDataY: [Double] = []
    private var calibrationDataZ: [Double] = []
    
    // MARK: - グラフ用リングバッファ
    private let maxDataPoints = 100
    
    // MARK: - 既存：CSVレコーダ（※DataRecorder は角度対応版を使用）
    private let recorder = DataRecorder()
    
    // MARK: - 既存：UDPテレメトリ送信（CSV: epoch_ms,x,y,z）
    private let telemetryClient = TelemetryClient(host: TELEMETRY_HOST, port: TELEMETRY_PORT)
    
    // MARK: - 追加：ガイド制御（保存開始/停止に同期）
    private let guideTx = GuideTelemetry(host: GUIDE_HOST, port: GUIDE_PORT)
    
    init() {
        setupMagnetometer()
    }
    
    deinit {
        motionManager.stopMagnetometerUpdates()
    }
    
    // MARK: - セットアップ
    private func setupMagnetometer() {
        if !motionManager.isMagnetometerAvailable {
            statusMessage = "磁力計が利用できません"
        }
        // 100Hz
        motionManager.magnetometerUpdateInterval = 0.01
    }
    
    // MARK: - 地磁気ベースライン取得（5秒）
    func startCalibration() {
        isCalibrating = true
        statusMessage = "地磁気ベースライン取得中."
        
        calibrationDataX.removeAll()
        calibrationDataY.removeAll()
        calibrationDataZ.removeAll()
        
        motionManager.startMagnetometerUpdates(to: .main) { [weak self] (data, _) in
            guard let self = self,
                  let magneticField = data?.magneticField else { return }
            self.calibrationDataX.append(magneticField.x)
            self.calibrationDataY.append(magneticField.y)
            self.calibrationDataZ.append(magneticField.z)
        }
        
        DispatchQueue.main.asyncAfter(deadline: .now() + 5.0) { [weak self] in
            self?.completeCalibration()
        }
    }
    
    private func completeCalibration() {
        motionManager.stopMagnetometerUpdates()
        
        if !calibrationDataX.isEmpty {
            baselineX = calibrationDataX.reduce(0, +) / Double(calibrationDataX.count)
            baselineY = calibrationDataY.reduce(0, +) / Double(calibrationDataY.count)
            baselineZ = calibrationDataZ.reduce(0, +) / Double(calibrationDataZ.count)
            isCalibrated = true
            statusMessage = String(
                format: "ベースライン設定完了 (X:%.2f, Y:%.2f, Z:%.2f)",
                baselineX, baselineY, baselineZ
            )
        } else {
            statusMessage = "キャリブレーション失敗"
        }
        isCalibrating = false
    }
    
    // MARK: - 測定開始（生→補正→記録/送信/描画）※既存処理は維持
    func startMeasurement() {
        guard isCalibrated else {
            statusMessage = "先に地磁気ベースラインを取得してください"
            return
        }
        
        isMeasuring = true
        statusMessage = "測定中..."
        magneticData.removeAll()
        
        // 既存：送信開始（60Hz）
        telemetryClient?.start()
        telemetryClient?.sendInterval = 1.0 / 60.0  // 60Hz（必要なら調整）
        
        motionManager.startMagnetometerUpdates(to: .main) { [weak self] (data, _) in
            guard let self = self,
                  let magneticField = data?.magneticField else { return }
            
            // 既存：補正（地磁気ベースライン差し引き）
            let correctedX = magneticField.x - self.baselineX
            let correctedY = magneticField.y - self.baselineY
            let correctedZ = magneticField.z - self.baselineZ
            
            // 既存：記録（保存ON時のみ DataRecorder に追記）
            self.recorder.append(timestamp: Date(), x: correctedX, y: correctedY, z: correctedZ)
            
            // 既存：UIの現在値
            self.currentX = correctedX
            self.currentY = correctedY
            self.currentZ = correctedZ
            
            // 既存：PCへUDP（CSV: epoch_ms,x,y,z）
            let t = Date().timeIntervalSince1970
            self.telemetryClient?.send(
                epochSeconds: t,
                x: correctedX, y: correctedY, z: correctedZ
            )
            
            // 既存：グラフ用リングバッファ
            let dataPoint = MagneticDataPoint(
                timestamp: Date(),
                x: correctedX,
                y: correctedY,
                z: correctedZ
            )
            self.magneticData.append(dataPoint)
            if self.magneticData.count > self.maxDataPoints {
                self.magneticData.removeFirst()
            }
        }
    }
    
    // MARK: - 測定停止
    func stopMeasurement() {
        motionManager.stopMagnetometerUpdates()
        isMeasuring = false
        statusMessage = "測定停止"
        telemetryClient?.stop()
    }
    
    // MARK: - 保存開始（角度付きで記録 & ガイド開始通知）
    func startRecording() {
        // 保存開始の“同一基準時刻”を作る
        let startDate = Date()
        // DataRecorder に「1周10秒」と「開始時刻」を渡す（内部で角度を付与して保存）
        recorder.start(periodSec: GUIDE_PERIOD_SEC, startedAt: startDate)
        isRecording = true
        
        // PC のガイド表示を同期開始（別ポートに JSON 1 行）
        let epochMs = Int64((startDate.timeIntervalSince1970 * 1000.0).rounded())
        guideTx?.start()
        guideTx?.sendStart(epochMs: epochMs, periodSec: GUIDE_PERIOD_SEC)
    }
    
    // MARK: - 保存停止＆CSVエクスポート（ガイド停止通知も）
    @discardableResult
    func stopRecordingAndExport() -> URL? {
        isRecording = false
        // ガイド停止通知
        guideTx?.sendStop()
        guideTx?.stop()
        // 角度列付きCSVを書き出し
        return recorder.stopAndExportCSV()
    }
}
