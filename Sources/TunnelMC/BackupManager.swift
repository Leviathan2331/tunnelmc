import Foundation
import Combine

@MainActor
final class BackupManager: ObservableObject {

    // MARK: - Published state

    @Published var isBackingUp: Bool = false
    @Published var isRestoring: Bool = false
    @Published var lastBackupDate: Date? {
        didSet {
            if let d = lastBackupDate {
                UserDefaults.standard.set(d, forKey: "lastBackupDate")
            }
        }
    }
    @Published var backupLog: [String] = []
    @Published var backups: [BackupEntry] = []

    // Settings
    @Published var backupOnStop: Bool = true {
        didSet { UserDefaults.standard.set(backupOnStop, forKey: "backupOnStop") }
    }
    @Published var maxBackups: Int = 10 {
        didSet {
            UserDefaults.standard.set(maxBackups, forKey: "maxBackups")
            Task { await pruneOldBackups() }
        }
    }
    @Published var scheduledBackupEnabled: Bool = false {
        didSet {
            UserDefaults.standard.set(scheduledBackupEnabled, forKey: "scheduledBackupEnabled")
            rescheduleTimer()
        }
    }
    @Published var scheduledHour: Int = 3 {
        didSet {
            UserDefaults.standard.set(scheduledHour, forKey: "scheduledHour")
            rescheduleTimer()
        }
    }
    @Published var scheduledMinute: Int = 0 {
        didSet {
            UserDefaults.standard.set(scheduledMinute, forKey: "scheduledMinute")
            rescheduleTimer()
        }
    }

    // MARK: - Private

    private var scheduleTimer: Timer?
    var serverFolder: URL?

    struct BackupEntry: Identifiable {
        let id = UUID()
        let url: URL
        let date: Date
        var displayName: String {
            let fmt = DateFormatter()
            fmt.dateStyle = .medium
            fmt.timeStyle = .short
            return fmt.string(from: date)
        }
        var fileSize: String {
            let bytes = (try? FileManager.default.attributesOfItem(atPath: url.path)[.size] as? Int) ?? 0
            return ByteCountFormatter.string(fromByteCount: Int64(bytes), countStyle: .file)
        }
    }

    // MARK: - Init

    init() {
        backupOnStop = UserDefaults.standard.object(forKey: "backupOnStop") as? Bool ?? true
        maxBackups = UserDefaults.standard.object(forKey: "maxBackups") as? Int ?? 10
        scheduledBackupEnabled = UserDefaults.standard.bool(forKey: "scheduledBackupEnabled")
        scheduledHour = UserDefaults.standard.object(forKey: "scheduledHour") as? Int ?? 3
        scheduledMinute = UserDefaults.standard.object(forKey: "scheduledMinute") as? Int ?? 0
        lastBackupDate = UserDefaults.standard.object(forKey: "lastBackupDate") as? Date
        rescheduleTimer()
    }

    // MARK: - Backup directory

    private var backupDir: URL? {
        guard let folder = serverFolder else { return nil }
        let dir = folder.deletingLastPathComponent().appendingPathComponent("TunnelMC-Backups", isDirectory: true)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir
    }

    // MARK: - Core backup logic

    func performBackup(reason: String = "manual") async {
        guard !isBackingUp else { return }
        guard let folder = serverFolder else {
            log("Backup skipped: no server folder selected.")
            return
        }

        isBackingUp = true
        log("Starting \(reason) backup...")

        let worldNames = ["world", "world_nether", "world_the_end"]
        var worldFolders: [URL] = []
        for name in worldNames {
            let candidate = folder.appendingPathComponent(name)
            var isDir: ObjCBool = false
            if FileManager.default.fileExists(atPath: candidate.path, isDirectory: &isDir), isDir.boolValue {
                worldFolders.append(candidate)
            }
        }

        if worldFolders.isEmpty {
            log("No world folders found (looked for: \(worldNames.joined(separator: ", "))). Has the server run at least once?")
            isBackingUp = false
            return
        }

        guard let dir = backupDir else {
            log("Could not create backup directory.")
            isBackingUp = false
            return
        }

        let fmt = DateFormatter()
        fmt.dateFormat = "yyyy-MM-dd_HH-mm-ss"
        let timestamp = fmt.string(from: Date())
        let zipName = "backup-\(timestamp).zip"
        let zipURL = dir.appendingPathComponent(zipName)

        let result = await Task.detached(priority: .userInitiated) { () -> Bool in
            let proc = Process()
            proc.executableURL = URL(fileURLWithPath: "/usr/bin/zip")
            proc.currentDirectoryURL = folder
            let relativePaths = worldFolders.map { $0.lastPathComponent }
            proc.arguments = ["-r", "-q", zipURL.path] + relativePaths
            do {
                try proc.run()
                proc.waitUntilExit()
                return proc.terminationStatus == 0
            } catch {
                return false
            }
        }.value

        if result {
            lastBackupDate = Date()
            log("Backup saved: \(zipName)")
            await refreshBackupList()
            await pruneOldBackups()
        } else {
            log("Backup failed — zip exited with an error.")
        }
        isBackingUp = false
    }

