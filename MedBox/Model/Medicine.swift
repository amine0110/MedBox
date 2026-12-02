import Foundation
import SwiftData

/// One medicine box at home.
@Model
final class Medicine {
    @Attribute(.unique) var id: UUID
    var name: String
    /// What it is for, as entered by the user ("headache", "fever").
    var uses: [String]
    /// How to take it, free text ("1 tablet, 3×/day, max 5 days").
    var dosage: String
    /// Last day of the expiry month (boxes print month + year).
    var expiry: Date?
    var boxesLeft: Int?
    var notes: String
    var gtin: String?
    var batch: String?
    @Attribute(.externalStorage) var photo: Data?
    @Attribute(.externalStorage) var photo2: Data?
    var createdAt: Date
    var updatedAt: Date

    init(id: UUID = UUID(), name: String = "", uses: [String] = [], dosage: String = "",
         expiry: Date? = nil, boxesLeft: Int? = nil, notes: String = "",
         gtin: String? = nil, batch: String? = nil, photo: Data? = nil, photo2: Data? = nil,
         createdAt: Date = .now, updatedAt: Date = .now) {
        self.id = id
        self.name = name
        self.uses = uses
        self.dosage = dosage
        self.expiry = expiry
        self.boxesLeft = boxesLeft
        self.notes = notes
        self.gtin = gtin
        self.batch = batch
        self.photo = photo
        self.photo2 = photo2
        self.createdAt = createdAt
        self.updatedAt = updatedAt
    }
}

enum ExpiryState: Int, Comparable {
    case expired = 0, soon, ok, unknown

    static func < (a: ExpiryState, b: ExpiryState) -> Bool { a.rawValue < b.rawValue }

    var label: String {
        switch self {
        case .expired: "Expired"
        case .soon: "Expires soon"
        case .ok: "OK"
        case .unknown: "No date"
        }
    }
}

extension Medicine {
    /// Days of warning before "expires soon".
    static let soonDays = 60

    func expiryState(now: Date = .now) -> ExpiryState {
        guard let expiry else { return .unknown }
        let cal = Calendar.current
        let today = cal.startOfDay(for: now)
        if expiry < today { return .expired }
        let limit = cal.date(byAdding: .day, value: Self.soonDays, to: today)!
        return expiry <= limit ? .soon : .ok
    }

    var expiryText: String {
        guard let expiry else { return "No expiry date" }
        return expiry.formatted(.dateTime.month(.abbreviated).year())
    }

    /// Lowercased text searched by the search bar.
    func matches(_ query: String) -> Bool {
        let q = query.trimmingCharacters(in: .whitespaces)
        if q.isEmpty { return true }
        let words = q.lowercased().folding(options: .diacriticInsensitive, locale: nil)
            .split(separator: " ")
        let hay = ([name, notes, dosage] + uses).joined(separator: " ")
            .lowercased().folding(options: .diacriticInsensitive, locale: nil)
        return words.allSatisfy { hay.contains($0) }
    }

    /// Clean tag text: trimmed, lowercased, single spaces.
    static func normalizeTag(_ s: String) -> String {
        s.lowercased().split(whereSeparator: \.isWhitespace).joined(separator: " ")
    }
}

extension Date {
    /// Last day (end) of the month for a month/year.
    static func endOfMonth(year: Int, month: Int) -> Date? {
        var c = DateComponents()
        c.year = year
        c.month = month
        c.day = 1
        let cal = Calendar.current
        guard let first = cal.date(from: c),
              let next = cal.date(byAdding: .month, value: 1, to: first) else { return nil }
        return cal.date(byAdding: .day, value: -1, to: next)
    }
}
