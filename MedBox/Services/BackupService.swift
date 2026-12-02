import Foundation
import SwiftData
import CryptoKit
import Observation

/// Copies every medicine (JSON + photos) to your own `medbox-backup` server
/// (see server/) and restores it after a fresh install. Only sends what
/// changed since the last upload.
///
/// The server is set at build time (`MEDBOX_BACKUP_HOST` in
/// Config/Local.xcconfig). Simulator builds never talk to it: they use
/// `MEDBOX_BACKUP_URL` from the environment, or no backup at all.
@MainActor
@Observable
final class BackupService {
    /// From Info.plist `MedBoxBackupHost` (filled from the build settings).
    static let configuredURL: URL? = {
        guard let host = Bundle.main.object(forInfoDictionaryKey: "MedBoxBackupHost") as? String,
              !host.trimmingCharacters(in: .whitespaces).isEmpty else { return nil }
        return URL(string: host.contains("://") ? host : "http://\(host)")
    }()

    let baseURL: URL?
    private(set) var lastSuccess: Date? = UserDefaults.standard.object(forKey: "backup.lastSuccess") as? Date
    private(set) var lastError: String?
    private(set) var busy = false
    private(set) var restoredCount = 0

    init() {
        if let env = ProcessInfo.processInfo.environment["MEDBOX_BACKUP_URL"], let u = URL(string: env) {
            baseURL = u
        } else {
            #if targetEnvironment(simulator)
            baseURL = nil
            #else
            baseURL = ProcessInfo.processInfo.arguments.contains("-demo") ? nil : Self.configuredURL
            #endif
        }
    }

    struct Record: Codable, Equatable {
        var id: UUID
        var name: String
        var uses: [String]
        var dosage: String
        var expiry: String?          // yyyy-MM-dd
        var boxesLeft: Int?
        var notes: String
        var gtin: String?
        var batch: String?
        var photos: [String: String] // slot ("1", "2") -> sha256 of the JPEG
        var createdAt: Date
        var updatedAt: Date
    }

    private let session: URLSession = {
        let c = URLSessionConfiguration.ephemeral
        c.timeoutIntervalForRequest = 15
        c.waitsForConnectivity = false
        return URLSession(configuration: c)
    }()

    /// What the server already has: "rec:<id>" -> JSON, "photo:<id>-<slot>" -> sha.
    private var sent: [String: String] {
        get { UserDefaults.standard.dictionary(forKey: "backup.sent") as? [String: String] ?? [:] }
        set { UserDefaults.standard.set(newValue, forKey: "backup.sent") }
    }

    private static let dayFormat: DateFormatter = {
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_US_POSIX")
        f.timeZone = .current
        f.dateFormat = "yyyy-MM-dd"
        return f
    }()

    private static let encoder: JSONEncoder = {
        let e = JSONEncoder()
        e.outputFormatting = [.sortedKeys]
        e.dateEncodingStrategy = .iso8601
        return e
    }()

    private static let decoder: JSONDecoder = {
        let d = JSONDecoder()
        d.dateDecodingStrategy = .iso8601
        return d
    }()

    // MARK: Entry points

    /// On launch: restore once per install, then upload.
    func start(context: ModelContext) async {
        guard baseURL != nil else { return }
        if !UserDefaults.standard.bool(forKey: "backup.restoreChecked") {
            do {
                restoredCount = try await restore(context: context)
                UserDefaults.standard.set(true, forKey: "backup.restoreChecked")
            } catch {
                lastError = "Couldn't reach the backup server to restore: \(error.localizedDescription)"
                return
            }
        }
        await sync(context: context)
    }

    func sync(context: ModelContext) async {
        guard let baseURL, !busy, UserDefaults.standard.bool(forKey: "backup.restoreChecked") else { return }
        busy = true
        defer { busy = false }
        do {
            try await upload(context: context, base: baseURL)
            lastError = nil
            lastSuccess = .now
            UserDefaults.standard.set(lastSuccess, forKey: "backup.lastSuccess")
        } catch {
            lastError = error.localizedDescription
        }
    }

    // MARK: Upload

