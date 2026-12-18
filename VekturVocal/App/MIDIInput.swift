// Vektur Vocal - CoreMIDI input for the standalone app
// Dream Music Temple
import CoreMIDI
import Foundation

/// Listens to every MIDI source on the system and forwards channel voice messages.
final class MIDIInput {
    private var client = MIDIClientRef()
    private var port = MIDIPortRef()
    private let handler: (UInt8, UInt8, UInt8) -> Void

    init(handler: @escaping (UInt8, UInt8, UInt8) -> Void) {
        self.handler = handler
        MIDIClientCreateWithBlock("Vektur Vocal" as CFString, &client) { [weak self] notification in
            if notification.pointee.messageID == .msgSetupChanged { self?.connectAll() }
        }
        MIDIInputPortCreateWithProtocol(client, "Vektur Vocal In" as CFString, ._1_0, &port) { [weak self] eventList, _ in
            self?.receive(eventList)
        }
        connectAll()
    }

    deinit {
        if port != 0 { MIDIPortDispose(port) }
        if client != 0 { MIDIClientDispose(client) }
    }

    /// True when a MIDI controller or another app is offering MIDI. The built-in network session (always
    /// present on iOS, used by no one until it is set up) does not count.
    static func hasExternalSources() -> Bool {
        for index in 0..<MIDIGetNumberOfSources() {
            let source = MIDIGetSource(index)
            var offline: Int32 = 0
            if MIDIObjectGetIntegerProperty(source, kMIDIPropertyOffline, &offline) == noErr, offline != 0 { continue }
            var entity = MIDIEntityRef(), device = MIDIDeviceRef()
            if MIDIEndpointGetEntity(source, &entity) == noErr, MIDIEntityGetDevice(entity, &device) == noErr {
                var owner: Unmanaged<CFString>?
                if MIDIObjectGetStringProperty(device, kMIDIPropertyDriverOwner, &owner) == noErr,
                   let name = owner?.takeRetainedValue() as String?, name == "com.apple.AppleMIDIRTPDriver" { continue }
            }
            return true
        }
        return false
    }

    private func connectAll() {
        for index in 0..<MIDIGetNumberOfSources() {
            MIDIPortConnectSource(port, MIDIGetSource(index), nil)   // connecting twice is harmless
        }
    }

    private func receive(_ list: UnsafePointer<MIDIEventList>) {
        guard let wordsOffset = MemoryLayout<MIDIEventPacket>.offset(of: \MIDIEventPacket.words) else { return }
        for packet in list.unsafeSequence() {
            let count = Int(packet.pointee.wordCount)
            let words = UnsafeRawPointer(packet).advanced(by: wordsOffset).assumingMemoryBound(to: UInt32.self)
            for i in 0..<count {
                let word = words[i]
                // Universal MIDI Packet type 2: MIDI 1.0 channel voice message
                guard (word >> 28) & 0xF == 0x2 else { continue }
                handler(UInt8((word >> 16) & 0xFF), UInt8((word >> 8) & 0x7F), UInt8(word & 0x7F))
            }
        }
    }
}
