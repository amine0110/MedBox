import SwiftUI

struct MedicineRow: View {
    let medicine: Medicine

    var body: some View {
        HStack(spacing: 12) {
            PhotoThumb(data: medicine.photo, key: medicine.id.uuidString, side: 56)
            VStack(alignment: .leading, spacing: 3) {
                Text(medicine.name).font(.headline).lineLimit(1)
                if !medicine.uses.isEmpty {
                    Text(medicine.uses.joined(separator: " · "))
                        .font(.subheadline).foregroundStyle(.secondary).lineLimit(1)
                }
                ExpiryBadge(medicine: medicine)
            }
        }
        .padding(.vertical, 2)
    }
}

struct PhotoThumb: View {
    let data: Data?
    let key: String
    var side: CGFloat = 56

    var body: some View {
        Group {
            if let img = Thumbs.image(for: data, key: key, side: side * 3) {
                Image(uiImage: img).resizable().scaledToFill()
            } else {
                Image(systemName: "pills.fill")
                    .font(.system(size: side * 0.4))
                    .foregroundStyle(.secondary)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .background(.quaternary)
            }
        }
        .frame(width: side, height: side)
        .clipShape(RoundedRectangle(cornerRadius: side * 0.2, style: .continuous))
    }
}

struct ExpiryBadge: View {
    let medicine: Medicine

    var body: some View {
        let state = medicine.expiryState()
        Label(text(state), systemImage: icon(state))
            .font(.caption.weight(.semibold))
            .foregroundStyle(color(state))
            .labelStyle(.titleAndIcon)
    }

    private func text(_ s: ExpiryState) -> String {
        switch s {
        case .expired: "Expired \(medicine.expiryText)"
        case .soon: "Expires \(medicine.expiryText)"
        case .ok: "Until \(medicine.expiryText)"
        case .unknown: "No expiry date"
        }
    }

    private func icon(_ s: ExpiryState) -> String {
        switch s {
        case .expired: "xmark.octagon.fill"
        case .soon: "exclamationmark.triangle.fill"
        case .ok: "checkmark.circle.fill"
        case .unknown: "questionmark.circle"
        }
    }

    private func color(_ s: ExpiryState) -> Color {
        switch s {
        case .expired: .red
        case .soon: .orange
        case .ok: .green
        case .unknown: .secondary
        }
    }
}
