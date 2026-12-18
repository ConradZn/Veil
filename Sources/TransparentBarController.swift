import AppKit
import CoreGraphics
import ApplicationServices
import ImageIO
import Darwin

/// SkyLight sub-level helper so Veil's transparent menu bar window sits strictly ABOVE Window Server's frosted grey
/// menu bar backdrop (layer 24) and strictly BELOW all right-side menu bar status icons (layer 25).
private enum SkyLightBridge {
    private static let handle = dlopen("/System/Library/PrivateFrameworks/SkyLight.framework/SkyLight", RTLD_LAZY)
    private typealias MainConnFn = @convention(c) () -> Int32
    private typealias SetSubLevelFn = @convention(c) (Int32, UInt32, Int32) -> Int32

    private static let mainConn: MainConnFn? = {
        guard let h = handle, let sym = dlsym(h, "SLSMainConnectionID") else { return nil }
        return unsafeBitCast(sym, to: MainConnFn.self)
    }()

    private static let setSubLevel: SetSubLevelFn? = {
        guard let h = handle, let sym = dlsym(h, "SLSSetWindowSubLevel") else { return nil }
        return unsafeBitCast(sym, to: SetSubLevelFn.self)
    }()

    static func raiseAboveMenuBarBackdrop(windowNumber: Int) {
        guard let cid = mainConn?(), let fn = setSubLevel, windowNumber > 0 else { return }
        _ = fn(cid, UInt32(windowNumber), 10)
    }
}

struct RenderedMenuItem {
    let title: String
    let isAppleLogo: Bool
    let isBoldAppTitle: Bool
    let isSelected: Bool
    let frameInBar: CGRect // top-left origin relative to screen left, y=0 at top
}

/// Custom NSView that paints the exact Retina cropped wallpaper strip + optional tint + native SF Pro left-side menu titles.
final class TransparentMenuBarView: NSView {
    var wallpaperImage: NSImage? { didSet { needsDisplay = true } }
    var tintColor: NSColor = .clear { didSet { needsDisplay = true } }
    var useLightText: Bool = true { didSet { needsDisplay = true } }
    var menuItems: [RenderedMenuItem] = [] { didSet { needsDisplay = true } }

    override var isFlipped: Bool { true }

    override func draw(_ dirtyRect: NSRect) {
        if let wp = wallpaperImage {
            wp.draw(in: bounds, from: .zero, operation: .copy, fraction: 1.0, respectFlipped: true, hints: nil)
        }
        // Soft top-down feathered scrim fading cleanly to 0% at bottom edge so no bar line ever appears
        if tintColor.alphaComponent > 0.001 {
            let topCol = tintColor
            let midCol = tintColor.withAlphaComponent(tintColor.alphaComponent * 0.45)
            let botCol = tintColor.withAlphaComponent(0.0)
            if let grad = NSGradient(colorsAndLocations: (topCol, 0.0), (midCol, 0.55), (botCol, 1.0)) {
                grad.draw(from: NSPoint(x: 0, y: 0), to: NSPoint(x: 0, y: bounds.height), options: [])
            }
        }

        let textColor: NSColor = useLightText
            ? NSColor.white.withAlphaComponent(0.96)
            : NSColor.black.withAlphaComponent(0.88)

        let shadow = NSShadow()
        shadow.shadowColor = useLightText
            ? NSColor.black.withAlphaComponent(0.32)
            : NSColor.white.withAlphaComponent(0.25)
        shadow.shadowOffset = NSSize(width: 0, height: -0.6)
        shadow.shadowBlurRadius = 1.5

        for item in menuItems {
            let rect = item.frameInBar
            if item.isSelected {
                let pillRect = rect.insetBy(dx: 2, dy: 2)
                let pillColor: NSColor = useLightText
                    ? NSColor.white.withAlphaComponent(0.22)
                    : NSColor.black.withAlphaComponent(0.14)
                pillColor.setFill()
                NSBezierPath(roundedRect: pillRect, xRadius: 5, yRadius: 5).fill()
            }

            if item.isAppleLogo {
                let font = NSFont.systemFont(ofSize: 15.0, weight: .regular)
                let attrs: [NSAttributedString.Key: Any] = [
                    .font: font,
                    .foregroundColor: textColor,
                    .shadow: shadow
                ]
                let str = NSAttributedString(string: "", attributes: attrs)
                let sz = str.size()
                let x = rect.midX - sz.width * 0.5
                let y = (bounds.height - sz.height) * 0.5 - 0.5
                str.draw(at: NSPoint(x: x, y: y))
            } else {
                let font = NSFont.systemFont(ofSize: 13.0, weight: item.isBoldAppTitle ? .bold : .medium)
                let attrs: [NSAttributedString.Key: Any] = [
                    .font: font,
                    .foregroundColor: textColor,
                    .shadow: shadow
                ]
                let str = NSAttributedString(string: item.title, attributes: attrs)
                let sz = str.size()
                let x = rect.midX - sz.width * 0.5
                let y = (bounds.height - sz.height) * 0.5
                str.draw(at: NSPoint(x: x, y: y))
            }
        }
    }
}

