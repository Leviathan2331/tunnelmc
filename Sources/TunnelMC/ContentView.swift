import SwiftUI
import UniformTypeIdentifiers

struct ContentView: View {
    @EnvironmentObject var server: ServerManager
    @EnvironmentObject var playit: PlayitManager
    @EnvironmentObject var backup: BackupManager
    @State private var commandText: String = ""
    @State private var showRestoreConfirm: Bool = false
    @State private var restoreEntry: BackupManager.BackupEntry? = nil

    var body: some View {
        HSplitView {
            VStack(alignment: .leading, spacing: 16) {
                serverSection
                Divider()
                tunnelSection
                Divider()
                backupSection
                Spacer()
            }
            .padding()
            .frame(minWidth: 340, maxWidth: 380)

            consoleSection
                .frame(minWidth: 380)
        }
        .alert("Restore backup?", isPresented: $showRestoreConfirm, presenting: restoreEntry) { entry in
            Button("Restore", role: .destructive) {
                Task { await backup.restoreBackup(entry, serverIsRunning: server.status != .stopped) }
            }
            Button("Cancel", role: .cancel) {}
        } message: { entry in
            Text("This will replace your current world with the backup from \(entry.displayName). The server must be stopped. This cannot be undone.")
        }
    }

    // MARK: Server controls

    private var serverSection: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("Minecraft Server").font(.headline)

            HStack {
                Text(server.serverFolder?.lastPathComponent ?? "No folder selected")
                    .lineLimit(1)
                    .truncationMode(.middle)
                    .foregroundStyle(.secondary)
                Spacer()
                Button("Choose…") { pickFolder() }
            }

            HStack {
                Circle()
                    .fill(statusColor)
                    .frame(width: 8, height: 8)
                Text(server.status.rawValue)
            }

            HStack {
                Button("Start") { server.start() }
                    .disabled(server.status != .stopped)
                Button("Stop") { server.stop() }
                    .disabled(server.status != .running && server.status != .starting)
                Button("Accept EULA") { server.acceptEULA() }
                    .disabled(server.serverFolder == nil)
            }

            DisclosureGroup("Java settings") {
                VStack(alignment: .leading, spacing: 6) {
                    HStack {
                        Text("Min RAM (MB)")
                        Spacer()
                        TextField("", value: $server.minHeapMB, formatter: NumberFormatter())
                            .frame(width: 80)
                    }
                    HStack {
                        Text("Max RAM (MB)")
                        Spacer()
                        TextField("", value: $server.maxHeapMB, formatter: NumberFormatter())
                            .frame(width: 80)
                    }
                    HStack {
                        Text("java path")
                        Spacer()
                        TextField("", text: $server.javaPath)
                            .frame(width: 160)
                    }
                }
                .padding(.top, 4)
            }

