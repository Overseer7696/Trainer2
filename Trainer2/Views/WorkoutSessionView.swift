import SwiftUI
import UIKit

private struct WorkoutStep: Identifiable {
    let id: String
    let kind: String
    let nameA: String
    let nameB: String?
    let sets: Int
    let reps: String
    let rest: Int
}

private struct WorkoutSetEntry {
    let weight: Double?
    let reps: Int?
    let phase: String?
    let timestamp: String

    var json: JSONValue {
        .object([
            "weight": weight.map { .number($0) } ?? .null,
            "reps": reps.map { .number(Double($0)) } ?? .null,
            "phase": phase.map(JSONValue.string) ?? .null,
            "ts": .string(timestamp)
        ])
    }
}

private struct WorkoutResultState: Identifiable {
    let id: String
    let name: String
    let kind: String
    let repsTarget: String
    let restTarget: Int
    let totalSets: Int
    var sets: [WorkoutSetEntry] = []

    var json: JSONValue {
        .object([
            "name": .string(name),
            "kind": .string(kind),
            "sets": .array(sets.map(\.json)),
            "repsTarget": .string(repsTarget),
            "restTarget": .number(Double(restTarget)),
            "totalSets": .number(Double(totalSets))
        ])
    }
}

struct WorkoutSessionView: View {
    @EnvironmentObject private var store: TrainerStore
    @Environment(\.dismiss) private var dismiss

    let clientID: String
    let clientName: String
    let day: ProgramDay

    @State private var steps: [WorkoutStep] = []
    @State private var results: [WorkoutResultState] = []
    @State private var currentBlock = 0
    @State private var currentSet = 0
    @State private var phase = "A"
    @State private var weightText = ""
    @State private var repsText = ""
    @State private var restUntil: Date?
    @State private var restAction: RestAction?
    @State private var restTask: Task<Void, Never>?
    @State private var startedAt = Date()
    @State private var showStopConfirmation = false
    @State private var showSaved = false
    @State private var didBuild = false

    private enum RestAction { case nextSet, nextExercise }

    private var currentStep: WorkoutStep? { steps.indices.contains(currentBlock) ? steps[currentBlock] : nil }
    private var currentResultName: String {
        guard let step = currentStep else { return "" }
        return step.kind == "single" ? step.nameA : (phase == "A" ? "🅰️ \(step.nameA)" : "🅱️ \(step.nameB ?? "")")
    }
    private var progress: Double {
        guard !steps.isEmpty else { return 0 }
        return min(1, Double(currentBlock) / Double(steps.count))
    }

