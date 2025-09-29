import SwiftUI
import CoreMotion

private let TELEMETRY_HOST = "172.16.0.68"   // PCのIP（既存）
private let TELEMETRY_PORT: UInt16 = 12345

private let GUIDE_HOST = TELEMETRY_HOST
private let GUIDE_PORT: UInt16 = 12349

class MagnetometerManager: ObservableObject {
    private let motionManager = CMMotionManager()

    // MARK: - UI公開
    @Published var magneticData: [MagneticDataPoint] = []
    @Published var statusMessage = "準備完了"
    @Published var isCalibrating = false
    @Published var isMeasuring = false
    @Published var isCalibrated = false
    @Published var currentX: Double = 0.0
    @Published var currentY: Double = 0.0
    @Published var currentZ: Double = 0.0

    // 一括共有用
    @Published var lastExportURL: URL?

    // MARK: - ベースライン
    private var baselineX: Double = 0.0
    private var baselineY: Double = 0.0
    private var baselineZ: Double = 0.0

    private var calibrationDataX: [Double] = []
    private var calibrationDataY: [Double] = []
    private var calibrationDataZ: [Double] = []

    private let maxDataPoints = 100

    // 送信（既存）
    private let telemetryClient = TelemetryClient(host: TELEMETRY_HOST, port: TELEMETRY_PORT)
    // ガイド
    private let guideTx = GuideTelemetry(host: GUIDE_HOST, port: GUIDE_PORT)
    // 記録
    private let recorder = DataRecorder()

    // 10°刻み
    private let angleSteps: [Double] = Array(stride(from: 0.0, through: 350.0, by: 10.0))
    @Published var angleIndex: Int = 0
    private let captureDuration: TimeInterval = 5.0
    private var captureTimer: Timer?

    // 進捗
    @Published var collectedCount: Int = 0
    var totalCount: Int { angleSteps.count } // 36

    init() {
        setupMagnetometer()
    }

    deinit {
        motionManager.stopMagnetometerUpdates()
        captureTimer?.invalidate()
    }

    private func setupMagnetometer() {
        if !motionManager.isMagnetometerAvailable {
            statusMessage = "磁力計が利用できません"
        }
        motionManager.magnetometerUpdateInterval = 0.01 // 100Hz
    }

    // MARK: - 地磁気ベースライン取得（5秒）
    func startCalibration() {
        isCalibrating = true
        statusMessage = "地磁気ベースライン取得中..."
        calibrationDataX.removeAll()
        calibrationDataY.removeAll()
        calibrationDataZ.removeAll()

        motionManager.startMagnetometerUpdates(to: .main) { [weak self] (data, _) in
            guard let self = self, let mf = data?.magneticField else { return }
            self.calibrationDataX.append(mf.x)
            self.calibrationDataY.append(mf.y)
            self.calibrationDataZ.append(mf.z)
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
            statusMessage = String(format: "ベースライン設定完了 (X:%.2f, Y:%.2f, Z:%.2f)",
                                   baselineX, baselineY, baselineZ)
        } else {
            statusMessage = "キャリブレーション失敗"
        }
        isCalibrating = false
    }

    // MARK: - 測定開始（既存：補正→送信→UI/グラフ）
    func startMeasurement() {
        guard isCalibrated else {
            statusMessage = "先に地磁気ベースラインを取得してください"
            return
        }
        isMeasuring = true
        statusMessage = "測定中..."
        magneticData.removeAll()

        // 収集状態を初期化
        recorder.resetAll()
        collectedCount = 0
        angleIndex = 0
        lastExportURL = nil

        telemetryClient?.start()
        telemetryClient?.sendInterval = 1.0 / 60.0

        motionManager.startMagnetometerUpdates(to: .main) { [weak self] (data, _) in
            guard let self = self, let mf = data?.magneticField else { return }

            let cx = mf.x - self.baselineX
            let cy = mf.y - self.baselineY
            let cz = mf.z - self.baselineZ

            // 5秒収集中のみ、レコーダにサンプル追加
            self.recorder.appendIfCapturing(x: cx, y: cy, z: cz)

            // UI
            self.currentX = cx; self.currentY = cy; self.currentZ = cz

            // UDP送信（既存）
            let t = Date().timeIntervalSince1970
            self.telemetryClient?.send(epochSeconds: t, x: cx, y: cy, z: cz)

            // グラフ
            let dp = MagneticDataPoint(timestamp: Date(), x: cx, y: cy, z: cz)
            self.magneticData.append(dp)
            if self.magneticData.count > self.maxDataPoints { self.magneticData.removeFirst() }
        }

        // ガイド接続開始（位置合わせはユーザー操作に合わせて）
        guideTx?.start()
        // 必要ならここでガイドを0°に移動: guideTx?.sendSetAngle(angleDeg: angleSteps[angleIndex])
    }

    func stopMeasurement() {
        motionManager.stopMagnetometerUpdates()
        isMeasuring = false
        statusMessage = "測定停止"
        telemetryClient?.stop()
        captureTimer?.invalidate()
    }

    // MARK: - 現在角度で5秒計測（ボタンで開始）。終了後：自動で次角度へ。全取得で一括共有。
    func captureThisAngleFor5Sec() {
        guard isMeasuring else {
            statusMessage = "測定を開始してください"
            return
        }
        // すでに全角度収集済みなら何もしない
        guard collectedCount < totalCount else {
            statusMessage = "全角度の収集は完了しています"
            return
        }

        let angle = angleSteps[angleIndex]
        // ガイドを現在角度に合わせる（安全のため毎回送る）
        guideTx?.sendSetAngle(angleDeg: angle)

        // 収集開始
        recorder.beginPointCapture(angleDeg: angle)
        statusMessage = String(format: "%.0f° を5秒計測中...（%d/%d 完了）", angle, collectedCount, totalCount)

        // 5秒後に自動終了
        captureTimer?.invalidate()
        captureTimer = Timer.scheduledTimer(withTimeInterval: captureDuration, repeats: false) { [weak self] _ in
            guard let self = self else { return }

            // 平均行の確定（蓄積）
            if let _ = self.recorder.endPointCaptureAndCommit() {
                self.collectedCount += 1
                self.statusMessage = String(format: "%.0f° 完了（%d/%d）", angle, self.collectedCount, self.totalCount)
            } else {
                self.statusMessage = "サンプルが不足しています（やり直してください）"
                return
            }

            // 全角度揃ったら一括CSVをエクスポート → 共有
            if self.collectedCount >= self.totalCount {
                if let url = self.recorder.exportAllRowsCSV() {
                    self.lastExportURL = url
                    self.statusMessage = "全角度の平均を保存・共有"
                } else {
                    self.statusMessage = "CSVの書き出しに失敗しました"
                }
                return
            }

            // まだ続く → 次角度に移動（ユーザーはプレートをセットして再度ボタン）
            self.angleIndex = (self.angleIndex + 1) % self.angleSteps.count
            let nextAngle = self.angleSteps[self.angleIndex]
            self.guideTx?.sendSetAngle(angleDeg: nextAngle)
            self.statusMessage = String(format: "次は %.0f°。プレートをセットして「この角度で5秒保存」を押してください。", nextAngle)
        }
    }

    // 任意：最初の角度に戻したいとき
    func initGuideToZero() {
        angleIndex = 0
        guideTx?.start()
        guideTx?.sendSetAngle(angleDeg: angleSteps[angleIndex])
        statusMessage = String(format: "ガイドを %.0f° にセット", angleSteps[angleIndex])
    }
}