            DisclosureGroup("World settings") {
                VStack(alignment: .leading, spacing: 10) {
                    VStack(alignment: .leading, spacing: 4) {
                        Text("Difficulty")
                        Picker("", selection: $server.difficulty) {
                            Text("🌸 Peaceful").tag("peaceful")
                            Text("🌿 Easy").tag("easy")
                            Text("⚔️ Normal").tag("normal")
                            Text("💀 Hard").tag("hard")
                        }
                        .pickerStyle(.segmented)
                        .labelsHidden()
                        Text("Peaceful: no hostile mobs, health regens. Easy/Normal/Hard: increasing mob damage.")
                            .font(.caption2)
                            .foregroundStyle(.secondary)
                    }

                    VStack(alignment: .leading, spacing: 4) {
                        HStack {
                            Text("Render distance")
                            Spacer()
                            Text("\(server.renderDistance) chunks")
                                .foregroundStyle(.secondary)
                                .monospacedDigit()
                        }
                        Slider(value: Binding(
                            get: { Double(server.renderDistance) },
                            set: { server.renderDistance = Int($0) }
                        ), in: 2...32, step: 1)
                        Text("How far players can see. Lower = better performance. Default: 10")
                            .font(.caption2)
                            .foregroundStyle(.secondary)
                    }

                    VStack(alignment: .leading, spacing: 4) {
                        HStack {
                            Text("Simulation distance")
                            Spacer()
                            Text("\(server.simulationDistance) chunks")
                                .foregroundStyle(.secondary)
                                .monospacedDigit()
                        }
                        Slider(value: Binding(
                            get: { Double(server.simulationDistance) },
                            set: { server.simulationDistance = Int($0) }
                        ), in: 2...32, step: 1)
                        Text("How far mobs/redstone/crops tick. Can be lower than render distance. Default: 10")
                            .font(.caption2)
                            .foregroundStyle(.secondary)
                    }

                    if server.status == .running {
                        Text("Changes take effect after the next server restart.")
                            .font(.caption2)
                            .foregroundStyle(.orange)
                    }
                    if server.serverFolder != nil && !FileManager.default.fileExists(atPath: server.serverFolder!.appendingPathComponent("server.properties").path) {
                        Text("server.properties not found yet — start the server once to generate it, then these controls will save automatically.")
                            .font(.caption2)
                            .foregroundStyle(.secondary)
                    }
                }
                .padding(.top, 4)
            }
        }
    }

    private var statusColor: Color {
        switch server.status {
        case .stopped: return .gray
        case .starting: return .yellow
        case .running: return .green
        case .stopping: return .orange
        }
    }

    // MARK: Tunnel controls

    private var tunnelSection: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("Starlink Tunnel (playit.gg)").font(.headline)
            Text(playit.status.rawValue).foregroundStyle(.secondary)

            HStack {
                Button("Start Tunnel") { playit.start() }
                    .disabled(playit.status == .running || playit.status == .awaitingClaim || playit.agentPath == nil)
                Button("Stop Tunnel") { playit.stop() }
                    .disabled(playit.status != .running && playit.status != .awaitingClaim)
            }

            if let claim = playit.claimURL {
                VStack(alignment: .leading, spacing: 4) {
                    Text("First-time setup: open this link once to link the tunnel to your free playit.gg account.")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                    Button("Open claim page") { playit.openClaimPageInBrowser() }
                    Text(claim).font(.caption2).textSelection(.enabled)
                }
            }

            if let address = playit.tunnelAddress {
                VStack(alignment: .leading, spacing: 4) {
                    Text("Give this address to friends:")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                    Text(address)
                        .font(.system(.body, design: .monospaced))
                        .textSelection(.enabled)
                        .padding(6)
                        .background(.green.opacity(0.15))
                        .clipShape(RoundedRectangle(cornerRadius: 6))
                }
            }

            Text("This works even behind Starlink's CGNAT, since the connection is relayed through playit.gg instead of needing port forwarding.")
                .font(.caption2)
                .foregroundStyle(.secondary)
        }
    }

    // MARK: Backup

    private var backupSection: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("World Backups").font(.headline)

            // Manual backup button
            HStack {
                Button(backup.isBackingUp ? "Backing up…" : "Backup Now") {
                    Task { await backup.performBackup(reason: "manual") }
                }
                .disabled(backup.isBackingUp || server.serverFolder == nil)

                if let last = backup.lastBackupDate {
                    Text("Last: \(last, style: .relative) ago")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }

            // Auto-backup on stop toggle
            Toggle("Backup when server stops", isOn: $backup.backupOnStop)
                .toggleStyle(.checkbox)

            // Scheduled backup
            DisclosureGroup("Scheduled backup") {
                VStack(alignment: .leading, spacing: 8) {
                    Toggle("Enable daily backup", isOn: $backup.scheduledBackupEnabled)
                        .toggleStyle(.checkbox)

                    if backup.scheduledBackupEnabled {
                        HStack {
                            Text("Time")
                            Spacer()
                            Picker("Hour", selection: $backup.scheduledHour) {
                                ForEach(0..<24, id: \.self) { h in
                                    Text(String(format: "%02d", h)).tag(h)
                                }
                            }
                            .frame(width: 60)
                            .labelsHidden()
                            Text(":")
                            Picker("Minute", selection: $backup.scheduledMinute) {
                                ForEach([0, 15, 30, 45], id: \.self) { m in
                                    Text(String(format: "%02d", m)).tag(m)
                                }
                            }
                            .frame(width: 60)
                            .labelsHidden()
                        }
                        Text("Backs up daily at \(String(format: "%02d:%02d", backup.scheduledHour, backup.scheduledMinute)). App must be running.")
                            .font(.caption2)
                            .foregroundStyle(.secondary)
                    }
                }
                .padding(.top, 4)
            }

            // Backup limit
            HStack {
                Text("Keep at most")
                Stepper("\(backup.maxBackups) backups", value: $backup.maxBackups, in: 1...50)
            }
            .font(.caption)

            // Backup list
            if !backup.backups.isEmpty {
                DisclosureGroup("Saved backups (\(backup.backups.count)/\(backup.maxBackups))") {
                    VStack(alignment: .leading, spacing: 4) {
                        ForEach(backup.backups) { entry in
                            HStack {
                                VStack(alignment: .leading, spacing: 1) {
                                    Text(entry.displayName)
                                        .font(.caption)
                                    Text(entry.fileSize)
                                        .font(.caption2)
                                        .foregroundStyle(.secondary)
                                }
                                Spacer()
                                // Restore
                                Button {
                                    restoreEntry = entry
                                    showRestoreConfirm = true
                                } label: {
                                    Image(systemName: "arrow.counterclockwise")
                                        .foregroundStyle(.blue)
                                }
                                .buttonStyle(.plain)
                                .help("Restore this backup")
                                .disabled(backup.isRestoring || server.status != .stopped)

                                // Show in Finder
                                Button {
                                    backup.revealInFinder(entry)
                                } label: {
                                    Image(systemName: "folder")
                                }
                                .buttonStyle(.plain)
                                .help("Show in Finder")

                                // Delete
                                Button {
                                    backup.deleteBackup(entry)
                                } label: {
                                    Image(systemName: "trash")
                                        .foregroundStyle(.red)
                                }
                                .buttonStyle(.plain)
                                .help("Delete backup")
                            }
                            .padding(.vertical, 2)
                            Divider()
                        }
                    }
                    .padding(.top, 4)
                }

                if server.status != .stopped {
                    Text("Stop the server before restoring.")
                        .font(.caption2)
                        .foregroundStyle(.orange)
                }
                if backup.isRestoring {
                    HStack(spacing: 6) {
                        ProgressView().scaleEffect(0.6)
                        Text("Restoring…").font(.caption2)
                    }
                }
            }

            // Backup log
            if !backup.backupLog.isEmpty {
                Text(backup.backupLog.last ?? "")
                    .font(.caption2)
                    .foregroundStyle(.secondary)
                    .lineLimit(2)
            }
        }
    }

    // MARK: Console

    private var consoleSection: some View {
        VStack(spacing: 0) {
            ScrollViewReader { proxy in
                ScrollView {
                    LazyVStack(alignment: .leading, spacing: 2) {
                        ForEach(Array(server.consoleLines.enumerated()), id: \.offset) { idx, line in
                            Text(line)
                                .font(.system(.caption, design: .monospaced))
                                .id(idx)
                        }
                        ForEach(Array(playit.logLines.enumerated()), id: \.offset) { idx, line in
                            Text("[tunnel] " + line)
                                .font(.system(.caption, design: .monospaced))
                                .foregroundStyle(.blue)
                                .id("p\(idx)")
                        }
                    }
                    .padding(8)
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
                .background(Color.black.opacity(0.85))
                .onChange(of: server.consoleLines.count) { _ in
                    proxy.scrollTo(server.consoleLines.count - 1, anchor: .bottom)
                }
            }

            HStack {
                TextField("Type a server command and press enter", text: $commandText)
                    .textFieldStyle(.roundedBorder)
                    .onSubmit(sendCommand)
                Button("Send", action: sendCommand)
                    .disabled(commandText.isEmpty || server.status != .running)
            }
            .padding(8)
        }
    }

    private func sendCommand() {
        guard !commandText.isEmpty else { return }
        server.sendCommand(commandText)
        commandText = ""
    }

    private func pickFolder() {
        let panel = NSOpenPanel()
        panel.canChooseDirectories = true
        panel.canChooseFiles = false
        panel.allowsMultipleSelection = false
        panel.prompt = "Select Server Folder"
        if panel.runModal() == .OK {
            server.serverFolder = panel.url
        }
    }
}

#if canImport(AppKit)
import AppKit
#endif
