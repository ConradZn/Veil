import AppKit
import SwiftUI

// MARK: - Native macOS 26 Tahoe Apple UI Adaptive Palette

private enum VeilPrism {
    static let obsidian      = Color(nsColor: .windowBackgroundColor)
    static let surface       = Color(nsColor: .controlBackgroundColor).opacity(0.62)
    static let surface2      = Color(nsColor: .quaternaryLabelColor).opacity(0.32)
    static let border        = Color(nsColor: .separatorColor).opacity(0.55)
    static let textPrimary   = Color.primary
    static let textSecondary = Color.secondary
    static let textMuted     = Color.secondary.opacity(0.75)
    static let silver        = Color.accentColor
    static let chrome        = Color.accentColor
    static let emerald       = Color(nsColor: .systemGreen)
    static let amber         = Color(nsColor: .systemOrange)
    static let rose          = Color(nsColor: .systemRed)
    static let sky           = Color.accentColor
}

private struct VeilVisualEffectFallback: NSViewRepresentable {
    func makeNSView(context: Context) -> NSVisualEffectView {
        let v = NSVisualEffectView()
        v.material = .popover
        v.blendingMode = .behindWindow
        v.state = .active
        v.wantsLayer = true
        v.layer?.cornerRadius = 20
        v.layer?.masksToBounds = true
        return v
    }
    func updateNSView(_ nsView: NSVisualEffectView, context: Context) {}
}

private struct VeilPopoverGlassModifier: ViewModifier {
    func body(content: Content) -> some View {
        let shape = RoundedRectangle(cornerRadius: 20, style: .continuous)
        if #available(macOS 26.0, *) {
            content.glassEffect(.regular, in: shape)
        } else {
            content
                .background(VeilVisualEffectFallback())
                .clipShape(shape)
                .overlay(shape.strokeBorder(Color(nsColor: .separatorColor).opacity(0.45), lineWidth: 0.75))
        }
    }
}

private struct VeilPillToggle: View {
    @Binding var isOn: Bool

    var body: some View {
        Toggle("", isOn: $isOn)
            .toggleStyle(.switch)
            .controlSize(.small)
            .labelsHidden()
    }
}

private struct VeilStatusBadge: View {
    let text: String
    let color: Color
    var pulsingDot: Bool = true

    var body: some View {
        HStack(spacing: 5) {
            if pulsingDot {
                Circle()
                    .fill(color)
                    .frame(width: 6, height: 6)
                    .shadow(color: color.opacity(0.8), radius: 3)
            }
            Text(text)
                .font(.system(size: 10.5, weight: .semibold))
                .foregroundColor(color)
                .lineLimit(1)
        }
        .padding(.horizontal, 8.5)
        .padding(.vertical, 4)
        .background(color.opacity(0.14), in: Capsule())
        .overlay(Capsule().strokeBorder(color.opacity(0.30), lineWidth: 0.8))
    }
}

private struct VeilAppIconBadge: View {
    let size: CGFloat

    var body: some View {
        Image(nsImage: NSApp.applicationIconImage)
            .resizable()
            .interpolation(.high)
            .frame(width: size / 0.805, height: size / 0.805)
            .frame(width: size, height: size)
            .clipShape(RoundedRectangle(cornerRadius: size * 0.265, style: .continuous))
    }
}

struct VeilPopoverView: View {
    @ObservedObject var state: VeilState
    let onHeightChanged: () -> Void
    let onQuit: () -> Void

    private var t: VeilL10n { state.l10n }

    private var hiddenCount: Int {
        state.detectedApps.filter { state.hiddenAppIDs.contains($0.id) || $0.isCurrentlyHidden }.count
    }

    private var statusBadgeText: String {
        if !state.axTrusted { return "OFF" }
        if hiddenCount > 0 { return "\(hiddenCount) \(t.hiddenBadge)" }
        return state.transparentBarEnabled ? "ON" : "READY"
    }

