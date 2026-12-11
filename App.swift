import SwiftUI
import ActivityKit
import UserNotifications

@main
struct RaspisanieApp: App {
    var body: some Scene { WindowGroup { ContentView() } }
}

@MainActor
func syncActivity() async {
    guard ActivityAuthorizationInfo().areActivitiesEnabled else { return }
    guard let s = segment(at: .now) else {
        for a in Activity<LessonAttributes>.activities { await a.end(nil, dismissalPolicy: .immediate) }
        return
    }
    let content = ActivityContent(state: s, staleDate: s.end)
    if let a = Activity<LessonAttributes>.activities.first {
        await a.update(content)
    } else {
        _ = try? Activity<LessonAttributes>.request(attributes: LessonAttributes(), content: content)
    }
}

func scheduleBreakNotifications() async {
    let c = UNUserNotificationCenter.current()
    _ = try? await c.requestAuthorization(options: [.alert, .sound])
    c.removeAllPendingNotificationRequests()
    for s in segments(for: .now) where !s.isBreak && s.end > .now {
        let n = UNMutableNotificationContent()
        n.title = "Перемена"
        n.body = "Закончился урок: \(s.title)"
        n.sound = .default
        let tr = UNTimeIntervalNotificationTrigger(timeInterval: max(1, s.end.timeIntervalSinceNow), repeats: false)
        try? await c.add(UNNotificationRequest(identifier: "\(s.end.timeIntervalSince1970)", content: n, trigger: tr))
    }
}

struct ContentView: View {
    @Environment(\.scenePhase) var phase

    var body: some View {
        TimelineView(.periodic(from: .now, by: 1)) { ctx in
            let now = ctx.date
            ScrollView {
                VStack(spacing: 14) {
                    if let c = segment(at: now) {
                        Text(c.label.uppercased()).font(.footnote).foregroundStyle(.gray)
                        Text(timerInterval: c.range, countsDown: true, showsHours: false)
                            .font(.system(size: 80, weight: .bold, design: .rounded))
                            .monospacedDigit()
                        Text(c.title).font(.title2.bold())
                        Text(c.subtitle).foregroundStyle(.gray)
                    } else {
                        Text("Уроков сейчас нет").font(.title2.bold()).padding(.top, 40)
                    }
                    Divider().padding(.vertical, 8)
                    ForEach(segments(for: now).filter { !$0.isBreak }) { s in
                        HStack {
                            Text(s.subtitle).foregroundStyle(.gray).frame(width: 64, alignment: .leading)
                            Text(s.title).bold(s.start <= now && now < s.end)
                            Spacer()
                            Text(s.start, style: .time).foregroundStyle(.gray)
                        }
                        .opacity(s.end <= now ? 0.35 : 1)
                    }
                }
                .padding()
            }
        }
        .preferredColorScheme(.dark)
        .task {
            await scheduleBreakNotifications()
            while !Task.isCancelled {
                await syncActivity()
                let next = segments(for: .now).map(\.end).first { $0 > .now } ?? .now.addingTimeInterval(60)
                try? await Task.sleep(nanoseconds: UInt64(max(1, next.timeIntervalSinceNow) * 1_000_000_000))
            }
        }
        .onChange(of: phase) { p in
            if p == .active { Task { await syncActivity() } }
        }
    }
}
