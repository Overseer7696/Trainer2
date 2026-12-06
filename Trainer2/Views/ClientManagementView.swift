import SwiftUI
import UIKit

private struct ClientEditorTarget: Identifiable {
    let id: String?
    var identifiableID: String { id ?? "new-client" }
    var isNew: Bool { id == nil }
    var stableID: String { identifiableID }
}

struct ClientsView: View {
    @EnvironmentObject private var store: TrainerStore
    @State private var query = ""
    @State private var statusFilter = "all"
    @State private var editorTarget: ClientEditorTarget?

    private var filtered: [LegacyRecord] {
        store.data.clients.filter { client in
            let status = client.fields["status"]?.string ?? "active"
            let matchesStatus = statusFilter == "all" || status == statusFilter
            let matchesQuery = query.isEmpty || [client.name, client.fields["phone"]?.string ?? "", client.fields["goal"]?.string ?? ""]
                .contains { $0.localizedCaseInsensitiveContains(query) }
            return matchesStatus && matchesQuery
        }
        .sorted {
            let a = $0.fields["status"]?.string ?? "active"
            let b = $1.fields["status"]?.string ?? "active"
            if (a == "active") != (b == "active") { return a == "active" }
            return $0.name.localizedCaseInsensitiveCompare($1.name) == .orderedAscending
        }
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 14) {
                    HStack(spacing: 10) {
                        Image(systemName: "magnifyingglass").foregroundStyle(.secondary)
                        TextField("Имя, телефон или цель", text: $query)
                            .textInputAutocapitalization(.never)
                    }
                    .padding(12).background(.background, in: RoundedRectangle(cornerRadius: 13))

                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 8) {
                            filterChip("Все", value: "all")
                            filterChip("Активные", value: "active")
                            filterChip("Пауза", value: "paused")
                            filterChip("Архив", value: "archived")
                        }
                    }

                    HStack {
                        Text("Клиенты").font(.headline)
                        Spacer()
                        Text("\(filtered.count) из \(store.data.clients.count)")
                            .font(.caption).foregroundStyle(.secondary)
                    }
                    if filtered.isEmpty {
                        ContentUnavailableView(query.isEmpty ? "Клиентов пока нет" : "Ничего не найдено",
                                               systemImage: "person.crop.circle.badge.plus",
                                               description: Text(query.isEmpty ? "Добавьте первого клиента или импортируйте резервную копию." : "Измените запрос или фильтр."))
                            .padding(.top, 30)
                    } else {
                        LazyVStack(spacing: 10) {
                            ForEach(filtered) { client in
                                NavigationLink { ClientDetailView(clientID: client.id) } label: {
                                    ClientCard(record: client)
                                }
                                .buttonStyle(.plain)
                            }
                        }
                    }
                }
                .padding(16)
            }
            .background(Color(uiColor: .systemGroupedBackground))
            .navigationTitle("Клиенты")
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button { editorTarget = ClientEditorTarget(id: nil) } label: {
                        Image(systemName: "plus.circle.fill").font(.title3)
                    }
                    .tint(TrainerStyle.accent)
                    .accessibilityLabel("Добавить клиента")
                }
                ToolbarItem(placement: .topBarTrailing) {
                    NavigationLink { SettingsView() } label: { Image(systemName: "gearshape.fill") }
                }
            }
            .sheet(item: $editorTarget) { target in
                ClientEditorView(clientID: target.id)
                    .environmentObject(store)
            }
        }
    }

    private func filterChip(_ title: String, value: String) -> some View {
        Button(title) { statusFilter = value }
            .font(.caption.weight(.semibold))
            .padding(.horizontal, 13).padding(.vertical, 8)
            .background(statusFilter == value ? TrainerStyle.accent : Color(uiColor: .secondarySystemBackground), in: Capsule())
            .foregroundStyle(statusFilter == value ? .white : .primary)
    }
}

