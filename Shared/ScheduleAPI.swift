import Foundation

// MARK: - Ответ сервера (в JSON ключи на русском)

private struct APIResponse: Decodable {
    let data: APIData
}

private struct APIData: Decodable {
    let rasp: [APILesson]
    let info: APIInfo?
}

private struct APIInfo: Decodable {
    let group: APIGroup?
}

private struct APIGroup: Decodable {
    let name: String?
}

private struct APILesson: Decodable {
    let id: Int
    let startText: String
    let endText: String
    let from: String
    let to: String
    let discipline: String
    let room: String?
    let teacherFIO: String?
    let teacher: String?
    let subgroupNumber: Int?

    enum CodingKeys: String, CodingKey {
        case id = "код"
        case startText = "датаНачала"
        case endText = "датаОкончания"
        case from = "начало"
        case to = "конец"
        case discipline = "дисциплина"
        case room = "аудитория"
        case teacherFIO = "фиоПреподавателя"
        case teacher = "преподаватель"
        case subgroupNumber = "номерПодгруппы"
    }

    func toLesson() -> Lesson? {
        let parser = Moscow.formatter("yyyy-MM-dd'T'HH:mm:ss")
        parser.locale = Locale(identifier: "en_US_POSIX")
        guard let start = parser.date(from: startText),
              let end = parser.date(from: endText) else { return nil }

        // Подгруппа указана в названии: «…, п/г 2»
        var sub = subgroupNumber ?? 0
        if let r = discipline.range(of: #"п/г\s*\d"#, options: .regularExpression) {
            let digits = discipline[r].filter { $0.isNumber }
            if let n = Int(digits) { sub = n }
        }
        let cleanName = discipline
            .replacingOccurrences(of: #",\s*п/г\s*\d"#, with: "", options: .regularExpression)
            .trimmingCharacters(in: .whitespaces)

        let roomText = (room ?? "").isEmpty ? "—" : (room ?? "—")
        return Lesson(
            id: id,
            start: start,
            end: end,
            from: from,
            to: to,
            name: cleanName,
            room: roomText,
            teacher: teacherFIO ?? teacher ?? "",
            subgroup: sub
        )
    }
}

// MARK: - Загрузка

enum ScheduleAPI {
    static let baseURL = "https://edu.donstu.ru/api/Rasp"

    /// Одна неделя, в которую попадает date.
    static func fetchWeek(groupID: Int, date: Date) async throws -> (lessons: [Lesson], groupName: String) {
        let dayFormatter = Moscow.formatter("yyyy-MM-dd")
        dayFormatter.locale = Locale(identifier: "en_US_POSIX")

        var components = URLComponents(string: baseURL)!
        components.queryItems = [
            URLQueryItem(name: "idGroup", value: String(groupID)),
            URLQueryItem(name: "sdate", value: dayFormatter.string(from: date)),
        ]
        var request = URLRequest(url: components.url!)
        request.timeoutInterval = 8   // не ждать долго: виджету на обновление дают считанные секунды

        let (data, _) = try await URLSession.shared.data(for: request)
        let response = try JSONDecoder().decode(APIResponse.self, from: data)
        let lessons = response.data.rasp.compactMap { $0.toLesson() }
        return (lessons, response.data.info?.group?.name ?? "")
    }

    /// Эта и следующая неделя вместе.
    static func fetchLessons(groupID: Int) async throws -> (lessons: [Lesson], groupName: String) {
        let now = Date()
        let nextWeek = now.addingTimeInterval(7 * 24 * 3600)

        async let first = fetchWeek(groupID: groupID, date: now)
        async let second = fetchWeek(groupID: groupID, date: nextWeek)

        let week1 = try await first
        let week2 = try? await second   // если следующая неделя не загрузилась — не страшно

        var byID: [Int: Lesson] = [:]
        for lesson in week1.lessons + (week2?.lessons ?? []) { byID[lesson.id] = lesson }
        let all = byID.values.sorted { $0.start < $1.start }

        var name = week1.groupName
        if name.isEmpty { name = week2?.groupName ?? "" }
        return (all, name)
    }
}

// MARK: - Копия расписания на случай, когда сети нет

enum Cache {
    static func save(_ lessons: [Lesson], key: String) {
        if let data = try? JSONEncoder().encode(lessons) {
            UserDefaults.standard.set(data, forKey: key)
        }
    }

    static func load(key: String) -> [Lesson]? {
        guard let data = UserDefaults.standard.data(forKey: key) else { return nil }
        return try? JSONDecoder().decode([Lesson].self, from: data)
    }
}