    private func upload(context: ModelContext, base: URL) async throws {
        let meds = try context.fetch(FetchDescriptor<Medicine>())
        var done = sent
        defer { sent = done }

        for m in meds {
            var hashes: [String: String] = [:]
            for (slot, data) in [("1", m.photo), ("2", m.photo2)] {
                guard let data else { continue }
                let sha = SHA256.hash(data: data).map { String(format: "%02x", $0) }.joined()
                hashes[slot] = sha
                let key = "photo:\(m.id)-\(slot)"
                if done[key] != sha {
                    try await send("PUT", base.appendingPathComponent("api/photos/\(m.id.uuidString.lowercased())-\(slot).jpg"),
                                   body: data, type: "image/jpeg")
                    done[key] = sha
                }
            }
            let rec = Record(id: m.id, name: m.name, uses: m.uses, dosage: m.dosage,
                             expiry: m.expiry.map { Self.dayFormat.string(from: $0) },
                             boxesLeft: m.boxesLeft, notes: m.notes, gtin: m.gtin, batch: m.batch,
                             photos: hashes, createdAt: m.createdAt, updatedAt: m.updatedAt)
            let json = try Self.encoder.encode(rec)
            let key = "rec:\(m.id)"
            let text = String(decoding: json, as: UTF8.self)
            if done[key] != text {
                try await send("PUT", base.appendingPathComponent("api/medicines/\(m.id.uuidString.lowercased())"),
                               body: json, type: "application/json")
                done[key] = text
            }
        }

        // Deleted on the phone -> moved to the server's trash. Only ids this
        // install uploaded, so a fresh install never deletes server data.
        let local = Set(meds.map { "rec:\($0.id)" })
        for key in done.keys where key.hasPrefix("rec:") && !local.contains(key) {
            let id = String(key.dropFirst(4))
            try await send("DELETE", base.appendingPathComponent("api/medicines/\(id.lowercased())"))
            done[key] = nil
            done["photo:\(id)-1"] = nil
            done["photo:\(id)-2"] = nil
        }
    }

    private func send(_ method: String, _ url: URL, body: Data? = nil, type: String? = nil) async throws {
        var req = URLRequest(url: url)
        req.httpMethod = method
        if let type { req.setValue(type, forHTTPHeaderField: "Content-Type") }
        req.httpBody = body
        let (_, resp) = try await session.data(for: req)
        guard let code = (resp as? HTTPURLResponse)?.statusCode, code == 200 || code == 404 && method == "DELETE" else {
            throw URLError(.badServerResponse)
        }
    }

    // MARK: Restore

    /// Brings back medicines missing on the phone. Returns how many.
    private func restore(context: ModelContext) async throws -> Int {
        guard let base = baseURL else { return 0 }
        let (data, resp) = try await session.data(from: base.appendingPathComponent("api/medicines"))
        guard (resp as? HTTPURLResponse)?.statusCode == 200 else { throw URLError(.badServerResponse) }
        let records = try Self.decoder.decode([String: Record].self, from: data)
        let localIDs = Set(try context.fetch(FetchDescriptor<Medicine>()).map(\.id))
        var count = 0
        for rec in records.values where !localIDs.contains(rec.id) {
            func photo(_ slot: String) async -> Data? {
                guard rec.photos[slot] != nil else { return nil }
                let url = base.appendingPathComponent("api/photos/\(rec.id.uuidString.lowercased())-\(slot).jpg")
                guard let (d, r) = try? await session.data(from: url),
                      (r as? HTTPURLResponse)?.statusCode == 200 else { return nil }
                return d
            }
            let m = Medicine(id: rec.id, name: rec.name, uses: rec.uses, dosage: rec.dosage,
                             expiry: rec.expiry.flatMap { Self.dayFormat.date(from: $0) },
                             boxesLeft: rec.boxesLeft, notes: rec.notes, gtin: rec.gtin, batch: rec.batch,
                             photo: await photo("1"), photo2: await photo("2"),
                             createdAt: rec.createdAt, updatedAt: rec.updatedAt)
            context.insert(m)
            count += 1
        }
        try context.save()
        return count
    }
}
