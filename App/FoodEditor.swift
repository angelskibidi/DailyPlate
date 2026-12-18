import SwiftData
import SwiftUI
import PhotosUI
import CoreTransferable
import ImageIO
import UniformTypeIdentifiers

struct FoodEditor: View {
    let entry: DiaryEntry?
    let day: String
    @Query private var history: [DiaryEntry]
    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var context
    @State private var form: FoodForm
    @State private var meal: Meal
    private enum Lookup: String, Identifiable {
        case barcode, produce
        var id: String { rawValue }
    }
    @State private var lookup: Lookup?
    @State private var photo: Data?
    @State private var selection: PhotosPickerItem?
    @State private var error: String?
    @State private var originalForm: FoodForm
    @State private var originalMeal: Meal
    @State private var originalPhoto: Data?
    @State private var confirmDiscard = false
    @State private var replacement: FoodForm?
    @State private var lookedUpLabel: FoodForm?

    init(entry: DiaryEntry?, day: String) {
        self.entry = entry
        self.day = day
        var descriptor = FetchDescriptor<DiaryEntry>(sortBy: [SortDescriptor(\.created, order: .reverse)])
        descriptor.fetchLimit = 60
        _history = Query(descriptor)
        let attached = entry.flatMap { $0.modelContext == nil ? nil : $0 }
        let initial = attached?.form ?? FoodForm()
        let initialMeal = attached.flatMap { Meal(rawValue: $0.meal) } ?? .lunch
        _form = State(initialValue: initial)
        _originalForm = State(initialValue: initial)
        _meal = State(initialValue: initialMeal)
        _originalMeal = State(initialValue: initialMeal)
        _originalPhoto = State(initialValue: attached?.photo)
        _photo = State(initialValue: attached?.photo)
    }

    private var dirty: Bool { form != originalForm || meal != originalMeal || photo != originalPhoto || selection != nil }

    private var recent: [DiaryEntry] {
        var seen = Set<[String]>()
        var labels: [DiaryEntry] = []
        for entry in history {
            let key = [entry.name.lowercased(), entry.portion.lowercased(), entry.barcode]
            if seen.insert(key).inserted { labels.append(entry) }
            if labels.count == 12 { break }
        }
        return labels
    }

