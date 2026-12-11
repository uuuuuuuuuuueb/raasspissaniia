import WidgetKit
import SwiftUI
import ActivityKit

extension View {
    @ViewBuilder func blackBG() -> some View {
        if #available(iOS 17.0, *) { containerBackground(Color.black, for: .widget) }
        else { background(Color.black) }
    }
}

// MARK: Виджет
struct Entry: TimelineEntry { let date: Date; let seg: Segment? }

struct Provider: TimelineProvider {
    func placeholder(in context: Context) -> Entry { Entry(date: .now, seg: segment(at: .now)) }
    func getSnapshot(in context: Context, completion: @escaping (Entry) -> Void) {
        completion(placeholder(in: context))
    }
    func getTimeline(in context: Context, completion: @escaping (Timeline<Entry>) -> Void) {
        let now = Date()
        let segs = segments(for: now).filter { $0.end > now }
        var es = [Entry(date: now, seg: segment(at: now))]
        for s in segs where s.start > now { es.append(Entry(date: s.start, seg: s)) }
        if let l = segs.last { es.append(Entry(date: l.end, seg: nil)) }
        let midnight = cal.startOfDay(for: now).addingTimeInterval(86400)
        completion(Timeline(entries: es, policy: .after(midnight)))
    }
}

struct WidgetView: View {
    let e: Entry
    @Environment(\.widgetFamily) var family
    var body: some View {
        Group {
            if let s = e.seg {
                VStack(alignment: .leading, spacing: 4) {
                    Text(s.label.uppercased()).font(.caption2).foregroundStyle(.gray)
                    Text(timerInterval: s.range, countsDown: true, showsHours: false)
                        .font(.system(size: family == .accessoryRectangular ? 24 : (family == .systemSmall ? 38 : 48),
                                      weight: .bold, design: .rounded))
                        .monospacedDigit().minimumScaleFactor(0.6)
                    Text(s.title).font(.headline).lineLimit(1)
                    if family != .accessoryRectangular {
                        Text(s.subtitle).font(.caption).foregroundStyle(.gray).lineLimit(1)
                    }
                    ProgressView(timerInterval: s.range, countsDown: false) { EmptyView() } currentValueLabel: { EmptyView() }
                        .tint(.white)
                }
            } else {
                Text("Уроков нет").font(.headline)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .foregroundStyle(.white)
        .blackBG()
    }
}

struct ScheduleWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "ScheduleWidget", provider: Provider()) { WidgetView(e: $0) }
            .configurationDisplayName("До перемены")
            .description("Сколько осталось до конца урока или перемены")
            .supportedFamilies([.systemSmall, .systemMedium, .accessoryRectangular])
    }
}

// MARK: Dynamic Island / Live Activity
struct LessonLive: Widget {
    var body: some WidgetConfiguration {
        ActivityConfiguration(for: LessonAttributes.self) { ctx in
            let s = ctx.state
            VStack(alignment: .leading, spacing: 6) {
                HStack {
                    VStack(alignment: .leading) {
                        Text(s.title).font(.headline).lineLimit(1)
                        Text(s.label).font(.caption).foregroundStyle(.gray)
                    }
                    Spacer()
                    Text(timerInterval: s.range, countsDown: true, showsHours: false)
                        .font(.system(size: 34, weight: .bold, design: .rounded)).monospacedDigit()
                        .frame(width: 110, alignment: .trailing)
                }
                ProgressView(timerInterval: s.range, countsDown: false) { EmptyView() } currentValueLabel: { EmptyView() }
                    .tint(.white)
            }
            .padding()
            .foregroundStyle(.white)
            .activityBackgroundTint(.black)
        } dynamicIsland: { ctx in
            let s = ctx.state
            return DynamicIsland {
                DynamicIslandExpandedRegion(.leading) {
                    Text(s.title).font(.headline).lineLimit(1)
                }
                DynamicIslandExpandedRegion(.trailing) {
                    Text(timerInterval: s.range, countsDown: true, showsHours: false)
                        .font(.system(size: 26, weight: .bold, design: .rounded)).monospacedDigit()
                        .frame(width: 90, alignment: .trailing)
                }
                DynamicIslandExpandedRegion(.bottom) {
                    VStack(spacing: 4) {
                        ProgressView(timerInterval: s.range, countsDown: false) { EmptyView() } currentValueLabel: { EmptyView() }
                            .tint(.white)
                        Text("\(s.label) · \(s.subtitle)").font(.caption).foregroundStyle(.gray)
                    }
                }
            } compactLeading: {
                Image(systemName: s.isBreak ? "figure.walk" : "book.fill")
            } compactTrailing: {
                Text(timerInterval: s.range, countsDown: true, showsHours: false)
                    .monospacedDigit().font(.caption.bold()).frame(width: 46)
            } minimal: {
                Image(systemName: s.isBreak ? "figure.walk" : "book.fill")
            }
        }
    }
}

@main
struct RaspisanieWidgets: WidgetBundle {
    var body: some Widget {
        ScheduleWidget()
        LessonLive()
    }
}
