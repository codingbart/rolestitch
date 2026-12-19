import SwiftUI
import WidgetKit

struct TrackerEntry: TimelineEntry {
    let date: Date
    let snapshot: TrackerSnapshot?
}

struct TrackerProvider: TimelineProvider {
    func placeholder(in context: Context) -> TrackerEntry {
        TrackerEntry(date: .now, snapshot: TrackerSnapshot(tracked: 12, submitted: 8, interviewing: 2))
    }

    func getSnapshot(in context: Context, completion: @escaping (TrackerEntry) -> Void) {
        completion(context.isPreview ? placeholder(in: context) : TrackerEntry(date: .now, snapshot: .read()))
    }

    func getTimeline(in context: Context, completion: @escaping (Timeline<TrackerEntry>) -> Void) {
        let entry = TrackerEntry(date: .now, snapshot: .read())
        completion(Timeline(entries: [entry], policy: .after(.now.addingTimeInterval(3600))))
    }
}

struct TrackerView: View {
    let entry: TrackerEntry
    @Environment(\.widgetFamily) private var family
    private let lime = Color(red: 0.87, green: 0.96, blue: 0.42)

    var body: some View {
        VStack(alignment: .leading) {
            Label("RoleStitch", systemImage: "folder.fill").font(.subheadline.bold()).foregroundStyle(lime)
            Spacer()
            if let counts = entry.snapshot {
                if family == .systemMedium {
                    HStack {
                        metric(counts.tracked, "Tracked")
                        Spacer()
                        metric(counts.submitted, "Applied")
                        Spacer()
                        metric(counts.interviewing, "Interview")
                    }
                } else {
                    metric(counts.submitted, "Applications")
                    Text("\(counts.interviewing) in interview").font(.caption).foregroundStyle(.secondary)
                }
            } else {
                Text("Enable widget counts in Data & Privacy.").font(.subheadline)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .foregroundStyle(.white)
        .minimumScaleFactor(0.7)
        .privacySensitive()
        .containerBackground(Color(white: 0.075), for: .widget)
        .widgetURL(URL(string: "rolestitch://saved"))
    }

    private func metric(_ value: Int, _ title: String) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(value.formatted()).font(.largeTitle.bold()).monospacedDigit()
            Text(title).font(.caption.bold())
        }.accessibilityElement(children: .combine)
    }
}

@main
struct TrackerWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: TrackerSnapshot.kind, provider: TrackerProvider()) { entry in
            TrackerView(entry: entry)
        }
        .configurationDisplayName("Application Tracker")
        .description("See your application counts and open Saved.")
        .supportedFamilies([.systemSmall, .systemMedium])
    }
}
