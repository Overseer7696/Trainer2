import SwiftUI
import Charts

private struct WorkoutSetMetric: Identifiable {
    let id: Int
    let weight: Double?
    let reps: Int?
    let phase: String?
    var volume: Double { (weight ?? 0) * Double(reps ?? 0) }
    var estimatedOneRM: Double? {
        guard let weight, let reps, weight > 0, reps > 0 else { return nil }
        return weight * (1 + Double(reps) / 30)
    }
}

private struct WorkoutExerciseMetric: Identifiable {
    let id: Int
    let name: String
    let kind: String
    let sets: [WorkoutSetMetric]
    var volume: Double { sets.reduce(0) { $0 + $1.volume } }
    var maxWeight: Double { sets.compactMap(\.weight).max() ?? 0 }
    var setCount: Int { sets.count }
    var bestEstimatedOneRM: Double { sets.compactMap(\.estimatedOneRM).max() ?? 0 }
}

private struct WorkoutMetric: Identifiable {
    let record: LegacyRecord
    var id: String { record.id }
    var clientID: String { record.fields["clientId"]?.string ?? "" }
    var clientName: String { record.fields["clientName"]?.string ?? record.name }
    var dayName: String { record.fields["dayName"]?.string ?? "" }
    var date: Date { Self.parseDate(record.fields["date"]?.string) ?? .distantPast }
    var early: Bool { record.fields["early"]?.bool ?? false }
    var exercises: [WorkoutExerciseMetric] {
        (record.fields["results"]?.array ?? []).enumerated().map { index, raw in
            let fields = raw.object ?? [:]
            let sets = (fields["sets"]?.array ?? []).enumerated().map { setIndex, item -> WorkoutSetMetric in
                let values = item.object ?? [:]
                return WorkoutSetMetric(id: setIndex,
                    weight: values["weight"]?.number,
                    reps: values["reps"]?.number.map(Int.init),
                    phase: values["phase"]?.string)
            }
            return WorkoutExerciseMetric(id: index, name: fields["name"]?.string ?? "Упражнение", kind: fields["kind"]?.string ?? "single", sets: sets)
        }
    }
    var totalSets: Int { exercises.reduce(0) { $0 + $1.setCount } }
    var totalVolume: Double { exercises.reduce(0) { $0 + $1.volume } }
    static func parseDate(_ value: String?) -> Date? {
        guard let value else { return nil }
        if let date = ISO8601DateFormatter().date(from: value) { return date }
        let formatter = DateFormatter(); formatter.locale = Locale(identifier: "en_US_POSIX"); formatter.dateFormat = "yyyy-MM-dd"
        return formatter.date(from: value)
    }
}

private struct ExerciseProgressPoint: Identifiable {
    let id: Int
    let date: Date
    let maxWeight: Double
}

struct HistoryView: View {
    @EnvironmentObject private var store: TrainerStore
    @State private var search = ""
    @State private var selectedClient = "Все"
    @State private var showOverall = false
    @State private var deletingWorkout: WorkoutMetric?

    private var workouts: [WorkoutMetric] {
        store.data.workouts.map(WorkoutMetric.init(record:)).sorted { $0.date > $1.date }
    }
    private var clientNames: [String] { Array(Set(workouts.map(\.clientName))).sorted() }
    private var filtered: [WorkoutMetric] {
        workouts.filter { workout in
            (selectedClient == "Все" || workout.clientName == selectedClient) &&
            (search.isEmpty || workout.clientName.localizedCaseInsensitiveContains(search) || workout.dayName.localizedCaseInsensitiveContains(search))
        }
    }

