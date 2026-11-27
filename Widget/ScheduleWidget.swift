import WidgetKit
import SwiftUI
import AppIntents

// MARK: - Настройки виджета (долгое нажатие на виджет → «Изменить виджет»)

struct ConfigIntent: WidgetConfigurationIntent {
    static var title: LocalizedStringResource = "Расписание ДГТУ"
    static var description = IntentDescription("Ссылка на расписание группы и номер подгруппы.")

    @Parameter(title: "Ссылка или код группы", default: "73332")
    var group: String

    @Parameter(title: "Подгруппа (0 — все)", default: 0)
    var subgroup: Int
}

// MARK: - Запись в ленте виджета

struct ScheduleEntry: TimelineEntry {
    let date: Date          // момент, когда iOS сама покажет эту запись
    let lessons: [Lesson]   // все пары (виджет сам выберет нужные на момент date)
    let message: String?    // подсказка или ошибка вместо расписания
}

// MARK: - Поставщик данных

struct Provider: AppIntentTimelineProvider {
    typealias Entry = ScheduleEntry
    typealias Intent = ConfigIntent

    func placeholder(in context: Context) -> ScheduleEntry {
        ScheduleEntry(date: Date(), lessons: SampleData.lessons(), message: nil)
    }

    func snapshot(for configuration: ConfigIntent, in context: Context) async -> ScheduleEntry {
        if context.isPreview { return placeholder(in: context) }
        let result = await load(configuration)
        return ScheduleEntry(date: Date(), lessons: result.lessons, message: result.message)
    }

    func timeline(for configuration: ConfigIntent, in context: Context) async -> Timeline<ScheduleEntry> {
        let result = await load(configuration)
        let now = Date()
        let horizon = now.addingTimeInterval(3 * 24 * 3600)

        // Заранее готовим записи на каждый важный момент: начало и конец каждой пары
        // и полночь (чтобы «Завтра» сменилось на «Сегодня»). iOS переключит их сама,
        // точно по времени, не запуская наш код.
        var times: Set<Date> = [now]
        for lesson in result.lessons {
            for t in [lesson.start, lesson.end] where t > now && t < horizon {
                times.insert(t)
            }
        }
        let cal = Moscow.calendar
        var midnight = cal.startOfDay(for: now)
        for _ in 0..<4 {
            if let next = cal.date(byAdding: .day, value: 1, to: midnight) {
                midnight = next
                if midnight < horizon { times.insert(midnight) }
            }
        }

        let entries = times.sorted().map {
            ScheduleEntry(date: $0, lessons: result.lessons, message: result.message)
        }
        // Через 4 часа просим iOS обновить данные с сайта (замены, переносы)
        return Timeline(entries: entries, policy: .after(now.addingTimeInterval(4 * 3600)))
    }

    /// Грузит расписание; без сети берёт последнюю сохранённую копию.
    private func load(_ config: ConfigIntent) async -> (lessons: [Lesson], message: String?) {
        guard let groupID = parseGroupID(config.group) else {
            return ([], "Нажмите и удерживайте виджет → «Изменить виджет» и вставьте ссылку на расписание")
        }
        let subgroup = min(max(config.subgroup, 0), 9)
        let cacheKey = "cache_\(groupID)"
        do {
            let fetched = try await ScheduleAPI.fetchLessons(groupID: groupID)
            Cache.save(fetched.lessons, key: cacheKey)
            return (visibleLessons(fetched.lessons, subgroup: subgroup), nil)
        } catch {
            if let cached = Cache.load(key: cacheKey) {
                return (visibleLessons(cached, subgroup: subgroup), nil)
            }
            return ([], "Не удалось загрузить расписание")
        }
    }
}

// MARK: - Внешний вид

struct ScheduleView: View {
    @Environment(\.widgetFamily) private var family
    let entry: ScheduleEntry

    private let accent = Color.orange

    var body: some View {
        let plan = makePlan(lessons: entry.lessons, at: entry.date)
        content(plan)
            .containerBackground(.fill.tertiary, for: .widget)
    }