    private var statusBadgeColor: Color {
        if !state.axTrusted { return VeilPrism.amber }
        return VeilPrism.emerald
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 11) {
                // Header: Native App Icon + Title + Version Pill + Subtitle + Live Status Badge
                HStack(spacing: 10) {
                    Image(nsImage: NSApp.applicationIconImage)
                        .resizable()
                        .interpolation(.high)
                        .frame(width: 38, height: 38)

                    VStack(alignment: .leading, spacing: 2) {
                        HStack(spacing: 5) {
                            Text("Veil")
                                .font(.system(size: 14.5, weight: .bold))
                                .foregroundColor(VeilPrism.textPrimary)

                            Text("v1.2")
                                .font(.system(size: 9.5, weight: .semibold, design: .monospaced))
                                .foregroundColor(VeilPrism.silver)
                                .padding(.horizontal, 5)
                                .padding(.vertical, 1.5)
                                .background(VeilPrism.silver.opacity(0.14), in: Capsule())
                        }

                        Text(t.subtitle)
                            .font(.system(size: 11, weight: .medium))
                            .foregroundColor(VeilPrism.textSecondary)
                            .lineLimit(1)
                    }

                    Spacer(minLength: 4)

                    VeilStatusBadge(text: statusBadgeText, color: statusBadgeColor, pulsingDot: true)
                }

                // Accessibility permission banner (only if not yet granted)
                if !state.axTrusted {
                    bentoCard(tint: VeilPrism.amber) {
                        VStack(alignment: .leading, spacing: 8) {
                            HStack(alignment: .top, spacing: 6) {
                                Image(systemName: "lock.shield.fill")
                                    .foregroundColor(VeilPrism.amber)
                                    .font(.system(size: 12.5))
                                Text(t.axNeededDesc)
                                    .font(.system(size: 11))
                                    .foregroundColor(VeilPrism.textPrimary)
                                    .fixedSize(horizontal: false, vertical: true)
                            }
                            Button {
                                state.requestAccessibilityPermission()
                            } label: {
                                Label(t.axNeededTitle, systemImage: "arrow.up.right.square")
                                    .font(.system(size: 11, weight: .semibold))
                                    .foregroundColor(.white)
                                    .frame(maxWidth: .infinity)
                                    .padding(.vertical, 6.5)
                                    .background(Color.accentColor, in: RoundedRectangle(cornerRadius: 8.5, style: .continuous))
                            }
                            .buttonStyle(.plain)
                        }
                    }
                }

                // CARD 1: Running Menu Bar Apps with checkboxes
                bentoCard(tint: nil) {
                    VStack(alignment: .leading, spacing: 8) {
                        HStack {
                            Image(systemName: "menubar.rectangle")
                                .font(.system(size: 10.5, weight: .semibold))
                                .foregroundColor(VeilPrism.silver)
                            Text(t.menuBarAppsHeader)
                                .font(.system(size: 11.5, weight: .semibold))
                                .foregroundColor(VeilPrism.textPrimary)
                            Spacer()
                            if hiddenCount > 0 {
                                Button {
                                    state.togglePeekHidden()
                                } label: {
                                    Text(state.isPeekingHidden ? t.hideAgainBtn : "\(t.peekHiddenBtn) (\(hiddenCount))")
                                        .font(.system(size: 10, weight: .semibold))
                                        .foregroundColor(state.isPeekingHidden ? VeilPrism.amber : VeilPrism.sky)
                                        .padding(.horizontal, 7.5)
                                        .padding(.vertical, 2.5)
                                        .background((state.isPeekingHidden ? VeilPrism.amber : VeilPrism.sky).opacity(0.15), in: Capsule())
                                }
                                .buttonStyle(.plain)
                            }
                        }

                        if state.detectedApps.isEmpty {
                            Text(t.noAppsDetected)
                                .font(.system(size: 11))
                                .foregroundColor(VeilPrism.textSecondary)
                                .frame(maxWidth: .infinity, alignment: .center)
                                .padding(.vertical, 10)
                        } else {
                            ScrollView(.vertical, showsIndicators: false) {
                                VStack(spacing: 5) {
                                    ForEach(state.detectedApps) { entry in
                                        let visible = !state.hiddenAppIDs.contains(entry.id)
                                        Button {
                                            state.toggleApp(entry)
                                        } label: {
                                            HStack(spacing: 9) {
                                                Image(nsImage: entry.icon)
                                                    .resizable()
                                                    .interpolation(.high)
                                                    .frame(width: 20, height: 20)
                                                    .opacity(visible ? 1.0 : 0.42)

                                                Text(entry.displayName)
                                                    .font(.system(size: 12, weight: .medium))
                                                    .foregroundColor(visible ? VeilPrism.textPrimary : VeilPrism.textSecondary)
                                                    .lineLimit(1)

                                                Spacer()

                                                if !visible {
                                                    Text(t.hiddenBadge)
                                                        .font(.system(size: 9.5, weight: .semibold))
                                                        .foregroundColor(VeilPrism.textMuted)
                                                        .padding(.horizontal, 6)
                                                        .padding(.vertical, 2)
                                                        .background(Color.white.opacity(0.07), in: Capsule())
                                                }

                                                Image(systemName: visible ? "checkmark.circle.fill" : "circle")
                                                    .font(.system(size: 15, weight: .semibold))
                                                    .foregroundColor(visible ? VeilPrism.emerald : VeilPrism.textMuted.opacity(0.55))
                                            }
                                            .padding(.horizontal, 9)
                                            .padding(.vertical, 6)
                                            .background(
                                                VeilPrism.obsidian.opacity(visible ? 0.85 : 0.45),
                                                in: RoundedRectangle(cornerRadius: 10, style: .continuous)
                                            )
                                            .overlay(
                                                RoundedRectangle(cornerRadius: 10, style: .continuous)
                                                    .strokeBorder(VeilPrism.border, lineWidth: 1)
                                            )
                                        }
                                        .buttonStyle(.plain)
                                        .disabled(state.isMovingIcon)
                                    }
                                }
                            }
                            .frame(maxHeight: 205)
                        }
                    }
                }

                // CARD 2: Transparent Menu Bar
                bentoCard(tint: state.transparentBarEnabled ? VeilPrism.silver : nil) {
                    VStack(alignment: .leading, spacing: 8) {
                        HStack(spacing: 8) {
                            Image(systemName: "sparkles")
                                .font(.system(size: 11, weight: .semibold))
                                .foregroundColor(VeilPrism.silver)
                            Text(t.transparentBarTitle)
                                .font(.system(size: 12, weight: .semibold))
                                .foregroundColor(VeilPrism.textPrimary)
                            Spacer()
                            VeilPillToggle(isOn: $state.transparentBarEnabled)
                        }

                        if state.transparentBarEnabled {
                            HStack(spacing: 8) {
                                Text(t.tintLabel)
                                    .font(.system(size: 11, weight: .medium))
                                    .foregroundColor(VeilPrism.textSecondary)
                                Slider(value: $state.barTintOpacity, in: 0.0...0.40)
                                    .controlSize(.mini)
                                    .tint(VeilPrism.silver)
                                Text("\(Int(round(state.barTintOpacity * 100)))%")
                                    .font(.system(size: 10.5, weight: .semibold, design: .monospaced))
                                    .foregroundColor(VeilPrism.textSecondary)
                                    .frame(width: 30, alignment: .trailing)
                            }
                        }
                    }
                }

                // Unified Footer Action Bar (matches Aera, LenSMC & SharpScaler pixel-for-pixel)
                HStack(spacing: 7) {
                    Menu {
                        ForEach(VeilLang.allCases) { lang in
                            Button {
                                state.language = lang
                                onHeightChanged()
                            } label: {
                                HStack {
                                    Text("\(lang.shortCode) · \(lang.displayName)")
                                    if state.language == lang {
                                        Image(systemName: "checkmark")
                                    }
                                }
                            }
                        }
                    } label: {
                        HStack(spacing: 4) {
                            Image(systemName: "globe")
                                .font(.system(size: 10.5, weight: .semibold))
                            Text(state.language.shortCode)
                                .font(.system(size: 11, weight: .bold))
                        }
                        .foregroundColor(VeilPrism.textPrimary)
                        .padding(.horizontal, 9)
                        .padding(.vertical, 7)
                        .background(VeilPrism.surface2, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                        .overlay(RoundedRectangle(cornerRadius: 10, style: .continuous).strokeBorder(VeilPrism.border, lineWidth: 1))
                    }
                    .menuStyle(.borderlessButton)
                    .fixedSize()

                    Button {
                        state.setLaunchAtLogin(!state.launchAtLogin)
                    } label: {
                        HStack(spacing: 5) {
                            Image(systemName: state.launchAtLogin ? "checkmark.circle.fill" : "circle")
                                .font(.system(size: 11, weight: .semibold))
                                .foregroundColor(state.launchAtLogin ? VeilPrism.emerald : VeilPrism.textSecondary)
                            Text(t.launchAtLogin)
                                .font(.system(size: 11, weight: .medium))
                                .foregroundColor(VeilPrism.textPrimary)
                                .lineLimit(1)
                        }
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 7)
                        .padding(.horizontal, 8)
                        .background(VeilPrism.surface2, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                        .overlay(RoundedRectangle(cornerRadius: 10, style: .continuous).strokeBorder(VeilPrism.border, lineWidth: 1))
                    }
                    .buttonStyle(.plain)

                    Button {
                        state.refreshAXStatus()
                        state.scanMenuBarApps()
                        state.transparentBar.forceRefresh()
                        onHeightChanged()
                    } label: {
                        Image(systemName: "arrow.clockwise")
                            .font(.system(size: 11.5, weight: .semibold))
                            .foregroundColor(VeilPrism.textSecondary)
                            .frame(width: 30, height: 30)
                            .background(VeilPrism.surface2, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                            .overlay(RoundedRectangle(cornerRadius: 10, style: .continuous).strokeBorder(VeilPrism.border, lineWidth: 1))
                    }
                    .buttonStyle(.plain)
                    .help(t.refreshBarBtn)

                    Button(action: onQuit) {
                        Image(systemName: "power")
                            .font(.system(size: 11.5, weight: .semibold))
                            .foregroundColor(VeilPrism.rose)
                            .frame(width: 30, height: 30)
                            .background(VeilPrism.rose.opacity(0.12), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                            .overlay(RoundedRectangle(cornerRadius: 10, style: .continuous).strokeBorder(VeilPrism.rose.opacity(0.28), lineWidth: 1))
                    }
                    .buttonStyle(.plain)
                    .help(t.quitBtn)
                }
            }
            .padding(14)
        .frame(width: 342)
        .modifier(VeilPopoverGlassModifier())
        .onChange(of: state.axTrusted) { _ in onHeightChanged() }
        .onChange(of: state.transparentBarEnabled) { _ in onHeightChanged() }
        .onChange(of: state.detectedApps.count) { _ in onHeightChanged() }
    }

    @ViewBuilder
    private func bentoCard<Content: View>(tint: Color?, @ViewBuilder content: () -> Content) -> some View {
        content()
            .padding(10)
            .background(VeilPrism.surface, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 14, style: .continuous)
                    .strokeBorder(tint?.opacity(0.32) ?? VeilPrism.border, lineWidth: 1)
            )
    }
}

/// Borderless floating PrismUI V3 glass panel anchored below the "V" status item (matches Aera, LenSMC & SharpScaler).
final class VeilMenuPanel: NSPanel {
    override var canBecomeKey: Bool { true }
    override var canBecomeMain: Bool { false }
}

final class VeilAppDelegate: NSObject, NSApplicationDelegate {
    let state = VeilState()
    private var menuPanel: VeilMenuPanel?
    private var hostingView: NSHostingView<VeilPopoverView>?
    private var clickOutsideMonitor: Any?
    private weak var anchorButton: NSStatusBarButton?

