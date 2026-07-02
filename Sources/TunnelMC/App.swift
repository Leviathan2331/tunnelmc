import SwiftUI

@main
struct TunnelMCApp: App {
    @StateObject private var serverManager = ServerManager()
    @StateObject private var playitManager = PlayitManager()
    @StateObject private var backupManager = BackupManager()

    var body: some Scene {
        WindowGroup {
            ContentView()
                .environmentObject(serverManager)
                .environmentObject(playitManager)
                .environmentObject(backupManager)
                .frame(minWidth: 900, minHeight: 620)
                .onAppear {
                    // Keep BackupManager in sync with the selected server folder.
                    backupManager.serverFolder = serverManager.serverFolder
                    Task { await backupManager.refreshBackupList() }
                }
                .onChange(of: serverManager.serverFolder) { folder in
                    backupManager.serverFolder = folder
                    Task { await backupManager.refreshBackupList() }
                }
                .onChange(of: serverManager.status) { status in
                    if status == .stopped && backupManager.backupOnStop {
                        Task { await backupManager.performBackup(reason: "auto (server stopped)") }
                    }
                }
        }
        .windowResizability(.contentSize)
    }
}