    var body: some View {
        Screen(title: "История тренировок") {
            VStack(alignment: .leading, spacing: 14) {
                if !workouts.isEmpty {
                    HStack(spacing: 10) {
                        MetricCard(title: "Всего тренировок", value: "\(workouts.count)", symbol: "figure.strengthtraining.traditional")
                        MetricCard(title: "Общий тоннаж", value: volumeLabel(workouts.reduce(0) { $0 + $1.totalVolume }), symbol: "scalemass.fill")
                    }
                    Button { showOverall = true } label: {
                        Label("Общая аналитика", systemImage: "chart.xyaxis.line")
                            .font(.headline).frame(maxWidth: .infinity).padding(14)
                            .background(TrainerStyle.accent.opacity(0.12), in: RoundedRectangle(cornerRadius: 14))
                    }.buttonStyle(.plain).foregroundStyle(TrainerStyle.accent)
                }
                TextField("Поиск по клиенту или дню", text: $search).textFieldStyle(.roundedBorder)
                if !clientNames.isEmpty {
                    Picker("Клиент", selection: $selectedClient) {
                        Text("Все клиенты").tag("Все")
                        ForEach(clientNames, id: \.self) { Text($0).tag($0) }
                    }.pickerStyle(.menu)
                }
                if filtered.isEmpty {
                    ContentUnavailableView("История пока пуста", systemImage: "chart.xyaxis.line", description: Text("Завершённые тренировки появятся здесь."))
                } else {
                    VStack(spacing: 10) {
                        ForEach(filtered) { workout in
                            NavigationLink { WorkoutDetailView(workoutID: workout.id) } label: {
                                workoutRow(workout)
                            }.buttonStyle(.plain)
                                .contextMenu { Button(role: .destructive) { deletingWorkout = workout } label: { Label("Удалить", systemImage: "trash") } }
                        }
                    }
                }
            }
        }
        .sheet(isPresented: $showOverall) { OverallProgressView() }
.confirmationDialog(
    "Удалить тренировку?",
    isPresented: Binding(
        get: { deletingWorkout != nil },
        set: { if !$0 { deletingWorkout = nil } }
    ),
    titleVisibility: .visible
) {
    Button("Удалить запись", role: .destructive) {
        if let workout = deletingWorkout {
            store.data.workouts.removeAll {
                $0.id == workout.id
            }
        }
        deletingWorkout = nil
    }

    Button("Отмена", role: .cancel) {
        deletingWorkout = nil
    }
} message: {
    Text(
        deletingWorkout.map {
            "Запись клиента «\($0.clientName)» будет удалена."
        } ?? ""
    )
}   
}

    private func workoutRow(_ workout: WorkoutMetric) -> some View {
        HStack(spacing: 12) {
            Image(systemName: "figure.strengthtraining.traditional").font(.title3).foregroundStyle(TrainerStyle.accent)
                .frame(width: 44, height: 44).background(TrainerStyle.accent.opacity(0.12), in: RoundedRectangle(cornerRadius: 12))
            VStack(alignment: .leading, spacing: 4) {
                Text(workout.clientName).font(.subheadline.weight(.semibold)).foregroundStyle(.primary)
                Text(workout.date.formatted(date: .abbreviated, time: .shortened) + (workout.dayName.isEmpty ? "" : " · \(workout.dayName)"))
                    .font(.caption).foregroundStyle(.secondary)
                Text("\(workout.exercises.count) упр. · \(workout.totalSets) подх. · \(volumeLabel(workout.totalVolume)) кг")
                    .font(.caption2).foregroundStyle(.secondary)
            }
            Spacer(minLength: 2)
            if workout.early { Image(systemName: "exclamationmark.circle.fill").foregroundStyle(.orange) }
            Image(systemName: "chevron.right").font(.caption).foregroundStyle(.tertiary)
        }.padding(12).background(Color(uiColor: .secondarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: 15))
    }
}

struct WorkoutDetailView: View {
    @EnvironmentObject private var store: TrainerStore
    let workoutID: String
    @State private var showDelete = false
    private var workout: WorkoutMetric? { store.data.workouts.first(where: { $0.id == workoutID }).map(WorkoutMetric.init(record:)) }

