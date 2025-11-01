import WidgetKit
import SwiftUI

struct EasyDenonWidgetEntry: TimelineEntry {
    let date: Date
    let volume: Double
}

struct EasyDenonWidgetProvider: TimelineProvider {
    let appGroupID = "group.easydenon.shared"
    func placeholder(in context: Context) -> EasyDenonWidgetEntry {
        EasyDenonWidgetEntry(date: Date(), volume: 30)
    }
    func getSnapshot(in context: Context, completion: @escaping (EasyDenonWidgetEntry) -> ()) {
        let entry = EasyDenonWidgetEntry(date: Date(), volume: getVolume())
        completion(entry)
    }
    func getTimeline(in context: Context, completion: @escaping (Timeline<EasyDenonWidgetEntry>) -> ()) {
        let entry = EasyDenonWidgetEntry(date: Date(), volume: getVolume())
        let timeline = Timeline(entries: [entry], policy: .never)
        completion(timeline)
    }
    private func getVolume() -> Double {
        let defaults = UserDefaults(suiteName: appGroupID)
        return defaults?.double(forKey: "widget_volume") ?? 30
    }
}

struct EasyDenonWidgetView: View {
    var entry: EasyDenonWidgetProvider.Entry
    let appGroupID = "group.easydenon.shared"
    var body: some View {
        VStack {
            Text("Denon Volume")
                .font(.headline)
            Text(String(format: "%.0f dB", entry.volume))
                .font(.title)
            HStack {
                Button(action: { sendCommand("down") }) {
                    Image(systemName: "minus.circle.fill")
                        .resizable()
                        .frame(width: 40, height: 40)
                        .foregroundColor(.red)
                }
                Button(action: { sendCommand("up") }) {
                    Image(systemName: "plus.circle.fill")
                        .resizable()
                        .frame(width: 40, height: 40)
                        .foregroundColor(.green)
                }
            }
        }
        .padding()
    }
    private func sendCommand(_ direction: String) {
        let defaults = UserDefaults(suiteName: appGroupID)
        defaults?.set(direction, forKey: "widget_command")
        WidgetCenter.shared.reloadAllTimelines()
    }
}

@main
struct EasyDenonWidget: Widget {
    let kind: String = "EasyDenonWidget"
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: kind, provider: EasyDenonWidgetProvider()) { entry in
            EasyDenonWidgetView(entry: entry)
        }
        .configurationDisplayName("Denon Volume Control")
        .description("Control your Denon amplifier volume from your home screen.")
        .supportedFamilies([.systemSmall, .systemMedium])
    }
}