private struct ClientCard: View {
    let record: LegacyRecord
    private var status: String { record.fields["status"]?.string ?? "active" }
    private var statusLabel: String {
        switch status { case "paused": return "На паузе"; case "archived": return "Архив"; default: return "Активный" }
    }
    private var programCount: Int {
        record.programDays.reduce(0) { $0 + $1.blocks.count }
    }
    var body: some View {
        HStack(spacing: 12) {
            ZStack {
                RoundedRectangle(cornerRadius: 14).fill(TrainerStyle.accent)
                Text(String(record.name.prefix(1)).uppercased()).font(.title2.bold()).foregroundStyle(.white)
            }.frame(width: 52, height: 52)
            VStack(alignment: .leading, spacing: 4) {
                Text(record.name).font(.subheadline.weight(.semibold)).foregroundStyle(.primary)
                if let goal = record.fields["goal"]?.string, !goal.isEmpty {
                    Text(goal).font(.caption).foregroundStyle(.secondary).lineLimit(1)
                }
                HStack(spacing: 8) {
                    Label(statusLabel, systemImage: status == "active" ? "checkmark.circle.fill" : status == "paused" ? "pause.circle.fill" : "archivebox")
                    Text("\(programCount) упр.")
                    if let phone = record.fields["phone"]?.string, !phone.isEmpty { Text(phone) }
                }
                .font(.caption2).foregroundStyle(.secondary).lineLimit(1)
            }
            Spacer(minLength: 0)
            Image(systemName: "chevron.right").font(.caption.weight(.semibold)).foregroundStyle(.tertiary)
        }
        .padding(12).background(Color(uiColor: .secondarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: 17))
    }
}

struct ClientEditorView: View {
    @EnvironmentObject private var store: TrainerStore
    @Environment(\.dismiss) private var dismiss
    let clientID: String?

    @State private var name = ""
    @State private var phone = ""
    @State private var age = ""
    @State private var height = ""
    @State private var weight = ""
    @State private var goal = ""
    @State private var status = "active"
    @State private var health = ""
    @State private var notes = ""
    @State private var errorMessage: String?
    @State private var loaded = false

    private var isEditing: Bool { clientID != nil }

    var body: some View {
        NavigationStack {
            Form {
                Section("Основное") {
                    TextField("Имя и фамилия *", text: $name)
                        .textInputAutocapitalization(.words)
                    TextField("Телефон", text: $phone)
                        .keyboardType(.phonePad)
                    TextField("Цель тренировок", text: $goal)
                }
                Section("Показатели") {
                    HStack {
                        numericField("Возраст", value: $age, suffix: "лет", keyboard: .numberPad)
                        Divider().frame(height: 38)
                        numericField("Рост", value: $height, suffix: "см", keyboard: .numberPad)
                        Divider().frame(height: 38)
                        numericField("Вес", value: $weight, suffix: "кг", keyboard: .decimalPad)
                    }
                }
                Section("Статус") {
                    Picker("Статус клиента", selection: $status) {
                        Text("Активный").tag("active")
                        Text("На паузе").tag("paused")
                        Text("Архив").tag("archived")
                    }
                    .pickerStyle(.segmented)
                }
                Section {
                    TextEditor(text: $health).frame(minHeight: 85)
                    if health.isEmpty { Text("Травмы, ограничения, противопоказания").font(.caption).foregroundStyle(.tertiary) }
                } header: { Text("Здоровье и ограничения") }
                Section {
                    TextEditor(text: $notes).frame(minHeight: 85)
                    if notes.isEmpty { Text("Пожелания, особенности и заметки тренера").font(.caption).foregroundStyle(.tertiary) }
                } header: { Text("Заметки") }
                if let errorMessage {
                    Section { Text(errorMessage).foregroundStyle(.red).font(.footnote) }
                }
            }
            .navigationTitle(isEditing ? "Профиль клиента" : "Новый клиент")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Отмена") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Сохранить", action: save).fontWeight(.semibold)
                }
            }
            .onAppear(perform: load)
        }
        .presentationDetents([.large])
    }

    private func numericField(_ title: String, value: Binding<String>, suffix: String, keyboard: UIKeyboardType) -> some View {
        VStack(alignment: .leading, spacing: 5) {
            Text(title).font(.caption).foregroundStyle(.secondary)
            TextField("—", text: value).keyboardType(keyboard).font(.body.weight(.medium))
            Text(suffix).font(.caption2).foregroundStyle(.tertiary)
        }.frame(maxWidth: .infinity, alignment: .leading)
    }

    private func load() {
        guard !loaded else { return }
        loaded = true
        guard let clientID, let client = store.data.clients.first(where: { $0.id == clientID }) else { return }
        name = client.name
        phone = client.fields["phone"]?.string ?? ""
        age = client.fields["age"]?.string ?? ""
        height = client.fields["height"]?.string ?? ""
        weight = client.fields["weight"]?.string ?? ""
        goal = client.fields["goal"]?.string ?? ""
        status = client.fields["status"]?.string ?? "active"
        health = client.fields["health"]?.string ?? ""
        notes = client.fields["notes"]?.string ?? ""
    }

    private func save() {
        let cleanName = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !cleanName.isEmpty else { errorMessage = "Введите имя клиента."; return }
        let values: [String: JSONValue] = [
            "name": .string(cleanName), "phone": .string(phone.trimmingCharacters(in: .whitespacesAndNewlines)),
            "age": .string(age), "height": .string(height), "weight": .string(weight),
            "goal": .string(goal.trimmingCharacters(in: .whitespacesAndNewlines)), "status": .string(status),
            "health": .string(health.trimmingCharacters(in: .whitespacesAndNewlines)),
            "notes": .string(notes.trimmingCharacters(in: .whitespacesAndNewlines))
        ]
        if let clientID, let index = store.data.clients.firstIndex(where: { $0.id == clientID }) {
            for (key, value) in values { store.data.clients[index].fields[key] = value }
        } else {
            var fields = values
            fields["id"] = .string(UUID().uuidString)
            fields["createdAt"] = .string(ISO8601DateFormatter().string(from: Date()))
            fields["days"] = .array([.object(["name": .string("Тренировка 1"), "blocks": .array([])])])
            store.data.clients.append(LegacyRecord(fields: fields))
        }
        dismiss()
    }
}

