import Foundation
import SwiftUI
import UniformTypeIdentifiers

@MainActor final class TrainerStore: ObservableObject {
    @Published var data = TrainerData() { didSet { save() } }
    @Published var selectedTab = 0
    @Published var showImporter = false
    @Published var showExporter = false
    @Published var exportDocument: BackupDocument?
    private let url: URL

    init() {
        let base = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask).first!
        url = base.appendingPathComponent("trainer-data.json")
        load()
        if data.exercises.isEmpty {
            data.exercises = SeedExercises.all
            save()
        }
    }
    var isDark: Bool { data.settings["theme"]?.string == "dark" }
    func toggleTheme() { data.settings["theme"] = .string(isDark ? "light" : "dark") }
    func save() {
        guard let bytes = try? JSONEncoder.pretty.encode(data) else { return }
        try? bytes.write(to: url, options: .atomic)
    }
    private func load() {
        guard let bytes = try? Data(contentsOf: url), let decoded = try? JSONDecoder().decode(TrainerData.self, from: bytes) else { return }
        data = decoded
    }
    func importBackup(_ bytes: Data) throws {
        // Reject unrelated or malformed JSON before replacing the current local database.
        let object = try JSONSerialization.jsonObject(with: bytes, options: [])
        guard let root = object as? [String: Any] else {
            throw BackupImportError.invalidRoot
        }
        let collectionKeys = ["clients", "exercises", "workouts", "schedule"]
        let hasValidCollection = collectionKeys.contains { key in
            guard let value = root[key] else { return false }
            return value is [[String: Any]]
        }
        let hasSettings = root["settings"] is [String: Any]
        guard hasValidCollection || hasSettings else {
            throw BackupImportError.unrecognizedFormat
        }
        let decoded = try JSONDecoder().decode(TrainerData.self, from: bytes)
        data = decoded
    }
    func makeBackup() { exportDocument = BackupDocument(data: (try? JSONEncoder.pretty.encode(data)) ?? Data()) ; showExporter = true }
    func toggleFavorite(_ record: LegacyRecord) {
        guard let index = data.exercises.firstIndex(where: { $0.id == record.id }) else { return }
        data.exercises[index].fields["favorite"] = .bool(!data.exercises[index].isFavorite)
    }
}

extension JSONEncoder {
    static var pretty: JSONEncoder { let e = JSONEncoder(); e.outputFormatting = [.prettyPrinted, .sortedKeys]; return e }
}
struct BackupDocument: FileDocument {
    static var readableContentTypes: [UTType] {
        [.json]
    }

    var data: Data

    init(data: Data = Data()) {
        self.data = data
    }

    init(configuration: ReadConfiguration) throws {
        data = configuration.file.regularFileContents ?? Data()
    }

    func fileWrapper(
        configuration: WriteConfiguration
    ) throws -> FileWrapper {
        return FileWrapper(regularFileWithContents: data)
    }
}
private enum BackupImportError: LocalizedError {
    case invalidRoot
    case unrecognizedFormat

    var errorDescription: String? {
        switch self {
        case .invalidRoot: return "Файл должен содержать JSON-объект резервной копии."
        case .unrecognizedFormat: return "Не найдены разделы резервной копии Тренера. Текущие данные не изменены."
        }
    }
}
