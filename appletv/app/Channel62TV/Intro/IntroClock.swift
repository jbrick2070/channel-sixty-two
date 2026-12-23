import AVFoundation
import QuartzCore

/// The one clock of the intro: the song. Everything on screen asks it what time it is.
@MainActor
final class IntroClock {
    private let engine = AVAudioEngine()
    private let node = AVAudioPlayerNode()
    private var startedAt = 0.0        // where in the show the music began
    private var hostStart: Double?     // used when there is no sound output at all
    private var last = 0.0
    private(set) var usesMusic = false

    func start(music: AVAudioPCMBuffer?, at time: Double, muted: Bool) {
        startedAt = time
        last = time
        let session = AVAudioSession.sharedInstance()
        try? session.setCategory(.ambient)
        try? session.setActive(true)
        if let music, let rest = Self.part(of: music, from: time) {
            engine.attach(node)
            engine.connect(node, to: engine.mainMixerNode, format: rest.format)
            // Silent when the viewer's own music is playing. The clock runs all the same.
            engine.mainMixerNode.outputVolume = muted || session.secondaryAudioShouldBeSilencedHint ? 0 : 0.8
            engine.prepare()
            if (try? engine.start()) != nil {
                node.scheduleBuffer(rest, at: nil)
                node.play()
                usesMusic = true
            }
        }
        hostStart = CACurrentMediaTime()
    }

    // intro:begin clock
    /// Seconds into the show, taken from the music that is being heard right now.
    var now: Double {
        guard let hostStart else { return startedAt }
        let host = CACurrentMediaTime()
        var time = startedAt + host - hostStart
        if usesMusic, let render = node.lastRenderTime, render.isHostTimeValid, let heard = node.playerTime(forNodeTime: render) {
            let age = host - AVAudioTime.seconds(forHostTime: render.hostTime)
            time = startedAt + Double(heard.sampleTime) / heard.sampleRate + age - AVAudioSession.sharedInstance().outputLatency
        }
        last = max(last, time)
        return last
    }
    // intro:end

    func stop() {
        node.stop()
        engine.stop()
    }

    private static func part(of whole: AVAudioPCMBuffer, from time: Double) -> AVAudioPCMBuffer? {
        let skip = AVAudioFrameCount(max(0, time) * whole.format.sampleRate)
        guard skip > 0 else { return whole }
        guard skip < whole.frameLength, let part = AVAudioPCMBuffer(pcmFormat: whole.format, frameCapacity: whole.frameLength - skip) else { return nil }
        part.frameLength = whole.frameLength - skip
        for channel in 0..<Int(whole.format.channelCount) {
            part.floatChannelData![channel].update(from: whole.floatChannelData![channel] + Int(skip), count: Int(part.frameLength))
        }
        return part
    }
}
