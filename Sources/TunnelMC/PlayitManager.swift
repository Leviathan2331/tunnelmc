import Foundation
import Combine

@MainActor
final class PlayitManager: ObservableObject {
    enum Status: String {
        case awaitingClaim = "Waiting for you to claim the tunnel"
        case running = "Tunnel active"
        case stopped = "Stopped"
        case error = "Error"
    }

    @Published var status: Status = .stopped
    @Published var logLines: [String] = []
    @Published var claimURL: String?
    @Published var tunnelAddress: String?

    private var process: Process?
    private let supportDir: URL
    var agentPath: String?

    init() {
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        supportDir = base.appendingPathComponent("TunnelMC", isDirectory: true)
        try? FileManager.default.createDirectory(at: supportDir, withIntermediateDirectories: true)
        agentPath = PlayitManager.locateAgent()
    }

    /// Finds the playit-cli binary. Checks inside the app bundle first
    /// (copied there by package-app.sh), then falls back to a previously
    /// compiled copy in Application Support.
    static func locateAgent() -> String? {
        // 1. Bundled inside TunnelMC.app/Contents/Resources/
        if let bundled = Bundle.main.path(forResource: "playit-cli", ofType: nil),
           FileManager.default.isExecutableFile(atPath: bundled) {
            return bundled
        }

        // 2. Previously compiled via the old "Build from Source" flow
        let support = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        let compiled = support
            .appendingPathComponent("TunnelMC/playit-agent-src-v0.15.25/target/release/playit-cli")
        if FileManager.default.isExecutableFile(atPath: compiled.path) {
            return compiled.path
        }

        return nil
    }

    private func appendLine(_ line: String) {
        logLines.append(line)
        if logLines.count > 1000 {
            logLines.removeFirst(logLines.count - 1000)
        }
    }

    func start() {
        guard let agentPath, FileManager.default.isExecutableFile(atPath: agentPath) else {
            appendLine("[TunnelMC] playit-cli not found in app bundle.")
            status = .error
            return
        }
        guard process == nil else { return }

        let proc = Process()
        proc.executableURL = URL(fileURLWithPath: agentPath)
        proc.currentDirectoryURL = supportDir
        proc.environment = ProcessInfo.processInfo.environment.merging(
            ["PLAYIT_SECRET_PATH": supportDir.appendingPathComponent("playit.toml").path]
        ) { _, new in new }

        let pipe = Pipe()
        proc.standardOutput = pipe
        proc.standardError = pipe

        pipe.fileHandleForReading.readabilityHandler = { [weak self] handle in
            let data = handle.availableData
            guard !data.isEmpty, let text = String(data: data, encoding: .utf8) else { return }
            let lines = text.split(separator: "\n", omittingEmptySubsequences: true).map(String.init)
            Task { @MainActor in
                for line in lines {
                    self?.appendLine(line)
                    self?.parse(line: line)
                }
            }
        }

        proc.terminationHandler = { [weak self] _ in
            Task { @MainActor in
                self?.appendLine("[TunnelMC] playit agent exited.")
                self?.status = .stopped
                self?.process = nil
            }
        }

        do {
            try proc.run()
            process = proc
            status = .awaitingClaim
            appendLine("[TunnelMC] Starting playit agent...")
        } catch {
            appendLine("[TunnelMC] Failed to start agent: \(error.localizedDescription)")
            status = .error
        }
    }

    func stop() {
        process?.terminate()
        process = nil
        status = .stopped
        claimURL = nil
        tunnelAddress = nil
    }

    private func parse(line: String) {
        if let range = line.range(of: "https://playit.gg/claim/") {
            claimURL = String(line[range.lowerBound...]).trimmingCharacters(in: .whitespaces)
            status = .awaitingClaim
        }
        if line.lowercased().contains("tunnel running") || line.contains(".joinmc.link") || line.contains(".playit.gg") {
            for token in line.split(separator: " ") {
                if token.contains(".joinmc.link") || token.contains(".playit.gg") {
                    tunnelAddress = token.trimmingCharacters(in: CharacterSet(charactersIn: ".,"))
                    status = .running
                }
            }
        }
    }

    func openClaimPageInBrowser() {
        guard let urlString = claimURL, let url = URL(string: urlString) else { return }
        #if canImport(AppKit)
        NSWorkspace.shared.open(url)
        #endif
    }
}

#if canImport(AppKit)
import AppKit
#endif
