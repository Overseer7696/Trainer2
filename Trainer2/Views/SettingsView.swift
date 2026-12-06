import SwiftUI
import UniformTypeIdentifiers

struct SettingsView: View {
    @EnvironmentObject private var store: TrainerStore
    @State private var pendingImport: Data?
    @State private var showImportConfirmation = false
    @State private var importError: String?

    var body: some View {
        Form {
            Section("Внешний вид") { Toggle("Тёмная тема", isOn: Binding(get: { store.isDark }, set: { _ in store.toggleTheme() })) }
            Section("Отчёты и документы") {
                NavigationLink { ReportsView() } label: { Label("Отчёты и экспорт PDF", systemImage: "doc.richtext") }
            }
            Section("Данные") {
                Button { store.makeBackup() } label: { Label("Экспортировать резервную копию", systemImage: "square.and.arrow.up") }
                Button { store.showImporter = true } label: { Label("Импортировать резервную копию", systemImage: "square.and.arrow.down") }
                LabeledContent("Клиенты", value: "\(store.data.clients.count)")
                LabeledContent("Упражнения", value: "\(store.data.exercises.count)")
                LabeledContent("Тренировки", value: "\(store.data.workouts.count)")
            }
            Section("О приложении") {
                Text("Тренер 2.0 · ранняя версия")
                Text("Данные хранятся локально на устройстве. Исходные поля старого приложения сохраняются при импорте, даже если интерфейс для них ещё не добавлен.").font(.footnote).foregroundStyle(.secondary)
            }
        }
        .navigationTitle("Настройки")
        .fileImporter(isPresented: $store.showImporter, allowedContentTypes: [.json]) { result in
            do {
                let url = try result.get()
                let access = url.startAccessingSecurityScopedResource()
                defer { if access { url.stopAccessingSecurityScopedResource() } }
                pendingImport = try Data(contentsOf: url)
                showImportConfirmation = true
            } catch {
                importError = error.localizedDescription
            }
        }
        .confirmationDialog("Заменить текущие данные?", isPresented: $showImportConfirmation, titleVisibility: .visible) {
            Button("Заменить данные из копии", role: .destructive) {
                guard let pendingImport else { return }
                do {
                    try store.importBackup(pendingImport)
                    self.pendingImport = nil
                } catch {
                    importError = error.localizedDescription
                }
            }
            Button("Отмена", role: .cancel) { pendingImport = nil }
        } message: {
            Text("Текущая база клиентов, программ, тренировок и расписания будет заменена. Перед импортом рекомендуется экспортировать резервную копию.")
        }
        .alert("Не удалось импортировать", isPresented: Binding(
            get: { importError != nil },
            set: { if !$0 { importError = nil } }
        )) {
            Button("Закрыть", role: .cancel) { importError = nil }
        } message: {
            Text(importError ?? "Неизвестная ошибка")
        }
        .fileExporter(
    isPresented: $store.showExporter,
    document: store.exportDocument ?? BackupDocument(),
    contentType: .json,
    defaultFilename: "trainer-backup"
) { _ in }
    }
}
