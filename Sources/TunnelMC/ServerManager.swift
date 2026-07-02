import Foundation
import Combine

@MainActor
final class ServerManager: ObservableObject {
    enum Status: String {
        case stopped = "Stopped"
        case starting = "Starting"
        case running = "Running"
        case stopping = "Stopping"
    }

    @Published var status: Status = .stopped
    @Published var consoleLines: [String] = []
    @Published var serverFolder: URL? {
        didSet {
            if let url = serverFolder {
                UserDefaults.standard.set(url.path, forKey: "serverFolderPath")
            }
            loadProperties()
        }
    }
    @Published var minHeapMB: Int = 1024
    @Published var maxHeapMB: Int = 4096
    @Published var javaPath: String = "/Library/Java/JavaVirtualMachines/jdk-25.jdk/Contents/Home/bin/java"
    @Published var renderDistance: Int = 10 {
        didSet { writeProperty("view-distance", value: "\(renderDistance)") }
    }
    @Published var simulationDistance: Int = 10 {
        didSet { writeProperty("simulation-distance", value: "\(simulationDistance)") }
    }
    @Published var difficulty: String = "normal" {
        didSet { writeProperty("difficulty", value: difficulty) }
    }

    private var process: Process?
    private var stdinPipe: Pipe?

    // MARK: server.properties helpers

    private var propertiesURL: URL? {
        serverFolder?.appendingPathComponent("server.properties")
    }

    /// Reads all key=value pairs from server.properties into a dictionary.
    private func readProperties() -> [String: String] {
        guard let url = propertiesURL,
              let raw = try? String(contentsOf: url, encoding: .utf8) else { return [:] }
        var result: [String: String] = [:]
        for line in raw.split(separator: "\n", omittingEmptySubsequences: true) {
            guard !line.hasPrefix("#") else { continue }
            let parts = line.split(separator: "=", maxSplits: 1).map(String.init)
            if parts.count == 2 { result[parts[0]] = parts[1] }
        }
        return result
    }

    /// Writes a single key back into server.properties, preserving all other lines.
    private func writeProperty(_ key: String, value: String) {
        guard let url = propertiesURL,
              FileManager.default.fileExists(atPath: url.path),
              var raw = try? String(contentsOf: url, encoding: .utf8) else { return }

        let pattern = "(?m)^(\(NSRegularExpression.escapedPattern(for: key))=).*$"
        if let regex = try? NSRegularExpression(pattern: pattern),
           regex.firstMatch(in: raw, range: NSRange(raw.startIndex..., in: raw)) != nil {
            raw = regex.stringByReplacingMatches(
                in: raw,
                range: NSRange(raw.startIndex..., in: raw),
                withTemplate: "\(key)=\(value)"
            )
        } else {
            // Key didn't exist yet — append it.
            raw += "\n\(key)=\(value)\n"
        }

        try? raw.write(to: url, atomically: true, encoding: .utf8)
    }

    /// Loads current values from server.properties into our published properties.
    func loadProperties() {
        let props = readProperties()
        if let v = props["view-distance"].flatMap(Int.init) { renderDistance = v }
        if let v = props["simulation-distance"].flatMap(Int.init) { simulationDistance = v }
        if let v = props["difficulty"] { difficulty = v }
    }

    init() {
        if let saved = UserDefaults.standard.string(forKey: "serverFolderPath") {
            serverFolder = URL(fileURLWithPath: saved)
        }
        // Try to find a real java install rather than the Apple stub.
        if let found = ServerManager.locateJava() {
            javaPath = found
        }
    }

    static func locateJava() -> String? {
        // Ask macOS directly via java_home, which is the most reliable source.
        let task = Process()
        task.executableURL = URL(fileURLWithPath: "/usr/libexec/java_home")
        let pipe = Pipe()
        task.standardOutput = pipe
        task.standardError = Pipe()
        if (try? task.run()) != nil {
            task.waitUntilExit()
            let data = pipe.fileHandleForReading.readDataToEndOfFile()
            if let home = String(data: data, encoding: .utf8)?.trimmingCharacters(in: .whitespacesAndNewlines),
               !home.isEmpty {
                let candidate = home + "/bin/java"
                if FileManager.default.isExecutableFile(atPath: candidate) {
                    return candidate
                }
            }
        }

        // Fall back to common Homebrew install locations.
        let candidates = [
            "/opt/homebrew/opt/openjdk/bin/java",
            "/usr/local/opt/openjdk/bin/java",
            "/opt/homebrew/opt/openjdk@21/bin/java",
            "/usr/local/opt/openjdk@21/bin/java"
        ]
        for path in candidates {
            if FileManager.default.isExecutableFile(atPath: path) {
                return path
            }
        }
        return nil
    }

