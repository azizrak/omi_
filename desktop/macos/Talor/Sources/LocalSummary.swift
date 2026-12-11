import Foundation

enum LocalSummary {
    struct Result { let text: String; let usedExtract: Bool }

    // Run off the UI thread. The helper owns the model memory only while it generates a summary.
    static func generate(_ transcript: String, helper: URL?, model: URL?) -> Result {
        guard !transcript.isEmpty else { return Result(text: "", usedExtract: false) }
        if let helper, let model {
            let process = Process()
            let input = Pipe(), output = Pipe()
            process.executableURL = helper
            process.arguments = [model.path]
            process.standardInput = input
            process.standardOutput = output
            process.standardError = FileHandle.nullDevice
            do {
                try process.run()
                try input.fileHandleForWriting.write(contentsOf: Data(transcript.utf8))
                try input.fileHandleForWriting.close()
                let data = output.fileHandleForReading.readDataToEndOfFile()
                process.waitUntilExit()
                if process.terminationStatus == 0,
                   let generated = String(data: data, encoding: .utf8)?.trimmingCharacters(in: .whitespacesAndNewlines),
                   !generated.isEmpty { return Result(text: generated, usedExtract: false) }
            } catch {
                try? input.fileHandleForWriting.close()
                if process.isRunning { process.terminate() }
            }
        }
        return Result(text: Summary.make(transcript), usedExtract: true)
    }
}
