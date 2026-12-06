import SwiftUI
import UIKit
import UniformTypeIdentifiers

struct ReportsView: View {
    @EnvironmentObject private var store: TrainerStore
    @State private var selectedClientID = ""
    @State private var exportDocument: ReportPDFDocument?
    @State private var exportName = "trainer-report"
    @State private var isExporting = false

    private var clients: [LegacyRecord] { store.data.clients.sorted { $0.name.localizedCaseInsensitiveCompare($1.name) == .orderedAscending } }
    private var selectedClient: LegacyRecord? { clients.first { $0.id == selectedClientID } ?? clients.first }

    var body: some View {
        Form {
            Section {
                if clients.isEmpty {
                    ContentUnavailableView("Нет клиентов", systemImage: "person.crop.circle.badge.questionmark", description: Text("Добавьте клиента, чтобы сформировать персональный отчёт или программу."))
                } else {
                    Picker("Клиент", selection: $selectedClientID) {
                        ForEach(clients) { client in Text(client.name).tag(client.id) }
                    }
                    .pickerStyle(.menu)
                }
            } header: { Text("Персональные документы") }

            Section("Отчёт по клиенту") {
                Button { exportClientReport() } label: {
                    Label("Экспортировать отчёт клиента в PDF", systemImage: "doc.text.image")
                }.disabled(selectedClient == nil)
                Text("Профиль, цель, показатели, история занятий, упражнения и результаты подходов.")
                    .font(.footnote).foregroundStyle(.secondary)
            }

            Section("Программа тренировок") {
                Button { exportProgram() } label: {
                    Label("Экспортировать программу в PDF", systemImage: "dumbbell.fill")
                }.disabled(selectedClient == nil)
                Text("Дни программы, упражнения, суперсеты, подходы, повторы и отдых.")
                    .font(.footnote).foregroundStyle(.secondary)
            }

            Section("Общий отчёт") {
                Button { exportOverview() } label: {
                    Label("Сводный отчёт по всем клиентам", systemImage: "chart.bar.doc.horizontal")
                }
                Text("Количество клиентов и тренировок, общий тоннаж, активность клиентов и ближайшие записи.")
                    .font(.footnote).foregroundStyle(.secondary)
            }

            Section("Резервная копия") {
                Button { store.makeBackup() } label: {
                    Label("Экспортировать все данные (JSON)", systemImage: "externaldrive.badge.timemachine")
                }
                Text("JSON содержит клиентов, упражнения, программы, историю, расписание и настройки. Для полного переноса данных используйте именно резервную копию.")
                    .font(.footnote).foregroundStyle(.secondary)
            }
        }
        .navigationTitle("Отчёты и экспорт")
        .onAppear { if selectedClientID.isEmpty { selectedClientID = clients.first?.id ?? "" } }
        .fileExporter(isPresented: $isExporting, document: exportDocument, contentType: .pdf, defaultFilename: exportName) { _ in }
    }

    private func beginExport(_ data: Data, name: String) {
        exportDocument = ReportPDFDocument(data: data)
        exportName = name
        isExporting = true
    }

    private func exportClientReport() {
        guard let client = selectedClient else { return }
        let pdf = PDFReportBuilder.clientReport(client: client, data: store.data)
        beginExport(pdf, name: "client-\(safeName(client.name))-report")
    }

    private func exportProgram() {
        guard let client = selectedClient else { return }
        let pdf = PDFReportBuilder.programReport(client: client, exercises: store.data.exercises)
        beginExport(pdf, name: "client-\(safeName(client.name))-program")
    }

    private func exportOverview() {
        let pdf = PDFReportBuilder.overviewReport(data: store.data)
        beginExport(pdf, name: "trainer-overview")
    }

    private func safeName(_ value: String) -> String {
        let allowed = CharacterSet.alphanumerics.union(CharacterSet(charactersIn: "-_"))
        let result = value.replacingOccurrences(of: " ", with: "-").unicodeScalars.filter { allowed.contains($0) }
        return String(String.UnicodeScalarView(result)).lowercased()
    }
}

