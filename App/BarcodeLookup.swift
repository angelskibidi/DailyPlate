import SwiftUI
import SwiftData
#if os(iOS)
import AVFoundation
import VisionKit
#endif

struct BarcodeLookup: View {
    let apply: (FoodForm) -> Void
    let manual: (String) -> Void
    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss
    @State private var code = ""
    @State private var message = ""
    @State private var task: Task<Void, Never>?
    #if os(iOS)
    @State private var camera = false
    #endif

    var body: some View {
        NavigationStack {
            Form {
                Section("Product barcode") {
                    TextField("8, 12, 13 or 14 digits", text: $code)
                        #if os(iOS)
                        .keyboardType(.numberPad)
                        #endif
                    #if os(iOS)
                    Button { Task { await openCamera() } } label: {
                        Label("Scan with camera", systemImage: "barcode.viewfinder")
                    }
                    #endif
                }.disabled(task != nil)
                Section {
                    Button("Look up product") {
                        task = Task { await lookup() }
                    }.disabled(task != nil || !FoodForm.validBarcode(code))
                    if task != nil { ProgressView() }
                    if !message.isEmpty { Text(message) }
                    Button("Enter label manually") {
                        task?.cancel()
                        manual(code)
                        dismiss()
                    }.disabled(!code.isEmpty && !FoodForm.validBarcode(code))
                    if !code.isEmpty && !FoodForm.validBarcode(code) {
                        Text("Use 8, 12, 13 or 14 digits. Clear the field to continue without a barcode.").font(.footnote)
                    }
                } footer: {
                    Text("Lookup checks your past entries first. For a new product, it sends the barcode to Open Food Facts. Review the values against your package.")
                }
            }.formStyle(.grouped).navigationTitle("Find a food")
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { task?.cancel(); dismiss() }
                }
            }
            .onDisappear { task?.cancel() }
            #if os(iOS)
            .sheet(isPresented: $camera) {
                VStack {
                    HStack { Text("Scan a product barcode").font(.headline); Spacer(); Button("Close") { camera = false } }
                        .padding()
                    BarcodeCamera { result in
                        code = result
                        camera = false
                        message = "Barcode captured. Tap Look up product."
                    } failed: {
                        camera = false
                        message = "Camera unavailable. Type the digits under the barcode."
                    }
                }
            }
            #endif
        }
        #if os(macOS)
        .frame(width: 450, height: 360)
        #endif
    }

    private func finish(_ form: FoodForm) { apply(form); dismiss() }

    @MainActor private func lookup() async {
        defer { task = nil }
        message = ""
        let identifier = FoodForm.canonicalBarcode(code)
        guard !identifier.isEmpty else { return }
        let variants = [8, 12, 13, 14].map { String(identifier.suffix($0)) }
            .filter { FoodForm.canonicalBarcode($0) == identifier }
        var query = FetchDescriptor<DiaryEntry>(predicate: #Predicate { variants.contains($0.barcode) },
                                                sortBy: [SortDescriptor(\.created, order: .reverse)])
        query.fetchLimit = 1
        do {
            try Task.checkCancellation()
            if let saved = try context.fetch(query).first {
                finish(saved.form)
                return
            }
            let result = try await ProductLookup.fetch(code)
            try Task.checkCancellation()
            finish(result)
        } catch let failure as LookupFailure {
            if Task.isCancelled { return }
            failure.printDiagnostic()
            message = failure.localizedDescription
        } catch {
            if !Task.isCancelled { message = "Lookup failed. \(error.localizedDescription)" }
        }
    }

    #if os(iOS)
    @MainActor private func openCamera() async {
        guard DataScannerViewController.isSupported else {
            message = "This device doesn’t support live scanning. Type the barcode below the label."
            return
        }
        let allowed = await AVCaptureDevice.requestAccess(for: .video)
        if allowed && DataScannerViewController.isAvailable { camera = true }
        else { message = "Camera unavailable. Type the barcode, or check camera access in Settings." }
    }
    #endif
}

#if os(iOS)
private struct BarcodeCamera: UIViewControllerRepresentable {
    let found: (String) -> Void
    let failed: () -> Void
    func makeCoordinator() -> Coordinator { Coordinator(parent: self) }
    func makeUIViewController(context: Context) -> DataScannerViewController {
        let controller = DataScannerViewController(recognizedDataTypes: [.barcode(symbologies: [.ean8, .ean13, .itf14])],
            qualityLevel: .balanced, recognizesMultipleItems: false, isHighlightingEnabled: true)
        controller.delegate = context.coordinator
        return controller
    }
    func updateUIViewController(_ controller: DataScannerViewController, context: Context) {
        guard !controller.isScanning, !context.coordinator.finished else { return }
        do { try controller.startScanning() }
        catch { context.coordinator.finished = true; DispatchQueue.main.async { failed() } }
    }
    static func dismantleUIViewController(_ controller: DataScannerViewController, coordinator: Coordinator) {
        controller.stopScanning()
    }
    @MainActor final class Coordinator: NSObject, DataScannerViewControllerDelegate {
        let parent: BarcodeCamera
        var finished = false
        init(parent: BarcodeCamera) { self.parent = parent }
        func dataScanner(_ dataScanner: DataScannerViewController, didAdd addedItems: [RecognizedItem], allItems: [RecognizedItem]) {
            for item in addedItems {
                guard !finished, case .barcode(let barcode) = item,
                      let code = barcode.payloadStringValue, FoodForm.validBarcode(code) else { continue }
                finished = true
                dataScanner.stopScanning()
                parent.found(code)
            }
        }
        func dataScanner(_ dataScanner: DataScannerViewController, becameUnavailableWithError error: DataScannerViewController.ScanningUnavailable) {
            guard !finished else { return }
            finished = true
            parent.failed()
        }
    }
}
#endif
