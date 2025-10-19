//
//  AudioTrimDemoView.swift
//  audio-trim-demo
//
//  Created by Mikhail Kuzmenko on 17.10.2025.
//

import SwiftUI
import AVFoundation

struct AudioTrimDemoView: View {
    
    @StateObject private var vm = AudioTrimDemoViewModel()
    
    @State private var silenceThreshold: Float = -45
    @State private var minSilenceDuration: Double = 0.3
    @State private var paddingDuration: Double = 0.1
    @State private var chunkDuration: Double = 1.0
    
    var body: some View {
        ScrollView {
            VStack(spacing: 20) {
                
                // load wav example or record voice
                HStack(spacing: 20) {
                    Button("Load WAV") {
                        vm.loadLocalWav()
                    }
                    .buttonStyle(.borderedProminent)
                    
                    
                    Button(vm.isRecording ? "Stop Recording" : "Start Recording") {
                        Task { await vm.toggleRecording() }
                    }
                    .buttonStyle(.borderedProminent)
                }
                
                // play original audio
                HStack {
                    Button(vm.isPlayingOriginal ? "Stop Original" : "Play Original") {
                        vm.togglePlayOriginal()
                    }
                    .buttonStyle(.borderedProminent)
                    .disabled(vm.originalURL == nil)
                }
                
                // original audio info
                VStack {
                    Text("Original Audio:")
                        .font(.headline)
                    Text(vm.originalInfoText)
                        .font(.caption)
                        .multilineTextAlignment(.center)
                        .padding(.horizontal)
                        .fixedSize(horizontal: false, vertical: true)
                    if vm.isPlayingOriginal {
                        ProgressView(value: vm.originalProgress)
                            .progressViewStyle(LinearProgressViewStyle())
                            .frame(height: 4)
                            .accentColor(.blue)
                    }
                }
                
                Divider()
                
                // trim and play / pause
                HStack(spacing: 20) {
                    Button("Trim Silence") {
                        Task {
                            await vm.trimSilence(silenceThreshold: silenceThreshold,
                                                 minSilenceDuration: minSilenceDuration,
                                                 paddingDuration: paddingDuration,
                                                 chunkDuration: chunkDuration)
                        }
                    }
                    .buttonStyle(.borderedProminent)
                    
                    Button(vm.isPlayingTrimmed ? "Stop Trimmed" : "Play Trimmed") {
                        vm.togglePlayTrimmed()
                    }
                    .buttonStyle(.borderedProminent)
                    .disabled(vm.trimmedURL == nil)
                }
                
                // trimmed audio info
                VStack {
                    Text("Trimmed Audio:")
                        .font(.headline)
                    Text(vm.trimmedInfoText)
                        .font(.caption)
                        .multilineTextAlignment(.center)
                        .padding(.horizontal)
                        .fixedSize(horizontal: false, vertical: true)
                    if vm.isPlayingTrimmed {
                        ProgressView(value: vm.trimmedProgress)
                            .progressViewStyle(LinearProgressViewStyle())
                            .frame(height: 4)
                            .accentColor(.blue)
                    }
                }
                
                Spacer()
                
                AudioSettingsView(
                    silenceThreshold: $silenceThreshold,
                    minSilenceDuration: $minSilenceDuration,
                    paddingDuration: $paddingDuration,
                    chunkDuration: $chunkDuration
                )
            }
            .padding()
        }
    }
}