    var body: some View {
        NavigationStack {
            Group {
                if steps.isEmpty {
                    ContentUnavailableView("Нет упражнений", systemImage: "dumbbell", description: Text("В выбранном дне нет упражнений, которые можно запустить."))
                } else if currentStep != nil {
                    sessionContent
                } else {
                    ContentUnavailableView("Тренировка завершена", systemImage: "checkmark.circle.fill")
                }
            }
            .background(Color(uiColor: .systemGroupedBackground))
            .navigationTitle(day.name)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button("Стоп", role: .destructive) { showStopConfirmation = true }
                }
                ToolbarItem(placement: .topBarTrailing) {
                    Text("\(min(currentBlock + 1, steps.count))/\(steps.count)")
                        .font(.subheadline.monospacedDigit().weight(.semibold)).foregroundStyle(.secondary)
                }
            }
            .alert("Завершить тренировку?", isPresented: $showStopConfirmation) {
                Button("Продолжить", role: .cancel) {}
                Button("Завершить и сохранить", role: .destructive) { finish(early: true) }
            } message: {
                Text("В историю попадут все подходы, которые уже записаны.")
            }
            .alert("Тренировка сохранена", isPresented: $showSaved) {
                Button("Готово") { dismiss() }
            } message: {
                Text("Результаты добавлены в историю тренировок.")
            }
            .onAppear(perform: buildSteps)
            .onDisappear { restTask?.cancel() }
        }
        .interactiveDismissDisabled(!results.flatMap(\.sets).isEmpty)
    }

    private var sessionContent: some View {
        ScrollView {
            VStack(spacing: 16) {
                VStack(alignment: .leading, spacing: 8) {
                    HStack {
                        Text("ПРОГРЕСС ТРЕНИРОВКИ").font(.caption.bold()).foregroundStyle(.secondary)
                        Spacer()
                        Text("\(Int(progress * 100))%").font(.caption.monospacedDigit().bold()).foregroundStyle(TrainerStyle.accent)
                    }
                    ProgressView(value: progress).tint(TrainerStyle.accent)
                    Text("Упражнение \(currentBlock + 1) из \(steps.count)").font(.caption).foregroundStyle(.secondary)
                }
                .padding(16).background(.background, in: RoundedRectangle(cornerRadius: 18))

                if let step = currentStep {
                    VStack(alignment: .leading, spacing: 10) {
                        if step.kind == "superset" {
                            Label("СУПЕРСЕТ · А + Б", systemImage: "arrow.trianglehead.2.clockwise.rotate.90")
                                .font(.caption.bold()).foregroundStyle(TrainerStyle.accent)
                        } else {
                            Text("ТЕКУЩЕЕ УПРАЖНЕНИЕ").font(.caption.bold()).foregroundStyle(.secondary)
                        }
                        Text(currentResultName).font(.title2.bold())
                        Text("Цель: \(step.reps) повторений · \(step.sets) подхода(ов)")
                            .font(.subheadline).foregroundStyle(.secondary)
                        if step.kind == "superset" {
                            HStack(spacing: 8) {
                                phasePill("А", active: phase == "A")
                                phasePill("Б", active: phase == "B")
                                Spacer()
                                Text("Оба упражнения подряд").font(.caption).foregroundStyle(.secondary)
                            }.padding(.top, 3)
                        }
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(18).background(.background, in: RoundedRectangle(cornerRadius: 18))

                    if let restUntil {
                        restCard(until: restUntil)
                    } else {
                        VStack(alignment: .leading, spacing: 14) {
                            HStack {
                                Text("Подход \(currentSet + 1) из \(step.sets)").font(.headline)
                                Spacer()
                                Text(step.kind == "superset" ? "Фаза \(phase)" : "Рабочий подход")
                                    .font(.caption.weight(.semibold)).foregroundStyle(TrainerStyle.accent)
                            }
                            HStack(spacing: 12) {
                                inputCard(title: "Вес, кг", hint: "0", text: $weightText, keyboard: .decimalPad)
                                inputCard(title: "Повторы", hint: step.reps, text: $repsText, keyboard: .numberPad)
                            }
                            Button(action: completeCurrentPhase) {
                                Label(step.kind == "superset" && phase == "A" ? "Записать А и перейти к Б" : "Записать подход", systemImage: "checkmark.circle.fill")
                                    .font(.headline).frame(maxWidth: .infinity).padding(.vertical, 15)
                            }
                            .buttonStyle(.borderedProminent).tint(TrainerStyle.accent)
                        }
                        .padding(18).background(.background, in: RoundedRectangle(cornerRadius: 18))
                    }

                    let completed = results.indices.contains(currentBlock) ? results[currentBlock].sets.count : 0
                    VStack(alignment: .leading, spacing: 8) {
                        Text("Записано в этом упражнении").font(.headline)
                        Text("\(completed) из \(step.sets * (step.kind == "superset" ? 2 : 1)) фаз")
                            .font(.subheadline).foregroundStyle(.secondary)
                        if completed > 0, results.indices.contains(currentBlock) {
                            ForEach(Array(results[currentBlock].sets.enumerated()), id: \.offset) { index, entry in
                                HStack {
                                    Text("\(index + 1). \(entry.phase.map { "Фаза \($0) · " } ?? "")")
                                    Spacer()
                                    Text("\(entry.weight.map { String(format: "%g кг", $0) } ?? "Вес не указан") · \(entry.reps.map(String.init) ?? "—") повт.")
                                        .foregroundStyle(.secondary)
                                }.font(.caption)
                            }
                        }
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(16).background(.background, in: RoundedRectangle(cornerRadius: 18))
                }
            }.padding(16)
        }
    }

    private func phasePill(_ title: String, active: Bool) -> some View {
        Text("\(title) · \(title == "А" ? currentStep?.nameA ?? "" : currentStep?.nameB ?? "")")
            .font(.caption.weight(.semibold)).lineLimit(1)
            .padding(.horizontal, 10).padding(.vertical, 7)
            .background(active ? TrainerStyle.accent : Color(uiColor: .tertiarySystemGroupedBackground), in: Capsule())
            .foregroundStyle(active ? .white : .secondary)
    }

    private func inputCard(title: String, hint: String, text: Binding<String>, keyboard: UIKeyboardType) -> some View {
        VStack(alignment: .leading, spacing: 7) {
            Text(title).font(.caption).foregroundStyle(.secondary)
            TextField(hint, text: text).keyboardType(keyboard).font(.title2.bold().monospacedDigit())
                .padding(12).background(Color(uiColor: .tertiarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: 12))
        }.frame(maxWidth: .infinity, alignment: .leading)
    }

    private func restCard(until deadline: Date) -> some View {
        TimelineView(.periodic(from: .now, by: 1)) { context in
            let remaining = max(0, Int(ceil(deadline.timeIntervalSince(context.date))))
            VStack(spacing: 12) {
                Image(systemName: "timer").font(.largeTitle).foregroundStyle(TrainerStyle.accent)
                Text("Время отдыха").font(.headline)
                Text(String(format: "%02d:%02d", remaining / 60, remaining % 60))
                    .font(.system(size: 48, weight: .bold, design: .rounded).monospacedDigit())
                Text("Следующий этап начнётся автоматически").font(.caption).foregroundStyle(.secondary)
                Button("Пропустить отдых", action: skipRest)
                    .buttonStyle(.borderedProminent).tint(TrainerStyle.accent)
            }
            .frame(maxWidth: .infinity).padding(22)
            .background(TrainerStyle.accent.opacity(0.09), in: RoundedRectangle(cornerRadius: 18))
            .onChange(of: remaining) { _, value in if value == 0 { completeRest() } }
        }
    }

    private func buildSteps() {
        guard !didBuild else { return }
        didBuild = true
        let exercises = Dictionary(uniqueKeysWithValues: store.data.exercises.map { ($0.id, $0) })
        for block in day.blocks {
            if block.type == "single" {
                guard let exercise = exercises[block.exerciseId] else { continue }
                steps.append(WorkoutStep(id: block.id, kind: "single", nameA: exercise.name, nameB: nil, sets: max(1, block.sets), reps: block.reps.isEmpty ? "12-15" : block.reps, rest: max(0, block.rest)))
            } else {
                guard let a = exercises[block.exA], let b = exercises[block.exB] else { continue }
                steps.append(WorkoutStep(id: block.id, kind: "superset", nameA: a.name, nameB: b.name, sets: max(1, block.sets), reps: block.reps.isEmpty ? "12-15" : block.reps, rest: max(0, block.rest)))
            }
        }
        results = steps.map { step in
            WorkoutResultState(id: step.id, name: step.kind == "single" ? step.nameA : "\(step.nameA) + \(step.nameB ?? "")", kind: step.kind, repsTarget: step.reps, restTarget: step.rest, totalSets: step.sets)
        }
        startedAt = Date()
    }

    private func completeCurrentPhase() {
        guard let step = currentStep, results.indices.contains(currentBlock) else { return }
        let weight = Double(weightText.replacingOccurrences(of: ",", with: "."))
        let reps = Int(repsText)
        results[currentBlock].sets.append(WorkoutSetEntry(weight: weight, reps: reps, phase: step.kind == "superset" ? phase : nil, timestamp: ISO8601DateFormatter().string(from: Date())))
        weightText = ""
        repsText = ""

        if step.kind == "superset" && phase == "A" {
            phase = "B"
            return
        }
        if currentSet + 1 < step.sets {
            beginRest(seconds: step.rest, action: .nextSet)
        } else if currentBlock + 1 < steps.count {
            beginRest(seconds: step.rest, action: .nextExercise)
        } else {
            finish(early: false)
        }
    }

    private func beginRest(seconds: Int, action: RestAction) {
        guard seconds > 0 else {
            restAction = action
            completeRest()
            return
        }
        restTask?.cancel()
        restAction = action
        let deadline = Date().addingTimeInterval(TimeInterval(seconds))
        restUntil = deadline
        restTask = Task {
            try? await Task.sleep(nanoseconds: UInt64(seconds) * 1_000_000_000)
            guard !Task.isCancelled else { return }
            completeRest()
        }
    }

    private func skipRest() {
        restTask?.cancel()
        completeRest()
    }

    private func completeRest() {
        guard restUntil != nil || restAction != nil else { return }
        restTask?.cancel()
        restTask = nil
        restUntil = nil
        let action = restAction
        restAction = nil
        switch action {
        case .nextSet:
            currentSet += 1
            phase = "A"
        case .nextExercise:
            currentBlock += 1
            currentSet = 0
            phase = "A"
        case .none: break
        }
    }

    private func finish(early: Bool) {
        restTask?.cancel()
        let filled = results.filter { !$0.sets.isEmpty }
        guard !filled.isEmpty else {
            dismiss()
            return
        }
        let iso = ISO8601DateFormatter()
        let workout = LegacyRecord(fields: [
            "id": .string(UUID().uuidString),
            "clientId": .string(clientID),
            "clientName": .string(clientName),
            "dayName": .string(day.name),
            "date": .string(iso.string(from: Date())),
            "startedAt": .string(iso.string(from: startedAt)),
            "results": .array(filled.map(\.json)),
            "early": .bool(early)
        ])
        store.data.workouts.insert(workout, at: 0)

        let formatter = DateFormatter()
        formatter.calendar = Calendar.current
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.dateFormat = "yyyy-MM-dd"
        let today = formatter.string(from: Date())
        for index in store.data.schedule.indices {
            if store.data.schedule[index].fields["clientId"]?.string == clientID,
               store.data.schedule[index].fields["date"]?.string == today,
               store.data.schedule[index].fields["done"]?.bool != true {
                store.data.schedule[index].fields["done"] = .bool(true)
                store.data.schedule[index].fields["status"] = .string("done")
            }
        }
        showSaved = true
    }
}