/// True transparent menu bar for macOS Sequoia:
/// Places a click-through Retina wallpaper strip directly ABOVE Window Server's frosted grey bar (layer 24 sublevel 10)
/// and BELOW all native right-side status icons (layer 25), drawing pixel-exact left-side menu titles via Accessibility.
final class TransparentBarController {
    private var overlays: [CGDirectDisplayID: NSWindow] = [:]
    private var cachedWallpaperKeys: [CGDirectDisplayID: String] = [:]
    private var cachedLuminance: [CGDirectDisplayID: Bool] = [:] // true = dark wallpaper → use white text
    private var lastNonEmptyMenuItems: [RenderedMenuItem] = []
    private var pollTimer: Timer?
    private var menuMonitor: Any?
    private var observers: [NSObjectProtocol] = []

    var isEnabled: Bool = false {
        didSet {
            if isEnabled {
                start()
            } else {
                stop()
            }
        }
    }

    /// 0.0 = 100% pure clear wallpaper, up to 0.40 = subtle dark/light glass tint
    var tintOpacity: Double = 0.0 {
        didSet {
            if isEnabled {
                refreshAll(forceWallpaperReload: false)
            }
        }
    }

    deinit {
        stop()
    }

    func start() {
        installObservers()
        refreshAll(forceWallpaperReload: true)
        startTimers()
    }

    func stop() {
        pollTimer?.invalidate()
        pollTimer = nil
        if let mon = menuMonitor {
            NSEvent.removeMonitor(mon)
            menuMonitor = nil
        }
        removeObservers()
        for (_, win) in overlays {
            win.orderOut(nil)
        }
        overlays.removeAll()
        cachedWallpaperKeys.removeAll()
        cachedLuminance.removeAll()
        lastNonEmptyMenuItems.removeAll()
    }

    func forceRefresh() {
        cachedWallpaperKeys.removeAll()
        if isEnabled {
            refreshAll(forceWallpaperReload: true)
        }
    }

    private func installObservers() {
        removeObservers()
        let nc = NotificationCenter.default
        let ws = NSWorkspace.shared.notificationCenter
        let dc = DistributedNotificationCenter.default()

        observers.append(nc.addObserver(forName: NSApplication.didChangeScreenParametersNotification, object: nil, queue: .main) { [weak self] _ in
            self?.scheduleRefresh(forceWallpaper: true, delay: 0.15)
        })
        observers.append(ws.addObserver(forName: NSWorkspace.activeSpaceDidChangeNotification, object: nil, queue: .main) { [weak self] _ in
            self?.scheduleRefresh(forceWallpaper: true, delay: 0.08)
        })
        observers.append(ws.addObserver(forName: NSWorkspace.didWakeNotification, object: nil, queue: .main) { [weak self] _ in
            self?.scheduleRefresh(forceWallpaper: true, delay: 0.6)
        })
        observers.append(ws.addObserver(forName: NSWorkspace.sessionDidBecomeActiveNotification, object: nil, queue: .main) { [weak self] _ in
            self?.scheduleRefresh(forceWallpaper: true, delay: 0.4)
        })
        observers.append(ws.addObserver(forName: NSWorkspace.didActivateApplicationNotification, object: nil, queue: .main) { [weak self] _ in
            self?.refreshMenuTitlesOnly()
            self?.scheduleRefresh(forceWallpaper: false, delay: 0.06)
        })
        observers.append(dc.addObserver(forName: Notification.Name("AppleInterfaceThemeChangedNotification"), object: nil, queue: .main) { [weak self] _ in
            self?.scheduleRefresh(forceWallpaper: true, delay: 0.2)
        })

        // Refresh menu selection pill quickly whenever user clicks or moves inside the top 28pt bar
        menuMonitor = NSEvent.addGlobalMonitorForEvents(matching: [.leftMouseDown, .leftMouseUp, .mouseMoved]) { [weak self] _ in
            guard let self = self, self.isEnabled, let main = NSScreen.main else { return }
            let mouse = NSEvent.mouseLocation
            if main.frame.maxY - mouse.y <= 32 {
                self.refreshMenuTitlesOnly()
            }
        }
    }

