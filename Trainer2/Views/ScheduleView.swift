import SwiftUI

private enum ScheduleMode: String, CaseIterable, Identifiable {
    case day = "День", week = "Неделя", month = "Месяц"
    var id: String { rawValue }
}

struct ScheduleView: View {
    @EnvironmentObject private var store: TrainerStore
    @State private var selectedDate = Calendar.current.startOfDay(for: .now)
    @State private var mode: ScheduleMode = .day
    @State private var editor: ScheduleEditorTarget?
    @State private var showHours = false
    @State private var detail: LegacyRecord?

    private var isoDate: String { Self.iso(selectedDate) }
    private var dayRecords: [LegacyRecord] { records(on: isoDate) }
    private var monthDays: [Date?] {
        let cal = Calendar.current
        guard let interval = cal.dateInterval(of: .month, for: selectedDate),
              let dayRange = cal.range(of: .day, in: .month, for: selectedDate) else { return [] }
        let firstWeekday = cal.component(.weekday, from: interval.start)
        let offset = (firstWeekday + 5) % 7
        return Array(repeating: nil, count: offset) + dayRange.compactMap { day in
            cal.date(byAdding: .day, value: day - 1, to: interval.start)
        }.map(Optional.some)
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 16) {
                    Picker("Период", selection: $mode) {
                        ForEach(ScheduleMode.allCases) { Text($0.rawValue).tag($0) }
                    }.pickerStyle(.segmented)
                    dateNavigator
                    if mode == .month { monthContent }
                    else if mode == .week { weekContent }
                    else { dayContent }
                }.padding(16)
            }
            .background(Color(uiColor: .systemGroupedBackground))
            .navigationTitle("Расписание")
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button("Сегодня") { selectedDate = Calendar.current.startOfDay(for: .now) }
                }
                ToolbarItem(placement: .topBarTrailing) {
                    Button { showHours = true } label: { Image(systemName: "clock.badge.gearshape") }
                }
                ToolbarItem(placement: .topBarTrailing) {
                    Button { editor = ScheduleEditorTarget(id: nil, date: isoDate, time: "10:00") } label: { Image(systemName: "plus.circle.fill").font(.title3) }
                        .tint(TrainerStyle.accent)
                }
            }
            .sheet(item: $editor) { target in
                ScheduleEditorView(target: target).environmentObject(store)
            }
            .sheet(isPresented: $showHours) { ScheduleHoursView().environmentObject(store) }
            .sheet(item: $detail) { record in
                ScheduleDetailView(recordID: record.id) { id in
                    detail = nil
                    editor = ScheduleEditorTarget(id: id, date: record.fields["date"]?.string ?? isoDate,
                                                  time: record.fields["time"]?.string ?? "10:00")
                }
                .environmentObject(store)
            }
        }
    }

    private var dateNavigator: some View {
        HStack {
            Button { shift(-1) } label: { Image(systemName: "chevron.left").font(.headline).frame(width: 40, height: 40) }
            Spacer()
            VStack(spacing: 3) {
                Text(navigationTitle).font(.headline)
                Text(mode == .day ? selectedDate.formatted(.dateTime.weekday(.wide)) : selectedDate.formatted(.dateTime.year()))
                    .font(.caption).foregroundStyle(.secondary)
            }
            Spacer()
            Button { shift(1) } label: { Image(systemName: "chevron.right").font(.headline).frame(width: 40, height: 40) }
        }
        .padding(.horizontal, 8).background(.background, in: RoundedRectangle(cornerRadius: 15))
    }

    private var navigationTitle: String {
        switch mode {
        case .day: return selectedDate.formatted(.dateTime.day().month(.wide))
        case .week:
            let start = weekStart(selectedDate)
            let end = Calendar.current.date(byAdding: .day, value: 6, to: start) ?? start
            return "\(start.formatted(.dateTime.day().month(.abbreviated))) – \(end.formatted(.dateTime.day().month(.abbreviated)))"
        case .month: return selectedDate.formatted(.dateTime.month(.wide).year())
        }
    }

    private var monthContent: some View {
        VStack(spacing: 10) {
            HStack {
                ForEach(["Пн", "Вт", "Ср", "Чт", "Пт", "Сб", "Вс"], id: \.self) { day in
                    Text(day).font(.caption.weight(.semibold)).foregroundStyle(.secondary).frame(maxWidth: .infinity)
                }
            }
            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 5), count: 7), spacing: 7) {
                ForEach(Array(monthDays.enumerated()), id: \.offset) { _, date in
                    if let date {
                        let dateISO = Self.iso(date)
                        let count = records(on: dateISO).filter { status($0) != "cancelled" }.count
                        Button { selectedDate = date; mode = .day } label: {
                            VStack(spacing: 5) {
                                Text("\(Calendar.current.component(.day, from: date))")
                                    .font(.subheadline.weight(Self.iso(date) == isoDate ? .bold : .regular))
                                Circle().fill(count > 0 ? TrainerStyle.accent : .clear).frame(width: 5, height: 5)
                            }
                            .frame(maxWidth: .infinity).frame(height: 45)
                            .background(Self.iso(date) == isoDate ? TrainerStyle.accent.opacity(0.16) : Color(uiColor: .secondarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: 10))
                            .overlay(RoundedRectangle(cornerRadius: 10).stroke(Self.isToday(date) ? TrainerStyle.accent : .clear, lineWidth: 1.3))
                        }.buttonStyle(.plain).foregroundStyle(.primary)
                    } else { Color.clear.frame(height: 45) }
                }
            }
            HStack(spacing: 12) {
                Circle().fill(TrainerStyle.accent).frame(width: 7, height: 7)
                Text("Есть занятия").font(.caption).foregroundStyle(.secondary)
                Spacer()
                Text("Выберите день для просмотра").font(.caption).foregroundStyle(.secondary)
            }.padding(.top, 4)
        }.padding(14).background(.background, in: RoundedRectangle(cornerRadius: 18))
    }

    private var weekContent: some View {
        let start = weekStart(selectedDate)
        return VStack(spacing: 10) {
            ForEach(0..<7, id: \.self) { offset in
                if let date = Calendar.current.date(byAdding: .day, value: offset, to: start) {
                    let recordsToday = records(on: Self.iso(date))
                    Button { selectedDate = date; mode = .day } label: {
                        HStack(spacing: 12) {
                            VStack(spacing: 2) {
                                Text(date.formatted(.dateTime.weekday(.abbreviated))).font(.caption).foregroundStyle(.secondary)
                                Text(date.formatted(.dateTime.day())).font(.title3.bold())
                            }.frame(width: 48, height: 52)
                            VStack(alignment: .leading, spacing: 4) {
                                Text(recordsToday.isEmpty ? "Нет записей" : "\(recordsToday.count) занятий")
                                    .font(.subheadline.weight(.semibold))
                                if !recordsToday.isEmpty {
                                    Text(recordsToday.prefix(2).map { "\($0.fields["time"]?.string ?? "")  ·  \($0.fields["clientName"]?.string ?? $0.name)" }.joined(separator: "\n"))
                                        .font(.caption).foregroundStyle(.secondary).lineLimit(2).multilineTextAlignment(.leading)
                                }
                            }
                            Spacer()
                            Image(systemName: "chevron.right").font(.caption).foregroundStyle(.tertiary)
                        }
                        .padding(11).frame(maxWidth: .infinity, alignment: .leading)
                        .background(Self.iso(date) == isoDate ? TrainerStyle.accent.opacity(0.12) : Color(uiColor: .secondarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: 14))
                    }.buttonStyle(.plain).foregroundStyle(.primary)
                }
            }
        }
    }

    private var dayContent: some View {
        let hours = hoursFor(selectedDate)
        return VStack(spacing: 12) {
            HStack(spacing: 10) {
                ScheduleMetric(title: "Записей", value: "\(dayRecords.count)", icon: "calendar")
                ScheduleMetric(title: "Занято", value: durationLabel(dayRecords.filter { status($0) != "cancelled" }.reduce(0) { $0 + duration($1) }), icon: "clock")
            }
            if hours.off {
                ContentUnavailableView("Выходной день", systemImage: "bed.double", description: Text("В настройках можно изменить рабочие часы."))
            } else if dayRecords.isEmpty {
                ContentUnavailableView("На этот день записей нет", systemImage: "calendar.badge.plus", description: Text("Добавьте клиента на удобное время."))
                    .padding(.top, 20)
            } else {
                LazyVStack(spacing: 9) {
                    ForEach(dayRecords) { record in
                        Button { detail = record } label: { ScheduleRow(record: record) }
                            .buttonStyle(.plain)
                    }
                }
            }
            Button { editor = ScheduleEditorTarget(id: nil, date: isoDate, time: nextSuggestedTime) } label: {
                Label("Добавить занятие", systemImage: "plus").font(.headline).frame(maxWidth: .infinity).padding(14)
                    .background(TrainerStyle.accent, in: RoundedRectangle(cornerRadius: 14)).foregroundStyle(.white)
            }
        }
    }

    private var nextSuggestedTime: String {
        let last = dayRecords.last?.fields["time"]?.string ?? "09:00"
        let parts = last.split(separator: ":").compactMap { Int($0) }
        guard parts.count == 2 else { return "10:00" }
        let total = min(parts[0] * 60 + parts[1] + 60, 23 * 60)
        return String(format: "%02d:%02d", total / 60, total % 60)
    }

    private func shift(_ amount: Int) {
        let component: Calendar.Component = mode == .day ? .day : mode == .week ? .weekOfYear : .month
        if let next = Calendar.current.date(byAdding: component, value: amount, to: selectedDate) { selectedDate = next }
    }
    private func records(on date: String) -> [LegacyRecord] {
        store.data.schedule.filter { $0.fields["date"]?.string == date }
            .sorted { ($0.fields["time"]?.string ?? "") < ($1.fields["time"]?.string ?? "") }
    }
    private func status(_ record: LegacyRecord) -> String { record.fields["status"]?.string ?? ((record.fields["done"]?.bool == true) ? "done" : "planned") }
    private func duration(_ record: LegacyRecord) -> Int { Int(record.fields["duration"]?.number ?? 60) }
    private func durationLabel(_ minutes: Int) -> String { minutes < 60 ? "\(minutes) мин" : minutes % 60 == 0 ? "\(minutes / 60) ч" : "\(minutes / 60) ч \(minutes % 60) мин" }
    private func weekStart(_ date: Date) -> Date {
        let cal = Calendar.current; let weekday = cal.component(.weekday, from: date)
        return cal.date(byAdding: .day, value: -(weekday + 5) % 7, to: cal.startOfDay(for: date)) ?? date
    }
    private func hoursFor(_ date: Date) -> (off: Bool, start: Int, end: Int) {
        let dow = Calendar.current.component(.weekday, from: date) - 1
        let obj = store.data.settings["workHours"]?.object?[String(dow)]?.object
        let defaults: (Int, Int, Bool) = dow == 0 ? (9, 20, true) : dow == 6 ? (10, 15, false) : (9, 20, false)
        return (obj?["off"]?.bool ?? defaults.2, Int(obj?["start"]?.number ?? Double(defaults.0)), Int(obj?["end"]?.number ?? Double(defaults.1)))
    }
    private static func iso(_ date: Date) -> String { let f = DateFormatter(); f.locale = Locale(identifier: "en_US_POSIX"); f.calendar = Calendar(identifier: .gregorian); f.dateFormat = "yyyy-MM-dd"; return f.string(from: date) }
    private static func isToday(_ date: Date) -> Bool { Calendar.current.isDateInToday(date) }
}

