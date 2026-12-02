import SwiftUI
import SwiftData
import PhotosUI

/// Add or edit a medicine.
struct MedicineEditor: View {
    let medicine: Medicine?

    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss
    @Query private var all: [Medicine]

    @State private var name = ""
    @State private var uses: [String] = []
    @State private var newUse = ""
    @State private var dosage = ""
    @State private var hasExpiry = false
    @State private var expMonth = Calendar.current.component(.month, from: .now)
    @State private var expYear = Calendar.current.component(.year, from: .now) + 1
    @State private var exactExpiry: Date?
    @State private var boxesLeft: Int?
    @State private var notes = ""
    @State private var gtin: String?
    @State private var batch: String?
    @State private var photo: Data?
    @State private var photo2: Data?

    @State private var camera: PhotoSlot?
    @State private var pickerItem: PhotosPickerItem?
    @State private var pickerSlot: PhotoSlot = .main
    @State private var showLibrary = false
    @State private var scanning = false
    @State private var scan: BoxScanner.Result?
    @State private var loaded = false
    @FocusState private var useFocused: Bool

    enum PhotoSlot: Identifiable { case main, second; var id: Self { self } }

    var body: some View {
        NavigationStack {
            Form {
                photoSection
                if scanning || scan != nil { scanSection }
                Section("Name") {
                    TextField("Medicine name", text: $name)
                        .textInputAutocapitalization(.words)
                        .font(.headline)
                }
                usesSection
                Section {
                    TextField("e.g. 1 tablet 3×/day after meals, max 5 days", text: $dosage, axis: .vertical)
                        .lineLimit(2...5)
                } header: { Text("How to take it") } footer: {
                    Text("Copy it from the leaflet, the prescription or what the pharmacist told you.")
                }
                expirySection
                Section {
                    Toggle("Count boxes", isOn: Binding(get: { boxesLeft != nil },
                                                        set: { boxesLeft = $0 ? 1 : nil }))
                    if let n = boxesLeft {
                        Stepper("Boxes left: \(n)", value: Binding(get: { n }, set: { boxesLeft = $0 }), in: 0...20)
                    }
                }
                Section("Notes") {
                    TextField("Who it is for, where it is kept…", text: $notes, axis: .vertical)
                        .lineLimit(1...4)
                }
                secondPhotoSection
            }
            .navigationTitle(medicine == nil ? "New medicine" : "Edit")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save", action: save)
                        .disabled(name.trimmingCharacters(in: .whitespaces).isEmpty)
                }
            }
            .fullScreenCover(item: $camera) { slot in
                CameraPicker { img in setPhoto(img, slot: slot) }.ignoresSafeArea()
            }
            .photosPicker(isPresented: $showLibrary, selection: $pickerItem, matching: .images)
            .onChange(of: pickerItem) { _, item in
                guard let item else { return }
                Task {
                    if let data = try? await item.loadTransferable(type: Data.self), let img = UIImage(data: data) {
                        setPhoto(img, slot: pickerSlot)
                    }
                    pickerItem = nil
                }
            }
            .onAppear(perform: load)
        }
    }

    // MARK: Sections

    private var photoSection: some View {
        Section {
            if let photo, let img = UIImage(data: photo) {
                Image(uiImage: img).resizable().scaledToFill()
                    .frame(height: 200).frame(maxWidth: .infinity).clipped()
                    .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                    .listRowInsets(EdgeInsets(top: 8, leading: 8, bottom: 8, trailing: 8))
            }
            HStack {
                if CameraPicker.isAvailable {
                    Button { camera = .main } label: {
                        Label(photo == nil ? "Take photo" : "Retake", systemImage: "camera")
                    }
                    .buttonStyle(.borderedProminent)
                }
                Button { pickerSlot = .main; showLibrary = true } label: {
                    Label("Choose", systemImage: "photo.on.rectangle")
                }
                .buttonStyle(.bordered)
                Spacer()
                if photo != nil {
                    Button { if let photo, let img = UIImage(data: photo) { runScan(img) } } label: {
                        Image(systemName: "text.viewfinder")
                    }
                    .buttonStyle(.bordered)
                    .accessibilityLabel("Read the box again")
                }
            }
        } header: { Text("Photo of the box") } footer: {
            if photo == nil {
                Text("Show the name and the expiry date (or the small square code). The app reads them on your phone.")
            }
        }
    }

    @ViewBuilder private var scanSection: some View {
        Section("Found on the box") {
            if scanning {
                HStack { ProgressView(); Text("Reading the box…").foregroundStyle(.secondary) }
            } else if let scan {
                if scan.isEmpty {
                    Text("Nothing readable found. Fill in by hand, or take a sharper photo closer to the text.")
                        .foregroundStyle(.secondary)
                }
                if !scan.names.isEmpty {
                    VStack(alignment: .leading, spacing: 6) {
                        Text("Name? Tap to use").font(.caption).foregroundStyle(.secondary)
                        FlowLayout(spacing: 8) {
                            ForEach(scan.names, id: \.self) { n in
                                Button(n) { name = n }
                                    .buttonStyle(.bordered)
                                    .tint(name == n ? .accentColor : .secondary)
                            }
                        }
                    }
                }
                if let e = scan.expiry {
                    HStack {
                        VStack(alignment: .leading) {
                            Text("Expiry \(e.formatted(.dateTime.month(.wide).year()))")
                            Text(scan.expiryFromCode ? "From the box code" : "Read from the printed text, check it")
                                .font(.caption).foregroundStyle(.secondary)
                        }
                        Spacer()
                        Button("Use") { setExpiry(e, exact: scan.expiryFromCode) }.buttonStyle(.bordered)
                    }
                }
            }
        }
    }

    private var usesSection: some View {
        Section {
            if !uses.isEmpty {
                TagFlow(tags: uses) { tag in uses.removeAll { $0 == tag } }
            }
            HStack {
                TextField("Add an illness (fever, cough…)", text: $newUse)
                    .textInputAutocapitalization(.never)
                    .focused($useFocused)
                    .onSubmit { addUse(); if !uses.isEmpty { useFocused = true } }
                    .submitLabel(.done)
                if !newUse.isEmpty {
                    Button("Add", action: addUse)
                }
            }
            let suggestions = suggestedUses
            if !suggestions.isEmpty {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack {
                        ForEach(suggestions, id: \.self) { s in
                            Button("+ \(s)") { uses.append(s); newUse = "" }
                                .buttonStyle(.bordered).font(.subheadline)
                        }
                    }
                }
            }
        } header: { Text("What it is for") } footer: {
            Text("Write it in your own words, the way you will search for it later.")
        }
    }

    private var suggestedUses: [String] {
        let q = Medicine.normalizeTag(newUse)
        let known = Set(all.flatMap(\.uses)).subtracting(uses)
        return known.filter { q.isEmpty || $0.contains(q) }.sorted().prefix(12).map { $0 }
    }

    private var expirySection: some View {
        Section("Expiry date") {
            Toggle("Has an expiry date", isOn: $hasExpiry)
            if hasExpiry {
                HStack {
                    Picker("Month", selection: $expMonth) {
                        ForEach(1...12, id: \.self) { m in
                            Text(Calendar.current.monthSymbols[m - 1]).tag(m)
                        }
                    }
                    .labelsHidden()
                    Picker("Year", selection: $expYear) {
                        let y = Calendar.current.component(.year, from: .now)
                        ForEach((y - 5)...(y + 10), id: \.self) { Text(String($0)).tag($0) }
                    }
                    .labelsHidden()
                }
            }
        }
    }

    private var secondPhotoSection: some View {
        Section {
            if let photo2, let img = UIImage(data: photo2) {
                Image(uiImage: img).resizable().scaledToFit().frame(maxHeight: 160)
                Button("Remove second photo", role: .destructive) { self.photo2 = nil }
            } else {
                if CameraPicker.isAvailable {
                    Button { camera = .second } label: { Label("Take second photo", systemImage: "camera") }
                }
                Button { pickerSlot = .second; showLibrary = true } label: {
                    Label("Choose second photo", systemImage: "photo")
                }
            }
        } header: { Text("Second photo (optional)") } footer: {
            Text("The blister, the bottle or the leaflet.")
        }
    }

    // MARK: Actions

    private func load() {
        guard !loaded else { return }
        loaded = true
        guard let m = medicine else { return }
        name = m.name; uses = m.uses; dosage = m.dosage; boxesLeft = m.boxesLeft; notes = m.notes
        gtin = m.gtin; batch = m.batch; photo = m.photo; photo2 = m.photo2
        if let e = m.expiry { setExpiry(e, exact: true) }
    }

    private func setExpiry(_ d: Date, exact: Bool) {
        let c = Calendar.current.dateComponents([.year, .month], from: d)
        expYear = c.year!; expMonth = c.month!; hasExpiry = true
        exactExpiry = exact ? d : nil
    }

    private func addUse() {
        let t = Medicine.normalizeTag(newUse)
        if !t.isEmpty && !uses.contains(t) { uses.append(t) }
        newUse = ""
    }

    private func setPhoto(_ img: UIImage, slot: PhotoSlot) {
        let (small, data) = ImageTools.prepare(img)
        switch slot {
        case .main:
            photo = data
            runScan(small)
        case .second:
            photo2 = data
        }
    }

    private func runScan(_ img: UIImage) {
        scanning = true
        Task {
            let r = await BoxScanner.scan(img)
            scan = r
            scanning = false
            // Fill empty fields only; the user confirms by saving.
            if name.trimmingCharacters(in: .whitespaces).isEmpty, let n = r.names.first { name = n }
            if let e = r.expiry, !hasExpiry || r.expiryFromCode { setExpiry(e, exact: r.expiryFromCode) }
            if let g = r.gtin { gtin = g }
            if let b = r.batch { batch = b }
        }
    }

    private func save() {
        addUse()
        // Keep an exact day (from the box code) only if the month was not changed by hand.
        var expiry: Date? = hasExpiry ? Date.endOfMonth(year: expYear, month: expMonth) : nil
        if hasExpiry, let e = exactExpiry {
            let c = Calendar.current.dateComponents([.year, .month], from: e)
            if c.year == expYear && c.month == expMonth { expiry = e }
        }
        let m = medicine ?? Medicine()
        m.name = name.trimmingCharacters(in: .whitespacesAndNewlines)
        m.uses = uses
        m.dosage = dosage.trimmingCharacters(in: .whitespacesAndNewlines)
        m.expiry = expiry
        m.boxesLeft = boxesLeft
        m.notes = notes.trimmingCharacters(in: .whitespacesAndNewlines)
        m.gtin = gtin
        m.batch = batch
        m.photo = photo
        m.photo2 = photo2
        m.updatedAt = .now
        if medicine == nil { context.insert(m) }
        try? context.save()
        Reminders.requestPermissionIfNeeded()
        dismiss()
    }
}