    private func removeObservers() {
        for obs in observers {
            NotificationCenter.default.removeObserver(obs)
            NSWorkspace.shared.notificationCenter.removeObserver(obs)
            DistributedNotificationCenter.default().removeObserver(obs)
        }
        observers.removeAll()
    }

    private func startTimers() {
        pollTimer?.invalidate()
        pollTimer = Timer.scheduledTimer(withTimeInterval: 1.5, repeats: true) { [weak self] _ in
            self?.refreshAll(forceWallpaperReload: false)
        }
    }

    private func scheduleRefresh(forceWallpaper: Bool, delay: TimeInterval) {
        DispatchQueue.main.asyncAfter(deadline: .now() + delay) { [weak self] in
            guard let self = self, self.isEnabled else { return }
            self.refreshAll(forceWallpaperReload: forceWallpaper)
        }
    }

    private func screenID(for screen: NSScreen) -> CGDirectDisplayID {
        (screen.deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? CGDirectDisplayID) ?? CGMainDisplayID()
    }

    private func isDarkMode() -> Bool {
        NSApp.effectiveAppearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua
    }

    private func refreshMenuTitlesOnly() {
        guard isEnabled, AXIsProcessTrusted() else { return }
        let items = readFrontmostMenuBarItems()
        for screen in NSScreen.screens {
            let id = screenID(for: screen)
            guard let win = overlays[id], let view = win.contentView as? TransparentMenuBarView else { continue }
            let screenLeft = screen.frame.minX
            let screenRight = screen.frame.maxX
            let localItems = items.compactMap { item -> RenderedMenuItem? in
                guard item.frameInBar.midX >= screenLeft && item.frameInBar.midX <= screenRight else { return nil }
                var shifted = item.frameInBar
                shifted.origin.x -= screenLeft
                return RenderedMenuItem(
                    title: item.title,
                    isAppleLogo: item.isAppleLogo,
                    isBoldAppTitle: item.isBoldAppTitle,
                    isSelected: item.isSelected,
                    frameInBar: shifted
                )
            }
            if localItems.isEmpty || view.wallpaperImage == nil {
                win.orderOut(nil)
            } else {
                view.menuItems = localItems
            }
        }
    }