    var body: some View {
        Group {
            if let workout {
                List {
                    Section {
                        HStack { MetricCard(title: "Упражнений", value: "\(workout.exercises.count)", symbol: "dumbbell.fill"); MetricCard(title: "Объём, кг", value: volumeLabel(workout.totalVolume), symbol: "scalemass.fill") }
                        HStack { MetricCard(title: "Подходов", value: "\(workout.totalSets)", symbol: "repeat"); MetricCard(title: "Статус", value: workout.early ? "Досрочно" : "Завершена", symbol: workout.early ? "exclamationmark.circle" : "checkmark.circle") }
                    }
                    ForEach(workout.exercises) { exercise in
                        Section(exercise.name) {
                            HStack { Text("Подход"); Spacer(); Text("Вес"); Spacer(); Text("Повторы"); Spacer(); Text("Объём") }
                                .font(.caption.bold()).foregroundStyle(.secondary)
                            ForEach(exercise.sets) { set in
                                HStack(spacing: 6) {
                                    Text(set.phase.map { "\(set.id + 1) · \($0)" } ?? "\(set.id + 1)")
                                    Spacer(); Text(set.weight.map { numberLabel($0) + " кг" } ?? "—")
                                    Spacer(); Text(set.reps.map(String.init) ?? "—")
                                    Spacer(); Text(numberLabel(set.volume))
                                }.font(.subheadline.monospacedDigit())
                            }
                            HStack { Text("Итого по упражнению").font(.caption.bold()); Spacer(); Text("\(exercise.setCount) подх. · \(volumeLabel(exercise.volume)) кг").font(.caption.bold()).foregroundStyle(TrainerStyle.accent) }
                        }
                    }
                }.listStyle(.insetGrouped)
                    .navigationTitle(workout.clientName)
                    .navigationBarTitleDisplayMode(.inline)
                    .toolbar { ToolbarItem(placement: .topBarTrailing) { Button(role: .destructive) { showDelete = true } label: { Image(systemName: "trash") } } }
                    .confirmationDialog("Удалить тренировку?", isPresented: $showDelete) {
                        Button("Удалить", role: .destructive) { store.data.workouts.removeAll { $0.id == workoutID } }
                    }
            } else { ContentUnavailableView("Тренировка не найдена", systemImage: "questionmark.folder") }
        }
    }
}

struct ClientProgressView: View {
    @EnvironmentObject private var store: TrainerStore
    let clientID: String
    @State private var selectedExercise = ""
    private var client: LegacyRecord? { store.data.clients.first { $0.id == clientID } }
    private var workouts: [WorkoutMetric] { store.data.workouts.map(WorkoutMetric.init(record:)).filter { $0.clientID == clientID }.sorted { $0.date < $1.date } }
    private var exercises: [String] { Array(Set(workouts.flatMap { $0.exercises.map(\.name) })).sorted() }
    private var volume: Double { workouts.reduce(0) { $0 + $1.totalVolume } }
    private var points: [ExerciseProgressPoint] {
        workouts.flatMap { workout in workout.exercises.filter { $0.name == selectedExercise && $0.maxWeight > 0 }.map { ExerciseProgressPoint(id: workout.id.hashValue ^ $0.id, date: workout.date, maxWeight: $0.maxWeight) } }
    }
    private var bestSet: (weight: Double, reps: Int, estimated: Double)? {
        let sets = workouts.flatMap(\.exercises).filter { $0.name == selectedExercise }.flatMap(\.sets)
        return sets.compactMap { set -> (Double, Int, Double)? in
            guard let weight = set.weight, let reps = set.reps, let oneRM = set.estimatedOneRM else { return nil }
            return (weight, reps, oneRM)
        }.max { $0.2 < $1.2 }
    }
    private var exerciseChange: Int? {
        guard points.count >= 2, let first = points.first?.maxWeight, first > 0, let last = points.last?.maxWeight else { return nil }
        return Int(((last - first) / first * 100).rounded())
    }

