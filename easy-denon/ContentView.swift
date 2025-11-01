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
  @State private var feedback: String = ""
  @State private var ipAddressString: String = ""
  @State private var sliderValue: Double = 65.0

  let sources: [String: String] = [
    "Apple TV": "SIMPLAY",
    "PC": "SIGAME",
    "Phono": "SIPHONO",
    "TV": "SITV",
  ]
  @State private var currentSource: String? = nil
  @State private var isPlaying: Bool = false
  @State private var isPoweredOn: Bool = false

  var body: some View {
    VStack(spacing: 20) {
      Text("Amplifier Volume Control")
        .font(.title)
        .padding(.top)
      TextField(
        "Enter amplifier IP address",
        text: $ipAddressString,
        onEditingChanged: { _ in },
        onCommit: {
          saveIPAddress()
          queryCurrentVolume()
        }
      )
      .textFieldStyle(RoundedBorderTextFieldStyle())
      .padding(.horizontal)
      .keyboardType(.numbersAndPunctuation)
      // Power button above volume controls
      Button(action: {
        sendPowerCommand()
      }) {
        Image(systemName: isPoweredOn ? "power.circle.fill" : "power")
          .resizable()
          .frame(width: 50, height: 50)
          .foregroundColor(isPoweredOn ? .red : .green)
      }
      .padding(.bottom, 10)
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
          step: 1,  // Restrict to whole numbers
          onEditingChanged: { editing in
            sendSetVolumeCommand(sliderValue)
          }
        )
        .padding(.horizontal)
      }
      // Source selection grid
      VStack(alignment: .leading) {
        Text("Select Source")
          .font(.headline)
        if let currentSource = currentSource {
          Text("Current: \(currentSource)")
            .font(.subheadline)
            .foregroundColor(.secondary)
        }
        LazyVGrid(
          columns: Array(repeating: GridItem(.flexible()), count: 4),
          spacing: 16
        ) {
          ForEach(Array(sources.keys), id: \.self) { sourceLabel in
            Button(action: { sendSourceCommand(sourceLabel) }) {
              Text(sourceLabel)
                .frame(maxWidth: .infinity)
                .padding(.vertical, 8)
                .background(Color.blue.opacity(0.2))
                .cornerRadius(8)
            }
          }
        }
      }
      .padding(.horizontal)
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
      queryPowerState()
      queryCurrentSource()
      queryCurrentVolume()
    }
    .onReceive(denonManager.$feedback) { fb in
      feedback = fb
    }
  }

  private func saveIPAddress() {
    denonManager.setIpAddress(ipAddressString)
    UserDefaults.standard.set(ipAddressString, forKey: "amp_ip_address")
  }

  private func loadIPAddress() {
    if let savedIP = UserDefaults.standard.string(forKey: "amp_ip_address") {
      ipAddressString = savedIP
      denonManager.setIpAddress(ipAddressString)
    }
  }

  private func queryCurrentVolume() {
    denonManager.sendCommand(
      "MV?",
      completion: { response in
        DispatchQueue.main.async {
          guard let response = response, let vol = parseVolume(from: response)
          else { return }
          sliderValue = vol  // Show actual value, do not round
        }
      },
    )
  }

  private func parseVolume(from response: String) -> Double? {
    // Response format: MVxxx\r or MVxx\r
    guard let mvRange = response.range(of: "MV") else { return nil }
    let afterMV = response[mvRange.upperBound...]
    let nb = Double(
      afterMV.trimmingCharacters(in: .whitespacesAndNewlines)
        .replacingOccurrences(of: "\r", with: "")
    )
    guard let nb = nb else { return nil }
    if nb > 100 {
      return nb / 10
    }
    return nb
  }

  private func sendVolumeCommand(_ direction: String) {
    let command: String
    switch direction {
    case "up":
      command = "MVUP"
    case "down":
      command = "MVDOWN"
    default:
      return
    }
    denonManager.sendCommand(
      command,
      completion: { _ in
        DispatchQueue.main.async {
          queryCurrentVolume()
        }
      },
    )
  }

  private func displayText() -> String {
    return String(format: "Set Volume: %.1f dB", sliderValue)
  }

  private func sendSetVolumeCommand(_ volume: Double) {
    let roundedVolume = volume.rounded()
    let command = "MV\(Int(roundedVolume))"
    denonManager.sendCommand(
      command,
      completion: { _ in
        DispatchQueue.main.async {
          queryCurrentVolume()
        }
      },
    )
  }

  private func sendSourceCommand(_ source: String) {
    guard let command = sources[source] else {
      return
    }
    denonManager.sendCommand(
      command,
      completion: { _ in
        DispatchQueue.main.async {
          queryCurrentSource()
        }
      },
    )
  }

  private func queryCurrentSource() {
    denonManager.sendCommand(
      "SI?",
      completion: { response in
        DispatchQueue.main.async {
          if let response = response {
            // Response is typically like "SICD" or "SITUNER"
            let prefix = "SI"
            if response.hasPrefix(prefix) {
              let sourceName = String(response.dropFirst(prefix.count))
                .trimmingCharacters(in: .whitespacesAndNewlines)
              currentSource = sourceName
            }
          }
        }
      },
    )
  }

  private func sendPowerCommand() {
    let command = isPoweredOn ? "PWSTANDBY" : "PWON"
    denonManager.sendCommand(
      command,
      completion: { _ in
        DispatchQueue.main.async {
          isPoweredOn.toggle()
        }
      },
    )
  }

  private func queryPowerState() {
    denonManager.sendCommand(
      "PW?",
      completion: { response in
        DispatchQueue.main.async {
          if let response = response {
            isPoweredOn = response.contains("PWON")
          }
        }
      },
    )
  }
}

#Preview {
  ContentView()
}
