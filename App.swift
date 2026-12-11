import SwiftUI
import ActivityKit
import WidgetKit
import UserNotifications
import PhotosUI

@main
struct RaspisanieApp: App {
    var body: some Scene { WindowGroup { RootView() } }
}

func flag(_ k: String) -> Bool { UserDefaults.standard.object(forKey: k) as? Bool ?? true }

// MARK: Live Activity + уведомления
@MainActor
func syncActivity() async {
    guard ActivityAuthorizationInfo().areActivitiesEnabled else { return }
    guard flag("island"), let s = hero(at: .now), s.end.timeIntervalSinceNow < 7.5 * 3600 else {
        for a in Activity<LessonAttributes>.activities { await a.end(nil, dismissalPolicy: .immediate) }
        return
    }
    let content = ActivityContent(state: s, staleDate: s.end)
    if let a = Activity<LessonAttributes>.activities.first { await a.update(content) }
    else { _ = try? Activity<LessonAttributes>.request(attributes: LessonAttributes(), content: content) }
}

func scheduleBreakNotifications() async {
    let c = UNUserNotificationCenter.current()
    c.removeAllPendingNotificationRequests()
    guard flag("notes") else { return }
    _ = try? await c.requestAuthorization(options: [.alert, .sound])
    for s in segments(for: .now) where !s.isBreak && s.end > .now {
        let n = UNMutableNotificationContent()
        n.title = "Перемена"
        n.body = "Закончился урок: \(s.title)"
        n.sound = .default
        let tr = UNTimeIntervalNotificationTrigger(timeInterval: max(1, s.end.timeIntervalSinceNow), repeats: false)
        try? await c.add(UNNotificationRequest(identifier: "\(s.end.timeIntervalSince1970)", content: n, trigger: tr))
    }
}

// MARK: Модель
final class Model: ObservableObject {
    @Published var items: [Item] = Store.load() {
        didSet {
            Store.save(items)
            WidgetCenter.shared.reloadAllTimelines()
            Task { await syncActivity(); await scheduleBreakNotifications() }
        }
    }
}

// MARK: Liquid Glass (iOS 26) с запасным вариантом — матовое стекло
extension View {
    @ViewBuilder func glass(_ r: CGFloat = 28) -> some View {
        let shape = RoundedRectangle(cornerRadius: r, style: .continuous)
        #if compiler(>=6.2)
        if #available(iOS 26.0, *) { glassEffect(.regular, in: shape) }
        else { background(.ultraThinMaterial, in: shape) }
        #else
        background(.ultraThinMaterial, in: shape)
        #endif
    }
    @ViewBuilder func glassCircle() -> some View {
        #if compiler(>=6.2)
        if #available(iOS 26.0, *) { glassEffect(.regular.interactive(), in: Circle()) }
        else { background(.ultraThinMaterial, in: Circle()) }
        #else
        background(.ultraThinMaterial, in: Circle())
        #endif
    }
}

struct Backdrop: View {
    @State private var on = false
    var body: some View {
        ZStack {
            Color.black
            Circle().fill(Color.blue.opacity(0.55)).frame(width: 320, height: 320).blur(radius: 90)
                .offset(x: on ? -90 : 110, y: on ? -260 : -120)
            Circle().fill(Color.purple.opacity(0.45)).frame(width: 300, height: 300).blur(radius: 90)
                .offset(x: on ? 120 : -100, y: on ? 280 : 180)
            Circle().fill(Color.cyan.opacity(0.25)).frame(width: 220, height: 220).blur(radius: 80)
                .offset(x: on ? 100 : -120, y: on ? -40 : 60)
        }
        .ignoresSafeArea()
        .onAppear { withAnimation(.easeInOut(duration: 8).repeatForever(autoreverses: true)) { on = true } }
    }
}

// MARK: Корень
struct RootView: View {
    @StateObject private var m = Model()
    @Environment(\.scenePhase) private var phase
    @AppStorage("island") private var island = true
    @AppStorage("notes") private var notes = true

