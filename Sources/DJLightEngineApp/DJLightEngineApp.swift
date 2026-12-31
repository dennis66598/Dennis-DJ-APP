import AppKit
import SwiftUI
import Combine
import DJLightEngineCore

/// 应用入口说明：
/// 当前开发机只安装了 Command Line Tools（没有 Xcode），其 Swift 工具链不包含 SwiftUI 宏插件
/// （SwiftUIMacros），因此 `@State` / `@StateObject` / `@EnvironmentObject` / `@NSApplicationDelegateAdaptor`
/// 等基于宏的属性包装无法编译。这里改用纯 AppKit 启动 + `NSHostingView`，界面状态统一由 AppModel
/// （ObservableObject，Combine 的 `@Published` 是属性包装器而非宏）持有，模型变化时重建 rootView 触发刷新。
final class AppDelegate: NSObject, NSApplicationDelegate {
    private var window: NSWindow?
    private var hostingView: NSHostingView<RootView>?
    private var modelCancellable: AnyCancellable?
    private var pendingRefresh = false
    private var revision = 0

    func applicationDidFinishLaunching(_ notification: Notification) {
        let model = AppModel.shared
        let host = NSHostingView(rootView: RootView(model: model, revision: 0))
        host.autoresizingMask = [.width, .height]

        let win = NSWindow(
            contentRect: NSRect(x: 0, y: 0, width: 1320, height: 880),
            styleMask: [.titled, .closable, .miniaturizable, .resizable],
            backing: .buffered,
            defer: false
        )
        win.title = "DJ Light Engine"
        win.minSize = NSSize(width: 1180, height: 800)
        win.contentView = host
        win.center()
        win.isReleasedWhenClosed = false
        win.appearance = NSAppearance(named: .darkAqua)
        win.makeKeyAndOrderFront(nil)
        window = win
        hostingView = host

        // 模型任何 @Published 变化 → 下一轮事件循环刷新 SwiftUI 根视图（节流：每轮最多一次）
        modelCancellable = model.objectWillChange.sink { [weak self] in
            guard let self, !self.pendingRefresh else { return }
            self.pendingRefresh = true
            DispatchQueue.main.async {
                self.pendingRefresh = false
                // 注意：rootView 只持有同一个 AppModel 引用时，SwiftUI 会认为视图值未变化而跳过刷新，
                // 因此每次刷新都递增 revision，让根视图与页面视图的值真正发生变化。
                self.revision += 1
                self.hostingView?.rootView = RootView(model: AppModel.shared, revision: self.revision)
            }
        }

        model.start()
        NSApp.activate(ignoringOtherApps: true)
    }

    func applicationWillTerminate(_ notification: Notification) {
        AppModel.shared.shutdown()
    }

    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool {
        true
    }
}

@main
enum DJLightEngineMain {
    static let delegate = AppDelegate()

    static func main() {
        // 离屏快照模式：`DJLightEngine --snapshot <目录>`，不弹窗口、不抢焦点，
        // 逐页把 RootView 渲染为 PNG，用于检查 UI 布局（不依赖屏幕录制权限）。
        let args = CommandLine.arguments
        if let i = args.firstIndex(of: "--snapshot"), i + 1 < args.count {
            runSnapshots(dir: args[i + 1])
            return
        }
        let app = NSApplication.shared
        app.delegate = delegate
        app.setActivationPolicy(.regular)
        app.run()
    }

    static func runSnapshots(dir: String) {
        let app = NSApplication.shared
        app.setActivationPolicy(.accessory)
        let model = AppModel.shared
        model.start()
        // 快照模式先隐藏首次配置向导，渲染完向导页后再渲染正常页面（不改写配置）
        model.showSetupWizard = false
        let warmup = Date().addingTimeInterval(4.0)
        while Date() < warmup {
            RunLoop.current.run(mode: .default, before: Date().addingTimeInterval(0.05))
        }
        try? FileManager.default.createDirectory(atPath: dir, withIntermediateDirectories: true)

        // 首次配置向导快照（单独渲染 setupWizard.png）
        do {
            model.setupWizard = SetupWizardState()
            model.setupWizard.hostDraft = "192.168.1.50"
            model.showSetupWizard = true
            let host = NSHostingView(rootView: RootView(model: model, revision: 11))
            host.frame = NSRect(x: 0, y: 0, width: 1320, height: 880)
            host.appearance = NSAppearance(named: .darkAqua)
            let win = NSWindow(contentRect: host.frame, styleMask: [.titled, .closable, .resizable], backing: .buffered, defer: false)
            win.appearance = NSAppearance(named: .darkAqua)
            win.contentView = host
            win.setFrameOrigin(NSPoint(x: -4000, y: -4000))
            win.orderFront(nil)
            let settle = Date().addingTimeInterval(0.6)
            while Date() < settle { RunLoop.current.run(mode: .default, before: Date().addingTimeInterval(0.05)) }
            host.layoutSubtreeIfNeeded()
            if let rep = host.bitmapImageRepForCachingDisplay(in: host.bounds) {
                host.cacheDisplay(in: host.bounds, to: rep)
                if let data = rep.representation(using: .png, properties: [:]) {
                    try? data.write(to: URL(fileURLWithPath: dir + "/setupWizard.png"))
                }
            }
            win.orderOut(nil)
            model.showSetupWizard = false
        }

        for page in AppPage.allCases {
            model.selectedPage = page
            let host = NSHostingView(rootView: RootView(model: model, revision: 7))
            host.frame = NSRect(x: 0, y: 0, width: 1320, height: 880)
            host.appearance = NSAppearance(named: .darkAqua)
            let win = NSWindow(
                contentRect: host.frame,
                styleMask: [.titled, .closable, .resizable],
                backing: .buffered,
                defer: false
            )
            win.appearance = NSAppearance(named: .darkAqua)
            win.contentView = host
            win.setFrameOrigin(NSPoint(x: -4000, y: -4000))
            win.orderFront(nil)
            let settle = Date().addingTimeInterval(0.6)
            while Date() < settle {
                RunLoop.current.run(mode: .default, before: Date().addingTimeInterval(0.05))
            }
            host.layoutSubtreeIfNeeded()
            if let rep = host.bitmapImageRepForCachingDisplay(in: host.bounds) {
                host.cacheDisplay(in: host.bounds, to: rep)
                if let data = rep.representation(using: .png, properties: [:]) {
                    try? data.write(to: URL(fileURLWithPath: dir + "/\(page.rawValue).png"))
                }
            }
            win.orderOut(nil)
        }
        exit(0)
    }
}