    private func refreshAll(forceWallpaperReload: Bool) {
        guard isEnabled else { return }

        // Safety guard: never cover Window Server's menu bar titles until Accessibility permission is granted
        guard AXIsProcessTrusted() else {
            for (_, win) in overlays { win.orderOut(nil) }
            return
        }

        let activeScreens = NSScreen.screens
        let activeIDs = Set(activeScreens.map { screenID(for: $0) })

        for (id, win) in overlays where !activeIDs.contains(id) {
            win.orderOut(nil)
            overlays.removeValue(forKey: id)
            cachedWallpaperKeys.removeValue(forKey: id)
            cachedLuminance.removeValue(forKey: id)
        }

        let dark = isDarkMode()
        let frontMenuItems = readFrontmostMenuBarItems()

        for screen in activeScreens {
            let id = screenID(for: screen)
            let frame = screen.frame
            let visible = screen.visibleFrame
            let gapFromTop = frame.maxY - visible.maxY

            // Fullscreen app or auto-hidden menu bar → hide overlay cleanly!
            if gapFromTop < 10.0 {
                overlays[id]?.orderOut(nil)
                continue
            }

            // Cover the exact full menu bar band (including macOS's 1pt bottom hairline)
            let menuBarHeight = min(max(gapFromTop, 24.0), 44.0)
            let barRect = NSRect(
                x: frame.minX,
                y: frame.maxY - menuBarHeight,
                width: frame.width,
                height: menuBarHeight
            )

            let win: NSWindow
            let barView: TransparentMenuBarView
            if let existing = overlays[id], let v = existing.contentView as? TransparentMenuBarView {
                win = existing
                barView = v
                win.colorSpace = screen.colorSpace
                if win.frame != barRect {
                    win.setFrame(barRect, display: true)
                    barView.frame = NSRect(origin: .zero, size: barRect.size)
                }
            } else {
                let w = NSWindow(
                    contentRect: barRect,
                    styleMask: [.borderless],
                    backing: .buffered,
                    defer: false
                )
                w.isOpaque = false
                w.backgroundColor = .clear
                w.hasShadow = false
                w.ignoresMouseEvents = true
                w.colorSpace = screen.colorSpace
                w.level = NSWindow.Level(rawValue: Int(CGWindowLevelForKey(.mainMenuWindow)))
                w.collectionBehavior = [.canJoinAllSpaces, .stationary, .ignoresCycle, .fullScreenNone]
                w.sharingType = .none

                let v = TransparentMenuBarView(frame: NSRect(origin: .zero, size: barRect.size))
                v.autoresizingMask = [.width, .height]
                w.contentView = v
                overlays[id] = w
                win = w
                barView = v
            }

            let wpURL = NSWorkspace.shared.desktopImageURL(for: screen)
            let mtime = wpURL.flatMap { (try? FileManager.default.attributesOfItem(atPath: $0.path)[.modificationDate] as? Date)?.timeIntervalSince1970 } ?? 0
            let key = "\(wpURL?.path ?? "none")|\(mtime)|\(Int(frame.width))x\(Int(frame.height))|\(screen.backingScaleFactor)|\(Int(menuBarHeight))|\(dark)"

            if forceWallpaperReload || cachedWallpaperKeys[id] != key {
                cachedWallpaperKeys[id] = key
                if let (img, isDarkBg) = renderWallpaperStrip(for: screen, url: wpURL, menuBarHeight: menuBarHeight, isDark: dark) {
                    barView.wallpaperImage = img
                    cachedLuminance[id] = isDarkBg
                }
            }

            let useWhiteText = cachedLuminance[id] ?? dark
            barView.useLightText = useWhiteText
            let tintBase: NSColor = useWhiteText ? .black : .white
            barView.tintColor = tintBase.withAlphaComponent(CGFloat(tintOpacity))

            let screenLeft = frame.minX
            let screenRight = frame.maxX
            let localItems = frontMenuItems.compactMap { item -> RenderedMenuItem? in
                guard item.frameInBar.midX >= screenLeft && item.frameInBar.midX <= screenRight else { return nil }
                var shifted = item.frameInBar
                shifted.origin.x -= screenLeft
                return RenderedMenuItem(
                    title: item.title,
                    isAppleLogo: item.isAppleLogo,
                    isBoldAppTitle: item.isBoldAppTitle,
                    isSelected: item.isSelected,
                    frameInBar: shifted
                )
            }

            // CRITICAL SAFETY GUARD: Never cover Apple's native menu bar unless we have BOTH
            // a valid wallpaper strip AND valid readable menu titles for this screen!
            // Prevents blank/invisible menu bar on OS boot, login, or when AXMenuBar isn't ready.
            guard barView.wallpaperImage != nil, !localItems.isEmpty else {
                win.orderOut(nil)
                continue
            }

            barView.menuItems = localItems
            if !win.isVisible || forceWallpaperReload {
                SkyLightBridge.raiseAboveMenuBarBackdrop(windowNumber: win.windowNumber)
                win.orderFrontRegardless()
                SkyLightBridge.raiseAboveMenuBarBackdrop(windowNumber: win.windowNumber)
            }
        }
    }

