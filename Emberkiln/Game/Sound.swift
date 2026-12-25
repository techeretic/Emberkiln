import AVFoundation
import UIKit

/// Every sound is made in code when the app starts: there are no audio files.
final class Sound {
    static let shared = Sound()

    enum Effect: Hashable {
        case paddle, wall, steel, brick(Int), power, launch, lose, bomb, clear, over
    }

    private let engine = AVAudioEngine()
    private let format = AVAudioFormat(standardFormatWithSampleRate: 44_100, channels: 1)!
    private var players: [AVAudioPlayerNode] = []
    private var next = 0
    private var buffers: [Effect: AVAudioPCMBuffer] = [:]
    private var prepared = false

    /// One part of a sound: a tone that slides from one pitch to another, with some noise mixed in.
    private struct Part {
        var from: Double
        var to: Double
        var seconds: Double
        var noise = 0.0
    }

    func prepare() {
        guard !prepared else { return }
        prepared = true
        // Ambient: obeys the silent switch and plays over the user's own music.
        try? AVAudioSession.sharedInstance().setCategory(.ambient, options: [.mixWithOthers])
        for _ in 0..<8 {
            let player = AVAudioPlayerNode()
            engine.attach(player)
            engine.connect(player, to: engine.mainMixerNode, format: format)
            players.append(player)
        }
        engine.mainMixerNode.outputVolume = 0.55

        let scale = [0, 2, 4, 7, 9]
        buffers[.paddle] = make([Part(from: 196, to: 180, seconds: 0.07)])
        buffers[.wall] = make([Part(from: 330, to: 330, seconds: 0.04)], gain: 0.5)
        buffers[.steel] = make([Part(from: 1500, to: 1250, seconds: 0.06)], gain: 0.5)
        for step in 0..<12 {
            let pitch = 440 * pow(2, Double(scale[step % 5] + 12 * (step / 5)) / 12)
            buffers[.brick(step)] = make([Part(from: pitch, to: pitch, seconds: 0.09)])
        }
        buffers[.power] = make([Part(from: 523, to: 784, seconds: 0.08), Part(from: 784, to: 1046, seconds: 0.14)])
        buffers[.launch] = make([Part(from: 300, to: 620, seconds: 0.11)])
        buffers[.lose] = make([Part(from: 420, to: 105, seconds: 0.5)])
        buffers[.bomb] = make([Part(from: 170, to: 45, seconds: 0.38, noise: 0.8)], gain: 1.2)
        buffers[.clear] = make([523, 659, 784, 1046].map { Part(from: $0, to: $0, seconds: 0.11) })
        buffers[.over] = make([392, 330, 262, 196].map { Part(from: $0, to: $0, seconds: 0.17) })
    }

    func play(_ effect: Effect) {
        guard Settings.sound, prepared else { return }
        var key = effect
        if case .brick(let step) = effect { key = .brick(min(max(step, 0), 11)) }
        guard let buffer = buffers[key] else { return }
        if !engine.isRunning {
            do { try engine.start() } catch { return }
        }
        let player = players[next]
        next = (next + 1) % players.count
        player.scheduleBuffer(buffer, at: nil, options: .interrupts)
        if !player.isPlaying { player.play() }
    }

    private func make(_ parts: [Part], gain: Double = 1) -> AVAudioPCMBuffer? {
        let rate = format.sampleRate
        let total = parts.reduce(0) { $0 + Int($1.seconds * rate) }
        guard let buffer = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: AVAudioFrameCount(total)),
              let out = buffer.floatChannelData?[0] else { return nil }
        buffer.frameLength = AVAudioFrameCount(total)
        var index = 0
        var phase = 0.0
        for part in parts {
            let count = Int(part.seconds * rate)
            for i in 0..<count {
                let t = Double(i) / Double(count)
                phase += 2 * .pi * (part.from + (part.to - part.from) * t) / rate
                let attack = min(1, Double(i) / (0.003 * rate))
                let envelope = attack * pow(1 - t, 1.6)
                let tone = sin(phase) + 0.35 * sin(2 * phase) + 0.12 * sin(3 * phase)
                let sample = tone * (1 - part.noise) + Double.random(in: -1...1) * part.noise
                out[index] = Float(sample * envelope * 0.32 * gain)
                index += 1
            }
        }
        return buffer
    }
}

enum Haptics {
    private static let light = UIImpactFeedbackGenerator(style: .light)
    private static let rigid = UIImpactFeedbackGenerator(style: .rigid)
    private static let heavy = UIImpactFeedbackGenerator(style: .heavy)
    private static let notice = UINotificationFeedbackGenerator()

    static func tap() { if Settings.haptics { light.impactOccurred(intensity: 0.6) } }
    static func knock() { if Settings.haptics { rigid.impactOccurred() } }
    static func thud() { if Settings.haptics { heavy.impactOccurred() } }
    static func success() { if Settings.haptics { notice.notificationOccurred(.success) } }
    static func failure() { if Settings.haptics { notice.notificationOccurred(.error) } }
}
