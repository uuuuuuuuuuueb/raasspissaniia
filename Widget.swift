import WidgetKit
import SwiftUI
import ActivityKit

extension View {
    @ViewBuilder func widgetBG() -> some View {
        let g = LinearGradient(colors: [Color(white: 0.14), .black],
                               startPoint: .topLeading, endPoint: .bottomTrailing)
        if #available(iOS 17.0, *) { containerBackground(for: .widget) { g } }
        else { background(g) }
    }
}

// MARK: Виджет
struct Entry: TimelineEntry { let date: Date; let seg: Segment? }

struct Provider: TimelineProvider {
    func placeholder(in context: Context) -> Entry { Entry(date: .now, seg: hero(at: .now)) }
    func getSnapshot(in context: Context, completion: @escaping (Entry) -> Void) {
        completion(placeholder(in: context))
    }
    func getTimeline(in context: Context, completion: @escaping (Timeline<Entry>) -> Void) {
        let now = Date()
        let segs = segments(for: now).filter { $0.end > now }
        var dates = [now] + segs.filter { $0.start > now }.map(\.start)
        if let l = segs.last { dates.append(l.end) }
        let es = dates.map { Entry(date: $0, seg: hero(at: $0)) }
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
                    Text(s.label.uppercased()).font(.caption2).foregroundStyle(.white.opacity(0.6))
                    Text(timerInterval: s.range, countsDown: true, showsHours: s.end.timeIntervalSince(s.start) > 3600)
                        .font(.system(size: family == .accessoryRectangular ? 24 : (family == .systemSmall ? 36 : 46),
                                      weight: .bold, design: .rounded))
                        .monospacedDigit().minimumScaleFactor(0.5)
                    Text(s.title).font(.headline).lineLimit(1)
                    if family != .accessoryRectangular {
                        Text(s.subtitle).font(.caption).foregroundStyle(.white.opacity(0.6)).lineLimit(1)
                    }
                    if family == .systemMedium, let n = upcomingLessons(after: s.end).first {
                        Text("Следом: \(n.title) · \(hm(n.start))").font(.caption).lineLimit(1)
                    }
                }
            } else {
                Text("Расписание пустое").font(.headline)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .foregroundStyle(.white)
        .widgetBG()
    }
}

struct ScheduleWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "ScheduleWidget", provider: Provider()) { WidgetView(e: $0) }
            .configurationDisplayName("До перемены")
            .description("Сколько осталось до конца урока, перемены или до следующего урока")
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
                    Text(timerInterval: s.range, countsDown: true, showsHours: s.isLong)
                        .font(.system(size: 34, weight: .bold, design: .rounded)).monospacedDigit()
                        .minimumScaleFactor(0.5).lineLimit(1).frame(width: 150, alignment: .trailing)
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
                DynamicIslandExpandedRegion(.leading) { Text(s.title).font(.headline).lineLimit(1).foregroundStyle(.white) }
                DynamicIslandExpandedRegion(.trailing) {
                    Text(timerInterval: s.range, countsDown: true, showsHours: s.isLong)
                        .font(.system(size: 26, weight: .bold, design: .rounded)).monospacedDigit()
                        .minimumScaleFactor(0.5).lineLimit(1).frame(width: 120, alignment: .trailing).foregroundStyle(.white)
                }
                DynamicIslandExpandedRegion(.bottom) {
                    VStack(spacing: 4) {
                        ProgressView(timerInterval: s.range, countsDown: false) { EmptyView() } currentValueLabel: { EmptyView() }
                            .tint(.white)
                        Text("\(s.label) · \(s.subtitle)").font(.caption).foregroundStyle(.gray)
                        if !s.hw.isEmpty { Text("ДЗ: \(s.hw)").font(.caption).lineLimit(1).foregroundStyle(.white) }
                    }
                }
            } compactLeading: {
                Image(systemName: s.isBreak ? "figure.walk" : "book.fill").foregroundStyle(.white)
            } compactTrailing: {
                Text(timerInterval: s.range, countsDown: true, showsHours: s.isLong)
                    .monospacedDigit().font(.caption.bold()).minimumScaleFactor(0.6).lineLimit(1).frame(width: s.isLong ? 66 : 46).foregroundStyle(.white)
            } minimal: {
                Image(systemName: s.isBreak ? "figure.walk" : "book.fill").foregroundStyle(.white)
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
