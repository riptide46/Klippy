import AppKit

final class AppDelegate: NSObject, NSApplicationDelegate {
    private var statusBarController: StatusBarController?
    private var clipboardMonitor: ClipboardMonitor?

    func applicationDidFinishLaunching(_ notification: Notification) {
        let monitor = ClipboardMonitor(maxItems: 5)
        let controller = StatusBarController(monitor: monitor)
        self.clipboardMonitor = monitor
        self.statusBarController = controller
        monitor.start()
    }

    func applicationWillTerminate(_ notification: Notification) {
        clipboardMonitor?.stop()
    }
}