private struct ScheduleMetric: View {
    let title: String; let value: String; let icon: String
    var body: some View {
        HStack(spacing: 9) {
            Image(systemName: icon).foregroundStyle(TrainerStyle.accent)
            VStack(alignment: .leading, spacing: 2) { Text(value).font(.headline); Text(title).font(.caption).foregroundStyle(.secondary) }
            Spacer(minLength: 0)
        }.padding(12).frame(maxWidth: .infinity, alignment: .leading).background(.background, in: RoundedRectangle(cornerRadius: 13))
    }
}

private struct ScheduleRow: View {
    let record: LegacyRecord
    private var status: String { record.fields["status"]?.string ?? ((record.fields["done"]?.bool == true) ? "done" : "planned") }
    private var tint: Color { status == "done" ? .green : status == "cancelled" ? .gray : TrainerStyle.accent }
    private var statusText: String { status == "done" ? "Проведена" : status == "cancelled" ? "Отменена" : "Запланирована" }
    var body: some View {
        HStack(spacing: 12) {
            VStack(spacing: 3) {
                Text(record.fields["time"]?.string ?? "--:--").font(.headline.monospacedDigit())
                Text("\(Int(record.fields["duration"]?.number ?? 60)) мин").font(.caption2).foregroundStyle(.secondary)
            }.frame(width: 62)
            RoundedRectangle(cornerRadius: 3).fill(tint).frame(width: 4)
            VStack(alignment: .leading, spacing: 4) {
                Text(record.fields["clientName"]?.string ?? record.name).font(.subheadline.weight(.semibold))
                if let note = record.fields["note"]?.string, !note.isEmpty { Text(note).font(.caption).foregroundStyle(.secondary).lineLimit(1) }
                Text(statusText).font(.caption2.weight(.medium)).foregroundStyle(tint)
            }
            Spacer()
            Image(systemName: "chevron.right").font(.caption).foregroundStyle(.tertiary)
        }.padding(12).background(Color(uiColor: .secondarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: 15))
            .opacity(status == "cancelled" ? 0.65 : 1)
    }
}

