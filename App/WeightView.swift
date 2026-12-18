import Charts
import SwiftData
import SwiftUI

struct WeightView: View {
    @Query(sort: \WeightRecord.day, order: .reverse) private var weights: [WeightRecord]
    @Environment(\.modelContext) private var context
    @AppStorage("weightUnit") private var unit: WeightUnit = .pounds
    @State private var editor: EditDate?
    @State private var removal: WeightRecord?
    @State private var error: String?
    @State private var days = 0

    private struct EditDate: Identifiable {
        let id = UUID()
        var entry: WeightRecord?
    }

    var body: some View {
        NavigationStack {
            List {
                Section {
                    Picker("Weight unit", selection: $unit) {
                        ForEach(WeightUnit.allCases, id: \.self) { Text($0.rawValue).tag($0) }
                    }.pickerStyle(.segmented)
                    if let latest = weights.first {
                        LabeledContent("Latest weight", value: formatted(latest.kilograms))
                        Picker("Chart history", selection: $days) {
                            Text("30 days").tag(30)
                            Text("90 days").tag(90)
                            Text("All").tag(0)
                        }.pickerStyle(.segmented)
                        let today = WeightDay.stamp(.now)
                        let cutoff = today.addingTimeInterval(-Double(max(0, days - 1)) * 86_400)
                        let points = weights.reversed().filter { days == 0 || $0.day >= cutoff }
                        WeightTrend(points: points, unit: unit)
                    }
                }
                if weights.isEmpty {
                    ContentUnavailableView("No weights logged", systemImage: "scalemass",
                                           description: Text("Log your first weigh-in to start the chart."))
                } else {
                    Section("Weight history") {
                        ForEach(weights) { record in
                            HStack {
                                Text(WeightDay.localDate(record.day), format: .dateTime.month(.abbreviated).day().year())
                                Spacer()
                                Text(formatted(record.kilograms)).monospacedDigit()
                                Menu {
                                    Button("Edit weight") { editor = EditDate(entry: record) }
                                    Button("Delete weight", role: .destructive) { removal = record }
                                } label: { Image(systemName: "ellipsis.circle").frame(minWidth: 36, minHeight: 40) }
                                .accessibilityLabel("Weight entry options")
                            }
                        }
                    }
                }
            }
            .navigationTitle("Weight")
            .toolbar { Button { editor = EditDate() } label: { Label("Log weight", systemImage: "plus") } }
            .sheet(item: $editor) { route in WeightEditor(entry: route.entry, unit: unit) }
            .confirmationDialog("Delete this weigh-in?", isPresented: Binding(
                get: { removal != nil }, set: { if !$0 { removal = nil } }), presenting: removal) { record in
                    Button("Delete weight", role: .destructive) {
                        context.delete(record)
                        do { try context.save() } catch {
                            context.rollback()
                            self.error = error.localizedDescription
                        }
                    }
                }
            .alert("Couldn’t delete weight", isPresented: Binding(
                get: { error != nil }, set: { if !$0 { error = nil } })) {
                    Button("OK") { error = nil }
                } message: { Text(error ?? "") }
        }
        #if os(macOS)
        .frame(minWidth: 500, minHeight: 540)
        #endif
    }

    private func formatted(_ kg: Double) -> String {
        "\(unit.display(kg).formatted(.number.precision(.fractionLength(0...2)))) \(unit.rawValue)"
    }
}

private struct WeightTrend: View {
    let points: [WeightRecord]
    let unit: WeightUnit

    var body: some View {
        let values = points.map { unit.display($0.kilograms) }
        if let first = points.first, let last = points.last, let low = values.min(), let high = values.max() {
            let pad = max((high - low) * 0.12, 0.5)
            let start = WeightDay.localDate(first.day).addingTimeInterval(-43_200)
            let end = WeightDay.localDate(last.day).addingTimeInterval(43_200)
            Chart(points) { record in
                let date = WeightDay.localDate(record.day)
                let mass = unit.display(record.kilograms)
                LineMark(x: .value("Date", date), y: .value(unit.rawValue, mass))
                PointMark(x: .value("Date", date), y: .value(unit.rawValue, mass))
            }
            .foregroundStyle(leaf)
            .chartXScale(domain: start...end)
            .chartYScale(domain: max(0, low - pad)...(high + pad))
            .chartYAxisLabel(unit.rawValue)
            .frame(height: 205)
            .accessibilityLabel("Logged body weight in \(unit.rawValue)")
        } else {
            Text("No weigh-ins in this period.").foregroundStyle(.secondary)
        }
    }
}

private struct WeightEditor: View {
    let entry: WeightRecord?
    let unit: WeightUnit
    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var context
    @State private var date: Date
    @State private var text: String
    @State private var error: String?
    @State private var replaceExisting = false
    @State private var originalKG: Double?

    init(entry: WeightRecord?, unit: WeightUnit) {
        self.entry = entry
        self.unit = unit
        _originalKG = State(initialValue: entry?.kilograms)
        _date = State(initialValue: entry.map { min(WeightDay.localDate($0.day), .now) } ?? .now)
        _text = State(initialValue: entry.map { unit.display($0.kilograms).formatted(.number.grouping(.never).precision(.fractionLength(0...4))) } ?? "")
    }

    private var kg: Double? {
        guard let value = FoodForm.number(text), value > 0 else { return nil }
        let converted = unit.toKilograms(value)
        return converted.isFinite && converted > 0 ? converted : nil
    }

    var body: some View {
        NavigationStack {
            Form {
                DatePicker("Date", selection: $date, in: ...Date(), displayedComponents: .date).disabled(entry != nil)
                LabeledContent("Weight (\(unit.rawValue))") {
                    TextField("Weight", text: $text).multilineTextAlignment(.trailing)
                        #if os(iOS)
                        .keyboardType(.decimalPad)
                        #endif
                }
                if !text.isEmpty && kg == nil { Text("Enter a positive weight.").foregroundStyle(.secondary) }
                if let error { Text(error).foregroundStyle(.red) }
            }
            .formStyle(.grouped)
            .navigationTitle(entry == nil ? "Log weight" : "Edit weight")
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) { Button("Save") { save() }.disabled(kg == nil) }
            }
            .confirmationDialog("Replace the weight already logged for this date?", isPresented: $replaceExisting) {
                Button("Replace weight") { save(replace: true) }
                Button("Cancel", role: .cancel) {}
            }
        }
        #if os(macOS)
        .frame(width: 400, height: 260)
        #endif
    }

    private func save(replace: Bool = false) {
        guard let kg else { return }
        let day = WeightDay.stamp(date)
        do {
            if let entry {
                guard entry.modelContext != nil, entry.kilograms == originalKG else {
                    error = "This weigh-in changed. Reopen it to edit the latest value."
                    return
                }
                entry.kilograms = kg
            } else {
                let query = FetchDescriptor<WeightRecord>(predicate: #Predicate { $0.day == day })
                if let existing = try context.fetch(query).first {
                    guard replace else { replaceExisting = true; return }
                    existing.kilograms = kg
                } else {
                    context.insert(WeightRecord(day: day, kilograms: kg))
                }
            }
            try context.save()
            dismiss()
        } catch {
            context.rollback()
            self.error = error.localizedDescription
        }
    }
}
