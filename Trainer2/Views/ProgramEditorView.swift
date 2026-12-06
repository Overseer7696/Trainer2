import SwiftUI

struct ClientProgramView: View {
    @EnvironmentObject private var store: TrainerStore
    let clientID: String
    @State private var days: [ProgramDay] = []
    @State private var selectedDay = 0
    @State private var didLoad = false
    @State private var showAddDay = false
    @State private var newDayName = ""
    @State private var showSaved = false
    @State private var sessionDay: ProgramDay?

    private var client: LegacyRecord? { store.data.clients.first { $0.id == clientID } }
    private var exercises: [LegacyRecord] { store.data.exercises.sorted { $0.name.localizedCaseInsensitiveCompare($1.name) == .orderedAscending } }

    var body: some View {
        Group {
            if client == nil {
                ContentUnavailableView("Клиент не найден", systemImage: "person.crop.circle.badge.questionmark")
            } else {
                editor
            }
        }
        .navigationTitle("Программа")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Button { save() } label: { Label("Сохранить", systemImage: "checkmark") }
                    .fontWeight(.semibold)
            }
        }
        .onAppear(perform: loadIfNeeded)
        .sheet(item: $sessionDay) { selected in
            if let client {
                WorkoutSessionView(clientID: clientID, clientName: client.name, day: selected)
                    .environmentObject(store)
            }
        }
        .alert("Программа сохранена", isPresented: $showSaved) { Button("Готово", role: .cancel) {} }
        .sheet(isPresented: $showAddDay) {
            NavigationStack {
                Form { TextField("Название дня", text: $newDayName) }
                    .navigationTitle("Новый день")
                    .toolbar {
                        ToolbarItem(placement: .cancellationAction) { Button("Отмена") { showAddDay = false } }
                        ToolbarItem(placement: .confirmationAction) {
                            Button("Добавить") {
                                days.append(ProgramDay(name: newDayName.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? "Тренировка \(days.count + 1)" : newDayName))
                                selectedDay = days.count - 1
                                showAddDay = false
                            }
                        }
                    }
            }.presentationDetents([.medium])
        }
    }

    private var editor: some View {
        List {
            Section {
                NavigationLink {
                    ClientProgressView(clientID: clientID)
                } label: {
                    Label("Прогресс и рекорды клиента", systemImage: "chart.xyaxis.line")
                        .foregroundStyle(TrainerStyle.accent)
                }
            }
            Section {
                if !days.isEmpty {
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 8) {
                            ForEach(days.indices, id: \.self) { index in
                                Button(days[index].name) { selectedDay = index }
                                    .font(.subheadline.weight(.semibold))
                                    .padding(.horizontal, 13).padding(.vertical, 9)
                                    .background(selectedDay == index ? TrainerStyle.accent : Color(uiColor: .secondarySystemBackground), in: Capsule())
                                    .foregroundStyle(selectedDay == index ? .white : .primary)
                            }
                            Button { newDayName = "Тренировка \(days.count + 1)"; showAddDay = true } label: {
                                Label("День", systemImage: "plus").font(.subheadline.weight(.semibold))
                            }
                        }.padding(.vertical, 4)
                    }
                    if days.indices.contains(selectedDay) {
                        TextField("Название тренировки", text: $days[selectedDay].name)
                            .font(.headline)
                    }
                }
            }

            if days.indices.contains(selectedDay) {
                Section("Упражнения по порядку") {
                    if days[selectedDay].blocks.isEmpty {
                        ContentUnavailableView("День пока пуст", systemImage: "dumbbell", description: Text("Добавьте упражнение или суперсет ниже."))
                            .listRowBackground(Color.clear)
                    }
                    ForEach($days[selectedDay].blocks) { $block in
                        ProgramBlockEditor(block: $block, exercises: exercises)
                    }
                    .onDelete { days[selectedDay].blocks.remove(atOffsets: $0) }
                    .onMove { days[selectedDay].blocks.move(fromOffsets: $0, toOffset: $1) }
                }
                if !days[selectedDay].blocks.isEmpty {
                    Section {
                        Button {
                            persistProgram()
                            sessionDay = days[selectedDay]
                        } label: {
                            Label("Начать тренировку", systemImage: "play.fill")
                                .font(.headline).frame(maxWidth: .infinity).padding(.vertical, 7)
                        }
                        .listRowBackground(TrainerStyle.accent.opacity(0.12))
                        .tint(TrainerStyle.accent)
                    }
                }
                Section {
                    Button { days[selectedDay].blocks.append(ProgramBlock(type: "single")) } label: {
                        Label("Добавить упражнение", systemImage: "plus.circle.fill").foregroundStyle(TrainerStyle.accent)
                    }
                    Button { days[selectedDay].blocks.append(ProgramBlock(type: "superset")) } label: {
                        Label("Добавить суперсет", systemImage: "arrow.trianglehead.2.clockwise.rotate.90").foregroundStyle(TrainerStyle.accent)
                    }
                }
                if days.count > 1 {
                    Section {
                        Button(role: .destructive) {
                            days.remove(at: selectedDay)
                            selectedDay = min(selectedDay, days.count - 1)
                        } label: { Label("Удалить этот день", systemImage: "trash") }
                    }
                }
            }
        }
        .listStyle(.insetGrouped)
        .toolbar { EditButton() }
    }

    private func loadIfNeeded() {
        guard !didLoad, let client else { return }
        days = client.programDays
        if let rawDays = client.fields["days"]?.array, !rawDays.isEmpty {
            // The editor's identity is local; legacy JSON remains unchanged apart from edited fields.
        }
        didLoad = true
    }

    private func persistProgram() {
        guard let index = store.data.clients.firstIndex(where: { $0.id == clientID }) else { return }
        store.data.clients[index].fields["days"] = .array(days.map(\.json))
        store.data.clients[index].fields.removeValue(forKey: "program")
    }

    private func save() {
        persistProgram()
        showSaved = true
    }
}

