import SwiftUI
import SwiftData
import UserNotifications

struct SettingsView: View {
    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss
    @Environment(BackupService.self) private var backup
    @Query private var all: [Medicine]
    @State private var notifStatus: UNAuthorizationStatus = .notDetermined

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    LabeledContent("Medicines", value: "\(all.count)")
                    LabeledContent("Expired", value: "\(all.filter { $0.expiryState() == .expired }.count)")
                    LabeledContent("Expiring within 2 months", value: "\(all.filter { $0.expiryState() == .soon }.count)")
                }
                Section {
                    if let url = backup.baseURL {
                        LabeledContent("Server", value: url.host() ?? url.absoluteString)
                        LabeledContent("Last backup") {
                            Text(backup.lastSuccess.map { $0.formatted(.relative(presentation: .named)) } ?? "Never")
                        }
                        if let err = backup.lastError {
                            Label(err, systemImage: "exclamationmark.triangle")
                                .foregroundStyle(.orange).font(.footnote)
                        }
                        if backup.restoredCount > 0 {
                            Text("Restored \(backup.restoredCount) medicines from your server.").font(.footnote)
                        }
                        Button {
                            Task { await backup.start(context: context) }
                        } label: {
                            HStack {
                                Text("Back up now")
                                if backup.busy { Spacer(); ProgressView() }
                            }
                        }
                        .disabled(backup.busy)
                    } else {
                        Text("Backup is off in this build (Simulator, demo, or no server set).").foregroundStyle(.secondary)
                    }
                } header: { Text("Backup to your server") } footer: {
                    Text("Works at home and away through Tailscale. Every change is copied, with photos; the server keeps a daily copy for 60 days.")
                }
                Section {
                    switch notifStatus {
                    case .authorized, .provisional, .ephemeral:
                        Label("On: 30 days before and on the expiry day, at 9:00", systemImage: "bell.badge")
                    case .denied:
                        Button("Turn on in Settings") {
                            if let url = URL(string: UIApplication.openNotificationSettingsURLString) {
                                UIApplication.shared.open(url)
                            }
                        }
                    default:
                        Button("Turn on expiry reminders") {
                            Task {
                                _ = try? await UNUserNotificationCenter.current()
                                    .requestAuthorization(options: [.alert, .sound, .badge])
                                await refreshStatus()
                                Reminders.reschedule(all)
                            }
                        }
                    }
                } header: { Text("Reminders") }
                Section {
                    Text("MedBox only keeps what you write. It does not give medical advice; check the leaflet or ask a pharmacist or doctor.")
                        .font(.footnote).foregroundStyle(.secondary)
                }
            }
            .navigationTitle("Settings")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { Button("Done") { dismiss() } }
            .task { await refreshStatus() }
        }
    }

    private func refreshStatus() async {
        notifStatus = await UNUserNotificationCenter.current().notificationSettings().authorizationStatus
    }
}