private struct ScheduleEditorTarget: Identifiable, Equatable {
    let recordID: String?; let date: String; let time: String
    var id: String { recordID ?? "new-\(date)-\(time)" }
    init(id: String?, date: String, time: String) { self.recordID = id; self.date = date; self.time = time }
}

private struct ScheduleEditorView: View {
    @EnvironmentObject private var store: TrainerStore
    @Environment(\.dismiss) private var dismiss
    let target: ScheduleEditorTarget
    @State private var clientID = ""
    @State private var date = Date()
    @State private var time = Date()
    @State private var duration = 60
    @State private var note = ""
    @State private var status = "planned"
    @State private var error: String?

    private var existing: LegacyRecord? { target.recordID.flatMap { id in store.data.schedule.first { $0.id == id } } }
    private var activeClients: [LegacyRecord] { store.data.clients.filter { ($0.fields["status"]?.string ?? "active") == "active" }.sorted { $0.name < $1.name } }

    var body: some View {
        NavigationStack {
            Form {
                Section("Клиент") {
                    if activeClients.isEmpty { Text("Сначала добавьте активного клиента.").foregroundStyle(.secondary) }
                    else {
                        Picker("Клиент", selection: $clientID) {
                            Text("Выберите клиента").tag("")
                            ForEach(activeClients) { Text($0.name).tag($0.id) }
                        }
                    }
                }
                Section("Время занятия") {
                    DatePicker("Дата", selection: $date, displayedComponents: .date)
                    DatePicker("Время", selection: $time, displayedComponents: .hourAndMinute)
                    Picker("Длительность", selection: $duration) {
                        Text("30 минут").tag(30); Text("1 час").tag(60); Text("1,5 часа").tag(90); Text("2 часа").tag(120)
                    }
                }
                Section("Детали") {
                    TextField("Заметка, например: Верх тела", text: $note, axis: .vertical).lineLimit(2...4)
                    Picker("Статус", selection: $status) {
                        Text("Запланирована").tag("planned"); Text("Проведена").tag("done"); Text("Отменена").tag("cancelled")
                    }
                }
                if let error { Section { Text(error).foregroundStyle(.red).font(.footnote) } }
                if target.recordID != nil {
                    Section { Button("Удалить запись", role: .destructive, action: delete) }
                }
            }
            .navigationTitle(target.recordID == nil ? "Новая запись" : "Редактировать запись")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Отмена") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) { Button("Сохранить", action: save).fontWeight(.semibold) }
            }
            .onAppear(perform: load)
        }.presentationDetents([.large])
    }

    private func load() {
        guard let record = existing else {
            clientID = activeClients.first?.id ?? ""
            date = Self.parseDate(target.date) ?? .now
            time = Self.parseTime(target.time) ?? .now
            return
        }
        clientID = record.fields["clientId"]?.string ?? ""
        date = Self.parseDate(record.fields["date"]?.string ?? "") ?? .now
        time = Self.parseTime(record.fields["time"]?.string ?? "") ?? .now
        duration = Int(record.fields["duration"]?.number ?? 60)
        note = record.fields["note"]?.string ?? ""
        status = record.fields["status"]?.string ?? ((record.fields["done"]?.bool == true) ? "done" : "planned")
    }
    private func save() {
        guard let client = store.data.clients.first(where: { $0.id == clientID }) else { error = "Выберите клиента."; return }
        let df = DateFormatter(); df.locale = Locale(identifier: "en_US_POSIX"); df.dateFormat = "yyyy-MM-dd"
        let tf = DateFormatter(); tf.locale = Locale(identifier: "en_US_POSIX"); tf.dateFormat = "HH:mm"
        let values: [String: JSONValue] = ["clientId": .string(clientID), "clientName": .string(client.name), "date": .string(df.string(from: date)), "time": .string(tf.string(from: time)), "duration": .number(Double(duration)), "note": .string(note.trimmingCharacters(in: .whitespacesAndNewlines)), "done": .bool(status == "done"), "status": .string(status)]
        if let id = target.recordID, let index = store.data.schedule.firstIndex(where: { $0.id == id }) {
            values.forEach { store.data.schedule[index].fields[$0.key] = $0.value }
        } else {
            var fields = values; fields["id"] = .string(UUID().uuidString); fields["createdAt"] = .string(ISO8601DateFormatter().string(from: .now))
            store.data.schedule.append(LegacyRecord(fields: fields))
        }
        dismiss()
    }
    private func delete() {
        guard let id = target.recordID else { return }; store.data.schedule.removeAll { $0.id == id }; dismiss()
    }
    private static func parseDate(_ value: String) -> Date? { let f = DateFormatter(); f.locale = Locale(identifier: "en_US_POSIX"); f.dateFormat = "yyyy-MM-dd"; return f.date(from: value) }
    private static func parseTime(_ value: String) -> Date? { let f = DateFormatter(); f.locale = Locale(identifier: "en_US_POSIX"); f.dateFormat = "HH:mm"; return f.date(from: value) }
}

