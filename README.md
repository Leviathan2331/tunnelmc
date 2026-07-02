# TunnelMC

A minimal native Mac app for running a Minecraft server and exposing it to
friends through a [playit.gg](https://playit.gg) tunnel — no router/port
forwarding needed, which is why it works on Starlink (CGNAT blocks normal
port forwarding).

## Requirements

- macOS 13+
- Xcode Command Line Tools (`xcode-select --install`) — gives you `swift`
- Java 17+ installed (for the Minecraft server itself). Easiest via Homebrew:
  ```
  brew install openjdk@21
  ```
- A Minecraft server jar (e.g. vanilla `server.jar` from minecraft.net, or
  Paper/Fabric/Forge) placed in its own folder.

## Packaging as a real .app (no Terminal needed)

Once everything works via `swift run`, package it into a double-clickable
app you can keep in /Applications or your Dock:

```bash
swift build -c release
./package-app.sh
```

This creates `TunnelMC.app` in the project folder. Drag it into
`/Applications`, then launch it like any other Mac app — no Terminal
window needs to stay open.

Notes:
- The script ad-hoc signs the app so Gatekeeper doesn't call it "damaged."
  If macOS still blocks it the first time, right-click the app → Open, then
  confirm in the dialog (only needed once).
- If you change the Swift source later, just re-run both commands above to
  rebuild and re-package.
- Your server folder, Java path, and playit tunnel secret are all stored
  outside the app bundle (in UserDefaults and
  `~/Library/Application Support/TunnelMC/`), so rebuilding/repackaging
  never wipes your settings or your tunnel's claimed address.

## Build & run

```bash
cd TunnelMC
swift build -c release
swift run -c release
```

`swift run` opens the app window. The first build takes a minute; later ones
are fast.

(If you want a double-clickable `.app` later, the next step is wrapping this
same Swift Package target in an Xcode project with a proper Info.plist —
happy to do that once you've confirmed the core flow works.)

## First-time setup

1. Click **Choose…** and pick the folder where your `server.jar` lives.
2. Click **Accept EULA** (writes `eula=true` to `eula.txt`).
3. Click **Start**. Watch the console pane on the right for "Done" — that
   means the server is up.
4. **Important:** playit.gg's official releases no longer ship a macOS
   binary (their Mac app was discontinued). Instead, TunnelMC builds the
   agent from source on your machine using Rust. Install Rust once:
   ```
   brew install rust
   ```
   (or via https://rustup.rs if you'd rather not use Homebrew). You'll also
   need git, which comes with Xcode Command Line Tools.
5. Back in TunnelMC, click **Build from Source** under "Starlink
   Tunnel". This clones playit's `v0.15.25` tag (the last release before
   they restructured into a client/background-service split that macOS
   doesn't support) into
   `~/Library/Application Support/TunnelMC/playit-agent-src-v0.15.25`
   and runs `cargo build --release` — the first build takes a few minutes,
   watch the console pane for progress. Once done, the binary path is set
   automatically.
6. Click **Start Tunnel**. The first time ever, it'll show a **claim link** —
   click "Open claim page" and follow the one-time browser flow to link the
   tunnel to a free playit.gg account.
7. Once claimed, the app will show a public address like
   `something.joinmc.link` — give that to friends as the server address in
   their Minecraft client. That's it; it'll work even though Starlink gives
   you a CGNAT IP with no forwarded ports.

The tunnel's secret/config is stored locally in Application Support, so on
future launches you won't need to re-claim it — just Start Tunnel again.

## Notes / known limitations (v1 scope)

- Single server only, no multi-instance management yet (that's the next
  step toward a fuller Pterodactyl-like feature set: server profiles,
  backups, scheduled restarts, resource graphs, plugin manager).
- Java auto-detection checks a couple common Homebrew/System paths; if it
  picks the wrong one, fix it in the "Java settings" disclosure.
- playit.gg's free tier is best-effort bandwidth/latency; fine for casual
  play with friends, not meant for large public servers.
- The tunnel address parsing scrapes the agent's stdout for known string
  patterns — if playit changes their CLI output format this may need a
  small tweak in `PlayitManager.parse(line:)`.