    // MARK: - AXMenuBar Reader

    private func readMenuBarItems(for pid: pid_t) -> [RenderedMenuItem] {
        let appElem = AXUIElementCreateApplication(pid)
        var mbRef: CFTypeRef?
        guard AXUIElementCopyAttributeValue(appElem, kAXMenuBarAttribute as CFString, &mbRef) == .success,
              let mb = mbRef else {
            return []
        }
        var childrenRef: CFTypeRef?
        guard AXUIElementCopyAttributeValue(mb as! AXUIElement, kAXChildrenAttribute as CFString, &childrenRef) == .success,
              let children = childrenRef as? [AXUIElement] else {
            return []
        }

        var result: [RenderedMenuItem] = []
        for (idx, child) in children.enumerated() {
            var titleRef: CFTypeRef?
            _ = AXUIElementCopyAttributeValue(child, kAXTitleAttribute as CFString, &titleRef)
            let title = (titleRef as? String) ?? ""

            var posRef: CFTypeRef?
            var sizeRef: CFTypeRef?
            guard AXUIElementCopyAttributeValue(child, kAXPositionAttribute as CFString, &posRef) == .success,
                  AXUIElementCopyAttributeValue(child, kAXSizeAttribute as CFString, &sizeRef) == .success,
                  let posVal = posRef, let sizeVal = sizeRef else { continue }

            var pt = CGPoint.zero
            var sz = CGSize.zero
            AXValueGetValue(posVal as! AXValue, .cgPoint, &pt)
            AXValueGetValue(sizeVal as! AXValue, .cgSize, &sz)
            guard pt.y >= -5, pt.y <= 35, sz.width > 2, sz.height > 2 else { continue }

            var selRef: CFTypeRef?
            _ = AXUIElementCopyAttributeValue(child, kAXSelectedAttribute as CFString, &selRef)
            let isSelected = (selRef as? Bool) ?? false

            let isApple = (idx == 0 && (title == "Apple" || title.isEmpty || sz.width < 46))
            result.append(RenderedMenuItem(
                title: title,
                isAppleLogo: isApple,
                isBoldAppTitle: (idx == 1),
                isSelected: isSelected,
                frameInBar: CGRect(origin: pt, size: sz)
            ))
        }
        return result
    }

    private func readFrontmostMenuBarItems() -> [RenderedMenuItem] {
        let myPID = ProcessInfo.processInfo.processIdentifier
        let front = NSWorkspace.shared.frontmostApplication

        // When Veil itself or a non-regular accessory/login process is active, keep previous titles or fall back to Finder
        let isBackgroundOrSelf = (front == nil)
            || (front?.processIdentifier == myPID)
            || (front?.activationPolicy != .regular)

        if isBackgroundOrSelf {
            if !lastNonEmptyMenuItems.isEmpty {
                return lastNonEmptyMenuItems
            }
            if let finder = NSRunningApplication.runningApplications(withBundleIdentifier: "com.apple.finder").first {
                let finderItems = readMenuBarItems(for: finder.processIdentifier)
                if !finderItems.isEmpty {
                    lastNonEmptyMenuItems = finderItems
                    return finderItems
                }
            }
            return []
        }

        if let pid = front?.processIdentifier {
            let items = readMenuBarItems(for: pid)
            if !items.isEmpty {
                lastNonEmptyMenuItems = items
                return items
            }
        }
        return lastNonEmptyMenuItems
    }

    // MARK: - Retina Wallpaper Strip Renderer + Luminance Check

