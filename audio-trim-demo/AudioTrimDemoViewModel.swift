//
//  AudioTrimDemoViewModel.swift
//  audio-trim-demo
//
//  Created by Mikhail Kuzmenko on 17.10.2025.
//

import SwiftUI
import AVFoundation

@MainActor
final class AudioTrimDemoViewModel: NSObject, ObservableObject {
    
    @Published var isRecording = false
    @Published var isPlayingOriginal = false
    @Published var isPlayingTrimmed = false
    @Published var isTrimming = false
    @Published var originalInfoText = "–"
    @Published var trimmedInfoText = "–"
    
    var recorder: AVAudioRecorder?
    var player: AVAudioPlayer?
    var originalURL: URL?
    var trimmedURL: URL?
    
    @Published var originalProgress: Double = 0.0
    @Published var trimmedProgress: Double = 0.0
    private var playbackTimer: Timer?
    
    private let audioSession = AVAudioSession.sharedInstance()
    
    // MARK: - Recording
    
    func toggleRecording() async {
        if isRecording {
            await stopRecording()
        } else {
            startRecording()
        }
    }
    
    private func startRecording() {
        do {
            try audioSession.setCategory(.playAndRecord, mode: .default, options: [.defaultToSpeaker])
            try audioSession.setActive(true)
            
            let url = FileManager.default.temporaryDirectory.appendingPathComponent("original_audio.wav")
            let settings: [String: Any] = [
                AVFormatIDKey: Int(kAudioFormatLinearPCM),
                AVSampleRateKey: 44100,
                AVNumberOfChannelsKey: 1,
                AVLinearPCMBitDepthKey: 16,
                AVLinearPCMIsFloatKey: false,
                AVLinearPCMIsBigEndianKey: false
            ]
            recorder = try AVAudioRecorder(url: url, settings: settings)
            recorder?.record()
            originalURL = url
            isRecording = true
            originalInfoText = "Recording..."
        } catch {
            print("Recording failed:", error)
        }
    }
    
    private func stopRecording() async {
        recorder?.stop()
        isRecording = false
        recorder = nil
        await updateOriginalInfo()
    }
    
    // MARK: - Playback
    
    func togglePlayOriginal() {
        guard let url = originalURL else { return }
        if isPlayingOriginal {
            stopPlayback()
        } else {
            playAudio(url: url, isTrimmed: false)
        }
    }
    
    func togglePlayTrimmed() {
        guard let url = trimmedURL else { return }
        if isPlayingTrimmed {
            stopPlayback()
        } else {
            playAudio(url: url, isTrimmed: true)
        }
    }
    
    private func playAudio(url: URL, isTrimmed: Bool) {
        do {
            player = try AVAudioPlayer(contentsOf: url)
            player?.delegate = self
            player?.play()
            
            startPlaybackTimer(isTrimmed: isTrimmed)
            
            if isTrimmed {
                isPlayingTrimmed = true
            } else {
                isPlayingOriginal = true
            }
        } catch {
            print("Playback failed:", error)
        }
    }
    
    private func startPlaybackTimer(isTrimmed: Bool) {
        playbackTimer?.invalidate()
        playbackTimer = Timer.scheduledTimer(withTimeInterval: 0.05, repeats: true) { [weak self] _ in
            guard let self else { return }
            Task { @MainActor in
                if let player = self.player, player.isPlaying {
                    let progress = player.duration > 0 ? player.currentTime / player.duration : 0
                    if isTrimmed {
                        self.trimmedProgress = progress
                    } else {
                        self.originalProgress = progress
                    }
                } else {
                    if isTrimmed {
                        self.trimmedProgress = 0
                    } else {
                        self.originalProgress = 0
                    }
                    self.playbackTimer?.invalidate()
                }
            }
        }
    }
    
    private func stopPlayback() {
        player?.stop()
        player = nil
        isPlayingOriginal = false
        isPlayingTrimmed = false
        playbackTimer?.invalidate()
        playbackTimer = nil
        originalProgress = 0.0
        trimmedProgress = 0.0
    }
    
    func stopAll() async {
        if isRecording { await stopRecording() }
        stopPlayback()
    }
    
    // MARK: - Info
    
    private func updateOriginalInfo() async {
        guard let url = originalURL else { return }
        originalInfoText = await info(for: url)
    }
    
    private func updateTrimmedInfo() async {
        guard let url = trimmedURL else {
            trimmedInfoText = "No trimmed audio"
            return
        }
        trimmedInfoText = await info(for: url)
    }
    
