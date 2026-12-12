import WidgetKit
import SwiftUI
import ActivityKit

extension View {
    @ViewBuilder func widgetBG() -> some View {
        let g = LinearGradient(colors: [Color(white: 0.14), .black], startPoint: .topLeading, endPoint: .bottomTrailing)
        if #available(iOS 17.0, *) { containerBackground(for: .widget) { g } }
        else { background(g) }
    }
}

/// Таймер с ОГРАНИЧЕННОЙ шириной. На iOS 27 Text(timerInterval:) без рамок получает бесконечную ширину,
/// и вся карточка (остров, экран блокировки, виджет) рисуется чёрной. Ширину задаёт скрытый текст-шаблон.
struct Clock: View {
    let s: Segment
    var size: CGFloat
    var align: Alignment = .leading
    var body: some View {
        let f = Font.system(size: size, weight: .bold, design: .rounded).monospacedDigit()
        Text(s.isLong ? "00:00:00" : "00:00")
            .font(f)
            .hidden()
            .overlay(alignment: align) {
                Text(timerInterval: s.range, countsDown: true, showsHours: s.isLong)
                    .font(f)
                    .lineLimit(1)
            }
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

    func size(_ s: Segment) -> CGFloat {
        switch family {
        case .accessoryRectangular: return s.isLong ? 18 : 24
        case .systemSmall: return s.isLong ? 26 : 38
        default: return s.isLong ? 36 : 46
        }
    }

    var body: some View {
        Group {
            if let s = e.seg {
                VStack(alignment: .leading, spacing: 4) {
                    Text(s.label.uppercased()).font(.caption2).foregroundStyle(.white.opacity(0.6))
                    Clock(s: s, size: size(s), align: .leading)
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
                    Clock(s: s, size: 34, align: .trailing)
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
                    Text(s.title).font(.headline).lineLimit(1).foregroundStyle(.white)
                }
                DynamicIslandExpandedRegion(.trailing) {
                    Clock(s: s, size: 26, align: .trailing).foregroundStyle(.white)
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
                Clock(s: s, size: 13, align: .trailing).foregroundStyle(.white)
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
