import SwiftUI
import SwiftData

struct MedicineDetail: View {
    @Bindable var medicine: Medicine
    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss
    @State private var editing = false
    @State private var confirmDelete = false
    @State private var zoomed: ZoomPhoto?

    var body: some View {
        List {
            Section {
                photos
                    .listRowInsets(EdgeInsets())
                    .listRowBackground(Color.clear)
            }
            Section {
                ExpiryBadge(medicine: medicine).font(.body)
                if let n = medicine.boxesLeft {
                    LabeledContent("Boxes left", value: "\(n)")
                }
            }
            Section("Used for") {
                if medicine.uses.isEmpty {
                    Text("Not filled in").foregroundStyle(.secondary)
                } else {
                    TagFlow(tags: medicine.uses)
                }
            }
            Section("How to take it") {
                Text(medicine.dosage.isEmpty ? "Not filled in" : medicine.dosage)
                    .foregroundStyle(medicine.dosage.isEmpty ? .secondary : .primary)
            }
            if !medicine.notes.isEmpty {
                Section("Notes") { Text(medicine.notes) }
            }
            if medicine.gtin != nil || medicine.batch != nil {
                Section("From the box code") {
                    if let g = medicine.gtin { LabeledContent("Product code", value: g) }
                    if let b = medicine.batch { LabeledContent("Batch", value: b) }
                }
            }
            Section {
                Button("Delete medicine", role: .destructive) { confirmDelete = true }
            } footer: {
                Text("Added \(medicine.createdAt.formatted(date: .abbreviated, time: .omitted)). Only what you entered is shown here; check the leaflet or ask a pharmacist when in doubt.")
            }
        }
        .navigationTitle(medicine.name)
        .navigationBarTitleDisplayMode(.inline)
        .toolbar { Button("Edit") { editing = true } }
        .sheet(isPresented: $editing) { MedicineEditor(medicine: medicine) }
        .fullScreenCover(item: $zoomed) { PhotoZoom(data: $0.data) }
        .confirmationDialog("Delete \(medicine.name)?", isPresented: $confirmDelete, titleVisibility: .visible) {
            Button("Delete", role: .destructive) {
                context.delete(medicine)
                try? context.save()
                dismiss()
            }
        } message: {
            Text("It is also removed from the backup (kept there in the trash folder).")
        }
    }

    private var photos: some View {
        let list = [medicine.photo, medicine.photo2].compactMap { $0 }
        return Group {
            if list.isEmpty {
                PhotoThumb(data: nil, key: "", side: 120).frame(maxWidth: .infinity)
            } else {
                TabView {
                    ForEach(list, id: \.self) { data in
                        if let img = UIImage(data: data) {
                            Image(uiImage: img).resizable().scaledToFill()
                                .frame(maxWidth: .infinity).frame(height: 260).clipped()
                                .onTapGesture { zoomed = ZoomPhoto(data: data) }
                        }
                    }
                }
                .tabViewStyle(.page(indexDisplayMode: list.count > 1 ? .always : .never))
                .frame(height: 260)
                .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
            }
        }
    }
}

struct ZoomPhoto: Identifiable {
    let id = UUID()
    let data: Data
}

struct PhotoZoom: View {
    let data: Data
    @Environment(\.dismiss) private var dismiss
    @State private var scale: CGFloat = 1

    var body: some View {
        ZStack(alignment: .topTrailing) {
            Color.black.ignoresSafeArea()
            if let img = UIImage(data: data) {
                Image(uiImage: img).resizable().scaledToFit()
                    .scaleEffect(scale)
                    .gesture(MagnifyGesture().onChanged { scale = max(1, $0.magnification) }
                        .onEnded { _ in withAnimation { scale = 1 } })
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
            Button { dismiss() } label: {
                Image(systemName: "xmark.circle.fill").font(.largeTitle)
                    .symbolRenderingMode(.palette).foregroundStyle(.white, .white.opacity(0.3))
            }
            .padding()
            .accessibilityLabel("Close")
        }
    }
}

/// Wrapping row of tag chips.
struct TagFlow: View {
    let tags: [String]
    var onRemove: ((String) -> Void)? = nil

    var body: some View {
        FlowLayout(spacing: 8) {
            ForEach(tags, id: \.self) { tag in
                HStack(spacing: 4) {
                    Text(tag.capitalized)
                    if let onRemove {
                        Button { onRemove(tag) } label: { Image(systemName: "xmark") }
                            .buttonStyle(.plain)
                            .accessibilityLabel("Remove \(tag)")
                    }
                }
                .font(.subheadline.weight(.medium))
                .padding(.horizontal, 10).padding(.vertical, 5)
                .background(Color.accentColor.opacity(0.15), in: Capsule())
            }
        }
        .padding(.vertical, 2)
    }
}

struct FlowLayout: Layout {
    var spacing: CGFloat = 8

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let width = proposal.width ?? .infinity
        var x: CGFloat = 0, y: CGFloat = 0, rowH: CGFloat = 0, maxX: CGFloat = 0
        for v in subviews {
            let s = v.sizeThatFits(.unspecified)
            if x > 0 && x + s.width > width { x = 0; y += rowH + spacing; rowH = 0 }
            x += s.width + spacing
            rowH = max(rowH, s.height)
            maxX = max(maxX, x - spacing)
        }
        return CGSize(width: maxX, height: y + rowH)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        var x = bounds.minX, y = bounds.minY, rowH: CGFloat = 0
        for v in subviews {
            let s = v.sizeThatFits(.unspecified)
            if x > bounds.minX && x + s.width > bounds.maxX { x = bounds.minX; y += rowH + spacing; rowH = 0 }
            v.place(at: CGPoint(x: x, y: y), proposal: ProposedViewSize(s))
            x += s.width + spacing
            rowH = max(rowH, s.height)
        }
    }
}