    private func running(_ lesson: Lesson) -> Bool {
        isLessonRunning(lesson, at: entry.date)
    }

    private func marker(_ lesson: Lesson) -> String {
        running(lesson) ? "▶ " : ""
    }

    @ViewBuilder
    private func content(_ plan: DayPlan?) -> some View {
        switch family {
        case .accessoryInline:
            inline(plan)
        case .accessoryCircular:
            circular(plan)
        case .accessoryRectangular:
            rectangular(plan)
        default:
            home(plan)
        }
    }

    // MARK: Экран блокировки

    @ViewBuilder
    private func inline(_ plan: DayPlan?) -> some View {
        if let lesson = plan?.lessons.first {
            Text("\(marker(lesson))\(lesson.from) · \(lesson.room)")
        } else {
            Text(entry.message == nil ? "Пар нет" : "Нет данных")
        }
    }

    @ViewBuilder
    private func circular(_ plan: DayPlan?) -> some View {
        if let lesson = plan?.lessons.first {
            Text(lesson.from)
                .font(.headline)
                .widgetAccentable()
        } else {
            Text("—")
        }
    }

    @ViewBuilder
    private func rectangular(_ plan: DayPlan?) -> some View {
        if let lesson = plan?.lessons.first {
            VStack(alignment: .leading, spacing: 1) {
                Text("\(marker(lesson))\(lesson.from)–\(lesson.to) · \(lesson.room)")
                    .font(.headline)
                    .widgetAccentable()
                Text(lesson.name)
                    .font(.caption)
                    .lineLimit(2)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        } else {
            Text(entry.message ?? "Пар больше нет")
                .font(.caption)
        }
    }

    // MARK: Главный экран

    @ViewBuilder
    private func home(_ plan: DayPlan?) -> some View {
        if let plan = plan {
            let limit = family == .systemSmall ? 2 : (family == .systemLarge ? 7 : 4)
            VStack(alignment: .leading, spacing: family == .systemLarge ? 8 : 5) {
                Text(plan.label)
                    .font(.subheadline.bold())
                    .foregroundStyle(accent)
                ForEach(plan.lessons.prefix(limit)) { lesson in
                    if family == .systemSmall {
                        smallRow(lesson)
                    } else {
                        wideRow(lesson)
                    }
                }
                Spacer(minLength: 0)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        } else {
            Text(entry.message ?? "Пар больше нет")
                .font(.subheadline)
                .foregroundStyle(.secondary)
        }
    }

    private func smallRow(_ lesson: Lesson) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            Text("\(marker(lesson))\(lesson.from) · \(lesson.room)")
                .font(.caption.bold())
                .foregroundStyle(running(lesson) ? accent : .primary)
            Text(lesson.name)
                .font(.caption2)
                .foregroundStyle(.secondary)
                .lineLimit(1)
        }
    }

    private func wideRow(_ lesson: Lesson) -> some View {
        HStack(spacing: 8) {
            Text("\(marker(lesson))\(lesson.from)")
                .font(.footnote.bold())
                .foregroundStyle(running(lesson) ? accent : .primary)
            Text(lesson.name)
                .font(.footnote)
                .lineLimit(1)
            Spacer(minLength: 4)
            Text(lesson.room)
                .font(.footnote.bold())
                .foregroundStyle(accent)
        }
    }
}

// MARK: - Виджет и точка входа

struct ScheduleWidget: Widget {
    let kind = "ScheduleWidget"

    var body: some WidgetConfiguration {
        AppIntentConfiguration(kind: kind, intent: ConfigIntent.self, provider: Provider()) { entry in
            ScheduleView(entry: entry)
        }
        .configurationDisplayName("Расписание ДГТУ")
        .description("Ближайшие пары: время и аудитория.")
        .supportedFamilies([
            .systemSmall, .systemMedium, .systemLarge,
            .accessoryInline, .accessoryCircular, .accessoryRectangular,
        ])
    }
}

@main
struct DGTUWidgetBundle: WidgetBundle {
    var body: some Widget {
        ScheduleWidget()
    }
}