struct ReportPDFDocument: FileDocument {
    static var readableContentTypes: [UTType] { [.pdf] }
    var data: Data
    init(data: Data = Data()) { self.data = data }
    init(configuration: ReadConfiguration) throws { data = configuration.file.regularFileContents ?? Data() }
    func fileWrapper(configuration: WriteConfiguration) throws -> FileWrapper { FileWrapper(regularFileWithContents: data) }
}

private enum PDFReportBuilder {
    private static let pageRect = CGRect(x: 0, y: 0, width: 595, height: 842)
    private static var dateFormatter: DateFormatter {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "ru_RU")
        formatter.dateStyle = .medium
        formatter.timeStyle = .short
        return formatter
    }

    static func clientReport(client: LegacyRecord, data: TrainerData) -> Data {
        let workouts = data.workouts.filter { $0.fields["clientId"]?.string == client.id }.sorted { date($0) > date($1) }
        let renderer = UIGraphicsPDFRenderer(bounds: pageRect)
        return renderer.pdfData { context in
            var pageY: CGFloat = 46
            func newPage() { context.beginPage(); pageY = 48 }
            func write(_ value: String, size: CGFloat = 10, bold: Bool = false, color: UIColor = .darkText, gap: CGFloat = 5) {
                let font = bold ? UIFont.boldSystemFont(ofSize: size) : UIFont.systemFont(ofSize: size)
                let attributes: [NSAttributedString.Key: Any] = [.font: font, .foregroundColor: color]
                let rect = (value as NSString).boundingRect(with: CGSize(width: pageRect.width - 88, height: 10_000), options: [.usesLineFragmentOrigin, .usesFontLeading], attributes: attributes, context: nil)
                let height = max(size + 3, ceil(rect.height))
                if pageY + height > pageRect.height - 48 { newPage() }
                (value as NSString).draw(in: CGRect(x: 44, y: pageY, width: pageRect.width - 88, height: height), withAttributes: attributes)
                pageY += height + gap
            }
            newPage()
            write("ОТЧЁТ КЛИЕНТА", size: 21, bold: true, color: UIColor(red: 0.95, green: 0.34, blue: 0.17, alpha: 1), gap: 8)
            write(client.name, size: 17, bold: true, gap: 3)
            write("Сформирован: \(dateFormatter.string(from: Date()))", size: 9, color: .gray, gap: 14)
            write("ПРОФИЛЬ", size: 12, bold: true, gap: 7)
            let profile: [(String, String)] = [
                ("Телефон", client.fields["phone"]?.string ?? "—"),
                ("Возраст", client.fields["age"]?.string ?? "—"),
                ("Рост", client.fields["height"]?.string ?? "—"),
                ("Вес", client.fields["weight"]?.string ?? "—"),
                ("Цель", client.fields["goal"]?.string ?? "—"),
                ("Статус", client.fields["status"]?.string ?? "active")
            ]
            for item in profile { write("\(item.0): \(item.1)", size: 10, gap: 3) }
            if let health = client.fields["health"]?.string, !health.isEmpty { write("Ограничения и здоровье: \(health)", size: 10) }
            if let notes = client.fields["notes"]?.string, !notes.isEmpty { write("Заметки тренера: \(notes)", size: 10, gap: 10) }
            write("ИТОГИ", size: 12, bold: true, gap: 7)
            let totalVolume = workouts.reduce(0.0) { $0 + volume($1) }
            write("Тренировок: \(workouts.count)")
            write("Общий тоннаж: \(format(totalVolume)) кг")
            write("ПОДРОБНАЯ ИСТОРИЯ", size: 12, bold: true, gap: 7)
            if workouts.isEmpty { write("Записанных тренировок пока нет.", color: .gray) }
            for workout in workouts {
                write("\(dateFormatter.string(from: date(workout))) · \(workout.fields["dayName"]?.string ?? "Тренировка")", size: 11, bold: true, gap: 3)
                if workout.fields["early"]?.bool == true { write("Завершена досрочно", size: 9, color: .gray, gap: 3) }
                let results = workout.fields["results"]?.array ?? []
                for result in results {
                    let fields = result.object ?? [:]
                    let name = fields["name"]?.string ?? "Упражнение"
                    let sets = fields["sets"]?.array ?? []
                    write("• \(name)", size: 10, bold: true, gap: 2)
                    for (index, set) in sets.enumerated() {
                        let values = set.object ?? [:]
                        let weight = values["weight"]?.number.map(format) ?? "—"
                        let reps = values["reps"]?.number.map { String(Int($0)) } ?? "—"
                        let phase = values["phase"]?.string.map { " [\($0)]" } ?? ""
                        write("  Подход \(index + 1)\(phase): \(weight) кг × \(reps)", size: 9, color: .darkGray, gap: 2)
                    }
                }
                pageY += 6
            }
            write("Документ сформирован приложением «Тренер 2.0».", size: 8, color: .gray, gap: 0)
        }
    }

    static func programReport(client: LegacyRecord, exercises: [LegacyRecord]) -> Data {
        var lookup: [String: String] = [:]
        for exercise in exercises { lookup[exercise.id] = exercise.name }
        let days = client.programDays
        let renderer = UIGraphicsPDFRenderer(bounds: pageRect)
        return renderer.pdfData { context in
            var pageY: CGFloat = 48
            func newPage() { context.beginPage(); pageY = 48 }
            func write(_ value: String, size: CGFloat = 10, bold: Bool = false, color: UIColor = .darkText, gap: CGFloat = 5) {
                let font = bold ? UIFont.boldSystemFont(ofSize: size) : UIFont.systemFont(ofSize: size)
                let attributes: [NSAttributedString.Key: Any] = [.font: font, .foregroundColor: color]
                let rect = (value as NSString).boundingRect(with: CGSize(width: pageRect.width - 88, height: 10_000), options: [.usesLineFragmentOrigin, .usesFontLeading], attributes: attributes, context: nil)
                let height = max(size + 3, ceil(rect.height))
                if pageY + height > pageRect.height - 48 { newPage() }
                (value as NSString).draw(in: CGRect(x: 44, y: pageY, width: pageRect.width - 88, height: height), withAttributes: attributes)
                pageY += height + gap
            }
            newPage()
            write("ПРОГРАММА ТРЕНИРОВОК", size: 20, bold: true, color: UIColor(red: 0.95, green: 0.34, blue: 0.17, alpha: 1), gap: 8)
            write(client.name, size: 16, bold: true)
            write("Сформирована: \(dateFormatter.string(from: Date()))", size: 9, color: .gray, gap: 14)
            for (dayIndex, day) in days.enumerated() {
                write("ДЕНЬ \(dayIndex + 1) · \(day.name)", size: 13, bold: true, gap: 8)
                if day.blocks.isEmpty { write("Упражнения не добавлены.", color: .gray); continue }
                for (blockIndex, block) in day.blocks.enumerated() {
                    if block.type == "single" {
                        let name = lookup[block.exerciseId] ?? "Упражнение не найдено"
                        write("\(blockIndex + 1). \(name)", size: 11, bold: true, gap: 3)
                    } else {
                        let first = lookup[block.exA] ?? "Упражнение А не выбрано"
                        let second = lookup[block.exB] ?? "Упражнение Б не выбрано"
                        write("\(blockIndex + 1). СУПЕРСЕТ", size: 11, bold: true, gap: 3)
                        write("  А: \(first)", size: 10, gap: 2)
                        write("  Б: \(second)", size: 10, gap: 2)
                    }
                    write("  \(block.sets) подхода · \(block.reps) повторений · отдых \(block.rest) сек.", size: 9, color: .darkGray, gap: 7)
                }
                pageY += 7
            }
            write("Документ сформирован приложением «Тренер 2.0».", size: 8, color: .gray, gap: 0)
        }
    }

    static func overviewReport(data: TrainerData) -> Data {
        let renderer = UIGraphicsPDFRenderer(bounds: pageRect)
        return renderer.pdfData { context in
            var pageY: CGFloat = 48
            func newPage() { context.beginPage(); pageY = 48 }
            func write(_ value: String, size: CGFloat = 10, bold: Bool = false, color: UIColor = .darkText, gap: CGFloat = 5) {
                let font = bold ? UIFont.boldSystemFont(ofSize: size) : UIFont.systemFont(ofSize: size)
                let attributes: [NSAttributedString.Key: Any] = [.font: font, .foregroundColor: color]
                let rect = (value as NSString).boundingRect(with: CGSize(width: pageRect.width - 88, height: 10_000), options: [.usesLineFragmentOrigin, .usesFontLeading], attributes: attributes, context: nil)
                let height = max(size + 3, ceil(rect.height))
                if pageY + height > pageRect.height - 48 { newPage() }
                (value as NSString).draw(in: CGRect(x: 44, y: pageY, width: pageRect.width - 88, height: height), withAttributes: attributes)
                pageY += height + gap
            }
            newPage()
            write("СВОДНЫЙ ОТЧЁТ ТРЕНЕРА", size: 20, bold: true, color: UIColor(red: 0.95, green: 0.34, blue: 0.17, alpha: 1), gap: 8)
            write("Сформирован: \(dateFormatter.string(from: Date()))", size: 9, color: .gray, gap: 14)
            let totalVolume = data.workouts.reduce(0.0) { $0 + volume($1) }
            write("ОБЩИЕ ПОКАЗАТЕЛИ", size: 12, bold: true, gap: 7)
            write("Клиентов: \(data.clients.count)")
            write("Активных клиентов: \(data.clients.filter { ($0.fields["status"]?.string ?? "active") == "active" }.count)")
            write("Упражнений в библиотеке: \(data.exercises.count)")
            write("Всего тренировок: \(data.workouts.count)")
            write("Общий тоннаж: \(format(totalVolume)) кг", gap: 12)
            write("КЛИЕНТЫ", size: 12, bold: true, gap: 7)
            for client in data.clients.sorted(by: { $0.name < $1.name }) {
                let workouts = data.workouts.filter { $0.fields["clientId"]?.string == client.id }
                let volumeValue = workouts.reduce(0.0) { $0 + volume($1) }
                write("\(client.name) · \(client.fields["status"]?.string ?? "active")", size: 11, bold: true, gap: 2)
                write("  Тренировок: \(workouts.count) · тоннаж: \(format(volumeValue)) кг · цель: \(client.fields["goal"]?.string ?? "не указана")", size: 9, color: .darkGray, gap: 6)
            }
            write("БЛИЖАЙШИЕ ЗАПИСИ", size: 12, bold: true, gap: 7)
            let today = Calendar.current.startOfDay(for: Date())
            let upcoming = data.schedule.filter { record in
                guard let raw = record.fields["date"]?.string, let parsed = parseDate(raw) else { return false }
                return parsed >= today && (record.fields["status"]?.string ?? "planned") == "planned"
            }.sorted {
                let a = "\($0.fields["date"]?.string ?? "") \($0.fields["time"]?.string ?? "")"
                let b = "\($1.fields["date"]?.string ?? "") \($1.fields["time"]?.string ?? "")"
                return a < b
            }
            if upcoming.isEmpty { write("Предстоящих занятий нет.", color: .gray) }
            for record in upcoming.prefix(30) {
                write("\(record.fields["date"]?.string ?? "") · \(record.fields["time"]?.string ?? "") · \(record.fields["clientName"]?.string ?? record.name) · \(Int(record.fields["duration"]?.number ?? 60)) мин", size: 9, gap: 3)
            }
            write("Документ сформирован приложением «Тренер 2.0».", size: 8, color: .gray, gap: 0)
        }
    }

    private static func volume(_ workout: LegacyRecord) -> Double {
        (workout.fields["results"]?.array ?? []).reduce(0) { total, result in
            total + ((result.object?["sets"]?.array ?? []).reduce(0) { sum, set in
                let values = set.object ?? [:]
                return sum + (values["weight"]?.number ?? 0) * (values["reps"]?.number ?? 0)
            })
        }
    }

    private static func date(_ workout: LegacyRecord) -> Date {
        parseDate(workout.fields["date"]?.string) ?? .distantPast
    }

    private static func parseDate(_ value: String?) -> Date? {
        guard let value else { return nil }
        if let parsed = ISO8601DateFormatter().date(from: value) { return parsed }
        let formatter = DateFormatter(); formatter.locale = Locale(identifier: "en_US_POSIX"); formatter.dateFormat = "yyyy-MM-dd"
        return formatter.date(from: value)
    }

    private static func format(_ value: Double) -> String {
        value.formatted(.number.precision(.fractionLength(0...1)))
    }
}
