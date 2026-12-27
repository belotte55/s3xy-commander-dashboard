import AVFoundation
import UIKit
import DashCore

/// Sons courts fabriqués par l'app. Ils baissent la musique de l'iPhone sans la couper.
@MainActor
final class AlertPlayer {
    private var player: AVAudioPlayer?

    func play(_ sound: AlertSound) {
        let session = AVAudioSession.sharedInstance()
        try? session.setCategory(.playback, options: [.mixWithOthers, .duckOthers])
        try? session.setActive(true)
        player = try? AVAudioPlayer(data: Self.wav(sound))
        player?.play()
        Task {
            try? await Task.sleep(for: .seconds(1.2))
            if player?.isPlaying != true { try? session.setActive(false, options: .notifyOthersOnDeactivation) }
        }
    }

    func vibrate(critical: Bool) {
        UINotificationFeedbackGenerator().notificationOccurred(critical ? .error : .warning)
    }

    private static func wav(_ sound: AlertSound) -> Data {
        let notes: [(hz: Double, seconds: Double)]
        switch sound {
        case .soft: notes = [(660, 0.18), (880, 0.32)]
        case .sharp: notes = [(1320, 0.1), (0, 0.06), (1320, 0.1), (0, 0.06), (1320, 0.14)]
        case .low: notes = [(330, 0.28), (247, 0.4)]
        }
        let rate = 44_100.0
        var samples: [Int16] = []
        for note in notes {
            let count = Int(note.seconds * rate)
            for i in 0..<count {
                let t = Double(i) / rate
                // Attaque et fin adoucies, pour éviter les claquements.
                let envelope = min(1, t / 0.01, (note.seconds - t) / 0.06)
                samples.append(Int16(note.hz == 0 ? 0 : sin(2 * .pi * note.hz * t) * envelope * 18_000))
            }
        }
        var data = Data()
        func add<T: FixedWidthInteger>(_ v: T) { withUnsafeBytes(of: v.littleEndian) { data.append(contentsOf: $0) } }
        let bytes = UInt32(samples.count * 2)
        data.append(Data("RIFF".utf8)); add(36 + bytes); data.append(Data("WAVEfmt ".utf8))
        add(UInt32(16)); add(UInt16(1)); add(UInt16(1)); add(UInt32(rate)); add(UInt32(rate * 2)); add(UInt16(2)); add(UInt16(16))
        data.append(Data("data".utf8)); add(bytes)
        samples.forEach { add($0) }
        return data
    }
}
