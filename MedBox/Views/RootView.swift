import SwiftUI
import SwiftData

struct RootView: View {
    @Environment(\.modelContext) private var context
    @Environment(\.scenePhase) private var phase
    @Environment(BackupService.self) private var backup
    @Query(sort: \Medicine.name) private var all: [Medicine]

    enum Mode: String, CaseIterable { case all = "All", illness = "By illness" }

    @State private var search = ""
    @State private var mode: Mode = .all
    @State private var showNew = false
    @State private var showSettings = false

    private var filtered: [Medicine] { all.filter { $0.matches(search) } }

    var body: some View {
        NavigationStack {
            Group {
                if all.isEmpty {
                    EmptyCabinet { showNew = true }
                } else if mode == .all {
                    allList
                } else {
                    illnessList
                }
            }
            .navigationTitle("MedBox")
            .searchable(text: $search, prompt: "Medicine or illness")
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button { showSettings = true } label: {
                        Image(systemName: backup.lastError == nil ? "gearshape" : "exclamationmark.icloud")
                    }
                    .accessibilityLabel("Settings")
                }
                ToolbarItem(placement: .topBarTrailing) {
                    Button { showNew = true } label: { Image(systemName: "plus") }
                        .accessibilityLabel("Add medicine")
                }
            }
            .safeAreaInset(edge: .top) {
                if !all.isEmpty {
                    Picker("View", selection: $mode) {
                        ForEach(Mode.allCases, id: \.self) { Text($0.rawValue) }
                    }
                    .pickerStyle(.segmented)
                    .padding(.horizontal)
                    .padding(.bottom, 6)
                }
            }
            .navigationDestination(for: Medicine.self) { MedicineDetail(medicine: $0) }
            .navigationDestination(for: IllnessTag.self) { IllnessView(tag: $0.name) }
        }
        .sheet(isPresented: $showNew) { MedicineEditor(medicine: nil) }
        .sheet(isPresented: $showSettings) { SettingsView() }
        .task { await backup.start(context: context) }
        .onChange(of: phase) { _, p in
            if p == .active { Task { await backup.sync(context: context) } }
        }
        .onChange(of: all.map(\.updatedAt)) { _, _ in
            Reminders.reschedule(all)
            Task { await backup.sync(context: context) }
        }
    }

    // MARK: All, sorted by expiry

    private var allList: some View {
        let groups = Dictionary(grouping: filtered) { $0.expiryState() }
        return List {
            if filtered.isEmpty { noResults }
            ForEach([ExpiryState.expired, .soon, .ok, .unknown], id: \.self) { state in
                if let meds = groups[state], !meds.isEmpty {
                    Section(state == .ok ? "Good" : state.label) {
                        ForEach(meds.sorted(by: byExpiry)) { med in
                            NavigationLink(value: med) { MedicineRow(medicine: med) }
                        }
                    }
                }
            }
        }
    }

    private func byExpiry(_ a: Medicine, _ b: Medicine) -> Bool {
        switch (a.expiry, b.expiry) {
        case let (x?, y?) where x != y: x < y
        default: a.name.localizedCaseInsensitiveCompare(b.name) == .orderedAscending
        }
    }

    // MARK: By illness

    private var illnessList: some View {
        let tags = Self.tagCounts(all)
        let q = search.trimmingCharacters(in: .whitespaces)
        let shownTags = tags.filter { q.isEmpty || $0.name.localizedCaseInsensitiveContains(q) }
        let otherMeds = q.isEmpty ? [] : filtered
        let untagged = all.filter { $0.uses.isEmpty }
        return List {
            if shownTags.isEmpty && otherMeds.isEmpty { noResults }
            if !shownTags.isEmpty {
                Section("Illnesses") {
                    ForEach(shownTags, id: \.name) { tag in
                        NavigationLink(value: IllnessTag(name: tag.name)) {
                            HStack {
                                Label(tag.name.capitalized, systemImage: "cross.case")
                                Spacer()
                                Text("\(tag.count)").foregroundStyle(.secondary)
                            }
                        }
                    }
                }
            }
            if !otherMeds.isEmpty {
                Section("Medicines") {
                    ForEach(otherMeds) { med in
                        NavigationLink(value: med) { MedicineRow(medicine: med) }
                    }
                }
            } else if q.isEmpty && !untagged.isEmpty {
                Section("Not linked to an illness yet") {
                    ForEach(untagged) { med in
                        NavigationLink(value: med) { MedicineRow(medicine: med) }
                    }
                }
            }
        }
    }

    static func tagCounts(_ meds: [Medicine]) -> [(name: String, count: Int)] {
        var counts: [String: Int] = [:]
        for m in meds { for u in Set(m.uses) { counts[u, default: 0] += 1 } }
        return counts.map { ($0.key, $0.value) }
            .sorted { $0.name.localizedCaseInsensitiveCompare($1.name) == .orderedAscending }
    }

    private var noResults: some View {
        ContentUnavailableView.search(text: search)
            .listRowBackground(Color.clear)
    }
}

struct IllnessTag: Hashable { let name: String }

struct IllnessView: View {
    let tag: String
    @Query(sort: \Medicine.name) private var all: [Medicine]

    var body: some View {
        let meds = all.filter { $0.uses.contains(tag) }
        List {
            let usable = meds.filter { $0.expiryState() != .expired }
            let expired = meds.filter { $0.expiryState() == .expired }
            if !usable.isEmpty {
                Section("Usable") {
                    ForEach(usable) { med in NavigationLink(value: med) { MedicineRow(medicine: med) } }
                }
            }
            if !expired.isEmpty {
                Section("Expired") {
                    ForEach(expired) { med in NavigationLink(value: med) { MedicineRow(medicine: med) } }
                }
            }
        }
        .navigationTitle(tag.capitalized)
    }
}

struct EmptyCabinet: View {
    var add: () -> Void
    var body: some View {
        ContentUnavailableView {
            Label("No medicines yet", systemImage: "pills")
        } description: {
            Text("Take a photo of a box, write what it is for and when it expires.")
        } actions: {
            Button("Add a medicine", action: add).buttonStyle(.borderedProminent)
        }
    }
}