    func applicationDidFinishLaunching(_ notification: Notification) {
        NSApp.setActivationPolicy(.accessory)
        setupMenuPanel()

        state.onTogglePopover = { [weak self] button in
            self?.anchorButton = button
            self?.togglePanel(relativeTo: button)
        }
        state.setup()
    }

    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        state.refreshAXStatus()
        state.scanMenuBarApps()
        state.transparentBar.forceRefresh()
        return false
    }

    func applicationWillTerminate(_ notification: Notification) {
        state.cleanupOnTerminate()
    }

    private func setupMenuPanel() {
        let rootView = VeilPopoverView(
            state: state,
            onHeightChanged: { [weak self] in
                DispatchQueue.main.async {
                    self?.updatePanelSizeAndOrigin()
                }
            },
            onQuit: {
                NSApp.terminate(nil)
            }
        )

        let hosting = NSHostingView(rootView: rootView)
        hosting.translatesAutoresizingMaskIntoConstraints = false
        let fit = hosting.fittingSize

        let panel = VeilMenuPanel(
            contentRect: NSRect(x: 0, y: 0, width: 342, height: max(260, fit.height)),
            styleMask: [.borderless, .nonactivatingPanel],
            backing: .buffered,
            defer: false
        )
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = true
        panel.hidesOnDeactivate = false
        panel.level = .statusBar
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
        panel.isReleasedWhenClosed = false

        let container = NSView(frame: panel.contentRect(forFrameRect: panel.frame))
        container.wantsLayer = true
        container.layer?.backgroundColor = NSColor.clear.cgColor
        container.addSubview(hosting)

        NSLayoutConstraint.activate([
            hosting.leadingAnchor.constraint(equalTo: container.leadingAnchor),
            hosting.trailingAnchor.constraint(equalTo: container.trailingAnchor),
            hosting.topAnchor.constraint(equalTo: container.topAnchor),
            hosting.bottomAnchor.constraint(equalTo: container.bottomAnchor)
        ])

        panel.contentView = container
        self.menuPanel = panel
        self.hostingView = hosting
    }

