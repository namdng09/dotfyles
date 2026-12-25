// Stub CHỈ cho harness test engine (không thuộc XKey).
import Foundation

final class DebugLogger {
    static let shared = DebugLogger()
    func log(_ message: @autoclosure () -> String, source: String = "") {}
}

final class AppBehaviorDetector {
    static let shared = AppBehaviorDetector()
    func isInBrowserAddressBar() -> Bool { false }
}

extension Notification.Name {
    static let xkeySettingsDidChange = Notification.Name("XKey.settingsDidChange")
}
