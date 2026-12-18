import SwiftData
import SwiftUI

@main
struct DailyPlateApp: App {
    private let storage = Result {
        #if DEBUG
        if let token = ProcessInfo.processInfo.environment["DAILYPLATE_UI_TEST_STORE"], let id = UUID(uuidString: token) {
            let url = FileManager.default.temporaryDirectory.appendingPathComponent(id.uuidString + ".store")
            let config = ModelConfiguration(url: url, cloudKitDatabase: .none)
            return try ModelContainer(for: DiaryEntry.self, WeightRecord.self, configurations: config)
        }
        #endif
        return try ModelContainer(for: DiaryEntry.self, WeightRecord.self)
    }

    var body: some Scene {
        WindowGroup {
            switch storage {
            case .success(let container):
                TabView {
                    DiaryView().tabItem { Label("Diary", systemImage: "fork.knife") }
                    WeightView().tabItem { Label("Weight", systemImage: "scalemass") }
                }.tint(leaf).modelContainer(container)
            case .failure(let error):
                ContentUnavailableView("Couldn’t open your diary", systemImage: "externaldrive.badge.exclamationmark",
                                       description: Text(error.localizedDescription))
            }
        }
    }
}
