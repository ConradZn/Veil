import AppKit
import CoreGraphics
import ApplicationServices
import SwiftUI

struct MenuBarAppEntry: Identifiable, Equatable {
    let id: String          // bundleIdentifier or ownerName
    let displayName: String
    let pid: pid_t
    let icon: NSImage
    let isCurrentlyHidden: Bool
    let rect: CGRect        // live CGWindow top-left screen rect
    let sortX: CGFloat

    static func == (lhs: MenuBarAppEntry, rhs: MenuBarAppEntry) -> Bool {
        lhs.id == rhs.id &&
        lhs.displayName == rhs.displayName &&
        lhs.isCurrentlyHidden == rhs.isCurrentlyHidden &&
        lhs.rect == rhs.rect
    }
}

/// Real zero-gap menu bar icon hider:
/// Uses an invisible collapsible NSStatusItem (length = 10000 when collapsed, 1 when expanded)
/// immediately to the LEFT of Veil's "V" icon. When the user unchecks an app in Veil's list,
/// Veil automatically ⌘-drags that app's real macOS status icon to the left of the separator
/// and collapses it — so macOS itself shifts every remaining icon over with ZERO empty gap!
final class VeilState: ObservableObject {
    static let defaults = UserDefaults.standard
    private static let kHiddenApps = "veil.hiddenAppIDs"

    @Published var detectedApps: [MenuBarAppEntry] = []
    @Published var hiddenAppIDs: Set<String> {
        didSet {
            Self.defaults.set(Array(hiddenAppIDs), forKey: Self.kHiddenApps)
        }
    }
    @Published var isPeekingHidden: Bool = false {
        didSet {
            scanMenuBarApps()
            applySeparatorState()
        }
    }
    @Published var isMovingIcon: Bool = false
    @Published var axTrusted: Bool = AXIsProcessTrusted()

    @Published var transparentBarEnabled: Bool {
        didSet {
            Self.defaults.set(transparentBarEnabled, forKey: "veil.transparentBar")
            transparentBar.isEnabled = transparentBarEnabled
        }
    }
    @Published var barTintOpacity: Double {
        didSet {
            Self.defaults.set(barTintOpacity, forKey: "veil.barTintOpacity")
            transparentBar.tintOpacity = barTintOpacity
        }
    }
    @Published var language: VeilLang {
        didSet {
            Self.defaults.set(language.rawValue, forKey: "veil.language")
        }
    }
    @Published var launchAtLogin: Bool = false

    let transparentBar = TransparentBarController()

    private var toggleItem: NSStatusItem?
    private var separatorItem: NSStatusItem?
    private var peekWorkItem: DispatchWorkItem?
    private var axPollTimer: Timer?
    private var workspaceObservers: [NSObjectProtocol] = []

    var l10n: VeilL10n { VeilL10n(lang: language) }
    var onTogglePopover: ((NSStatusBarButton) -> Void)?

    init() {
        if let raw = Self.defaults.string(forKey: "veil.language"), let parsed = VeilLang(rawValue: raw) {
            self.language = parsed
        } else {
            self.language = VeilLang.defaultForSystem
        }
        let savedHidden = Self.defaults.stringArray(forKey: Self.kHiddenApps) ?? []
        self.hiddenAppIDs = Set(savedHidden)
        self.transparentBarEnabled = Self.defaults.object(forKey: "veil.transparentBar") as? Bool ?? true
        self.barTintOpacity = Self.defaults.object(forKey: "veil.barTintOpacity") as? Double ?? 0.0
        self.launchAtLogin = VeilLaunchAgent.isEnabled

        transparentBar.tintOpacity = barTintOpacity
        // Defer transparentBar.isEnabled until setup() (applicationDidFinishLaunching)
        // so we never paint an empty overlay before macOS finishes login / window server init.
    }

    deinit {
        axPollTimer?.invalidate()
        for obs in workspaceObservers {
            NSWorkspace.shared.notificationCenter.removeObserver(obs)
        }
    }

    func cleanupOnTerminate() {
        peekWorkItem?.cancel()
        separatorItem?.length = 1
        transparentBar.stop()
    }