    var body: some View {
        TabView {
            NowView(m: m).tabItem { Label("Сейчас", systemImage: "timer") }
            ScheduleView(m: m).tabItem { Label("Расписание", systemImage: "calendar") }
            ProfileView(m: m).tabItem { Label("Профиль", systemImage: "person.crop.circle") }
        }
        .preferredColorScheme(.dark)
        .task {
            await scheduleBreakNotifications()
            while !Task.isCancelled {
                await syncActivity()
                let next = min(hero(at: .now)?.end ?? .now.addingTimeInterval(60), .now.addingTimeInterval(900))
                try? await Task.sleep(nanoseconds: UInt64(max(1, next.timeIntervalSinceNow) * 1_000_000_000))
            }
        }
        .onChange(of: phase) { p in
            if p == .active { Task { await syncActivity() } }
        }
        .onChange(of: island) { _ in Task { await syncActivity() } }
        .onChange(of: notes) { _ in Task { await scheduleBreakNotifications() } }
    }
}

// MARK: Экран «Сейчас»
struct NowView: View {
    @ObservedObject var m: Model
    @AppStorage("name") private var name = ""
    @AppStorage("island") private var island = true

    var body: some View {
        TimelineView(.periodic(from: .now, by: 1)) { ctx in content(ctx.date) }
    }

    func content(_ now: Date) -> some View {
        let h = hero(at: now, items: m.items)
        let todays = segments(for: now, items: m.items).filter { !$0.isBreak }
        let after = upcomingLessons(after: h?.end ?? now, items: m.items).first
        let endLeft = todays.last.map { $0.end > now ? fmt($0.end.timeIntervalSince(now)) : "—" } ?? "—"
        return ZStack {
            Backdrop()
            ScrollView {
                VStack(spacing: 16) {
                    header(now)
                    heroCard(h, now)
                    HStack(spacing: 16) {
                        mini("Конец уроков", endLeft, "сегодня")
                        mini("Следом", after.map { fmt($0.start.timeIntervalSince(now)) } ?? "—", after?.title ?? "")
                    }
                    lessonList(todays, now)
                }
                .padding()
            }
        }
    }

    func header(_ now: Date) -> some View {
        HStack(spacing: 12) {
            AvatarView(size: 46)
            VStack(alignment: .leading, spacing: 2) {
                Text(name.isEmpty ? "Привет!" : "Привет, \(name)").font(.headline)
                Text("\(dayNames[cal.component(.weekday, from: now)]), \(hm(now))")
                    .font(.caption).foregroundStyle(.white.opacity(0.6))
            }
            Spacer()
        }
        .padding(.horizontal, 6)
    }

    func heroCard(_ h: Segment?, _ now: Date) -> some View {
        VStack(spacing: 10) {
            if let h {
                Text(h.label.uppercased()).font(.caption.weight(.semibold)).tracking(3)
                    .foregroundStyle(.white.opacity(0.6))
                Text(fmt(h.end.timeIntervalSince(now)))
                    .font(.system(size: 66, weight: .bold, design: .rounded)).monospacedDigit()
                    .minimumScaleFactor(0.45).lineLimit(1)
                    .contentTransition(.numericText())
                Text(h.title).font(.title2.bold()).multilineTextAlignment(.center)
                Text(h.subtitle).foregroundStyle(.white.opacity(0.6))
                if h.start < now {
                    ProgressView(value: min(1, max(0, now.timeIntervalSince(h.start) / h.end.timeIntervalSince(h.start))))
                        .tint(.white).padding(.top, 6)
                }
            } else {
                Text("Расписание пустое").font(.title3.bold())
                Text("Добавь уроки на вкладке «Расписание»").foregroundStyle(.white.opacity(0.6))
            }
            if h != nil {
                Button { withAnimation { island.toggle() } } label: {
                    Label(island ? "Таймер в острове" : "Вывести в остров", systemImage: "capsule.fill")
                        .font(.footnote.weight(.semibold))
                        .padding(.horizontal, 14).padding(.vertical, 8)
                        .background(Capsule().fill(Color.white.opacity(island ? 0.22 : 0.1)))
                }
                .buttonStyle(.plain).padding(.top, 6)
            }
        }
        .frame(maxWidth: .infinity)
        .padding(26)
        .glass(38)
    }

    func mini(_ t: String, _ v: String, _ s: String) -> some View {
        VStack(spacing: 4) {
            Text(t.uppercased()).font(.caption2.weight(.semibold)).tracking(1.5).foregroundStyle(.white.opacity(0.55))
            Text(v).font(.system(size: 24, weight: .bold, design: .rounded)).monospacedDigit()
                .minimumScaleFactor(0.5).lineLimit(1)
            Text(s).font(.caption).foregroundStyle(.white.opacity(0.55)).lineLimit(1)
        }
        .frame(maxWidth: .infinity).padding(.vertical, 18).padding(.horizontal, 8)
        .glass(28)
    }

