import SwiftUI
import AppKit

// MARK: - Profile constants

private enum Profile {
    static let identifier = "app.stoptahoe.majoros-deferral"
    static let displayName = "Stop macOS Tahoe Upgrade"
    static let maxDeferralDays = 90

    // Profile UUIDs must be globally unique per install, so we generate them once
    // on first run and persist them — never ship a hardcoded one.
    static func uuid(_ key: String) -> String {
        let storeKey = "stopTahoe.uuid.\(key)"
        if let existing = UserDefaults.standard.string(forKey: storeKey) { return existing }
        let fresh = UUID().uuidString
        UserDefaults.standard.set(fresh, forKey: storeKey)
        return fresh
    }

    static func mobileconfig(days: Int) -> String {
        let payloadUUID = uuid("payload")
        let topUUID = uuid("top")
        return """
        <?xml version="1.0" encoding="UTF-8"?>
        <!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
        <plist version="1.0">
        <dict>
            <key>PayloadContent</key>
            <array>
                <dict>
                    <key>PayloadType</key>
                    <string>com.apple.applicationaccess</string>
                    <key>PayloadVersion</key>
                    <integer>1</integer>
                    <key>PayloadIdentifier</key>
                    <string>\(identifier).restrictions</string>
                    <key>PayloadUUID</key>
                    <string>\(payloadUUID)</string>
                    <key>PayloadDisplayName</key>
                    <string>Major OS Update Deferral</string>
                    <key>forceDelayedMajorSoftwareUpdates</key>
                    <true/>
                    <key>enforcedSoftwareUpdateMajorOSDeferredInstallDelay</key>
                    <integer>\(days)</integer>
                </dict>
            </array>
            <key>PayloadType</key>
            <string>Configuration</string>
            <key>PayloadVersion</key>
            <integer>1</integer>
            <key>PayloadIdentifier</key>
            <string>\(identifier)</string>
            <key>PayloadUUID</key>
            <string>\(topUUID)</string>
            <key>PayloadDisplayName</key>
            <string>\(displayName)</string>
            <key>PayloadDescription</key>
            <string>Defers major macOS upgrades (e.g. macOS Tahoe) by \(days) days. Minor security updates and App Store app updates are unaffected.</string>
            <key>PayloadOrganization</key>
            <string>Stop Tahoe</string>
            <key>PayloadScope</key>
            <string>System</string>
            <key>PayloadRemovalDisallowed</key>
            <false/>
        </dict>
        </plist>
        """
    }
}

// MARK: - Model

@MainActor
final class GuardModel: ObservableObject {
    @Published var isBlocking = false
    @Published var deferralDays = Profile.maxDeferralDays
    @Published var nagsSilenced = false

    private let stateKey = "stopTahoe.lastActionWasBlock"
    private let daysKey = "stopTahoe.deferralDays"

    init() {
        isBlocking = UserDefaults.standard.bool(forKey: stateKey)
        let saved = UserDefaults.standard.integer(forKey: daysKey)
        if saved >= 1, saved <= Profile.maxDeferralDays { deferralDays = saved }
        refreshFromSystem()
    }

    private var profilePath: URL {
        let dir = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("StopTahoe", isDirectory: true)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir.appendingPathComponent("StopTahoe-Deferral.mobileconfig")
    }

    // Live check, no root needed. A manually-installed profile's restriction is
    // mirrored into this world-readable managed-preferences plist; the key vanishes
    // when the profile is removed. This reflects the real enforced state.
    private let managedPrefsPath = "/Library/Managed Preferences/com.apple.applicationaccess.plist"

    func refreshFromSystem() {
        let dict = NSDictionary(contentsOfFile: managedPrefsPath)
        let forced = (dict?["forceDelayedMajorSoftwareUpdates"] as? NSNumber)?.boolValue ?? false
        isBlocking = forced
        if let delay = (dict?["enforcedSoftwareUpdateMajorOSDeferredInstallDelay"] as? NSNumber)?.intValue,
           delay >= 1, delay <= Profile.maxDeferralDays {
            deferralDays = delay
        }
        UserDefaults.standard.set(isBlocking, forKey: stateKey)

        // Nags are silenced when automatic update checking is off. Read it from the
        // same tool the toggle uses, so the menu always matches reality. This read
        // needs no root.
        if let out = capture("/usr/sbin/softwareupdate", ["--schedule"]) {
            nagsSilenced = out.localizedCaseInsensitiveContains("turned off")
        }
    }

    private func capture(_ path: String, _ args: [String]) -> String? {
        let p = Process()
        p.executableURL = URL(fileURLWithPath: path)
        p.arguments = args
        let pipe = Pipe()
        p.standardOutput = pipe
        p.standardError = Pipe()
        do { try p.run() } catch { return nil }
        p.waitUntilExit()
        let data = pipe.fileHandleForReading.readDataToEndOfFile()
        return p.terminationStatus == 0 ? String(data: data, encoding: .utf8) : nil
    }