    private func info(for url: URL) async -> String {
        let asset = AVURLAsset(url: url)
        guard let durationCMTime = try? await asset.load(.duration) else { return "-" }
        let duration = CMTimeGetSeconds(durationCMTime)
        let size = (try? FileManager.default.attributesOfItem(atPath: url.path)[.size] as? UInt64) ?? 0
        let sizeKB = Double(size) / 1024.0
        return String(format: "Duration: %.2fs\nSize: %.1f KB", duration, sizeKB)
    }
    
    // MARK: - Trim Silence
    
    func trimSilence(silenceThreshold: Float,
                     minSilenceDuration: Double,
                     paddingDuration: Double,
                     chunkDuration: Double) async {
        guard let inputURL = originalURL else { return }
        isTrimming = true
        trimmedInfoText = "Trimming..."
        
        if let trimmedURL = await removeSilenceWithPaddingChunked(from: inputURL,
                                                                  silenceThreshold: silenceThreshold,
                                                                  minSilenceDuration: minSilenceDuration,
                                                                  paddingDuration: paddingDuration,
                                                                  chunkDuration: chunkDuration) {
            self.trimmedURL = trimmedURL
            isTrimming = false
            await updateTrimmedInfo()
        }
    }
    
    func removeSilenceWithPaddingChunked(
        from inputURL: URL,
        silenceThreshold: Float = -45.0,      // in dB, anything quieter is considered silence
        minSilenceDuration: Double = 0.3,     // in seconds, minimum silence duration to remove
        paddingDuration: Double = 0.1,        // in seconds, added before/after non-silent chunks
        chunkDuration: Double = 1.0           // in seconds, how big each processing chunk is
    ) async -> URL? {
        
        // 1️⃣ Load the audio asset
        let asset = AVURLAsset(url: inputURL)
        
        // 2️⃣ Get the first audio track
        guard let track = try? await asset.loadTracks(withMediaType: .audio).first else { return nil }
        
        // 3️⃣ Sample rate (how many samples per second)
        let sampleRate = Double((try? await track.load(.naturalTimeScale)) ?? 44100)
        
        // 4️⃣ Determine number of channels
        guard let formatDescriptions = try? await track.load(.formatDescriptions),
              let asbdPtr = CMAudioFormatDescriptionGetStreamBasicDescription(formatDescriptions.first!)
        else { return nil }
        let numChannels = Int(asbdPtr.pointee.mChannelsPerFrame)
        
        // 5️⃣ Prepare output file URL
        let outputURL = FileManager.default.temporaryDirectory.appendingPathComponent("nosilence_chunked.wav")
        try? FileManager.default.removeItem(at: outputURL)
        
        // 6️⃣ Output format (16-bit PCM WAV)
        guard let outputFormat = AVAudioFormat(
            commonFormat: .pcmFormatInt16,
            sampleRate: sampleRate,
            channels: 1,
            interleaved: true
        ), let outputFile = try? AVAudioFile(forWriting: outputURL, settings: outputFormat.settings) else {
            return nil
        }
        
        // 7️⃣ Setup AVAssetReader to read audio as Float32
        let reader: AVAssetReader
        do { reader = try AVAssetReader(asset: asset) } catch { return nil }
        
        let readerSettings: [String: Any] = [
            AVFormatIDKey: kAudioFormatLinearPCM,
            AVLinearPCMIsFloatKey: true,
            AVLinearPCMBitDepthKey: 32,
            AVLinearPCMIsNonInterleaved: false
        ]
        
        let trackOutput = AVAssetReaderTrackOutput(track: track, outputSettings: readerSettings)
        reader.add(trackOutput)
        reader.startReading()
        
        // 8️⃣ Precompute thresholds and chunk sizes
        let silenceLinear = pow(10, silenceThreshold / 20)       // convert dB to linear amplitude
        let paddingSamples = Int(paddingDuration * sampleRate)
        let chunkSamples = Int(chunkDuration * sampleRate)
        let minSilenceSamples = Int(minSilenceDuration * sampleRate)
        
        // 9️⃣ Helper: write silence padding
        func writeSilence(frames: Int) {
            guard frames > 0, let buffer = AVAudioPCMBuffer(pcmFormat: outputFile.processingFormat,
                                                            frameCapacity: AVAudioFrameCount(frames)) else {
                return
            }
            buffer.frameLength = AVAudioFrameCount(frames)
            for channel in 0..<Int(buffer.format.channelCount) {
                let ptr = buffer.floatChannelData![channel]
                memset(ptr, 0, frames * MemoryLayout<Float>.size)
            }
            try? outputFile.write(from: buffer)
        }
        
        // 1️⃣0️⃣ Track consecutive silent samples
        var silentSamples: [Float] = []
        var nonSilentSamples: [Float] = []
            
        // 1️⃣1️⃣ Process each CMSampleBuffer
        while let sampleBuffer = trackOutput.copyNextSampleBuffer(),
              let blockBuffer = CMSampleBufferGetDataBuffer(sampleBuffer) {
            
            let length = CMBlockBufferGetDataLength(blockBuffer)
            var data = Data(count: length)
            data.withUnsafeMutableBytes { ptr in
                guard let base = ptr.baseAddress else { return }
                CMBlockBufferCopyDataBytes(blockBuffer, atOffset: 0, dataLength: length, destination: base)
            }
            
            // Convert raw bytes to Float32 samples
            let floatSamples = data.withUnsafeBytes {
                Array(UnsafeBufferPointer<Float>(
                    start: $0.bindMemory(to: Float.self).baseAddress!,
                    count: length / MemoryLayout<Float>.size
                ))
            }
            
            // Convert to mono
            var monoSamples: [Float] = []
            if numChannels == 1 {
                monoSamples = floatSamples
            } else {
                for i in stride(from: 0, to: floatSamples.count, by: numChannels) {
                    let sum = (0..<numChannels).reduce(0) { $0 + floatSamples[i + $1] }
                    monoSamples.append(sum / Float(numChannels))
                }
            }
            
            // 1️⃣2️⃣ Process in chunks
            var i = 0
            while i < monoSamples.count {
                let end = min(i + chunkSamples, monoSamples.count)
                let slice = monoSamples[i..<end]
                
                let rms = sqrt(slice.reduce(0) { $0 + $1 * $1 } / Float(slice.count))
                
                if rms <= silenceLinear {
                    // Silence detected
                    silentSamples.append(contentsOf: slice)
                    
                    // If we have accumulated non-silent samples, write them with padding
                    if !nonSilentSamples.isEmpty {
                        writeSilence(frames: paddingSamples)
                        let buffer = AVAudioPCMBuffer(pcmFormat: outputFile.processingFormat, frameCapacity: AVAudioFrameCount(nonSilentSamples.count))!
                        buffer.frameLength = AVAudioFrameCount(nonSilentSamples.count)
                        for channel in 0..<Int(buffer.format.channelCount) {
                            let ptr = buffer.floatChannelData![channel]
                            for j in 0..<nonSilentSamples.count { ptr[j] = nonSilentSamples[j] }
                        }
                        try? outputFile.write(from: buffer)
                        writeSilence(frames: paddingSamples)
                        nonSilentSamples.removeAll()
                    }
                } else {
                    // Non-silent detected
                    if !silentSamples.isEmpty {
                        // Only write short silence if less than minSilenceSamples
                        if silentSamples.count < minSilenceSamples {
                            let buffer = AVAudioPCMBuffer(pcmFormat: outputFile.processingFormat, frameCapacity: AVAudioFrameCount(silentSamples.count))!
                            buffer.frameLength = AVAudioFrameCount(silentSamples.count)
                            for channel in 0..<Int(buffer.format.channelCount) {
                                let ptr = buffer.floatChannelData![channel]
                                for j in 0..<silentSamples.count { ptr[j] = silentSamples[j] }
                            }
                            try? outputFile.write(from: buffer)
                        }
                        silentSamples.removeAll()
                    }
                    nonSilentSamples.append(contentsOf: slice)
                }
                
                i += chunkSamples
            }
        }
        
        return outputURL
    }
    
    // MARK: - Load Local WAV
    
    func loadLocalWav() {
        guard let url = Bundle.main.url(forResource: "example", withExtension: "wav") else { return }
        originalURL = url
        Task { await updateOriginalInfo() }
    }
}

// MARK: - AVAudioPlayerDelegate
extension AudioTrimDemoViewModel: AVAudioPlayerDelegate {
    nonisolated func audioPlayerDidFinishPlaying(_ player: AVAudioPlayer, successfully flag: Bool) {
        Task { @MainActor in
            self.isPlayingOriginal = false
            self.isPlayingTrimmed = false
            self.playbackTimer?.invalidate()
            self.playbackTimer = nil
            self.originalProgress = 0.0
            self.trimmedProgress = 0.0
        }
    }
}
