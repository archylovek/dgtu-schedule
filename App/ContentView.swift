import SwiftUI
import WidgetKit

struct ContentView: View {
    @AppStorage("link") private var link = "https://lk.donstu.ru/WebApp/#/Rasp/Group/73332"
    @AppStorage("subgroup") private var subgroup = 0

    @State private var lessons: [Lesson] = []
    @State private var groupName = ""
    @State private var status = ""
    @State private var isLoading = false

    var body: some View {
        NavigationStack {
            List {
                Section("Расписание группы") {
                    TextField("Ссылка на расписание", text: $link, axis: .vertical)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                    Picker("Подгруппа", selection: $subgroup) {
                        Text("Все").tag(0)
                        ForEach(1...4, id: \.self) { Text("\($0)").tag($0) }
                    }
                    Button {
                        Task { await load() }
                    } label: {
                        if isLoading {
                            ProgressView()
                        } else {
                            Text("Загрузить расписание")
                        }
                    }
                    .disabled(isLoading)
                }

                if !status.isEmpty {
                    Section { Text(status).foregroundStyle(.secondary) }
                }

                Section("Виджет") {
                    Text("Добавьте виджет на главный экран или экран блокировки. Чтобы указать группу и подгруппу, нажмите на виджет и удерживайте → «Изменить виджет».")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                }

                ForEach(days, id: \.start) { day in
                    Section(header: Text(dayTitle(day.start))) {
                        ForEach(day.lessons) { lesson in
                            row(lesson)
                        }
                    }
                }
            }
            .navigationTitle(groupName.isEmpty ? "Пары ДГТУ" : groupName)
            .task { await load() }
        }
    }

    // MARK: Список пар по дням

    private struct Day {
        let start: Date
        let lessons: [Lesson]
    }

    private var days: [Day] {
        let cal = Moscow.calendar
        let now = Date()
        let visible = visibleLessons(lessons, subgroup: subgroup).filter { $0.end > now }
        let grouped = Dictionary(grouping: visible) { cal.startOfDay(for: $0.start) }
        return grouped.keys.sorted().map { key in
            Day(start: key, lessons: (grouped[key] ?? []).sorted { $0.start < $1.start })
        }
    }

    private func dayTitle(_ date: Date) -> String {
        let text = Moscow.formatter("EEEE, d MMMM").string(from: date)
        return text.prefix(1).uppercased() + text.dropFirst()
    }

    private func row(_ lesson: Lesson) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            HStack {
                Text("\(lesson.from)–\(lesson.to)")
                    .font(.subheadline.bold())
                Spacer()
                Text(lesson.room)
                    .font(.subheadline.bold())
                    .foregroundStyle(.orange)
            }
            Text(lesson.name)
                .font(.subheadline)
            if !lesson.teacher.isEmpty {
                Text(lesson.teacher)
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
        .padding(.vertical, 2)
    }

    // MARK: Загрузка

    private func load() async {
        guard let groupID = parseGroupID(link) else {
            status = "Не нашёл код группы в ссылке. Она должна выглядеть так: …/Rasp/Group/73332"
            return
        }
        isLoading = true
        defer { isLoading = false }
        do {
            let result = try await ScheduleAPI.fetchLessons(groupID: groupID)
            lessons = result.lessons
            groupName = result.groupName
            status = result.lessons.isEmpty ? "На ближайшие две недели пар нет." : ""
            WidgetCenter.shared.reloadAllTimelines()
        } catch {
            status = "Не удалось загрузить расписание. Проверьте интернет и ссылку."
        }
    }
}
