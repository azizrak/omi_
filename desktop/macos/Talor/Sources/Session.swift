import AVFoundation
import Combine
import Foundation

enum Source: String, CaseIterable { case pendant = "Pendant", mac = "Mac microphone" }
enum Phase { case idle, starting, recording, finishing }
struct SessionText: Codable { var transcript = ""; var summary = "" }

final class Session: ObservableObject {
    @Published var source = Source.pendant
    @Published private(set) var phase = Phase.idle
    @Published private(set) var status = "Ready"
    @Published private(set) var text = SessionText()
    @Published private(set) var muted = false
    @Published private(set) var devices: [(UUID, String)] = []
    private var id = UUID()
    private var recognizer: Recognizer?
    private var pendant: Pendant?
    private var mic: Microphone?
    private var recorded = false
    var whenFinished: (() -> Void)?
    private let file: URL

    init() {
        file = Foundation.FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("Talor/session.json")
        if let data = try? Data(contentsOf: file), let last = try? JSONDecoder().decode(SessionText.self, from: data) {
            text = last
        }
    }

    private func save() {
        do {
            try Foundation.FileManager.default.createDirectory(at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
            try JSONEncoder().encode(text).write(to: file, options: .atomic)
        } catch { status = "Couldn’t save this session on the Mac." }
    }

    func start() {
        guard phase == .idle else { return }
        let token = UUID()
        id = token
        recorded = false
        guard let url = Bundle.main.url(forResource: "ggml-tiny.en", withExtension: "bin") else {
            status = "The bundled speech model is missing."; return
        }
        phase = .starting
        status = "Preparing transcription…"
        let recognizer = Recognizer(modelURL: url, language: "en")
        self.recognizer = recognizer
        recognizer.onText = { [weak self] phrase in
            DispatchQueue.main.async {
                guard let self, self.id == token else { return }
                self.text.transcript += (self.text.transcript.isEmpty ? "" : " ") + phrase
                self.save()
            }
        }
        recognizer.onError = { [weak self] error in
            DispatchQueue.main.async { if self?.id == token { self?.stop(reason: error) } }
        }
        recognizer.prepare { [weak self] ok in
            DispatchQueue.main.async {
                guard let self, self.phase == .starting, self.id == token else { return }
                guard ok else { self.stop(reason: "Couldn’t load the English speech model."); return }
                self.openInput(token, recognizer)
            }
        }
    }

    private func ready() {
        guard phase == .starting else { return }
        recorded = true
        text = SessionText()
        phase = .recording
        status = "Listening"
    }

    private func openInput(_ token: UUID, _ recognizer: Recognizer) {
        if source == .mac {
            status = "Requesting microphone access…"
            AVCaptureDevice.requestAccess(for: .audio) { [weak self] allowed in
                DispatchQueue.main.async {
                    guard let self, self.id == token, self.phase == .starting else { return }
                    guard allowed else { self.stop(reason: "Allow Talor in System Settings → Privacy & Security → Microphone."); return }
                    let mic = Microphone()
                    do {
                        try mic.start(receive: recognizer.append)
                        self.mic = mic
                        self.ready()
                    } catch { self.stop(reason: error.localizedDescription) }
                }
            }
        } else {
            status = "Looking for your pendant…"
            let device = Pendant()
            pendant = device
            device.onStatus = { [weak self] in self?.status = $0 }
            device.onDevices = { [weak self] in self?.devices = $0 }
            device.onMuted = { [weak self] in self?.muted = $0 }
            device.onReady = { [weak self] in self?.ready() }
            device.onSamples = recognizer.append
            device.onError = { [weak self] in self?.stop(reason: $0) }
            device.start()
        }
    }

    func unmute() { pendant?.unmute() }

    func connect(_ device: UUID) { pendant?.select(device) }

    func stop(reason: String? = nil) {
        guard phase == .recording || phase == .starting else { return }
        phase = .finishing
        status = "Finishing…"
        pendant?.stop(); pendant = nil
        mic?.stop(); mic = nil
        devices = []
        muted = false
        let token = id
        recognizer?.finish { [weak self] in
            DispatchQueue.main.async {
                guard let self, self.id == token else { return }
                self.recognizer = nil
                let transcript = self.text.transcript
                let shouldSummarize = self.recorded
                if shouldSummarize && !transcript.isEmpty { self.status = "Writing summary…" }
                DispatchQueue.global(qos: .userInitiated).async {
                    let result = shouldSummarize ? LocalSummary.generate(transcript,
                        helper: Bundle.main.url(forAuxiliaryExecutable: "TalorSummary"),
                        model: Bundle.main.url(forResource: "summary", withExtension: "gguf")) : nil
                    DispatchQueue.main.async {
                        guard self.id == token else { return }
                        self.phase = .idle
                        self.status = reason ?? (shouldSummarize && transcript.isEmpty ? "No speech detected." : "Ready")
                        if let result {
                            self.text.summary = result.text
                            if result.usedExtract && reason == nil { self.status = "Key sentences · summary model unavailable" }
                            self.save()
                        }
                        self.whenFinished?()
                        self.whenFinished = nil
                    }
                }
            }
        }
    }
}
