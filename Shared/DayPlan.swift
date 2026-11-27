import Foundation

/// Что показывать в заданный момент: ближайший день, в котором ещё остались пары.
struct DayPlan {
    let label: String       // «Сегодня», «Завтра» или «пн 30.11»
    let lessons: [Lesson]   // пары этого дня, которые ещё не закончились
}

func makePlan(lessons: [Lesson], at date: Date) -> DayPlan? {
    let cal = Moscow.calendar
    let upcoming = lessons.filter { $0.end > date }.sorted { $0.start < $1.start }
    guard let first = upcoming.first else { return nil }

    let dayLessons = upcoming.filter { cal.isDate($0.start, inSameDayAs: first.start) }

    let label: String
    if cal.isDate(first.start, inSameDayAs: date) {
        label = "Сегодня"
    } else if let tomorrow = cal.date(byAdding: .day, value: 1, to: date),
              cal.isDate(first.start, inSameDayAs: tomorrow) {
        label = "Завтра"
    } else {
        label = Moscow.formatter("EE dd.MM").string(from: first.start)
    }
    return DayPlan(label: label, lessons: dayLessons)
}

func isLessonRunning(_ lesson: Lesson, at date: Date) -> Bool {
    lesson.start <= date && date < lesson.end
}

// Примерные данные для предпросмотра виджета в галерее виджетов
enum SampleData {
    static func lessons() -> [Lesson] {
        let cal = Moscow.calendar
        let day = cal.startOfDay(for: Date())
        func at(_ h: Int, _ m: Int) -> Date {
            cal.date(bySettingHour: h, minute: m, second: 0, of: day) ?? day
        }
        return [
            Lesson(id: 1, start: at(8, 30), end: at(10, 5), from: "08:30", to: "10:05",
                   name: "пр Высшая математика", room: "10-310", teacher: "", subgroup: 0),
            Lesson(id: 2, start: at(10, 15), end: at(11, 50), from: "10:15", to: "11:50",
                   name: "лек Информатика", room: "10-334", teacher: "", subgroup: 0),
            Lesson(id: 3, start: at(12, 0), end: at(13, 35), from: "12:00", to: "13:35",
                   name: "пр История России", room: "10-301", teacher: "", subgroup: 0),
        ]
    }
}