    func lessonList(_ ls: [Segment], _ now: Date) -> some View {
        VStack(spacing: 0) {
            if ls.isEmpty {
                Text("Сегодня уроков нет").foregroundStyle(.white.opacity(0.6)).padding()
            }
            ForEach(ls) { s in
                HStack {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(s.title).font(.headline)
                        Text("\(hm(s.start))–\(hm(s.end))").font(.caption).foregroundStyle(.white.opacity(0.55))
                    }
                    Spacer()
                    status(s, now)
                }
                .padding(.vertical, 12)
                .opacity(s.end <= now ? 0.35 : 1)
                if s.id != ls.last?.id { Divider().overlay(Color.white.opacity(0.12)) }
            }
        }
        .padding(.horizontal, 20).padding(.vertical, 8)
        .glass(32)
    }

    @ViewBuilder func status(_ s: Segment, _ now: Date) -> some View {
        if s.start > now {
            VStack(alignment: .trailing, spacing: 1) {
                Text("через").font(.caption2).foregroundStyle(.white.opacity(0.55))
                Text(fmt(s.start.timeIntervalSince(now))).font(.system(.callout, design: .rounded).bold()).monospacedDigit()
            }
        } else if s.end > now {
            Text("идёт").font(.caption.bold()).padding(.horizontal, 12).padding(.vertical, 6)
                .background(Capsule().fill(Color.white.opacity(0.2)))
        } else {
            Image(systemName: "checkmark").foregroundStyle(.white.opacity(0.5))
        }
    }
}

// MARK: Экран «Расписание» (+ добавление уроков)
struct ScheduleView: View {
    @ObservedObject var m: Model
    @State private var editing: Item?

    var body: some View {
        NavigationStack {
            ZStack(alignment: .bottomTrailing) {
                Backdrop()
                List {
                    ForEach([2, 3, 4, 5, 6, 7, 1], id: \.self) { d in
                        let rows = m.items.filter { $0.day == d }.sorted { $0.start < $1.start }
                        if !rows.isEmpty {
                            Section(dayNames[d]) {
                                ForEach(rows) { it in
                                    Button { editing = it } label: {
                                        HStack {
                                            Text(it.name)
                                            Spacer()
                                            Text("\(mm(it.start))–\(mm(it.end))").foregroundStyle(.white.opacity(0.55))
                                        }
                                    }
                                    .foregroundStyle(.white)
                                    .listRowBackground(Color.white.opacity(0.08))
                                }
                                .onDelete { idx in
                                    let ids = idx.map { rows[$0].id }
                                    m.items.removeAll { ids.contains($0.id) }
                                }
                            }
                        }
                    }
                }
                .scrollContentBackground(.hidden)

                Button {
                    editing = Item(day: cal.component(.weekday, from: .now), name: "", start: 510, end: 550)
                } label: {
                    Image(systemName: "plus").font(.title2.weight(.semibold)).foregroundStyle(.white)
                        .frame(width: 62, height: 62)
                }
                .buttonStyle(.plain)
                .glassCircle()
                .padding(20)
            }
            .navigationTitle("Расписание")
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Menu {
                        Button(role: .destructive) { m.items = defaultItems } label: {
                            Label("Сбросить к стандартному", systemImage: "arrow.counterclockwise")
                        }
                    } label: { Image(systemName: "ellipsis.circle") }
                }
            }
            .sheet(item: $editing) { it in
                ItemEditor(item: it) { saved in
                    if let i = m.items.firstIndex(where: { $0.id == saved.id }) { m.items[i] = saved }
                    else { m.items.append(saved) }
                }
            }
        }
    }
}

struct ItemEditor: View {
    @State var item: Item
    let onSave: (Item) -> Void
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            Form {
                TextField("Предмет", text: $item.name)
                Picker("День", selection: $item.day) {
                    ForEach([2, 3, 4, 5, 6, 7, 1], id: \.self) { Text(dayNames[$0]).tag($0) }
                }
                DatePicker("Начало", selection: bind(\.start), displayedComponents: .hourAndMinute)
                DatePicker("Конец", selection: bind(\.end), displayedComponents: .hourAndMinute)
            }
            .navigationTitle("Урок")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Отмена") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Готово") { onSave(item); dismiss() }
                        .disabled(item.name.trimmingCharacters(in: .whitespaces).isEmpty || item.end <= item.start)
                }
            }
        }
        .presentationDetents([.medium, .large])
    }

    func bind(_ kp: WritableKeyPath<Item, Int>) -> Binding<Date> {
        Binding(
            get: { cal.date(byAdding: .minute, value: item[keyPath: kp], to: cal.startOfDay(for: .now))! },
            set: { let c = cal.dateComponents([.hour, .minute], from: $0); item[keyPath: kp] = c.hour! * 60 + c.minute! }
        )
    }
}