    private func togglePanel(relativeTo button: NSStatusBarButton) {
        guard let panel = menuPanel else { return }
        if panel.isVisible {
            closePanel()
        } else {
            openPanel(relativeTo: button)
        }
    }

    private func openPanel(relativeTo button: NSStatusBarButton) {
        guard let panel = menuPanel else { return }
        anchorButton = button
        updatePanelSizeAndOrigin()
        panel.makeKeyAndOrderFront(nil)

        removeClickOutsideMonitor()
        clickOutsideMonitor = NSEvent.addGlobalMonitorForEvents(matching: [.leftMouseDown, .rightMouseDown]) { [weak self] _ in
            self?.closePanel()
        }
    }

    private func updatePanelSizeAndOrigin() {
        guard let panel = menuPanel, let hosting = hostingView else { return }
        hosting.layoutSubtreeIfNeeded()
        let fit = hosting.fittingSize
        let targetH = max(220, min(560, fit.height))
        let topBefore = panel.frame.maxY

        if let button = anchorButton, let btnWin = button.window {
            panel.setContentSize(NSSize(width: 342, height: targetH))
            let btnRect = btnWin.convertToScreen(button.frame)
            let screenFrame = btnWin.screen?.visibleFrame ?? NSScreen.main?.visibleFrame ?? NSRect(x: 0, y: 0, width: 1440, height: 900)
            var x = btnRect.midX - panel.frame.width * 0.5
            x = max(screenFrame.minX + 8, min(screenFrame.maxX - panel.frame.width - 8, x))
            let y = btnRect.minY - panel.frame.height - 6
            panel.setFrameOrigin(NSPoint(x: round(x), y: round(y)))
        } else if panel.isVisible {
            panel.setFrame(NSRect(x: panel.frame.minX, y: topBefore - targetH, width: 342, height: targetH), display: true)
        }
    }

    private func closePanel() {
        menuPanel?.orderOut(nil)
        removeClickOutsideMonitor()
    }

    private func removeClickOutsideMonitor() {
        if let mon = clickOutsideMonitor {
            NSEvent.removeMonitor(mon)
            clickOutsideMonitor = nil
        }
    }
}

let app = NSApplication.shared
let delegate = VeilAppDelegate()
app.delegate = delegate
app.run()