struct ClientDetailView: View {
    @EnvironmentObject private var store: TrainerStore
    @State private var showEditor = false
    @State private var showDeleteConfirmation = false
    @Environment(\.dismiss) private var dismiss
    let clientID: String

    private var client: LegacyRecord? { store.data.clients.first { $0.id == clientID } }
    private var workouts: [LegacyRecord] { store.data.workouts.filter { $0.fields["clientId"]?.string == clientID } }
    private var status: String { client?.fields["status"]?.string ?? "active" }
    private var statusText: String { status == "paused" ? "На паузе" : status == "archived" ? "Архив" : "Активный" }

    var body: some View {
        Group {
            if let client {
                ScrollView {
                    VStack(alignment: .leading, spacing: 15) {
                        VStack(alignment: .leading, spacing: 10) {
                            HStack(spacing: 12) {
                                ZStack {
                                    Circle().fill(TrainerStyle.accent).frame(width: 64, height: 64)
                                    Text(String(client.name.prefix(1)).uppercased()).font(.largeTitle.bold()).foregroundStyle(.white)
                                }
                                VStack(alignment: .leading, spacing: 4) {
                                    Text(client.name).font(.title2.bold())
                                    Text(statusText).font(.caption.weight(.semibold)).foregroundStyle(status == "active" ? .green : .secondary)
                                    if let goal = client.fields["goal"]?.string, !goal.isEmpty {
                                        Label(goal, systemImage: "target").font(.caption).foregroundStyle(.secondary)
                                    }
                                }
                                Spacer()
                            }
                            if let phone = client.fields["phone"]?.string, !phone.isEmpty {
                                Link(destination: URL(string: "tel:\(phone.filter { $0.isNumber || $0 == "+" })")!) {
                                    Label(phone, systemImage: "phone.fill").font(.subheadline.weight(.medium))
                                }.tint(TrainerStyle.accent)
                            }
                        }
                        .padding(16).frame(maxWidth: .infinity, alignment: .leading)
                        .background(.background, in: RoundedRectangle(cornerRadius: 18))

                        HStack(spacing: 10) {
                            clientMetric("Возраст", value: value(client, "age"), unit: "лет")
                            clientMetric("Рост", value: value(client, "height"), unit: "см")
                            clientMetric("Вес", value: value(client, "weight"), unit: "кг")
                        }

                        VStack(spacing: 10) {
                            NavigationLink { ClientProgramView(clientID: clientID) } label: {
                                actionRow("Программа тренировок", detail: "\(client.programDays.count) тренировочных дней", icon: "list.clipboard.fill")
                            }
                            NavigationLink { ClientProgressView(clientID: clientID) } label: {
                                actionRow("Прогресс и рекорды", detail: "\(workouts.count) тренировок в истории", icon: "chart.xyaxis.line")
                            }
                        }

                        if let health = client.fields["health"]?.string, !health.isEmpty {
                            infoCard("Здоровье и ограничения", text: health, icon: "heart.text.clipboard", warning: true)
                        }
                        if let notes = client.fields["notes"]?.string, !notes.isEmpty {
                            infoCard("Заметки тренера", text: notes, icon: "note.text")
                        }

                        VStack(alignment: .leading, spacing: 8) {
                            Text("Последние тренировки").font(.headline)
                            if workouts.isEmpty {
                                Text("Пока нет завершённых тренировок.").font(.subheadline).foregroundStyle(.secondary)
                                    .frame(maxWidth: .infinity, alignment: .leading).padding(14)
                                    .background(.background, in: RoundedRectangle(cornerRadius: 14))
                            } else {
                                ForEach(workouts.sorted { ($0.fields["date"]?.string ?? "") > ($1.fields["date"]?.string ?? "") }.prefix(5)) { workout in
                                    HStack {
                                        Image(systemName: "figure.strengthtraining.traditional").foregroundStyle(TrainerStyle.accent)
                                        VStack(alignment: .leading, spacing: 3) {
                                            Text(workout.fields["dayName"]?.string ?? workout.fields["name"]?.string ?? "Тренировка").font(.subheadline.weight(.medium))
                                            Text(workout.fields["date"]?.string ?? "Дата не указана").font(.caption).foregroundStyle(.secondary)
                                        }
                                        Spacer()
                                    }.padding(12).background(.background, in: RoundedRectangle(cornerRadius: 13))
                                }
                            }
                        }

                        Button(role: .destructive) { showDeleteConfirmation = true } label: {
                            Label("Удалить карточку клиента", systemImage: "trash").frame(maxWidth: .infinity).padding(12)
                        }
                        .padding(.top, 6)
                    }.padding(16)
                }
                .background(Color(uiColor: .systemGroupedBackground))
                .navigationTitle("Клиент")
                .navigationBarTitleDisplayMode(.inline)
                .toolbar {
                    ToolbarItem(placement: .topBarTrailing) {
                        Button("Изменить") { showEditor = true }
                    }
                }
                .sheet(isPresented: $showEditor) { ClientEditorView(clientID: clientID).environmentObject(store) }
                .confirmationDialog("Удалить клиента?", isPresented: $showDeleteConfirmation, titleVisibility: .visible) {
                    Button("Удалить клиента", role: .destructive) {
                        store.data.clients.removeAll { $0.id == clientID }
                        dismiss()
                    }
                } message: {
                    Text("Записи тренировок и расписания останутся в истории, но карточка клиента будет удалена.")
                }
            } else {
                ContentUnavailableView("Клиент не найден", systemImage: "person.crop.circle.badge.questionmark")
            }
        }
    }