    func enableBlocking() {
        let text = Profile.mobileconfig(days: deferralDays)
        do {
            try text.write(to: profilePath, atomically: true, encoding: .utf8)
        } catch let e {
            alert("Couldn't write profile", e.localizedDescription)
            return
        }
        NSWorkspace.shared.open(profilePath)
        openProfilesPane(after: 1.0)
        isBlocking = true
        UserDefaults.standard.set(true, forKey: stateKey)
        UserDefaults.standard.set(deferralDays, forKey: daysKey)
        alert(
            "Approve the profile",
            "System Settings will open. Go to General ▸ Device Management (or Profiles), select \"\(Profile.displayName)\" and click Install. You'll be asked for your admin password once.\n\nThis defers macOS Tahoe by \(deferralDays) days. App Store and minor security updates keep working."
        )
    }

    func disableBlocking() {
        openProfilesPane(after: 0)
        isBlocking = false
        UserDefaults.standard.set(false, forKey: stateKey)
        alert(
            "Remove the profile",
            "System Settings will open. Select \"\(Profile.displayName)\" under Device Management / Profiles and click the minus (–) to remove it."
        )
    }

    func openProfilesSettings() {
        openProfilesPane(after: 0)
    }

    func silenceNags() {
        guard runAdmin("/usr/sbin/softwareupdate --schedule off") else {
            alert("Couldn't change setting", "The admin prompt was cancelled or failed. Nothing was changed.")
            return
        }
        refreshFromSystem()
        alert(
            "macOS update nags silenced",
            "Automatic OS update checking is now off, so you won't be nagged about macOS Tahoe.\n\nApp Store app updates are unaffected and keep updating. To get a macOS security update, open System Settings ▸ General ▸ Software Update and check manually, or re-enable checks from this menu."
        )
    }

    func enableUpdateChecks() {
        guard runAdmin("/usr/sbin/softwareupdate --schedule on") else {
            alert("Couldn't change setting", "The admin prompt was cancelled or failed. Nothing was changed.")
            return
        }
        refreshFromSystem()
        alert("Automatic update checks re-enabled", "macOS will check for updates again — including offering the Tahoe upgrade.")
    }

    // Runs a command as root via the standard macOS admin password prompt.
    private func runAdmin(_ command: String) -> Bool {
        let script = "do shell script \"\(command)\" with administrator privileges"
        let p = Process()
        p.executableURL = URL(fileURLWithPath: "/usr/bin/osascript")
        p.arguments = ["-e", script]
        p.standardOutput = Pipe()
        p.standardError = Pipe()
        do { try p.run() } catch { return false }
        p.waitUntilExit()
        return p.terminationStatus == 0
    }

    private func openProfilesPane(after delay: Double) {
        guard let url = URL(string: "x-apple.systempreferences:com.apple.preferences.configurationprofiles") else { return }
        if delay <= 0 {
            NSWorkspace.shared.open(url)
        } else {
            DispatchQueue.main.asyncAfter(deadline: .now() + delay) {
                NSWorkspace.shared.open(url)
            }
        }
    }

    private func alert(_ title: String, _ body: String) {
        let a = NSAlert()
        a.messageText = title
        a.informativeText = body
        a.addButton(withTitle: "OK")
        NSApp.activate(ignoringOtherApps: true)
        a.runModal()
    }
}

// MARK: - Menu UI

struct MenuView: View {
    @ObservedObject var model: GuardModel

    var body: some View {
        Group {
            if model.isBlocking {
                Text("Tahoe upgrade: deferred \(model.deferralDays) days")
                Button("Re-install / refresh deferral") { model.enableBlocking() }
                Button("Allow Tahoe upgrade (remove block)") { model.disableBlocking() }
            } else {
                Text("Tahoe upgrade: NOT blocked")
                Button("Block macOS Tahoe upgrade") { model.enableBlocking() }
            }

            Divider()

            Menu("Deferral length") {
                ForEach([30, 60, 90], id: \.self) { d in
                    Button("\(d) days\(d == model.deferralDays ? "  ✓" : "")") {
                        model.deferralDays = d
                        if model.isBlocking { model.enableBlocking() }
                    }
                }
            }
            Button("Open Profiles in System Settings") { model.openProfilesSettings() }

            Divider()

            if model.nagsSilenced {
                Text("Update nags: silenced (OS checks off)")
                Button("Re-enable OS update checks") { model.enableUpdateChecks() }
            } else {
                Text("Update nags: active")
                Button("Silence macOS update nags…") { model.silenceNags() }
            }
            Button("Recheck status") { model.refreshFromSystem() }

            Divider()
            Text(model.nagsSilenced
                 ? "App Store apps still update. Check OS updates manually."
                 : "App Store + minor security updates stay enabled")
                .font(.caption)
            Button("Quit") { NSApp.terminate(nil) }
        }
    }
}

@main
struct StopTahoeApp: App {
    @StateObject private var model = GuardModel()

    var body: some Scene {
        MenuBarExtra("Stop Tahoe", systemImage: model.isBlocking ? "lock.shield.fill" : "lock.open") {
            MenuView(model: model)
        }
        .menuBarExtraStyle(.menu)
    }
}
