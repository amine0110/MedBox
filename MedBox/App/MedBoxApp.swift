import SwiftUI
import SwiftData

@main
struct MedBoxApp: App {
    let container: ModelContainer
    @State private var backup = BackupService()

    init() {
        // `-demo`: in-memory store with fake medicines (Simulator tests, screenshots).
        let demo = ProcessInfo.processInfo.arguments.contains("-demo")
        let config = ModelConfiguration(isStoredInMemoryOnly: demo)
        container = try! ModelContainer(for: Medicine.self, configurations: config)
        if demo { DemoData.insert(into: container.mainContext) }
    }

    var body: some Scene {
        WindowGroup {
            RootView()
                .environment(backup)
        }
        .modelContainer(container)
    }
}