    // MARK: - Restore

    func restoreBackup(_ entry: BackupEntry, serverIsRunning: Bool) async {
        guard !isRestoring else { return }
        guard serverIsRunning == false else {
            log("Cannot restore while the server is running. Stop the server first.")
            return
        }
        guard let folder = serverFolder else {
            log("No server folder selected.")
            return
        }

        isRestoring = true
        log("Restoring from \(entry.url.lastPathComponent)...")

        // Remove existing world folders before extracting
        let worldNames = ["world", "world_nether", "world_the_end"]
        for name in worldNames {
            let target = folder.appendingPathComponent(name)
            if FileManager.default.fileExists(atPath: target.path) {
                do {
                    try FileManager.default.removeItem(at: target)
                    log("Removed existing \(name)/")
                } catch {
                    log("Warning: could not remove \(name)/: \(error.localizedDescription)")
                }
            }
        }

        // Unzip into the server folder
        let success = await Task.detached(priority: .userInitiated) { () -> Bool in
            let proc = Process()
            proc.executableURL = URL(fileURLWithPath: "/usr/bin/unzip")
            proc.currentDirectoryURL = folder
            // -o overwrite without prompting, -q quiet
            proc.arguments = ["-o", "-q", entry.url.path, "-d", folder.path]
            do {
                try proc.run()
                proc.waitUntilExit()
                return proc.terminationStatus == 0
            } catch {
                return false
            }
        }.value

        if success {
            log("Restore complete. You can now start the server.")
        } else {
            log("Restore failed — unzip exited with an error.")
        }
        isRestoring = false
    }

    // MARK: - Pruning

    func pruneOldBackups() async {
        // backups is already sorted newest-first from refreshBackupList
        let toDelete = backups.dropFirst(maxBackups)
        guard !toDelete.isEmpty else { return }
        for entry in toDelete {
            try? FileManager.default.removeItem(at: entry.url)
            log("Auto-deleted old backup: \(entry.url.lastPathComponent)")
        }
        backups = Array(backups.prefix(maxBackups))
    }

    // MARK: - List management

    func refreshBackupList() async {
        guard let dir = backupDir else { backups = []; return }
        let entries = (try? FileManager.default.contentsOfDirectory(
            at: dir, includingPropertiesForKeys: [.creationDateKey]
        ))?.compactMap { url -> BackupEntry? in
            guard url.pathExtension == "zip" else { return nil }
            let date = (try? url.resourceValues(forKeys: [.creationDateKey]))?.creationDate ?? Date.distantPast
            return BackupEntry(url: url, date: date)
        } ?? []
        backups = entries.sorted { $0.date > $1.date }
    }

    func deleteBackup(_ entry: BackupEntry) {
        try? FileManager.default.removeItem(at: entry.url)
        backups.removeAll { $0.id == entry.id }
        log("Deleted backup: \(entry.url.lastPathComponent)")
    }

    func revealInFinder(_ entry: BackupEntry) {
        #if canImport(AppKit)
        NSWorkspace.shared.selectFile(entry.url.path, inFileViewerRootedAtPath: "")
        #endif
    }

    // MARK: - Scheduled backup

    private func rescheduleTimer() {
        scheduleTimer?.invalidate()
        scheduleTimer = nil
        guard scheduledBackupEnabled else { return }

        scheduleTimer = Timer.scheduledTimer(withTimeInterval: 60, repeats: true) { [weak self] _ in
            Task { @MainActor in
                guard let self else { return }
                let cal = Calendar.current
                let now = Date()
                let h = cal.component(.hour, from: now)
                let m = cal.component(.minute, from: now)
                guard h == self.scheduledHour && m == self.scheduledMinute else { return }
                if let last = self.lastBackupDate, cal.isDate(last, equalTo: now, toGranularity: .minute) { return }
                await self.performBackup(reason: "scheduled")
            }
        }
    }

    // MARK: - Logging

    private func log(_ message: String) {
        let fmt = DateFormatter()
        fmt.timeStyle = .medium
        backupLog.append("[\(fmt.string(from: Date()))] \(message)")
        if backupLog.count > 200 { backupLog.removeFirst(backupLog.count - 200) }
    }
}

#if canImport(AppKit)
import AppKit
#endif
