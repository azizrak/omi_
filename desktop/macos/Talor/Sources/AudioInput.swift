import AVFoundation
import Foundation
import TalorAudio

struct AudioPackets {
    private var sequence: UInt16?
    private var fragment: UInt8 = 0
    private var frame = Data()

    mutating func append(_ data: Data) -> Data? {
        let bytes = [UInt8](data)
        guard bytes.count > 3 else { self = AudioPackets(); return nil }
        let id = UInt16(bytes[0]) | UInt16(bytes[1]) << 8
        let index = bytes[2]
        let consecutive = sequence.map { $0 &+ 1 == id } ?? false
        sequence = id
        if index == 0 {
            let complete = consecutive && !frame.isEmpty ? frame : nil
            fragment = 0
            frame = Data(bytes.dropFirst(3))
            return complete
        }
        guard consecutive, !frame.isEmpty, index == fragment &+ 1,
              frame.count + bytes.count - 3 <= 1275 else { frame.removeAll(); return nil }
        fragment = index
        frame.append(contentsOf: bytes.dropFirst(3))
        return nil
    }
}

final class OpusInput {
    private let decoder = talor_decoder_open()
    private var packets = AudioPackets()
    func accept(_ data: Data) -> [Float]? {
        guard let packet = packets.append(data), let decoder else { return nil }
        var samples = [Float](repeating: 0, count: 1920)
        let count = packet.withUnsafeBytes {
            talor_decode(decoder, $0.bindMemory(to: UInt8.self).baseAddress, Int32(packet.count), &samples, 1920)
        }
        return count > 0 ? Array(samples.prefix(Int(count))) : nil
    }
    deinit { if let decoder { talor_decoder_close(decoder) } }
}

final class Microphone {
    private let engine = AVAudioEngine()
    private var tapped = false
    func start(receive: @escaping ([Float]) -> Void) throws {
        let node = engine.inputNode
        let input = node.outputFormat(forBus: 0)
        guard input.sampleRate > 0, input.channelCount > 0,
              let output = AVAudioFormat(commonFormat: .pcmFormatFloat32, sampleRate: 16000, channels: 1, interleaved: false),
              let converter = AVAudioConverter(from: input, to: output) else {
            throw NSError(domain: "Talor", code: 1, userInfo: [NSLocalizedDescriptionKey: "The Mac microphone is unavailable."])
        }
        node.installTap(onBus: 0, bufferSize: 1024, format: input) { buffer, _ in
            let size = AVAudioFrameCount(ceil(Double(buffer.frameLength) * 16000 / input.sampleRate) + 32)
            guard let pcm = AVAudioPCMBuffer(pcmFormat: output, frameCapacity: size) else { return }
            var sent = false
            var error: NSError?
            converter.convert(to: pcm, error: &error) { _, status in
                if sent { status.pointee = .noDataNow; return nil }
                sent = true
                status.pointee = .haveData
                return buffer
            }
            if error == nil, let floats = pcm.floatChannelData, pcm.frameLength > 0 {
                receive(Array(UnsafeBufferPointer(start: floats[0], count: Int(pcm.frameLength))))
            }
        }
        tapped = true
        do { try engine.start() } catch { stop(); throw error }
    }
    func stop() {
        if tapped { engine.inputNode.removeTap(onBus: 0); tapped = false }
        engine.stop()
    }
}
