import Foundation
import AppKit

/// Rekordbox 进程监控：
/// - 使用 NSWorkspace 的 didLaunch / didTerminate 应用生命周期通知（即时响应）
/// - 5 秒一次的低频进程检查作为兜底（容忍通知丢失、应用被强制退出等边界情况）
/// - 只按 Bundle Identifier 识别，不依赖应用名称
final class RekordboxMonitor {

    var bundleID: String
    /// 运行状态变化回调（主线程）
    var onRunningChanged: ((Bool) -> Void)?

    private(set) var isRunning = false
    private var timer: Timer?
    private var observers: [NSObjectProtocol] = []
    private var started = false

    init(bundleID: String) {
        self.bundleID = bundleID
    }

    deinit {
        stop()
    }

    func start() {
        guard !started else { return }
        started = true

        let center = NSWorkspace.shared.notificationCenter
        let launch = NSWorkspace.didLaunchApplicationNotification
        let terminate = NSWorkspace.didTerminateApplicationNotification
        observers.append(center.addObserver(forName: launch, object: nil, queue: .main) { [weak self] note in
            guard let self else { return }
            if let app = note.userInfo?[NSWorkspace.applicationUserInfoKey] as? NSRunningApplication,
               app.bundleIdentifier == self.bundleID {
                self.evaluate()
            }
        })
        observers.append(center.addObserver(forName: terminate, object: nil, queue: .main) { [weak self] note in
            guard let self else { return }
            if let app = note.userInfo?[NSWorkspace.applicationUserInfoKey] as? NSRunningApplication,
               app.bundleIdentifier == self.bundleID {
                // 给系统一点时间回收进程
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.3) { self.evaluate() }
            }
        })

        let t = Timer(timeInterval: 5.0, repeats: true) { [weak self] _ in self?.evaluate() }
        t.tolerance = 1.0
        RunLoop.main.add(t, forMode: .common)
        timer = t

        evaluate()
    }

    func stop() {
        timer?.invalidate()
        timer = nil
        for o in observers { NSWorkspace.shared.notificationCenter.removeObserver(o) }
        observers.removeAll()
        started = false
    }

    func updateBundleID(_ newID: String) {
        guard newID != bundleID else { return }
        bundleID = newID
        evaluate()
    }

    /// 检查一次当前状态；只在发生变化时回调
    func evaluate() {
        let running = Self.isRekordboxRunning(bundleID: bundleID)
        if running != isRunning {
            isRunning = running
            onRunningChanged?(running)
        }
    }

    static func isRekordboxRunning(bundleID: String) -> Bool {
        NSWorkspace.shared.runningApplications.contains { $0.bundleIdentifier == bundleID }
    }

    static func runningApplication(bundleID: String) -> NSRunningApplication? {
        NSWorkspace.shared.runningApplications.first { $0.bundleIdentifier == bundleID }
    }
}