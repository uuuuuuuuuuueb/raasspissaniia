import Foundation
import ActivityKit

let cal = Calendar.current
let dayNames = ["", "Воскресенье", "Понедельник", "Вторник", "Среда", "Четверг", "Пятница", "Суббота"]

struct Item: Codable, Identifiable, Hashable {
    var id = UUID()
    var day: Int      // 1 = вс ... 7 = сб
    var name: String
    var start: Int    // минуты от полуночи
    var end: Int
    var hw: String? = nil   // домашка (Plus)
}

struct Segment: Codable, Hashable, Identifiable {
    var title: String
    var subtitle: String
    var start: Date
    var end: Date
    var isBreak: Bool
    var hw: String = ""
    var id: Date { start }
    var range: ClosedRange<Date> { start...end }
    var label: String { isBreak ? "до урока" : "до перемены" }
    var isLong: Bool { end.timeIntervalSince(start) >= 3600 }
}

struct LessonAttributes: ActivityAttributes {
    typealias ContentState = Segment
}

private let bells: [Int: (Int, Int)] = [
    1: (510, 550), 2: (560, 600), 3: (615, 655), 4: (670, 710),
    5: (720, 760), 6: (765, 805), 7: (810, 850), 8: (860, 900), 9: (910, 950)
]
private let week: [Int: [(Int, String)]] = [
    2: [(1, "Разговоры о важном"), (2, "Физика"), (3, "Физ-ра"), (4, "Алгебра"),
        (5, "Русский язык"), (6, "Русский язык"), (7, "География")],
    3: [(1, "Урок 1"), (2, "Английский"), (3, "Русский язык"), (4, "Физика"),
        (5, "Литература"), (6, "История"), (7, "Химия"), (8, "География")],
    4: [(1, "Биология"), (2, "Алгебра"), (3, "Алгебра"), (4, "ОБЗР"),
        (5, "Литература"), (6, "Физ-ра"), (9, "ОГЭ без проблем")],
    5: [(1, "Россия — мои горизонты"), (2, "Обществознание"), (3, "Английский"), (4, "История"),
        (5, "Геометрия"), (6, "Геометрия"), (7, "Физика"), (8, "ОФП")],
    6: [(1, "Информатика"), (2, "Труд"), (3, "Вероятность и статистика"), (4, "Литература"),
        (5, "Химия"), (6, "Биология"), (7, "Английский")]
]
let defaultItems: [Item] = week.keys.sorted().flatMap { d in
    week[d]!.map { Item(day: d, name: $0.1, start: bells[$0.0]!.0, end: bells[$0.0]!.1) }
}

enum Store {
    static let d = UserDefaults(suiteName: "group.com.example.raspisanie") ?? .standard
    static func load() -> [Item] {
        guard let data = d.data(forKey: "items"),
              let v = try? JSONDecoder().decode([Item].self, from: data) else { return defaultItems }
        return v
    }
    static func save(_ v: [Item]) { d.set(try? JSONEncoder().encode(v), forKey: "items") }
}

func fmt(_ t: TimeInterval) -> String {
    let s = max(0, Int(t.rounded(.up)))
    let d = s / 86400, h = s % 86400 / 3600, m = s % 3600 / 60, c = s % 60
    if d > 0 { return String(format: "%dд %02d:%02d:%02d", d, h, m, c) }
    if h > 0 { return String(format: "%d:%02d:%02d", h, m, c) }
    return String(format: "%02d:%02d", m, c)
}
func hm(_ d: Date) -> String { String(format: "%02d:%02d", cal.component(.hour, from: d), cal.component(.minute, from: d)) }
func mm(_ m: Int) -> String { String(format: "%02d:%02d", m / 60, m % 60) }

private func at(_ day: Date, _ m: Int) -> Date {
    cal.date(byAdding: .minute, value: m, to: cal.startOfDay(for: day))!
}

func segments(for day: Date, items: [Item] = Store.load()) -> [Segment] {
    let wd = cal.component(.weekday, from: day)
    let ls = items.filter { $0.day == wd }.sorted { $0.start < $1.start }
    var out: [Segment] = []
    if let f = ls.first {
        out.append(Segment(title: "До уроков", subtitle: "Первый: \(f.name)",
                           start: at(day, f.start - 30), end: at(day, f.start), isBreak: true))
    }
    for (i, it) in ls.enumerated() {
        out.append(Segment(title: it.name, subtitle: "\(i + 1) урок",
                           start: at(day, it.start), end: at(day, it.end), isBreak: false, hw: it.hw ?? ""))
        if i + 1 < ls.count, ls[i + 1].start > it.end {
            out.append(Segment(title: "Перемена", subtitle: "Дальше: \(ls[i + 1].name)",
                               start: at(day, it.end), end: at(day, ls[i + 1].start), isBreak: true))
        }
    }
    return out
}

func segment(at now: Date, items: [Item] = Store.load()) -> Segment? {
    segments(for: now, items: items).first { $0.start <= now && now < $0.end }
}

/// Все уроки (без перемен) в ближайшие 8 дней, которые начнутся после `now`
func upcomingLessons(after now: Date, items: [Item] = Store.load()) -> [Segment] {
    (0...7).flatMap { i in segments(for: cal.date(byAdding: .day, value: i, to: now)!, items: items) }
        .filter { !$0.isBreak && $0.start > now }
}

/// Что показывать главным: текущий урок/перемена, а если уроков нет — отсчёт до следующего урока
func hero(at now: Date, items: [Item] = Store.load()) -> Segment? {
    if let s = segment(at: now, items: items) { return s }
    guard let n = upcomingLessons(after: now, items: items).first else { return nil }
    let wd = dayNames[cal.component(.weekday, from: n.start)]
    return Segment(title: n.title, subtitle: "\(wd), \(hm(n.start))", start: now, end: n.start, isBreak: true)
}
