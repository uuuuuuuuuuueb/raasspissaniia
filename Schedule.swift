import Foundation
import ActivityKit

let cal = Calendar.current

// Звонки: номер урока -> (час, мин начала, час, мин конца). 9 = доп. занятие в 15:10
let bells: [Int: (Int, Int, Int, Int)] = [
    1: (8, 30, 9, 10), 2: (9, 20, 10, 0), 3: (10, 15, 10, 55), 4: (11, 10, 11, 50),
    5: (12, 0, 12, 40), 6: (12, 45, 13, 25), 7: (13, 30, 14, 10), 8: (14, 20, 15, 0),
    9: (15, 10, 15, 50)
]

// Расписание: weekday (2 = пн ... 6 = пт) -> [(номер звонка, предмет)]
let week: [Int: [(Int, String)]] = [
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

struct Segment: Codable, Hashable, Identifiable {
    var title: String
    var subtitle: String
    var start: Date
    var end: Date
    var isBreak: Bool
    var id: Date { start }
    var range: ClosedRange<Date> { start...end }
    var label: String { isBreak ? "до урока" : "до перемены" }
}

struct LessonAttributes: ActivityAttributes {
    typealias ContentState = Segment
}

func segments(for day: Date) -> [Segment] {
    guard let ls = week[cal.component(.weekday, from: day)] else { return [] }
    let d0 = cal.startOfDay(for: day)
    func t(_ h: Int, _ m: Int) -> Date { cal.date(bySettingHour: h, minute: m, second: 0, of: d0)! }
    let items: [(Int, String, Date, Date)] = ls.compactMap { n, name in
        guard let b = bells[n] else { return nil }
        return (n, name, t(b.0, b.1), t(b.2, b.3))
    }
    var out: [Segment] = []
    if let f = items.first {
        out.append(Segment(title: "До уроков", subtitle: "Первый: \(f.1)",
                           start: f.2.addingTimeInterval(-1800), end: f.2, isBreak: true))
    }
    for (i, it) in items.enumerated() {
        out.append(Segment(title: it.1, subtitle: "Урок \(it.0)", start: it.2, end: it.3, isBreak: false))
        if i + 1 < items.count, items[i + 1].2 > it.3 {
            out.append(Segment(title: "Перемена", subtitle: "Дальше: \(items[i + 1].1)",
                               start: it.3, end: items[i + 1].2, isBreak: true))
        }
    }
    return out
}

func segment(at now: Date) -> Segment? {
    segments(for: now).first { $0.start <= now && now < $0.end }
}
