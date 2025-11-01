//
//  ContentView.swift
//  easy-denon
//
//  Created by timothee on 31/10/2025.
//

import Network
import SwiftUI

struct ContentView: View {
    @StateObject private var denonManager = DenonConnectionManager()
    @State private var ipAddress: String = ""
    @State private var feedback: String = ""
    @State private var isLoading: Bool = false
    @State private var sliderValue: Double = 65.0  // Default volume, now supports decimals
    @State private var isQueryingVolume: Bool = false
    @State private var isUpdatingFromAmp: Bool = false

    // App Group ID for widget communication
    let appGroupID = "group.easydenon.shared"
    // Timer for polling widget commands
    @State private var widgetCommandTimer: Timer? = nil

    var body: some View {
        VStack(spacing: 20) {
            Text("Amplifier Volume Control")
                .font(.title)
                .padding(.top)
            TextField(
                "Enter amplifier IP address",
                text: $ipAddress,
                onEditingChanged: { _ in },
                onCommit: {
                    saveIPAddress()
                    queryCurrentVolume()
                }
            )
            .textFieldStyle(RoundedBorderTextFieldStyle())
            .padding(.horizontal)
            .keyboardType(.numbersAndPunctuation)
            HStack(spacing: 40) {
                Button(action: { sendVolumeCommand("down") }) {
                    Image(systemName: "minus.circle.fill")
                        .resizable()
                        .frame(width: 50, height: 50)
                        .foregroundColor(.red)
                }
                Button(action: { sendVolumeCommand("up") }) {
                    Image(systemName: "plus.circle.fill")
                        .resizable()
                        .frame(width: 50, height: 50)
                        .foregroundColor(.green)
                }
            }
            VStack {
                Text(displayText())
                Slider(
                    value: $sliderValue,
                    in: 0...50,
                    step: 1, // Restrict to whole numbers
                    onEditingChanged: { editing in
                        if !editing && !isQueryingVolume && !isUpdatingFromAmp {
                            sendSetVolumeCommand(sliderValue)
                        }
                    }
                )
                .padding(.horizontal)
            }
            if isLoading || isQueryingVolume {
                ProgressView()
            }
            if !feedback.isEmpty {
                Text(feedback)
                    .foregroundColor(.gray)
                    .padding()
            }
            Spacer()
        }
        .padding()
        .onAppear {
            loadIPAddress()
            queryCurrentVolume()
        }
        .onReceive(denonManager.$feedback) { fb in
            feedback = fb
        }
    }

    private func saveIPAddress() {
        UserDefaults.standard.set(ipAddress, forKey: "amp_ip_address")
    }
    private func loadIPAddress() {
        if let savedIP = UserDefaults.standard.string(forKey: "amp_ip_address")
        {
            ipAddress = savedIP
        }
    }
    private func queryCurrentVolume() {
        guard !ipAddress.isEmpty else { return }
        isQueryingVolume = true
        denonManager.sendCommand(
            "MV?",
            expectResponse: true,
            completion: { response in
                DispatchQueue.main.async {
                    isQueryingVolume = false
                    if let response = response {
                        if let vol = parseVolume(from: response) {
                            sliderValue = vol // Show actual value, do not round
                            feedback = String(format: "Current volume: %.1f dB", vol)
                        } else {
                            feedback = "Could not parse volume response."
                        }
                    } else {
                        feedback = "No response from amplifier."
                    }
                }
            },
            ipAddress: ipAddress
        )
    }
    private func parseVolume(from response: String) -> Double? {
        // Response format: MVxxx\r or MVxx\r
        guard let mvRange = response.range(of: "MV") else { return nil }
        let afterMV = response[mvRange.upperBound...]
        let nb = Double(afterMV.trimmingCharacters(in: .whitespacesAndNewlines).replacingOccurrences(of: "\r", with: ""))
        guard let nb = nb else { return nil }
        if (nb > 100) {
            return nb / 10
        }
        return nb;
    }
    private func sendVolumeCommand(_ direction: String) {
        isLoading = true
        feedback = ""
        let command: String
        switch direction {
        case "up":
            command = "MVUP"
        case "down":
            command = "MVDOWN"
        default:
            feedback = "Unknown command."
            isLoading = false
            return
        }
        denonManager.sendCommand(
            command,
            completion: { _ in
                DispatchQueue.main.async {
                    isLoading = false
                    feedback = "Volume command sent successfully."
                    queryCurrentVolume()
                }
            },
            ipAddress: ipAddress
        )
    }
    private func displayText() -> String {
        return String(format: "Set Volume: %.1f dB", sliderValue)
    }
    private func sendSetVolumeCommand(_ volume: Double) {
        isLoading = true
        feedback = ""
        let roundedVolume = volume.rounded()
        let command = "MV\(Int(roundedVolume))"
        denonManager.sendCommand(
            command,
            completion: { _ in
                DispatchQueue.main.async {
                    isLoading = false
                    feedback = String(format: "Volume set to %.0f dB.", roundedVolume)
                    queryCurrentVolume()
                }
            },
            ipAddress: ipAddress,
        )
    }
}

#Preview {
    ContentView()
}