    var jarPath: URL? {
        guard let folder = serverFolder else { return nil }
        let direct = folder.appendingPathComponent("server.jar")
        if FileManager.default.fileExists(atPath: direct.path) {
            return direct
        }
        // Fall back: look for any .jar that isn't obviously a plugin/lib jar.
        if let contents = try? FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: nil) {
            return contents.first { $0.pathExtension == "jar" }
        }
        return nil
    }

    func appendLine(_ line: String) {
        consoleLines.append(line)
        if consoleLines.count > 2000 {
            consoleLines.removeFirst(consoleLines.count - 2000)
        }
    }

    func acceptEULA() {
        guard let folder = serverFolder else { return }
        let eula = folder.appendingPathComponent("eula.txt")
        try? "eula=true\n".write(to: eula, atomically: true, encoding: .utf8)
        appendLine("[TunnelMC] eula.txt written (eula=true)")
    }

    func start() {
        guard status == .stopped else { return }
        guard let folder = serverFolder, let jar = jarPath else {
            appendLine("[TunnelMC] No server folder/jar selected. Pick a folder containing server.jar first.")
            return
        }

        let proc = Process()
        proc.executableURL = URL(fileURLWithPath: javaPath)
        proc.currentDirectoryURL = folder
        proc.arguments = [
            "-Xms\(minHeapMB)M",
            "-Xmx\(maxHeapMB)M",
            "-jar", jar.path,
            "nogui"
        ]

        let outPipe = Pipe()
        let inPipe = Pipe()
        proc.standardOutput = outPipe
        proc.standardError = outPipe
        proc.standardInput = inPipe
        stdinPipe = inPipe

        outPipe.fileHandleForReading.readabilityHandler = { [weak self] handle in
            let data = handle.availableData
            guard !data.isEmpty, let text = String(data: data, encoding: .utf8) else { return }
            let lines = text.split(separator: "\n", omittingEmptySubsequences: true).map(String.init)
            Task { @MainActor in
                for line in lines {
                    self?.appendLine(line)
                    if line.contains("Done") && line.contains("For help, type") {
                        self?.status = .running
                    }
                    if line.lowercased().contains("you need to agree to the eula") {
                        self?.appendLine("[TunnelMC] Server refused to start: EULA not accepted. Click 'Accept EULA' then start again.")
                    }
                }
            }
        }

        proc.terminationHandler = { [weak self] _ in
            Task { @MainActor in
                self?.appendLine("[TunnelMC] Server process exited.")
                self?.status = .stopped
                self?.process = nil
                self?.stdinPipe = nil
            }
        }

        do {
            try proc.run()
            process = proc
            status = .starting
            appendLine("[TunnelMC] Launching: \(javaPath) -Xms\(minHeapMB)M -Xmx\(maxHeapMB)M -jar \(jar.lastPathComponent) nogui")
        } catch {
            appendLine("[TunnelMC] Failed to launch server: \(error.localizedDescription)")
        }
    }

    func sendCommand(_ command: String) {
        guard let pipe = stdinPipe else { return }
        let line = command + "\n"
        if let data = line.data(using: .utf8) {
            pipe.fileHandleForWriting.write(data)
        }
        appendLine("> \(command)")
    }

    func stop() {
        guard status == .running || status == .starting else { return }
        status = .stopping
        sendCommand("stop")

        // Safety net: force-terminate if it hasn't exited after a while.
        DispatchQueue.main.asyncAfter(deadline: .now() + 30) { [weak self] in
            guard let self, self.status == .stopping else { return }
            self.process?.terminate()
        }
    }
}
