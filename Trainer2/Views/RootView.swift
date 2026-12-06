import SwiftUI

struct RootView: View {
    @EnvironmentObject private var store: TrainerStore
    private let tabs = [
        ("Главная", "square.grid.2x2.fill"),
        ("Клиенты", "person.2.fill"),
        ("База", "books.vertical.fill"),
        ("Расписание", "calendar"),
        ("История", "chart.xyaxis.line")
    ]

    var body: some View {
        TabView(selection: $store.selectedTab) {
            DashboardView().tabItem { Label(tabs[0].0, systemImage: tabs[0].1) }.tag(0)
            ClientsView().tabItem { Label(tabs[1].0, systemImage: tabs[1].1) }.tag(1)
            ExercisesView().tabItem { Label(tabs[2].0, systemImage: tabs[2].1) }.tag(2)
            ScheduleView().tabItem { Label(tabs[3].0, systemImage: tabs[3].1) }.tag(3)
            HistoryView().tabItem { Label(tabs[4].0, systemImage: tabs[4].1) }.tag(4)
        }
        .tint(TrainerStyle.accent)
        .toolbarBackground(.visible, for: .tabBar)
    }
}

enum TrainerStyle {
    static let accent = Color(red: 1, green: 0.42, blue: 0.21)
    static let ink = Color(red: 0.10, green: 0.10, blue: 0.11)
}

struct Screen<Content: View>: View {
    let title: String
    @ViewBuilder var content: Content

    var body: some View {
        NavigationStack {
            ScrollView { content.padding(16) }
                .background(Color(uiColor: .systemGroupedBackground))
                .navigationTitle(title)
                .toolbar {
                    ToolbarItem(placement: .topBarTrailing) {
                        NavigationLink { SettingsView() } label: {
                            Image(systemName: "gearshape.fill")
                        }
                        .accessibilityLabel("Настройки")
                    }
                }
        }
    }
}

struct MetricCard: View {
    let title: String
    let value: String
    let symbol: String

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Image(systemName: symbol).foregroundStyle(TrainerStyle.accent).font(.title2)
            Text(value).font(.system(size: 27, weight: .bold, design: .rounded))
            Text(title).font(.caption).foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(15)
        .background(.background, in: RoundedRectangle(cornerRadius: 17))
    }
}

struct DashboardView: View {
    @EnvironmentObject private var store: TrainerStore

    private var upcomingRecords: [LegacyRecord] {
        let today = Self.isoDate(Date())
        return store.data.schedule
            .filter { record in
                let date = record.fields["date"]?.string ?? ""
                let status = record.fields["status"]?.string ?? ((record.fields["done"]?.bool == true) ? "done" : "planned")
                return date >= today && status == "planned"
            }
            .sorted {
                let lhs = "\($0.fields["date"]?.string ?? "") \($0.fields["time"]?.string ?? "")"
                let rhs = "\($1.fields["date"]?.string ?? "") \($1.fields["time"]?.string ?? "")"
                return lhs < rhs
            }
    }

    var body: some View {
        Screen(title: "Тренер") {
            VStack(alignment: .leading, spacing: 16) {
                ZStack(alignment: .bottomLeading) {
                    RoundedRectangle(cornerRadius: 22).fill(TrainerStyle.ink.gradient)
                    VStack(alignment: .leading, spacing: 7) {
                        Text(Date.now.formatted(date: .complete, time: .omitted))
                            .font(.subheadline).foregroundStyle(.white.opacity(0.7))
                        Text("Работаем на результат")
                            .font(.title2.bold()).foregroundStyle(.white)
                        Text("Ваша тренерская панель")
                            .foregroundStyle(.white.opacity(0.75))
                    }
                    .padding(20)
                }
                .frame(height: 145)

                LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], spacing: 12) {
                    MetricCard(title: "Клиенты", value: "\(store.data.clients.count)", symbol: "person.2.fill")
                    MetricCard(title: "Упражнения", value: "\(store.data.exercises.count)", symbol: "dumbbell.fill")
                    MetricCard(title: "Тренировки", value: "\(store.data.workouts.count)", symbol: "figure.strengthtraining.traditional")
                    MetricCard(title: "Записи", value: "\(store.data.schedule.count)", symbol: "calendar")
                }

                HStack(spacing: 10) {
                    NavigationLink { ClientsView() } label: {
                        Label("Клиенты", systemImage: "person.badge.plus")
                            .frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.borderedProminent)
                    .tint(TrainerStyle.accent)

                    NavigationLink { ReportsView() } label: {
                        Label("Отчёты", systemImage: "doc.richtext")
                            .frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.bordered)
                }

                VStack(alignment: .leading, spacing: 10) {
                    HStack {
                        Text("Ближайшие занятия").font(.headline)
                        Spacer()
                        NavigationLink("Все") { ScheduleView() }
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(TrainerStyle.accent)
                    }

                    if upcomingRecords.isEmpty {
                        ContentUnavailableView(
                            "Нет предстоящих занятий",
                            systemImage: "calendar.badge.plus",
                            description: Text("Добавьте запись в расписание, и она появится здесь.")
                        )
                        .padding(.vertical, 8)
                    } else {
                        ForEach(upcomingRecords.prefix(5)) { record in
                            RecordRow(record: record, icon: "calendar")
                        }
                    }
                }
                .padding(16)
                .background(.background, in: RoundedRectangle(cornerRadius: 18))
            }
        }
    }

    private static func isoDate(_ date: Date) -> String {
        let formatter = DateFormatter()
        formatter.calendar = Calendar(identifier: .gregorian)
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.timeZone = .current
        formatter.dateFormat = "yyyy-MM-dd"
        return formatter.string(from: date)
    }
}

struct RecordRow: View {
    let record: LegacyRecord
    let icon: String

    var body: some View {
        HStack(spacing: 12) {
            Image(systemName: icon)
                .foregroundStyle(TrainerStyle.accent)
                .frame(width: 38, height: 38)
                .background(TrainerStyle.accent.opacity(0.12), in: RoundedRectangle(cornerRadius: 11))
            VStack(alignment: .leading, spacing: 3) {
                Text(record.fields["clientName"]?.string ?? record.name)
                    .font(.subheadline.weight(.semibold))
                let date = record.fields["date"]?.string ?? ""
                let time = record.fields["time"]?.string ?? ""
                let duration = Int(record.fields["duration"]?.number ?? 60)
                Text([date, time, "\(duration) мин"].filter { !$0.isEmpty }.joined(separator: " · "))
                    .font(.caption).foregroundStyle(.secondary)
            }
            Spacer(minLength: 0)
        }
        .padding(.vertical, 4)
    }
}
