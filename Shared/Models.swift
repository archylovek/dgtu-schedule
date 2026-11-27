import Foundation

// MARK: - Модель пары

struct Lesson: Codable, Identifiable, Hashable {
    let id: Int
    let start: Date
    let end: Date
    let from: String      // "10:15" — время начала в том виде, как его отдаёт сайт
    let to: String        // "11:50"
    let name: String
    let room: String
    let teacher: String
    let subgroup: Int     // 0 — пара для всей группы
}

// Университет живёт по московскому времени, поэтому все даты разбираем в нём,
// даже если телефон стоит в другом часовом поясе.
enum Moscow {
    static let timeZone = TimeZone(identifier: "Europe/Moscow")!

    static var calendar: Calendar {
        var c = Calendar(identifier: .gregorian)
        c.timeZone = timeZone
        c.locale = Locale(identifier: "ru_RU")
        return c
    }

    static func formatter(_ format: String) -> DateFormatter {
        let f = DateFormatter()
        f.locale = Locale(identifier: "ru_RU")
        f.timeZone = timeZone
        f.dateFormat = format
        return f
    }
}

// MARK: - Ссылка на расписание -> код группы

/// Достаёт код группы из ссылки (…/Rasp/Group/73332, …idGroup=73332) или из просто числа.
func parseGroupID(_ text: String) -> Int? {
    let t = text.trimmingCharacters(in: .whitespacesAndNewlines)
    let patterns = [#"Group/(\d+)"#, #"idGroup=(\d+)"#, #"^(\d{3,})$"#]
    for pattern in patterns {
        if let range = t.range(of: pattern, options: [.regularExpression, .caseInsensitive]) {
            let digits = t[range].filter { $0.isNumber }
            if let n = Int(digits) { return n }
        }
    }
    return nil
}

/// Оставляет пары своей подгруппы и пары для всей группы. subgroup == 0 — показать всё.
func visibleLessons(_ lessons: [Lesson], subgroup: Int) -> [Lesson] {
    lessons.filter { subgroup == 0 || $0.subgroup == 0 || $0.subgroup == subgroup }
}
