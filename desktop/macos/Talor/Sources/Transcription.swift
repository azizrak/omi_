import Foundation
import NaturalLanguage
import TalorAudio

/// Audio arrives in 16 kHz mono. Split on a short pause, with a bounded delay during continuous speech.
struct Utterances {
    private var samples: [Float] = []
    private var preroll: [Float] = []
    private var quiet = 0
    private var voiced = 0

    mutating func append(_ block: [Float]) -> [Float]? {
        guard !block.isEmpty else { return nil }
        let power = block.reduce(Float(0)) { $0 + $1 * $1 } / Float(block.count)
        let speaking = power > 0.000009
        if samples.isEmpty && !speaking {
            preroll = Array((preroll + block).suffix(3200))
            return nil
        }
        if samples.isEmpty { samples = preroll; preroll.removeAll(keepingCapacity: true) }
        samples += block
        if speaking { voiced += block.count; quiet = 0 } else { quiet += block.count }
        if quiet >= 9600 || samples.count >= 96000 { return finish() }
        return nil
    }

    mutating func finish() -> [Float]? {
        defer { self = Utterances() }
        return voiced >= 2400 ? samples : nil
    }
}

final class Recognizer {
    private let queue = DispatchQueue(label: "talor.recognition", qos: .userInitiated)
    private var model: UnsafeMutableRawPointer?
    private var chunks = Utterances()
    private let modelURL: URL
    private let language: String
    var onText: ((String) -> Void)?
    var onError: ((String) -> Void)?

    init(modelURL: URL, language: String) {
        self.modelURL = modelURL
        self.language = language
    }

    func prepare(_ completion: @escaping (Bool) -> Void) {
        queue.async {
            self.model = talor_model_open(self.modelURL.path)
            completion(self.model != nil)
        }
    }

    func append(_ samples: [Float]) {
        queue.async {
            if let phrase = self.chunks.append(samples) { self.decode(phrase) }
        }
    }

    private func decode(_ samples: [Float]) {
        guard let model else { return }
        // Whisper needs at least a second of input for short utterances.
        let padded = samples + Array(repeating: 0, count: max(0, 17600 - samples.count))
        guard let raw = talor_transcribe(model, padded, Int32(padded.count), language) else {
            onError?("Transcription failed while processing this session.")
            return
        }
        defer { talor_free_text(raw) }
        let text = String(cString: raw).trimmingCharacters(in: .whitespacesAndNewlines)
        if !text.isEmpty { onText?(text) }
    }

    func finish(_ completion: @escaping () -> Void) {
        queue.async {
            if let last = self.chunks.finish() { self.decode(last) }
            completion()
        }
    }
    deinit { if let model { talor_model_close(model) } }
}

// Select representative, distinct sentences and preserve their original order.
enum Summary {
    static func make(_ transcript: String) -> String {
        let tokenizer = NLTokenizer(unit: .sentence)
        tokenizer.string = transcript
        let sentences = tokenizer.tokens(for: transcript.startIndex..<transcript.endIndex)
            .map { String(transcript[$0]).trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty }
        guard sentences.count > 1 else { return sentences.first ?? "" }
        let stop = Set("the a an and or to for from of in at on with it is are was were that this those these so we i you he she they be as by but have has had do just then".split(separator: " ").map(String.init))
        let words = sentences.map { sentence -> Set<String> in
            let tokenizer = NLTokenizer(unit: .word)
            tokenizer.string = sentence
            return Set(tokenizer.tokens(for: sentence.startIndex..<sentence.endIndex).map { sentence[$0].lowercased() }).subtracting(stop)
        }
        var frequency: [String: Int] = [:]
        for sentence in words { for word in sentence { frequency[word, default: 0] += 1 } }
        var selected: [Int] = []
        var used = Set<String>()
        for _ in 0..<min(3, (sentences.count + 2) / 3) {
            let remaining = sentences.indices.filter { !selected.contains($0) && !words[$0].isSubset(of: used) }
            let score: (Int) -> Double = { i in
                let value = words[i].subtracting(used).reduce(0.0) { $0 + log1p(Double(frequency[$1] ?? 0)) }
                return value / sqrt(Double(max(6, words[i].count)))
            }
            guard let best = remaining.max(by: { score($0) < score($1) }) else { break }
            selected.append(best)
            used.formUnion(words[best])
        }
        return selected.isEmpty ? sentences[0] : selected.sorted().map { sentences[$0] }.joined(separator: "\n\n")
    }
}
