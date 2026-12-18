import SwiftData
import SwiftUI

let leaf = Color(red: 0.13, green: 0.44, blue: 0.32)

struct DiaryView: View {
    @State private var date = Date()
    @State private var lastToday = Date()
    @Environment(\.scenePhase) private var phase

    var body: some View {
        DayView(date: $date)
            .onReceive(NotificationCenter.default.publisher(for: .NSCalendarDayChanged)) { _ in updateToday() }
            .onChange(of: phase) { _, phase in
                if phase == .active { updateToday() }
            }
    }

    private func updateToday() {
        let now = Date()
        if Calendar.current.isDate(date, inSameDayAs: lastToday) { date = now }
        lastToday = now
    }
}

private struct DayView: View {
    @Environment(\.modelContext) private var context
    @Environment(\.dynamicTypeSize) private var typeSize
    @Query private var entries: [DiaryEntry]
    @AppStorage("dailyCalorieGoal") private var goal = 0
    @Binding var date: Date
    @State private var editor: EditorRoute?
    @State private var settings = false
    @State private var error: String?
    @State private var pendingDeletion: DiaryEntry?

    private struct EditorRoute: Identifiable {
        let id = UUID()
        let entry: DiaryEntry?
        let day: String
    }
    init(date: Binding<Date>) {
        _date = date
        let day = DiaryEntry.dayKey(date.wrappedValue)
        _entries = Query(filter: #Predicate<DiaryEntry> { $0.day == day }, sort: \.created, order: .reverse)
    }

    private func edit(_ entry: DiaryEntry? = nil) {
        editor = EditorRoute(entry: entry, day: DiaryEntry.dayKey(date))
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 20) {
                    HStack {
                        Button { move(by: -1) } label: { Image(systemName: "chevron.left") }
                            .accessibilityLabel("Previous day")
                        Spacer()
                        DatePicker("Diary date", selection: $date, in: ...Date(), displayedComponents: .date)
                            .labelsHidden()
                        Spacer()
                        Button { move(by: 1) } label: { Image(systemName: "chevron.right") }
                            .disabled(Calendar.current.isDateInToday(date))
                            .accessibilityLabel("Next day")
                    }
                    summary
                    HStack {
                        Text("Meal log").font(.title2.bold())
                        Spacer()
                        Button { edit() } label: {
                            Label("Add food", systemImage: "plus")
                        }
                        .buttonStyle(.borderedProminent)
                        .accessibilityIdentifier("diary.add")
                    }
                    if entries.isEmpty {
                        ContentUnavailableView("No meals logged", systemImage: "fork.knife",
                                               description: Text("Add a food to start this day’s log."))
                    }
                    ForEach(Meal.allCases, id: \.self) { meal in
                        let group = entries.filter { $0.meal == meal.rawValue }
                        if !group.isEmpty {
                            VStack(alignment: .leading, spacing: 12) {
                                Text(meal.rawValue).font(.headline).foregroundStyle(.secondary)
                                ForEach(group) { entry in
                                    HStack {
                                        Button { edit(entry) } label: {
                                            HStack {
                                                VStack(alignment: .leading, spacing: 3) {
                                                    Text(entry.name).fontWeight(.medium)
                                                    Text("\(entry.servings.formatted()) × \(entry.portion)")
                                                        .font(.caption).foregroundStyle(.secondary)
                                                }
                                                Spacer()
                                                Text("\(entry.total.calories.formatted(.number.precision(.fractionLength(0)))) kcal")
                                                    .monospacedDigit()
                                            }.contentShape(Rectangle())
                                        }.buttonStyle(.plain)
                                        Menu {
                                            Button("Edit") { edit(entry) }
                                            Button("Delete", role: .destructive) { pendingDeletion = entry }
                                        } label: { Image(systemName: "ellipsis.circle").frame(minWidth: 44, minHeight: 44) }
                                        .accessibilityLabel("Options for \(entry.name)")
                                    }
                                    Divider()
                                }
                            }
                        }
                    }
                }.padding(20).frame(maxWidth: 680).frame(maxWidth: .infinity)
            }
            .navigationTitle("Daily Plate")
            .toolbar {
                Button { settings = true } label: { Label("Settings", systemImage: "slider.horizontal.3") }
            }
            .sheet(item: $editor) { route in
                FoodEditor(entry: route.entry, day: route.day)
            }
            .sheet(isPresented: $settings) { SettingsView(goal: $goal) }
            .confirmationDialog("Delete this food from your log?", isPresented: Binding(
                get: { pendingDeletion != nil }, set: { if !$0 { pendingDeletion = nil } }
            ), presenting: pendingDeletion) { item in
                Button("Delete \(item.name)", role: .destructive) {
                    context.delete(item)
                    do { try context.save() } catch {
                        context.rollback()
                        self.error = "Couldn’t delete this entry. \(error.localizedDescription)"
                    }
                }
                Button("Cancel", role: .cancel) {}
            }
            .alert("Diary", isPresented: Binding(get: { error != nil }, set: { if !$0 { error = nil } })) {
                Button("OK") { error = nil }
            } message: { Text(error ?? "") }
        }
        .tint(leaf)
        #if os(macOS)
        .frame(minWidth: 500, minHeight: 540)
        #endif
    }

    private func move(by days: Int) {
        if let next = Calendar.current.date(byAdding: .day, value: days, to: date) {
            date = min(next, Date())
        }
    }

    private var summary: some View {
        let total = entries.reduce(Nutrition.zero) { $0 + $1.total }
        return VStack(alignment: .leading, spacing: 12) {
            Text("Daily energy").font(.headline)
            Text("\(total.calories.formatted(.number.precision(.fractionLength(0)))) kcal")
                .font(.system(.largeTitle, design: .rounded, weight: .bold)).monospacedDigit()
                .accessibilityIdentifier("diary.energy")
            if goal > 0 {
                ProgressView(value: min(total.calories / Double(goal), 1)).tint(.white)
                Text("Daily goal \(goal.formatted()) kcal").font(.caption)
            }
            Divider().overlay(.white.opacity(0.35))
            let layout = typeSize.isAccessibilitySize ? AnyLayout(VStackLayout(alignment: .leading)) : AnyLayout(HStackLayout())
            layout {
                macro("Protein", total.protein)
                macro("Carbs", total.carbs)
                macro("Fat", total.fat)
            }
        }.foregroundStyle(.white).padding(20)
            .background(leaf.gradient, in: RoundedRectangle(cornerRadius: 20))
    }

    private func macro(_ label: String, _ grams: Double) -> some View {
        VStack(alignment: .leading, spacing: 3) {
            Text(label).font(.caption)
            Text("\(grams.formatted(.number.precision(.fractionLength(0...1)))) g").bold().monospacedDigit()
        }.frame(maxWidth: .infinity, alignment: .leading)
    }
}

private struct SettingsView: View {
    @Binding var goal: Int
    @Environment(\.dismiss) private var dismiss
    @State private var draft = ""
    private var value: Int? {
        draft.isEmpty ? 0 : Int(draft).flatMap { (1...1_000_000).contains($0) ? $0 : nil }
    }
    var body: some View {
        NavigationStack {
            Form {
                Section("Optional daily goal") {
                    TextField("Daily calories (kcal)", text: $draft)
                    Text("Enter your own target, or leave it blank to track intake only.").font(.caption)
                }
                Section("Privacy") {
                    Text("Your diary, photos and weight history are saved on this device. Produce search sends the food name and selected record ID to USDA. Barcode lookup sends the barcode to Open Food Facts.")
                    Link("Open Food Facts · Database license (ODbL)", destination: URL(string: "https://world.openfoodfacts.org/data")!)
                    Text("Daily Plate is a personal wellness log.").font(.caption)
                }
            }.formStyle(.grouped).navigationTitle("Settings")
            .onAppear { draft = goal > 0 ? String(goal) : "" }
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save") { if let value { goal = value; dismiss() } }.disabled(value == nil)
                }
            }
        }
        #if os(macOS)
        .frame(width: 470, height: 370)
        #endif
    }
}
