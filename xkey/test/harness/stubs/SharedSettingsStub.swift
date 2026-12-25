// Stub CHỈ cho harness test engine (không thuộc XKey). Thay SharedSettings thật (kéo theo UI, iCloud…).
import Foundation

struct StubPreferences {
    var modernStyle = false
    var spellCheckEnabled = false
}

final class SharedSettings {
    static let shared = SharedSettings()
    var modernStyle = false
    var spellCheckEnabled = false
    var restoreIfWrongSpelling = false
    var instantRestoreOnWrongSpelling = false
    func isWordInUserDictionary(_ word: String) -> Bool { false }
    func getSmartSwitchData() -> Data? { nil }
    func updateSmartSwitchLanguage(bundleIdentifier: String, language: Int) -> Data? { nil }
    func loadPreferences() -> StubPreferences { StubPreferences() }
}