    var body: some View {
        NavigationStack {
            Form {
                Section("Food") {
                    if entry == nil {
                        Button { lookup = .produce } label: { Label("Find produce", systemImage: "carrot") }
                        Button { lookup = .barcode } label: { Label("Find by barcode", systemImage: "barcode.viewfinder") }
                        let labels = recent
                        if !labels.isEmpty {
                            Menu("Use a recent food") {
                                ForEach(labels) { item in
                                    Button("\(item.name) · \(item.portion)") {
                                        choose(item.form)
                                    }
                                }
                            }
                        }
                    }
                    row("Name", "e.g. Greek yogurt", $form.name)
                    if let source = form.sourceURL, let url = URL(string: source) {
                        Link("Nutrition source", destination: url)
                    }
                    Picker("Meal", selection: $meal) {
                        ForEach(Meal.allCases, id: \.self) { Text($0.rawValue).tag($0) }
                    }
                    row("Label serving", "e.g. 170 g", $form.portion)
                    numeric("Servings eaten", $form.servings)
                }
                Section {
                    numeric("Calories (kcal)", $form.calories)
                    numeric("Protein (g)", $form.protein)
                    numeric("Carbs (g)", $form.carbs)
                    numeric("Fat (g)", $form.fat)
                } header: { Text("Nutrition per label serving") }
                  footer: { Text(form.validationMessage ?? "Values are per label serving.") }
                if let energy = FoodForm.number(form.calories), let amount = FoodForm.number(form.servings), amount > 0 {
                    LabeledContent("Calories to log", value: "\((energy * amount).formatted(.number.precision(.fractionLength(0...1)))) kcal")
                }
                Section("Meal photo") {
                    if let photo, let source = CGImageSourceCreateWithData(photo as CFData, nil),
                       let image = CGImageSourceCreateImageAtIndex(source, 0, nil) {
                        Image(decorative: image, scale: 1).resizable().scaledToFit().frame(maxHeight: 140)
                    }
                    PhotosPicker(selection: $selection, matching: .images) {
                        Label(photo == nil ? "Attach a photo" : "Change photo", systemImage: "photo")
                    }
                    if selection != nil { ProgressView("Preparing photo") }
                    if photo != nil { Button("Remove photo") { selection = nil; photo = nil } }
                }
                if let error { Text(error).foregroundStyle(.red) }
            }
            .formStyle(.grouped)
            .navigationTitle(entry == nil ? "Add food" : "Edit food")
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") {
                        if dirty { confirmDiscard = true } else { dismiss() }
                    }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save") { save() }.disabled(!form.valid || selection != nil)
                }
            }
            .sheet(item: $lookup, onDismiss: {
                if let label = lookedUpLabel {
                    lookedUpLabel = nil
                    choose(label)
                }
            }) { selection in
                switch selection {
                case .barcode:
                    BarcodeLookup(apply: { lookedUpLabel = $0 }, manual: { code in
                        if !code.isEmpty { form.barcode = code }
                    })
                case .produce:
                    ProducePicker { food in
                        lookedUpLabel = food
                        lookup = nil
                    }
                }
            }
            .interactiveDismissDisabled(dirty)
            .confirmationDialog("Discard your changes?", isPresented: $confirmDiscard) {
                Button("Discard changes", role: .destructive) { dismiss() }
                Button("Keep editing", role: .cancel) {}
            }
            .alert("Replace the food label you entered?", isPresented: Binding(
                get: { replacement != nil }, set: { if !$0 { replacement = nil } }
            ), presenting: replacement) { newLabel in
                Button("Replace label") { form = newLabel }
                Button("Keep current label", role: .cancel) {}
            }
            .task(id: selection) {
                guard let item = selection else { return }
                do {
                    guard let thumbnail = try await item.loadTransferable(type: MealThumbnail.self) else {
                        throw CocoaError(.fileReadCorruptFile)
                    }
                    try Task.checkCancellation()
                    guard item == selection else { return }
                    photo = thumbnail.data
                } catch {
                    if !Task.isCancelled && item == selection { self.error = "Couldn’t open that photo. \(error.localizedDescription)" }
                }
                if !Task.isCancelled && item == selection { selection = nil }
            }
        }
        #if os(macOS)
        .frame(minWidth: 510, minHeight: 570)
        #endif
    }

    private func choose(_ label: FoodForm) {
        if form != originalForm && form != label { replacement = label } else { form = label }
    }

    private func row(_ title: String, _ hint: String, _ value: Binding<String>) -> some View {
        LabeledContent(title) {
            TextField(hint, text: value).multilineTextAlignment(.trailing).accessibilityLabel(title)
        }
    }

    private func numeric(_ title: String, _ value: Binding<String>) -> some View {
        row(title, "Enter value", value)
            #if os(iOS)
            .keyboardType(.decimalPad)
            #endif
    }

    private func save() {
        guard form.valid, let values = form.nutrition, let amount = FoodForm.number(form.servings) else { return }
        if let entry {
            guard entry.modelContext != nil, entry.form == originalForm,
                  entry.meal == originalMeal.rawValue, entry.photo == originalPhoto else {
                error = "This entry changed in another window. Reopen it to see the latest version."
                return
            }
        }
        let target = entry ?? DiaryEntry(day: day)
        target.update(meal: meal, form: form, values: values, amount: amount, photo: photo)
        if entry == nil { context.insert(target) }
        do { try context.save(); dismiss() } catch {
            context.rollback()
            self.error = "Couldn’t save this food. \(error.localizedDescription)"
        }
    }

}

private struct MealThumbnail: Transferable {
    let data: Data

    static var transferRepresentation: some TransferRepresentation {
        FileRepresentation(importedContentType: .image) { received in
            guard let data = thumbnail(from: received.file) else { throw CocoaError(.fileReadCorruptFile) }
            return MealThumbnail(data: data)
        }
    }

    private static func thumbnail(from url: URL) -> Data? {
        guard let source = CGImageSourceCreateWithURL(url as CFURL, [kCGImageSourceShouldCache: false] as CFDictionary) else { return nil }
        let options: [CFString: Any] = [kCGImageSourceCreateThumbnailFromImageAlways: true,
                                        kCGImageSourceThumbnailMaxPixelSize: 1024,
                                        kCGImageSourceCreateThumbnailWithTransform: true]
        guard let image = CGImageSourceCreateThumbnailAtIndex(source, 0, options as CFDictionary) else { return nil }
        let output = NSMutableData()
        guard let destination = CGImageDestinationCreateWithData(output, UTType.jpeg.identifier as CFString, 1, nil) else { return nil }
        CGImageDestinationAddImage(destination, image, [kCGImageDestinationLossyCompressionQuality: 0.78] as CFDictionary)
        return CGImageDestinationFinalize(destination) ? output as Data : nil
    }
}