    func setup() {
        setupStatusItems()
        installObservers()
        refreshAXStatus()
        scanMenuBarApps()

        // Delay initial activation slightly so macOS WindowServer & login apps settle
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.35) { [weak self] in
            guard let self = self else { return }
            self.ensureSeparatorOrder()
            self.scanMenuBarApps()
            self.applySeparatorState()
            self.transparentBar.isEnabled = self.transparentBarEnabled
        }
        // Staggered post-login retries in case Finder / Desktop / AX warm up slowly at OS boot
        for delay in [1.5, 3.5] {
            DispatchQueue.main.asyncAfter(deadline: .now() + delay) { [weak self] in
                guard let self = self else { return }
                self.refreshAXStatus()
                self.scanMenuBarApps()
                self.applySeparatorState()
                if self.transparentBarEnabled {
                    self.transparentBar.forceRefresh()
                }
            }
        }
        startAXMonitorIfNeeded()
    }

    func requestAccessibilityPermission() {
        let opts = [kAXTrustedCheckOptionPrompt.takeUnretainedValue() as String: true] as CFDictionary
        _ = AXIsProcessTrustedWithOptions(opts)
        if let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility") {
            NSWorkspace.shared.open(url)
        }
        startAXMonitorIfNeeded()
    }

    private func startAXMonitorIfNeeded() {
        axPollTimer?.invalidate()
        guard !AXIsProcessTrusted() else {
            axTrusted = true
            return
        }
        axPollTimer = Timer.scheduledTimer(withTimeInterval: 1.5, repeats: true) { [weak self] _ in
            self?.refreshAXStatus()
        }
    }

    func refreshAXStatus() {
        let trusted = AXIsProcessTrusted()
        if trusted != axTrusted {
            axTrusted = trusted
            if trusted {
                axPollTimer?.invalidate()
                axPollTimer = nil
                transparentBar.forceRefresh()
            }
        }
    }

    // MARK: - Crisp "V" Icon + Invisible Collapsible Separator

    private func setupStatusItems() {
        // Created FIRST → placed to the RIGHT
        let toggle = NSStatusBar.system.statusItem(withLength: 26)
        toggle.autosaveName = "io.github.conradzn.veil.v2.toggle"
        if let btn = toggle.button {
            btn.image = makeCrispVIcon()
            btn.imagePosition = .imageOnly
            btn.target = self
            btn.action = #selector(handleStatusClick(_:))
            btn.sendAction(on: [.leftMouseUp, .rightMouseUp])
            btn.toolTip = "Veil — Click to choose visible menu bar icons · Right-click to peek hidden"
        }
        self.toggleItem = toggle

        // Created SECOND → placed immediately to the LEFT of "V"
        let sep = NSStatusBar.system.statusItem(withLength: 1)
        sep.autosaveName = "io.github.conradzn.veil.v2.separator"
        if let btn = sep.button {
            btn.image = nil
            btn.title = ""
        }
        self.separatorItem = sep
    }

    private func makeCrispVIcon() -> NSImage {
        let img = NSImage(size: NSSize(width: 18, height: 18), flipped: false) { _ in
            let path = NSBezierPath()
            path.move(to: NSPoint(x: 2.8, y: 14.2))
            path.line(to: NSPoint(x: 6.1, y: 14.2))
            path.line(to: NSPoint(x: 9.0, y: 6.5))
            path.line(to: NSPoint(x: 11.9, y: 14.2))
            path.line(to: NSPoint(x: 15.2, y: 14.2))
            path.line(to: NSPoint(x: 10.4, y: 3.4))
            path.line(to: NSPoint(x: 7.6, y: 3.4))
            path.close()
            NSColor.labelColor.setFill()
            path.fill()
            return true
        }
        img.isTemplate = true
        return img
    }

    @objc private func handleStatusClick(_ sender: NSStatusBarButton) {
        let event = NSApp.currentEvent
        let isRightClick = event?.type == .rightMouseUp || (event?.modifierFlags.contains(.option) ?? false)
        if isRightClick {
            togglePeekHidden()
            return
        }
        refreshAXStatus()
        scanMenuBarApps()
        onTogglePopover?(sender)
    }

    private func toggleWindowFrameCG() -> CGRect? {
        guard let win = toggleItem?.button?.window, let screen = NSScreen.screens.first else { return nil }
        let f = win.frame
        return CGRect(x: f.minX, y: screen.frame.maxY - f.maxY, width: f.width, height: f.height)
    }

    private func separatorWindowFrameCG() -> CGRect? {
        guard let win = separatorItem?.button?.window, let screen = NSScreen.screens.first else { return nil }
        let f = win.frame
        return CGRect(x: f.minX, y: screen.frame.maxY - f.maxY, width: f.width, height: f.height)
    }

    private func isSeparatorLeftOfToggle() -> Bool {
        guard let tog = toggleWindowFrameCG(),
              tog.width > 0,
              tog.minX > 80 else {
            return false
        }
        guard let sep = separatorWindowFrameCG(), sep.width > 0 else {
            return false
        }
        // When expanded, sep extends far left (sep.minX < 0) and its right edge meets toggle's left edge
        return sep.minX < tog.minX && sep.maxX <= tog.minX + 12
    }

    /// If macOS autosave ever restored the separator to the right of Veil's "V" icon, reset saved positions
    /// so expanding the separator can never push "V" or the entire menu bar off-screen.
    private func ensureSeparatorOrder() {
        guard let sepItem = separatorItem, sepItem.length <= 10 else { return }
        guard let sep = separatorWindowFrameCG(),
              let tog = toggleWindowFrameCG(),
              sep.width > 0, tog.width > 0 else { return }
        if sep.minX > tog.minX {
            sepItem.length = 1
            Self.defaults.removeObject(forKey: "NSStatusItem Preferred Position io.github.conradzn.veil.v2.toggle")
            Self.defaults.removeObject(forKey: "NSStatusItem Preferred Position io.github.conradzn.veil.v2.separator")
            NSStatusBar.system.removeStatusItem(sepItem)
            if let oldTog = toggleItem { NSStatusBar.system.removeStatusItem(oldTog) }
            separatorItem = nil
            toggleItem = nil
            setupStatusItems()
        }
    }

    private func hasAnyHiddenAppPresent() -> Bool {
        guard !hiddenAppIDs.isEmpty else { return false }
        let togLeftX = toggleWindowFrameCG()?.minX ?? 0
        return detectedApps.contains { entry in
            guard hiddenAppIDs.contains(entry.id) else { return false }
            return entry.rect.minX < 0 || (togLeftX > 0 && entry.rect.maxX <= togLeftX + 4)
        }
    }

    private func applySeparatorState() {
        guard let sep = separatorItem else { return }
        let shouldCollapse = !isPeekingHidden && !hiddenAppIDs.isEmpty
        guard shouldCollapse, hasAnyHiddenAppPresent() else {
            sep.length = 1
            return
        }

        // If separator is ALREADY expanded, do NOT re-check off-screen separator window geometry
        // (macOS hides the backing NSWindow of an off-screen NSStatusItem, making sep.button?.window nil!).
        // Just verify Veil's own "V" toggle is still safely on-screen.
        if sep.length > 10 {
            if let tog = toggleWindowFrameCG(), tog.minX >= 40 {
                return
            } else {
                sep.length = 1
                return
            }
        }

        guard isSeparatorLeftOfToggle() else {
            sep.length = 1
            return
        }

        let maxScreenW = NSScreen.screens.map { $0.frame.width }.max() ?? 1920
        let collapseLen = max(2000, maxScreenW + 200)
        sep.length = collapseLen

        // Self-healing safety net: verify Veil's own "V" toggle stayed visible on-screen after expanding
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.15) { [weak self] in
            guard let self = self, let currentSep = self.separatorItem, currentSep.length > 10 else { return }
            guard let tog = self.toggleWindowFrameCG(), tog.minX >= 40 else {
                currentSep.length = 1
                return
            }
        }
    }

    func togglePeekHidden() {
        peekWorkItem?.cancel()
        peekWorkItem = nil
        isPeekingHidden.toggle()
        if isPeekingHidden {
            let work = DispatchWorkItem { [weak self] in
                self?.isPeekingHidden = false
            }
            peekWorkItem = work
            DispatchQueue.main.asyncAfter(deadline: .now() + 8.0, execute: work)
        }
    }

    // MARK: - Real Zero-Gap Hide / Show via Automatic ⌘-Drag

    func toggleApp(_ entry: MenuBarAppEntry) {
        refreshAXStatus()
        guard axTrusted else {
            requestAccessibilityPermission()
            return
        }
        guard !isMovingIcon else { return }

        let currentlyHidden = hiddenAppIDs.contains(entry.id)
        if currentlyHidden {
            showAppIcon(entry.id)
        } else {
            hideAppIcon(entry.id)
        }
    }

    private func hideAppIcon(_ appID: String) {
        isMovingIcon = true
        // 1. Temporarily shrink separator so coordinates are visible and clean
        separatorItem?.length = 1

        DispatchQueue.main.asyncAfter(deadline: .now() + 0.12) { [weak self] in
            guard let self = self else { return }
            self.scanMenuBarApps()
            guard let target = self.detectedApps.first(where: { $0.id == appID }),
                  let sepRect = self.separatorWindowFrameCG(),
                  let togRect = self.toggleWindowFrameCG() else {
                self.isMovingIcon = false
                self.applySeparatorState()
                return
            }

            let srcPt = CGPoint(x: target.rect.midX, y: max(12.0, target.rect.midY))
            // Drop cleanly to the LEFT of the separator so expanding to 10000 pushes it off-screen with ZERO gap!
            let destX = min(sepRect.minX, togRect.minX) - 10.0
            let destPt = CGPoint(x: max(140.0, destX), y: 12.0)

            DispatchQueue.global(qos: .userInteractive).async {
                if srcPt.x > destX + 4 {
                    Self.performCommandDrag(from: srcPt, to: destPt)
                }
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.14) {
                    self.hiddenAppIDs.insert(appID)
                    self.scanMenuBarApps()
                    self.isPeekingHidden = false
                    self.applySeparatorState()
                    DispatchQueue.main.asyncAfter(deadline: .now() + 0.12) {
                        self.scanMenuBarApps()
                        self.isMovingIcon = false
                    }
                }
            }
        }
    }

    private func showAppIcon(_ appID: String) {
        isMovingIcon = true
        // 1. Expand separator so the hidden icon slides back onto the screen on the left
        separatorItem?.length = 1

        DispatchQueue.main.asyncAfter(deadline: .now() + 0.12) { [weak self] in
            guard let self = self else { return }
            self.scanMenuBarApps()
            guard let target = self.detectedApps.first(where: { $0.id == appID }),
                  let togRect = self.toggleWindowFrameCG() else {
                self.hiddenAppIDs.remove(appID)
                self.isMovingIcon = false
                self.applySeparatorState()
                return
            }

            let srcPt = CGPoint(x: target.rect.midX, y: max(12.0, target.rect.midY))
            // Drop cleanly to the RIGHT of Veil's "V" icon so it stays permanently visible!
            let destX = togRect.maxX + 16.0
            let destPt = CGPoint(x: destX, y: 12.0)

            DispatchQueue.global(qos: .userInteractive).async {
                if srcPt.x < togRect.minX {
                    Self.performCommandDrag(from: srcPt, to: destPt)
                }
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.14) {
                    self.hiddenAppIDs.remove(appID)
                    self.scanMenuBarApps()
                    self.applySeparatorState()
                    DispatchQueue.main.asyncAfter(deadline: .now() + 0.12) {
                        self.scanMenuBarApps()
                        self.isMovingIcon = false
                    }
                }
            }
        }
    }

    private static func performCommandDrag(from start: CGPoint, to end: CGPoint) {
        let savedCursor = CGEvent(source: nil)?.location ?? start
        guard let src = CGEventSource(stateID: .hidSystemState) else { return }

        CGWarpMouseCursorPosition(start)
        usleep(12_000)

        let cmdFlag: CGEventFlags = .maskCommand

        if let down = CGEvent(mouseEventSource: src, mouseType: .leftMouseDown, mouseCursorPosition: start, mouseButton: .left) {
            down.flags = cmdFlag
            down.post(tap: .cghidEventTap)
        }
        usleep(22_000)

        let steps = 5
        for i in 1...steps {
            let t = CGFloat(i) / CGFloat(steps)
            let pt = CGPoint(x: start.x + (end.x - start.x) * t, y: start.y + (end.y - start.y) * t)
            if let drag = CGEvent(mouseEventSource: src, mouseType: .leftMouseDragged, mouseCursorPosition: pt, mouseButton: .left) {
                drag.flags = cmdFlag
                drag.post(tap: .cghidEventTap)
            }
            usleep(10_000)
        }

        if let up = CGEvent(mouseEventSource: src, mouseType: .leftMouseUp, mouseCursorPosition: end, mouseButton: .left) {
            up.flags = cmdFlag
            up.post(tap: .cghidEventTap)
        }
        usleep(12_000)

        // Restore cursor back to where the user left it
        CGWarpMouseCursorPosition(savedCursor)
    }

    // MARK: - Live Menu Bar App Discovery (includes both visible AND hidden items!)

    func scanMenuBarApps() {
        // Use .optionAll so we still detect icons pushed off-screen by the 10000px separator
        guard let rawList = CGWindowListCopyWindowInfo([.optionAll], kCGNullWindowID) as? [[String: Any]] else {
            return
        }

        let myPID = ProcessInfo.processInfo.processIdentifier
        let myBid = Bundle.main.bundleIdentifier ?? "io.github.conradzn.veil"
        let togLeftX = toggleWindowFrameCG()?.minX ?? 0

        var grouped: [String: (name: String, pid: pid_t, icon: NSImage, rect: CGRect)] = [:]

        for w in rawList {
            let layer = w[kCGWindowLayer as String] as? Int ?? 0
            guard layer == 25 else { continue }
            guard let boundsDict = w[kCGWindowBounds as String] as? [String: Any],
                  let x = boundsDict["X"] as? Double,
                  let y = boundsDict["Y"] as? Double,
                  let width = boundsDict["Width"] as? Double,
                  let height = boundsDict["Height"] as? Double else { continue }

            guard y <= 5, height >= 12, height <= 45, width >= 6, width <= 260 else { continue }

            let pid = w[kCGWindowOwnerPID as String] as? pid_t ?? 0
            if pid == myPID { continue }

            let ownerName = w[kCGWindowOwnerName as String] as? String ?? ""
            if ownerName.isEmpty || ownerName == "Window Server" || ownerName == "Veil" { continue }

            let runningApp = NSRunningApplication(processIdentifier: pid)
            let bid = runningApp?.bundleIdentifier ?? ownerName
            if bid == myBid || bid == "com.apple.controlcenter" { continue }

            let displayName = runningApp?.localizedName ?? ownerName
            let appIcon = runningApp?.icon ?? NSImage(systemSymbolName: "app.fill", accessibilityDescription: nil) ?? NSImage()
            let rect = CGRect(x: x, y: y, width: width, height: height)

            if grouped[bid] == nil {
                grouped[bid] = (displayName, pid, appIcon, rect)
            }
        }

        let entries: [MenuBarAppEntry] = grouped.map { (id, val) in
            let isHidden = hiddenAppIDs.contains(id) || (val.rect.minX < 0) || (togLeftX > 0 && val.rect.maxX < togLeftX - 5 && !isPeekingHidden)
            return MenuBarAppEntry(
                id: id,
                displayName: val.name,
                pid: val.pid,
                icon: val.icon,
                isCurrentlyHidden: isHidden,
                rect: val.rect,
                sortX: val.rect.minX
            )
        }.sorted { lhs, rhs in
            if lhs.isCurrentlyHidden != rhs.isCurrentlyHidden { return !lhs.isCurrentlyHidden }
            return lhs.displayName.localizedCaseInsensitiveCompare(rhs.displayName) == .orderedAscending
        }

        if entries != detectedApps {
            detectedApps = entries
        }
    }

    private func installObservers() {
        let ws = NSWorkspace.shared.notificationCenter
        let refresh: (Notification) -> Void = { [weak self] _ in
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.4) {
                guard let self = self, !self.isMovingIcon else { return }
                self.scanMenuBarApps()
                self.applySeparatorState()
            }
        }
        workspaceObservers.append(ws.addObserver(forName: NSWorkspace.didLaunchApplicationNotification, object: nil, queue: .main, using: refresh))
        workspaceObservers.append(ws.addObserver(forName: NSWorkspace.didTerminateApplicationNotification, object: nil, queue: .main, using: refresh))
        workspaceObservers.append(ws.addObserver(forName: NSWorkspace.sessionDidBecomeActiveNotification, object: nil, queue: .main) { [weak self] _ in
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.4) {
                self?.scanMenuBarApps()
                self?.applySeparatorState()
                if self?.transparentBarEnabled == true {
                    self?.transparentBar.forceRefresh()
                }
            }
        })
    }

    func setLaunchAtLogin(_ enabled: Bool) {
        if VeilLaunchAgent.setEnabled(enabled) {
            launchAtLogin = enabled
        }
    }
}

enum VeilLaunchAgent {
    static let label = "io.github.conradzn.veil"
    static var plistURL: URL {
        FileManager.default.homeDirectoryForCurrentUser
            .appendingPathComponent("Library/LaunchAgents/\(label).plist")
    }

    static var isEnabled: Bool {
        FileManager.default.fileExists(atPath: plistURL.path)
    }

    static func setEnabled(_ enabled: Bool) -> Bool {
        let fm = FileManager.default
        if !enabled {
            try? fm.removeItem(at: plistURL)
            return true
        }
        let appPath = Bundle.main.bundleURL.path
        let dir = plistURL.deletingLastPathComponent()
        try? fm.createDirectory(at: dir, withIntermediateDirectories: true)
        let plist: [String: Any] = [
            "Label": label,
            "ProgramArguments": ["/usr/bin/open", "-g", appPath],
            "RunAtLoad": true,
            "KeepAlive": false
        ]
        guard let data = try? PropertyListSerialization.data(fromPropertyList: plist, format: .xml, options: 0) else {
            return false
        }
        do {
            try data.write(to: plistURL, options: .atomic)
            return true
        } catch {
            return false
        }
    }
}