    private func value(_ client: LegacyRecord, _ key: String) -> String {
        let result = client.fields[key]?.string ?? ""
        return result.isEmpty ? "—" : result
    }

    private func clientMetric(_ title: String, value: String, unit: String) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(title).font(.caption).foregroundStyle(.secondary)
            Text(value).font(.title3.bold())
            Text(unit).font(.caption2).foregroundStyle(.tertiary)
        }.frame(maxWidth: .infinity, alignment: .leading).padding(12)
            .background(.background, in: RoundedRectangle(cornerRadius: 14))
    }

    private func actionRow(_ title: String, detail: String, icon: String) -> some View {
        HStack(spacing: 12) {
            Image(systemName: icon).font(.title3).foregroundStyle(TrainerStyle.accent)
                .frame(width: 42, height: 42).background(TrainerStyle.accent.opacity(0.12), in: RoundedRectangle(cornerRadius: 12))
            VStack(alignment: .leading, spacing: 3) {
                Text(title).font(.subheadline.weight(.semibold)).foregroundStyle(.primary)
                Text(detail).font(.caption).foregroundStyle(.secondary)
            }
            Spacer()
            Image(systemName: "chevron.right").font(.caption).foregroundStyle(.tertiary)
        }.padding(12).background(.background, in: RoundedRectangle(cornerRadius: 15))
    }

    private func infoCard(_ title: String, text: String, icon: String, warning: Bool = false) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Label(title, systemImage: icon).font(.subheadline.bold())
                .foregroundStyle(warning ? .orange : .primary)
            Text(text).font(.subheadline).frame(maxWidth: .infinity, alignment: .leading)
        }.padding(14).background(.background, in: RoundedRectangle(cornerRadius: 15))
    }
}
