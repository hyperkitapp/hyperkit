import Foundation

extension ShellScreen {
    /// Speech to text for the page (protocol: "Dictation"), where the app
    /// can use the microphone.
    var dictation: ShellDictation? { `extension`(ShellDictation.self) }

    /// Stops a dictation this screen's page started, keeping what it heard.
    public func endDictation() {
        guard let dictation else { return }
        Task { await dictation.stop(reason: "hidden") }
    }
}