    var body: some View {
        Screen(title: "Прогресс клиента") {
            if let client {
                VStack(alignment: .leading, spacing: 16) {
                    Text(client.name).font(.title2.bold())
                    LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], spacing: 10) {
                        MetricCard(title: "Тренировок", value: "\(workouts.count)", symbol: "figure.strengthtraining.traditional")
                        MetricCard(title: "Тоннаж", value: "\(volumeLabel(volume / 1000)) т", symbol: "scalemass.fill")
                    }
                    if workouts.isEmpty {
                        ContentUnavailableView("Пока нет тренировок", systemImage: "chart.xyaxis.line", description: Text("История клиента появится после первого занятия."))
                    } else if exercises.isEmpty {
                        Text("Нет упражнений с результатами.").foregroundStyle(.secondary)
                    } else {
                        VStack(alignment: .leading, spacing: 8) {
                            Text("Прогресс по упражнению").font(.headline)
                            Picker("Упражнение", selection: $selectedExercise) { ForEach(exercises, id: \.self) { Text($0).tag($0) } }.pickerStyle(.menu)
                            if let bestSet {
                                HStack {
                                    MetricCard(title: "Лучший вес", value: "\(numberLabel(bestSet.weight)) кг × \(bestSet.reps)", symbol: "trophy.fill")
                                    MetricCard(title: "Расчётный 1ПМ", value: "\(numberLabel(bestSet.estimated)) кг", symbol: "arrow.up.forward")
                                }
                            }
                            if let change = exerciseChange {
                                Label("Изменение максимального веса: \(change > 0 ? "+" : "")\(change)%", systemImage: change >= 0 ? "chart.line.uptrend.xyaxis" : "chart.line.downtrend.xyaxis")
                                    .font(.subheadline.weight(.semibold)).foregroundStyle(change >= 0 ? .green : .orange)
                            }
                            if points.count >= 2 {
                                Chart(points) { point in
                                    LineMark(x: .value("Дата", point.date), y: .value("Вес", point.maxWeight)).interpolationMethod(.catmullRom).foregroundStyle(TrainerStyle.accent)
                                    PointMark(x: .value("Дата", point.date), y: .value("Вес", point.maxWeight)).foregroundStyle(TrainerStyle.accent)
                                }.frame(height: 220).chartYAxisLabel("кг")
                            } else {
                                ContentUnavailableView("Недостаточно данных", systemImage: "chart.xyaxis.line", description: Text("Нужно минимум две тренировки с указанным весом."))
                            }
                        }.padding(16).background(.background, in: RoundedRectangle(cornerRadius: 18))
                    }
                }
            } else { ContentUnavailableView("Клиент не найден", systemImage: "person.crop.circle.badge.questionmark") }
        }
        .onAppear { if selectedExercise.isEmpty { selectedExercise = exercises.first ?? "" } }
    }
}

struct OverallProgressView: View {
    @EnvironmentObject private var store: TrainerStore
    private var all: [WorkoutMetric] { store.data.workouts.map(WorkoutMetric.init(record:)) }
    private var recent: [WorkoutMetric] { all.filter { $0.date >= Calendar.current.date(byAdding: .day, value: -30, to: Date()) ?? .distantPast } }
    private var leaders: [(name: String, count: Int)] {
        let counts = Dictionary(grouping: all, by: \.clientName).map { (name: $0.key, count: $0.value.count) }
        return counts.sorted { $0.count > $1.count }.prefix(5).map { $0 }
    }
    var body: some View {
        NavigationStack {
            List {
                Section("За последние 30 дней") {
                    HStack { MetricCard(title: "Тренировок", value: "\(recent.count)", symbol: "figure.strengthtraining.traditional"); MetricCard(title: "Тоннаж", value: "\(volumeLabel(recent.reduce(0) { $0 + $1.totalVolume } / 1000)) т", symbol: "scalemass.fill") }
                }
                Section("Топ клиентов по числу тренировок") {
                    if leaders.isEmpty { ContentUnavailableView("Нет данных", systemImage: "chart.bar") }
                    ForEach(Array(leaders.enumerated()), id: \.offset) { index, item in
                        HStack { Text("\(index + 1).").foregroundStyle(.secondary); Text(item.name); Spacer(); Text("\(item.count) трен.").fontWeight(.semibold).foregroundStyle(TrainerStyle.accent) }
                    }
                }
            }.navigationTitle("Общая аналитика").navigationBarTitleDisplayMode(.inline)
        }
    }
}

private func volumeLabel(_ value: Double) -> String { value.formatted(.number.precision(.fractionLength(0))) }
private func numberLabel(_ value: Double) -> String { value.formatted(.number.precision(.fractionLength(0...1))) }
