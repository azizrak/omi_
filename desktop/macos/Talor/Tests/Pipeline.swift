import Foundation

@main
struct PipelineTest {
    static func main() throws {
        var assembly = AudioPackets()
        precondition(assembly.append(Data([255, 255, 0, 42])) == nil)
        precondition(assembly.append(Data([0, 0, 1, 99])) == nil)
        precondition(assembly.append(Data([1, 0, 0, 7])) == Data([42, 99]))
        precondition(assembly.append(Data([3, 0, 1, 3])) == nil)
        precondition(assembly.append(Data([4, 0, 0, 8])) == nil)
        var quiet = Utterances()
        for _ in 0..<600 { precondition(quiet.append(Array(repeating: 0, count: 320)) == nil) }
        precondition(quiet.finish() == nil)
        let body = "We approved the pendant prototype. The prototype needs radio testing. Radio testing starts on Monday. I had coffee."
        let short = Summary.make(body)
        precondition(!short.isEmpty && short.count < body.count && short.contains("prototype"))
        precondition(Summary.make("") == "")
        let ready = DispatchSemaphore(value: 0), finished = DispatchSemaphore(value: 0)
        let engine = Recognizer(modelURL: URL(fileURLWithPath: CommandLine.arguments[1]), language: "en")
        var transcript = ""
        engine.onText = { transcript += $0 + " " }
        engine.onError = { fatalError($0) }
        engine.prepare { precondition($0); ready.signal() }
        precondition(ready.wait(timeout: .now() + 60) == .success)
        let input = OpusInput()
        let bytes = [UInt8](try Data(contentsOf: URL(fileURLWithPath: CommandLine.arguments[2])))
        var cursor = 0, decoded = 0
        var sequence: UInt16 = 65400
        func send(_ payload: ArraySlice<UInt8>, _ index: UInt8) {
            var packet = Data([UInt8(truncatingIfNeeded: sequence), UInt8(sequence >> 8), index])
            packet.append(contentsOf: payload)
            sequence &+= 1
            if let samples = input.accept(packet) {
                precondition(samples.count == 320)
                decoded += 1
                engine.append(samples)
            }
        }
        while cursor < bytes.count {
            let length = Int(bytes[cursor]) | Int(bytes[cursor + 1]) << 8
            cursor += 2
            var index: UInt8 = 0
            let end = cursor + length
            while cursor < end {
                let next = min(end, cursor + 45)
                send(bytes[cursor..<next], index)
                cursor = next
                index += 1
            }
        }
        send([0][...], 0)
        engine.finish { finished.signal() }
        precondition(finished.wait(timeout: .now() + 120) == .success)
        print("Decoded \(decoded) frames. Transcript: \(transcript)")
        print("Summary: \(Summary.make(transcript))")
        let lower = transcript.lowercased()
        precondition(decoded > 400 && lower.contains("country") && lower.contains("americans"))
        let helper = URL(fileURLWithPath: CommandLine.arguments[3])
        let model = URL(fileURLWithPath: CommandLine.arguments[4])
        let recap = LocalSummary.generate(transcript, helper: helper, model: model)
        precondition(!recap.usedExtract && !recap.text.isEmpty && recap.text.lowercased().contains("country"))
        print("Generated summary: \(recap.text)")
        let decisions = "We approved the silver pendant prototype. The gold prototype is postponed. Lena will test the antenna on Friday."
        let result = LocalSummary.generate(decisions, helper: helper, model: model)
        let report = result.text.lowercased()
        precondition(!result.usedExtract && report.contains("silver") && report.contains("friday"))
        precondition(LocalSummary.generate(body, helper: nil, model: nil).usedExtract)
        print("Pipeline passed.")
    }
}