private struct ProgramBlockEditor: View {
    @Binding var block: ProgramBlock
    let exercises: [LegacyRecord]

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Label(block.type == "single" ? "Упражнение" : "Суперсет А + Б", systemImage: block.type == "single" ? "dumbbell.fill" : "arrow.trianglehead.2.clockwise.rotate.90")
                    .font(.subheadline.bold()).foregroundStyle(block.type == "single" ? .primary : TrainerStyle.accent)
                Spacer()
                Menu {
                    Button("Обычное упражнение") { block.type = "single" }
                    Button("Суперсет") { block.type = "superset" }
                } label: { Image(systemName: "ellipsis.circle").foregroundStyle(.secondary) }
            }
            if block.type == "single" {
                exercisePicker(title: "Упражнение", selection: $block.exerciseId)
            } else {
                exercisePicker(title: "🅰️ Первое упражнение", selection: $block.exA)
                exercisePicker(title: "🅱️ Второе упражнение", selection: $block.exB)
            }
            HStack(spacing: 12) {
                numericField("Подходы", value: $block.sets, range: 1...30)
                VStack(alignment: .leading, spacing: 5) {
                    Text("Повторы").font(.caption).foregroundStyle(.secondary)
                    TextField("12-15", text: $block.reps).textFieldStyle(.roundedBorder)
                }
                numericField("Отдых, сек", value: $block.rest, range: 0...900)
            }
        }
        .padding(.vertical, 7)
    }

    private func exercisePicker(title: String, selection: Binding<String>) -> some View {
        VStack(alignment: .leading, spacing: 5) {
            Text(title).font(.caption).foregroundStyle(.secondary)
            Picker(title, selection: selection) {
                Text("Не выбрано").tag("")
                ForEach(exercises) { exercise in Text(exercise.name).tag(exercise.id) }
            }.pickerStyle(.menu).tint(TrainerStyle.accent).frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    private func numericField(_ title: String, value: Binding<Int>, range: ClosedRange<Int>) -> some View {
        VStack(alignment: .leading, spacing: 5) {
            Text(title).font(.caption).foregroundStyle(.secondary)
            Stepper(value: value, in: range) { Text("\(value.wrappedValue)").font(.subheadline.monospacedDigit()) }
                .labelsHidden()
            Text("\(value.wrappedValue)").font(.subheadline.monospacedDigit()).frame(maxWidth: .infinity, alignment: .center)
        }.frame(maxWidth: .infinity)
    }
}