    private func renderWallpaperStrip(for screen: NSScreen, url: URL?, menuBarHeight: CGFloat, isDark: Bool) -> (NSImage, Bool)? {
        let screenW = screen.frame.width
        let screenH = screen.frame.height
        let scale = max(1.0, screen.backingScaleFactor)
        let maxPx = max(2560, Int(ceil(max(screenW, screenH) * scale * 1.25)))
        guard let url = url, let cgImg = loadBestWallpaperCGImage(from: url, isDark: isDark, maxPixelSize: maxPx) else { return nil }

        let outW = Int(round(screenW * scale))
        let outH = Int(round(menuBarHeight * scale))
        guard outW > 0, outH > 0 else { return nil }

        let imgW = CGFloat(cgImg.width)
        let imgH = CGFloat(cgImg.height)
        guard imgW > 0, imgH > 0 else { return nil }

        let fullW = screenW * scale
        let fullH = screenH * scale
        let ratio = max(fullW / imgW, fullH / imgH)
        let drawW = imgW * ratio
        let drawH = imgH * ratio
        let drawX = (fullW - drawW) * 0.5
        let drawY = CGFloat(outH) - (fullH + drawH) * 0.5

        // Match exact display ColorSync profile (or wallpaper's embedded sRGB/P3 profile) so zero gamma/brightness seam appears
        let targetCS: CGColorSpace = {
            if let screenCS = screen.colorSpace?.cgColorSpace, screenCS.model == .rgb {
                return screenCS
            }
            if let imgCS = cgImg.colorSpace, imgCS.model == .rgb {
                return imgCS
            }
            return CGColorSpace(name: CGColorSpace.sRGB) ?? CGColorSpaceCreateDeviceRGB()
        }()

        guard let ctx = CGContext(
            data: nil,
            width: outW,
            height: outH,
            bitsPerComponent: 8,
            bytesPerRow: outW * 4,
            space: targetCS,
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        ) else { return nil }

        ctx.interpolationQuality = .high
        ctx.draw(cgImg, in: CGRect(x: drawX, y: drawY, width: drawW, height: drawH))

        // Sample average luminance of the top strip to choose white vs black menu bar text
        var isDarkBg = true
        if let data = ctx.data {
            let ptr = data.bindMemory(to: UInt8.self, capacity: outW * outH * 4)
            var totalLuma: Double = 0
            var samples = 0
            let stepX = max(1, outW / 40)
            let stepY = max(1, outH / 4)
            for y in stride(from: 0, to: outH, by: stepY) {
                for x in stride(from: 0, to: outW, by: stepX) {
                    let off = (y * outW + x) * 4
                    let r = Double(ptr[off]) / 255.0
                    let g = Double(ptr[off + 1]) / 255.0
                    let b = Double(ptr[off + 2]) / 255.0
                    totalLuma += 0.2126 * r + 0.7152 * g + 0.0722 * b
                    samples += 1
                }
            }
            if samples > 0 {
                isDarkBg = (totalLuma / Double(samples)) < 0.56
            }
        }

        guard let cropped = ctx.makeImage() else { return nil }
        return (NSImage(cgImage: cropped, size: NSSize(width: screenW, height: menuBarHeight)), isDarkBg)
    }

    private func loadBestWallpaperCGImage(from url: URL, isDark: Bool, maxPixelSize: Int) -> CGImage? {
        var resolvedURL = url
        var isDir: ObjCBool = false
        if FileManager.default.fileExists(atPath: url.path, isDirectory: &isDir), isDir.boolValue {
            if let files = try? FileManager.default.contentsOfDirectory(at: url, includingPropertiesForKeys: nil),
               let first = files.first(where: { ["heic", "jpg", "jpeg", "png", "tiff"].contains($0.pathExtension.lowercased()) }) {
                resolvedURL = first
            }
        }
        guard let src = CGImageSourceCreateWithURL(resolvedURL as CFURL, nil) else {
            return NSImage(contentsOf: resolvedURL)?.cgImage(forProposedRect: nil, context: nil, hints: nil)
        }
        let count = CGImageSourceGetCount(src)
        guard count > 0 else { return nil }
        let index = (count == 2 && isDark) ? 1 : 0
        let thumbOpts: [CFString: Any] = [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceCreateThumbnailWithTransform: true,
            kCGImageSourceThumbnailMaxPixelSize: maxPixelSize,
            kCGImageSourceShouldCacheImmediately: true
        ]
        if let thumb = CGImageSourceCreateThumbnailAtIndex(src, index, thumbOpts as CFDictionary) {
            return thumb
        }
        return CGImageSourceCreateImageAtIndex(src, index, nil)
    }
}