// MARK: Профиль
struct AvatarView: View {
    var size: CGFloat
    @AppStorage("avatar") private var avatar = Data()
    @AppStorage("name") private var name = ""

    var body: some View {
        Group {
            if let ui = UIImage(data: avatar) {
                Image(uiImage: ui).resizable().scaledToFill()
            } else {
                Text(name.first.map { String($0).uppercased() } ?? "?")
                    .font(.system(size: size * 0.42, weight: .bold, design: .rounded))
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .background(LinearGradient(colors: [.blue, .purple], startPoint: .topLeading, endPoint: .bottomTrailing))
            }
        }
        .frame(width: size, height: size)
        .clipShape(Circle())
        .overlay(Circle().stroke(Color.white.opacity(0.25), lineWidth: 1))
    }
}

struct ProfileView: View {
    @ObservedObject var m: Model
    @AppStorage("name") private var name = ""
    @AppStorage("cls") private var cls = ""
    @AppStorage("avatar") private var avatar = Data()
    @AppStorage("island") private var island = true
    @AppStorage("notes") private var notes = true
    @State private var pick: PhotosPickerItem?

    var body: some View {
        let todayCount = m.items.filter { $0.day == cal.component(.weekday, from: .now) }.count
        let hours = Double(m.items.reduce(0) { $0 + ($1.end - $1.start) }) / 60
        return ZStack {
            Backdrop()
            ScrollView {
                VStack(spacing: 18) {
                    PhotosPicker(selection: $pick, matching: .images) {
                        AvatarView(size: 120)
                            .overlay(alignment: .bottomTrailing) {
                                Image(systemName: "camera.fill").font(.caption).foregroundStyle(.white)
                                    .padding(9).background(Circle().fill(Color.black.opacity(0.65)))
                            }
                    }
                    .padding(.top, 20)
                    Text(name.isEmpty ? "Твой профиль" : name).font(.title2.bold())
                    if !cls.isEmpty { Text(cls).foregroundStyle(.white.opacity(0.6)) }

                    VStack(spacing: 0) {
                        TextField("Имя", text: $name).padding(.vertical, 12)
                        Divider().overlay(Color.white.opacity(0.12))
                        TextField("Класс", text: $cls).padding(.vertical, 12)
                    }
                    .padding(.horizontal, 20).glass(28)

                    HStack(spacing: 12) {
                        stat("\(todayCount)", "сегодня")
                        stat("\(m.items.count)", "в неделю")
                        stat(String(format: "%.1f", hours), "часов")
                    }

                    VStack(spacing: 0) {
                        Toggle("Таймер в Dynamic Island", isOn: $island).padding(.vertical, 12)
                        Divider().overlay(Color.white.opacity(0.12))
                        Toggle("Уведомления о перемене", isOn: $notes).padding(.vertical, 12)
                    }
                    .padding(.horizontal, 20).glass(28)
                }
                .padding()
            }
        }
        .onChange(of: pick) { item in
            Task { @MainActor in
                if let d = try? await item?.loadTransferable(type: Data.self), let ui = UIImage(data: d) {
                    avatar = squareJPEG(ui)
                }
            }
        }
    }

    func stat(_ v: String, _ t: String) -> some View {
        VStack(spacing: 2) {
            Text(v).font(.system(size: 26, weight: .bold, design: .rounded))
            Text(t).font(.caption).foregroundStyle(.white.opacity(0.6))
        }
        .frame(maxWidth: .infinity).padding(.vertical, 16).glass(24)
    }

    func squareJPEG(_ ui: UIImage) -> Data {
        let s: CGFloat = 300
        let img = UIGraphicsImageRenderer(size: CGSize(width: s, height: s)).image { _ in
            let k = max(s / ui.size.width, s / ui.size.height)
            let w = ui.size.width * k, h = ui.size.height * k
            ui.draw(in: CGRect(x: (s - w) / 2, y: (s - h) / 2, width: w, height: h))
        }
        return img.jpegData(compressionQuality: 0.8) ?? Data()
    }
}
