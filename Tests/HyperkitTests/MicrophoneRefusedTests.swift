import AVFoundation
import Speech
import Testing
@testable import Hyperkit

/// AVFAudio raises, rather than throws, for a microphone it will not open as
/// asked, and that ended the app. Both ways it does so are here on a node
/// that needs no microphone.
struct MicrophoneRefusedTests {
    private func pump(from format: AVAudioFormat) throws -> AudioPump {
        let (_, feed) = AsyncStream<AnalyzerInput>.makeStream()
        return try AudioPump(from: format, to: format, feed: feed, onLevel: { _ in })
    }

    @Test func aTapInAFormatTheDeviceDoesNotHaveIsAnErrorNotACrash() throws {
        let engine = AVAudioEngine()
        let node = engine.mainMixerNode
        let format = node.outputFormat(forBus: 0)
        let pump = try pump(from: format)
        try pump.install(on: node, format: format)
        // A second tap on the bus is what it raises for on every device.
        #expect(throws: (any Error).self) { try pump.install(on: node, format: format) }
        node.removeTap(onBus: 0)
        // And the node is still good for one.
        try pump.install(on: node, format: format)
        node.removeTap(onBus: 0)
    }

    @Test func whatIsThrownInsideIsThrownAsItWas() {
        struct Own: Error {}
        #expect(throws: Own.self) { try raising { throw Own() } }
        #expect(throws: Never.self) { try raising {} }
    }
}