private struct ScheduleDetailView: View {
    @EnvironmentObject private var store: TrainerStore
    @Environment(\.dismiss) private var dismiss
    let recordID: String
    let edit: (String) -> Void
    private var record: LegacyRecord? { store.data.schedule.first { $0.id == recordID } }
    var body: some View {
        NavigationStack {
            Group {
                if let record {
                    Form {
                        Section("Занятие") {
                            LabeledContent("Клиент", value: record.fields["clientName"]?.string ?? record.name)
                            LabeledContent("Дата", value: record.fields["date"]?.string ?? "—")
                            LabeledContent("Время", value: record.fields["time"]?.string ?? "—")
                            LabeledContent("Длительность", value: "\(Int(record.fields["duration"]?.number ?? 60)) мин")
                            LabeledContent("Статус", value: statusText(record))
                        }
                        if let note = record.fields["note"]?.string, !note.isEmpty { Section("Заметка") { Text(note) } }
                        Section {
                            Button("Отметить как проведённую") { updateStatus("done") }
                            Button("Отметить как запланированную") { updateStatus("planned") }
                            Button("Отменить занятие", role: .destructive) { updateStatus("cancelled") }
                        }
                    }
                } else { ContentUnavailableView("Запись не найдена", systemImage: "calendar.badge.exclamationmark") }
            }
            .navigationTitle("Детали занятия").navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Закрыть") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) { if record != nil { Button("Изменить") { edit(recordID) } } }
            }
        }.presentationDetents([.medium, .large])
    }
    private func updateStatus(_ value: String) {
        guard let index = store.data.schedule.firstIndex(where: { $0.id == recordID }) else { return }
        store.data.schedule[index].fields["status"] = .string(value)
        store.data.schedule[index].fields["done"] = .bool(value == "done")
        dismiss()
    }
    private func statusText(_ record: LegacyRecord) -> String {
        let status = record.fields["status"]?.string ?? "planned"
        return status == "done" ? "Проведена" : status == "cancelled" ? "Отменена" : "Запланирована"
    }
}

