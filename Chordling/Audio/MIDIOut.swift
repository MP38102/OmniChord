import CoreMIDI
import Foundation

/// Schickt alle gespielten Noten als MIDI raus: als virtuelle Quelle für andere Apps
/// und direkt an alle angeschlossenen Ziele (z.B. Computer per USB).
final class MIDIOut {
    private var client = MIDIClientRef()
    private var source = MIDIEndpointRef()
    private var port = MIDIPortRef()
    private var timer: DispatchSourceTimer?
    private let core: SynthCore
    var enabled = true
    var channel: UInt8 = 0

    init(core: SynthCore) {
        self.core = core
        MIDIClientCreateWithBlock("Chordling" as CFString, &client) { _ in }
        MIDISourceCreateWithProtocol(client, "Chordling" as CFString, ._1_0, &source)
        MIDIOutputPortCreate(client, "Chordling Out" as CFString, &port)

        // Alle 2 ms die gesammelten Noten verschicken.
        let t = DispatchSource.makeTimerSource(queue: DispatchQueue(label: "chordling.midi", qos: .userInteractive))
        t.schedule(deadline: .now(), repeating: .milliseconds(2))
        t.setEventHandler { [weak self] in self?.flush() }
        t.resume()
        timer = t
    }

    deinit {
        timer?.cancel()
        MIDIClientDispose(client)
    }

    private func flush() {
        let messages = core.drainMIDI()
        guard enabled, !messages.isEmpty else { return }
        for m in messages {
            let status: UInt8 = (m.on ? 0x90 : 0x80) | (channel & 0x0F)
            let word = MIDI1UPChannelVoiceMessage(0, status >> 4, status & 0x0F, m.note, m.velocity)
            var list = MIDIEventList()
            let packet = MIDIEventListInit(&list, ._1_0)
            _ = withUnsafePointer(to: word) { ptr in
                MIDIEventListAdd(&list, MemoryLayout<MIDIEventList>.size, packet, 0, 1, ptr)
            }
            MIDIReceivedEventList(source, &list)
            for i in 0..<MIDIGetNumberOfDestinations() {
                MIDISendEventList(port, MIDIGetDestination(i), &list)
            }
        }
    }
}
