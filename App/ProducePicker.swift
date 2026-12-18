import SwiftUI

struct ProducePicker: View {
    let use: (FoodForm) -> Void
    @Environment(\.dismiss) private var dismiss
    @State private var term = ""
    @State private var hits: [USDALookup.Hit] = []
    @State private var cache: [String: [USDALookup.Hit]] = [:]
    @State private var message = ""
    @State private var busy = false
    @State private var retry = 0
    private var query: String { term.trimmingCharacters(in: .whitespacesAndNewlines).lowercased() }

    var body: some View {
        NavigationStack {
            List {
                Section("USDA FoodData Central") {
                    if query.count < 2 {
                        Text("Search by name, including the variety or how it was prepared.").foregroundStyle(.secondary)
                    } else if busy {
                        ProgressView("Searching USDA")
                    } else if !message.isEmpty {
                        Text(message)
                        Button("Retry search") { retry += 1 }
                    } else if hits.isEmpty {
                        Text("No matching USDA produce records.").foregroundStyle(.secondary)
                    } else {
                        ForEach(hits) { hit in
                            NavigationLink {
                                USDARecordView(hit: hit, use: use)
                            } label: {
                                VStack(alignment: .leading) {
                                    Text(hit.description)
                                    Text("\(hit.dataType) · FDC \(hit.fdcId)").font(.caption).foregroundStyle(.secondary)
                                }
                            }
                        }
                    }
                }
                let local = (ProduceFood.fruits + ProduceFood.vegetables).filter { $0.matches(query) }
                if !local.isEmpty {
                    Section("FDA raw produce · offline") {
                        ForEach(local) { food in
                            NavigationLink(food.name) { ProducePortion(food: food, use: use) }
                        }
                    }
                }
            }
            .navigationTitle("Find produce")
            .searchable(text: $term, prompt: "Apple, spinach, baked potato…")
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Close") { dismiss() } } }
            .task(id: "\(query)#\(retry)") {
                let keyword = query
                hits = []
                message = ""
                busy = false
                guard keyword.count >= 2 else { return }
                if let saved = cache[keyword] { hits = saved; return }
                busy = true
                do {
                    try await Task.sleep(nanoseconds: 750_000_000)
                    let found = try await USDALookup.search(keyword)
                    try Task.checkCancellation()
                    guard keyword == query else { return }
                    if cache.count >= 50 { cache.removeAll() }
                    cache[keyword] = found
                    hits = found
                } catch {
                    guard !Task.isCancelled, keyword == query else { return }
                    message = error.localizedDescription
                }
                if !Task.isCancelled && keyword == query { busy = false }
            }
        }
        #if os(macOS)
        .frame(minWidth: 440, minHeight: 460)
        #endif
    }
}

private struct USDARecordView: View {
    let hit: USDALookup.Hit
    let use: (FoodForm) -> Void
    @State private var food: ProduceFood?
    @State private var message: String?
    @State private var attempt = 0

    var body: some View {
        Group {
            if let food {
                ProducePortion(food: food, use: use)
            } else if let message {
                VStack(spacing: 12) {
                    Text(message)
                    Button("Retry") { attempt += 1 }
                }.padding()
            } else {
                ProgressView("Loading USDA record")
            }
        }
        .task(id: attempt) {
            message = nil
            do {
                let record = try await USDALookup.food(hit.id)
                try Task.checkCancellation()
                food = record
            } catch {
                if !Task.isCancelled { message = error.localizedDescription }
            }
        }
    }
}

private struct ProducePortion: View {
    let food: ProduceFood
    let use: (FoodForm) -> Void
    @State private var amount = ""
    @State private var measureID = ""
    private var form: FoodForm? {
        guard let value = FoodForm.number(amount) else { return nil }
        return food.label(amount: value, measure: food.measures.first { $0.id == measureID })
    }

    var body: some View {
        Form {
            Section {
                Text(food.name).font(.headline)
                if let url = URL(string: food.source) {
                    Link(food.fdcID.map { "USDA record \($0)" } ?? "FDA raw produce table", destination: url)
                }
                Picker("Measure", selection: $measureID) {
                    Text("Edible weight in grams").tag("")
                    ForEach(food.measures) { measure in
                        Text("\(measure.title) (\(measure.grams.formatted()) g)").tag(measure.id)
                    }
                }
                .onChange(of: measureID) { _, id in amount = id.isEmpty ? "" : "1" }
                TextField(measureID.isEmpty ? "Grams eaten" : "Number of portions", text: $amount)
                    #if os(iOS)
                    .keyboardType(.decimalPad)
                    #endif
            } footer: {
                Text("Weigh the part you eat. Match raw or cooked weight to the selected record.")
            }
            if let form, let nutrients = form.nutrition, let count = FoodForm.number(form.servings) {
                let total = nutrients.scaled(by: count)
                Section("For your amount") {
                    LabeledContent("Calories", value: "\(total.calories.formatted(.number.precision(.fractionLength(0...1)))) kcal")
                    ForEach([("Protein", total.protein), ("Carbs", total.carbs), ("Fat", total.fat)], id: \.0) { item in
                        LabeledContent(item.0, value: "\(item.1.formatted(.number.precision(.fractionLength(0...1)))) g")
                    }
                }
            }
        }
        .formStyle(.grouped)
        .navigationTitle("Portion")
        .toolbar {
            ToolbarItem(placement: .confirmationAction) {
                Button("Use food") { if let form { use(form) } }.disabled(form == nil)
            }
        }
    }
}