private struct ScheduleHoursView: View {
    @EnvironmentObject private var store: TrainerStore
    @Environment(\.dismiss) private var dismiss
    @State private var hours: [Int: DayHours] = [:]
    private let names = [(1, "Понедельник"), (2, "Вторник"), (3, "Среда"), (4, "Четверг"), (5, "Пятница"), (6, "Суббота"), (0, "Воскресенье")]
    var body: some View {
        NavigationStack {
            Form {
                ForEach(names, id: \.0) { item in
                    let day = item.0
                    Section(item.1) {
                        Toggle("Выходной", isOn: Binding(get: { hours[day]?.off ?? (day == 0) }, set: { hours[day, default: DayHours()].off = $0 }))
                        if !(hours[day]?.off ?? (day == 0)) {
                            Stepper("Начало: \(hours[day]?.start ?? 9):00", value: Binding(get: { hours[day]?.start ?? 9 }, set: { hours[day, default: DayHours()].start = $0 }), in: 5...15)
                            Stepper("Конец: \(hours[day]?.end ?? 20):00", value: Binding(get: { hours[day]?.end ?? 20 }, set: { hours[day, default: DayHours()].end = $0 }), in: 12...23)
                        }
                    }
                }
            }
            .navigationTitle("Рабочие часы").navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Отмена") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) { Button("Сохранить", action: save) }
            }
            .onAppear(perform: load)
        }.presentationDetents([.large])
    }
    private func load() {
        let raw = store.data.settings["workHours"]?.object ?? [:]
        for day in 0...6 {
            let defaults = DayHours(start: day == 6 ? 10 : 9, end: day == 6 ? 15 : 20, off: day == 0)
            if let item = raw[String(day)]?.object {
                hours[day] = DayHours(start: Int(item["start"]?.number ?? Double(defaults.start)), end: Int(item["end"]?.number ?? Double(defaults.end)), off: item["off"]?.bool ?? defaults.off)
            } else { hours[day] = defaults }
        }
    }
    private func save() {
        var raw: [String: JSONValue] = [:]
        for (day, value) in hours {
            guard value.off || value.start < value.end else { return }
            raw[String(day)] = .object(["start": .number(Double(value.start)), "end": .number(Double(value.end)), "off": .bool(value.off)])
        }
        store.data.settings["workHours"] = .object(raw)
        dismiss()
    }
}

private struct DayHours { var start = 9; var end = 20; var off = false }
