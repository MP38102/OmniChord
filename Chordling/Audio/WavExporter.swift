import AVFoundation

enum WavExporter {
    /// Rendert eine Schleife offline als WAV-Datei. Es werden zwei Durchläufe berechnet und nur der
    /// zweite gespeichert, damit Hall und Delay vom Ende nahtlos in den Anfang übergehen.
    static func export(loop: SavedLoop, sampleRate: Double = 44100) throws -> URL {
        let core = SynthCore(sampleRate: Float(sampleRate), renderMetronome: false)
        core.load(layers: loop.layers, bpm: loop.bpm, bars: loop.bars)
        core.setMetronome(false)
        core.startPlaybackForExport()

        let loopSeconds = Double(loop.bars * 4) * 60 / loop.bpm
        let loopFrames = Int(loopSeconds * sampleRate)
        let block = 512

        let format = AVAudioFormat(standardFormatWithSampleRate: sampleRate, channels: 2)!
        let safeName = loop.name.replacingOccurrences(of: "/", with: "-")
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("\(safeName).wav")
        try? FileManager.default.removeItem(at: url)
        let settings: [String: Any] = [
            AVFormatIDKey: kAudioFormatLinearPCM,
            AVSampleRateKey: sampleRate,
            AVNumberOfChannelsKey: 2,
            AVLinearPCMBitDepthKey: 16,
            AVLinearPCMIsFloatKey: false,
            AVLinearPCMIsBigEndianKey: false,
        ]
        let file = try AVAudioFile(forWriting: url, settings: settings, commonFormat: .pcmFormatFloat32, interleaved: false)
        let buffer = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: AVAudioFrameCount(block))!

        for pass in 0..<2 {
            var done = 0
            while done < loopFrames {
                let n = min(block, loopFrames - done)
                core.render(frames: n, left: buffer.floatChannelData![0], right: buffer.floatChannelData![1])
                if pass == 1 {
                    buffer.frameLength = AVAudioFrameCount(n)
                    try file.write(from: buffer)
                }
                done += n
            }
        }
        return url
    }
}
