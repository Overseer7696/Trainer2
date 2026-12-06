import SwiftUI

struct ExercisesView: View {
    @EnvironmentObject private var store: TrainerStore
    @State private var query = ""
    @State private var category = "Все"
    @State private var favoritesOnly = false
    private let categories: [(String, String)] = [
        ("Все", "Все"), ("legs", "Ноги"), ("glutes", "Ягодицы"), ("back", "Спина"),
        ("chest", "Грудь"), ("shoulders", "Плечи"), ("arms", "Руки"), ("abs", "Пресс"), ("cardio", "Кардио")
    ]
    private var filtered: [LegacyRecord] {
        store.data.exercises.filter { item in
            (category == "Все" || item.category == category) && (!favoritesOnly || item.isFavorite) &&
            (query.isEmpty || item.name.localizedCaseInsensitiveContains(query) || item.muscles.localizedCaseInsensitiveContains(query))
        }
    }
    var body: some View {
        Screen(title: "Библиотека") {
            VStack(alignment: .leading, spacing: 14) {
                TextField("Найти упражнение", text: $query).textFieldStyle(.roundedBorder)
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 8) {
                        ForEach(categories, id: \.0) { item in
                            Button(item.1) { category = item.0; favoritesOnly = false }
                                .font(.caption.weight(.semibold))
                                .padding(.horizontal, 12).padding(.vertical, 8)
                                .background(category == item.0 && !favoritesOnly ? TrainerStyle.accent : Color(uiColor: .secondarySystemBackground), in: Capsule())
                                .foregroundStyle(category == item.0 && !favoritesOnly ? .white : .primary)
                        }
                        Button { favoritesOnly.toggle(); category = "Все" } label: {
                            Label("Избранное", systemImage: favoritesOnly ? "star.fill" : "star")
                                .font(.caption.weight(.semibold)).padding(.horizontal, 12).padding(.vertical, 8)
                                .background(favoritesOnly ? TrainerStyle.accent : Color(uiColor: .secondarySystemBackground), in: Capsule())
                                .foregroundStyle(favoritesOnly ? .white : .primary)
                        }
                    }
                }
                Text("Показано: \(filtered.count) из \(store.data.exercises.count)")
                    .font(.caption).foregroundStyle(.secondary)
                if filtered.isEmpty {
                    ContentUnavailableView("Ничего не найдено", systemImage: "magnifyingglass", description: Text("Измените запрос или категорию."))
                } else {
                    LazyVStack(spacing: 10) {
                        ForEach(filtered) { item in
                            NavigationLink { ExerciseDetailView(record: item) } label: {
                                ExerciseRow(record: item)
                            }.buttonStyle(.plain)
                        }
                    }
                }
            }
        }
    }
}

private struct ExerciseRow: View {
    let record: LegacyRecord
    var body: some View {
        HStack(spacing: 12) {
            AsyncImage(url: URL(string: record.photo)) { phase in
                if let image = phase.image { image.resizable().scaledToFill() }
                else { Image(systemName: "dumbbell.fill").font(.title2).foregroundStyle(TrainerStyle.accent) }
            }
            .frame(width: 64, height: 64).background(Color(uiColor: .secondarySystemBackground))
            .clipShape(RoundedRectangle(cornerRadius: 12))
            VStack(alignment: .leading, spacing: 4) {
                Text(record.name).font(.subheadline.weight(.semibold)).foregroundStyle(.primary)
                Text(record.muscles).font(.caption).foregroundStyle(.secondary).lineLimit(2)
                if record.isCustom { Text("Своё упражнение").font(.caption2).foregroundStyle(TrainerStyle.accent) }
            }
            Spacer(minLength: 2)
            if record.isFavorite { Image(systemName: "star.fill").foregroundStyle(TrainerStyle.accent) }
            Image(systemName: "chevron.right").font(.caption).foregroundStyle(.tertiary)
        }
        .padding(10).background(Color(uiColor: .secondarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: 16))
    }
}

private struct ExerciseDetailView: View {
    @EnvironmentObject private var store: TrainerStore
    let record: LegacyRecord
    private var current: LegacyRecord { store.data.exercises.first(where: { $0.id == record.id }) ?? record }
    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                AsyncImage(url: URL(string: current.photo)) { phase in
                    if let image = phase.image { image.resizable().scaledToFit() }
                    else { RoundedRectangle(cornerRadius: 18).fill(Color(uiColor: .secondarySystemBackground)).overlay(Image(systemName: "dumbbell.fill").font(.largeTitle).foregroundStyle(TrainerStyle.accent)) }
                }.frame(maxWidth: .infinity).frame(height: 220).clipShape(RoundedRectangle(cornerRadius: 18))
                VStack(alignment: .leading, spacing: 6) {
                    Text(current.name).font(.title2.bold())
                    Text(current.muscles).foregroundStyle(.secondary)
                    Button { store.toggleFavorite(current) } label: {
                        Label(current.isFavorite ? "Убрать из избранного" : "В избранное", systemImage: current.isFavorite ? "star.fill" : "star")
                    }.tint(TrainerStyle.accent)
                }
                if !current.schema.isEmpty { DetailSection(title: "Схема", content: current.schema) }
                if !current.technique.isEmpty { DetailListSection(title: "Техника", items: current.technique, symbol: "checkmark.circle.fill") }
                if !current.mistakes.isEmpty { DetailListSection(title: "Частые ошибки", items: current.mistakes, symbol: "exclamationmark.triangle.fill") }
                if !current.tip.isEmpty { DetailSection(title: "Совет", content: current.tip) }
            }.padding(16)
        }
        .background(Color(uiColor: .systemGroupedBackground))
        .navigationTitle("Упражнение").navigationBarTitleDisplayMode(.inline)
    }
}

private struct DetailSection: View {
    let title: String; let content: String
    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(title).font(.headline)
            Text(content).font(.body).frame(maxWidth: .infinity, alignment: .leading)
        }.padding(14).background(Color(uiColor: .secondarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: 14))
    }
}

private struct DetailListSection: View {
    let title: String; let items: [String]; let symbol: String
    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(title).font(.headline)
            ForEach(Array(items.enumerated()), id: \.offset) { _, item in
                Label(item, systemImage: symbol).font(.subheadline).frame(maxWidth: .infinity, alignment: .leading)
            }
        }.padding(14).background(Color(uiColor: .secondarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: 14))
    }
}



