@preconcurrency import AVFAudio
import Foundation

@MainActor
public final class AVAudioEngineRecorder: AudioRecordingService {
    public private(set) var isRecording = false

    public var permission: RecordingPermission {
        switch AVAudioApplication.shared.recordPermission {
        case .granted: .granted
        case .denied: .denied
        case .undetermined: .undetermined
        @unknown default: .undetermined
        }
    }

    private var engine: AVAudioEngine?
    private var rawFile: AVAudioFile?
    private var rawURL: URL?
    private var outputURL: URL?
    private var hasInputTap = false

    public init() {}

    public func requestPermission() async -> RecordingPermission {
        guard permission == .undetermined else { return permission }
        let granted = await AVAudioApplication.requestRecordPermission()
        return granted ? .granted : .denied
    }

    public func startRecording() throws {
        guard permission == .granted else { throw ServiceError.permissionDenied }
        cancelRecording()

        let session = AVAudioSession.sharedInstance()
        try session.setCategory(
            .playAndRecord,
            mode: .spokenAudio,
            options: [.defaultToSpeaker, .allowBluetoothHFP]
        )
        try session.setActive(true, options: .notifyOthersOnDeactivation)

        let rawURL = FileManager.default.temporaryDirectory
            .appendingPathComponent("accent-arcade-\(UUID().uuidString).caf")
        let outputURL = FileManager.default.temporaryDirectory
            .appendingPathComponent("accent-arcade-\(UUID().uuidString).wav")

        let engine = AVAudioEngine()
        let input = engine.inputNode
        let format = input.outputFormat(forBus: 0)
        guard format.sampleRate > 0, format.channelCount > 0 else {
            throw ServiceError.recordingFailed
        }

        self.engine = engine
        self.rawURL = rawURL
        self.outputURL = outputURL
        do {
            let file = try AVAudioFile(forWriting: rawURL, settings: format.settings)
            rawFile = file
            input.installTap(onBus: 0, bufferSize: 1_024, format: format) { buffer, _ in
                do {
                    try file.write(from: buffer)
                } catch {
                    // The stop path checks that the file contains audio and reports a neutral retry.
                }
            }
            hasInputTap = true
            engine.prepare()
            try engine.start()
            isRecording = true
        } catch {
            cancelRecording()
            throw error
        }
    }

    public func stopRecording() async throws -> URL {
        guard isRecording, let engine, let rawURL, let outputURL else {
            throw ServiceError.recordingFailed
        }

        if hasInputTap {
            engine.inputNode.removeTap(onBus: 0)
            hasInputTap = false
        }
        engine.stop()
        self.engine = nil
        rawFile = nil
        isRecording = false

        var completed = false
        defer {
            try? FileManager.default.removeItem(at: rawURL)
            if !completed { try? FileManager.default.removeItem(at: outputURL) }
            self.rawURL = nil
            self.outputURL = nil
            try? AVAudioSession.sharedInstance().setActive(
                false,
                options: .notifyOthersOnDeactivation
            )
        }

        try convertToScoringWAV(source: rawURL, destination: outputURL)
        let attributes = try FileManager.default.attributesOfItem(atPath: outputURL.path)
        guard let size = attributes[.size] as? NSNumber, size.intValue > 44 else {
            try? FileManager.default.removeItem(at: outputURL)
            throw ServiceError.recordingFailed
        }
        completed = true
        return outputURL
    }

    public func cancelRecording() {
        if let engine {
            if hasInputTap { engine.inputNode.removeTap(onBus: 0) }
            engine.stop()
        }
        engine = nil
        rawFile = nil
        hasInputTap = false
        isRecording = false

        if let rawURL { try? FileManager.default.removeItem(at: rawURL) }
        if let outputURL { try? FileManager.default.removeItem(at: outputURL) }
        rawURL = nil
        outputURL = nil
        try? AVAudioSession.sharedInstance().setActive(false, options: .notifyOthersOnDeactivation)
    }

    private func convertToScoringWAV(source: URL, destination: URL) throws {
        let inputFile = try AVAudioFile(forReading: source)
        guard let outputFormat = AVAudioFormat(
            commonFormat: .pcmFormatInt16,
            sampleRate: 16_000,
            channels: 1,
            interleaved: true
        ), let converter = AVAudioConverter(from: inputFile.processingFormat, to: outputFormat) else {
            throw ServiceError.recordingFailed
        }

        let outputFile = try AVAudioFile(
            forWriting: destination,
            settings: outputFormat.settings,
            commonFormat: .pcmFormatInt16,
            interleaved: true
        )
        let outputCapacity: AVAudioFrameCount = 4_096
        let state = AudioConversionState()

        while !state.reachedEnd {
            guard let outputBuffer = AVAudioPCMBuffer(
                pcmFormat: outputFormat,
                frameCapacity: outputCapacity
            ) else {
                throw ServiceError.recordingFailed
            }

            var conversionError: NSError?
            let status = converter.convert(to: outputBuffer, error: &conversionError) {
                requestedPackets, statusPointer in
                if state.reachedEnd {
                    statusPointer.pointee = .endOfStream
                    return nil
                }

                let ratio = inputFile.processingFormat.sampleRate / outputFormat.sampleRate
                let requestedFrames = max(1, AVAudioFrameCount(Double(requestedPackets) * ratio))
                guard let inputBuffer = AVAudioPCMBuffer(
                    pcmFormat: inputFile.processingFormat,
                    frameCapacity: requestedFrames
                ) else {
                    statusPointer.pointee = .noDataNow
                    return nil
                }

                do {
                    try inputFile.read(into: inputBuffer, frameCount: requestedFrames)
                    if inputBuffer.frameLength == 0 {
                        state.reachedEnd = true
                        statusPointer.pointee = .endOfStream
                        return nil
                    }
                    statusPointer.pointee = .haveData
                    return inputBuffer
                } catch {
                    state.inputFailure = error
                    state.reachedEnd = true
                    statusPointer.pointee = .endOfStream
                    return nil
                }
            }

            if let inputFailure = state.inputFailure { throw inputFailure }
            if let conversionError { throw conversionError }
            if outputBuffer.frameLength > 0 { try outputFile.write(from: outputBuffer) }

            switch status {
            case .endOfStream: state.reachedEnd = true
            case .error: throw ServiceError.recordingFailed
            case .haveData, .inputRanDry: break
            @unknown default: throw ServiceError.recordingFailed
            }
        }
    }
}

private final class AudioConversionState: @unchecked Sendable {
    private let lock = NSLock()
    private var storedReachedEnd = false
    private var storedInputFailure: Error?

    var reachedEnd: Bool {
        get { lock.withLock { storedReachedEnd } }
        set { lock.withLock { storedReachedEnd = newValue } }
    }

    var inputFailure: Error? {
        get { lock.withLock { storedInputFailure } }
        set { lock.withLock { storedInputFailure = newValue } }
    }
}
