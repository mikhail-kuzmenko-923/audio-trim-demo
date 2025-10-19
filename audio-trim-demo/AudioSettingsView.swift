//
//  AudioSettingsView.swift
//  audio-trim-demo
//
//  Created by Mikhail Kuzmenko on 17.10.2025.
//

import SwiftUI

struct AudioSettingsView: View {
    
    @Binding var silenceThreshold: Float      // in dB
    @Binding var minSilenceDuration: Double   // in seconds
    @Binding var paddingDuration: Double      // in seconds
    @Binding var chunkDuration: Double        // in seconds
    
    var body: some View {
        VStack(alignment: .leading, spacing: 20) {
            Text("Settings:")
                .font(.headline)
            
            // Silence Threshold
            VStack(alignment: .leading) {
                Text("Silence Threshold: \(Int(silenceThreshold)) dB")
                Slider(
                    value: $silenceThreshold,
                    in: -80 ... -20,
                    step: 1
                )
            }
            
            // Minimum Silence Duration
            VStack(alignment: .leading) {
                Text("Min Silence Duration: \(String(format: "%.2f", minSilenceDuration)) s")
                Slider(
                    value: $minSilenceDuration,
                    in: 0.05 ... 2.0,
                    step: 0.05
                )
            }
            
            // Padding Duration
            VStack(alignment: .leading) {
                Text("Padding Duration: \(String(format: "%.2f", paddingDuration)) s")
                Slider(
                    value: $paddingDuration,
                    in: 0.0 ... 0.5,
                    step: 0.01
                )
            }
            
            // Chunk Duration
            VStack(alignment: .leading) {
                Text("Chunk Duration: \(String(format: "%.2f", chunkDuration)) s")
                Slider(
                    value: $chunkDuration,
                    in: 0.01 ... 2.0,
                    step: 0.01
                )
            }
        }
        .padding()
    }
}
