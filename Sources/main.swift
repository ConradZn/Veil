import AppKit
import SwiftUI

struct VeilPopoverView: View {
    @ObservedObject var state: VeilState
    @Environment(\.colorScheme) private var colorScheme

    private var t: VeilL10n { state.l10n }
    private var isDark: Bool { colorScheme == .dark }

    private var hiddenCount: Int {
        state.detectedApps.filter { state.hiddenAppIDs.contains($0.id) || $0.isCurrentlyHidden }.count
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            // Header
            HStack(spacing: 8) {
                ZStack {
                    RoundedRectangle(cornerRadius: 8, style: .continuous)
                        .fill(LinearGradient(colors: [Color(red: 0.16, green: 0.19, blue: 0.25), Color(red: 0.08, green: 0.09, blue: 0.12)], startPoint: .topLeading, endPoint: .bottomTrailing))
                        .frame(width: 28, height: 28)
                    Text("V")
                        .font(.system(size: 14, weight: .black, design: .rounded))
                        .foregroundColor(.white)
                }

                VStack(alignment: .leading, spacing: 1) {
                    Text("Veil")
                        .font(.system(size: 13.5, weight: .bold))
                    Text(t.subtitle)
                        .font(.system(size: 10.5))
                        .foregroundColor(.secondary)
                }

                Spacer()

                Menu {
                    ForEach(VeilLang.allCases) { lang in
                        Button {
                            state.language = lang
                        } label: {
                            HStack {
                                Text(lang.displayName)
                                if state.language == lang {
                                    Image(systemName: "checkmark")
                                }
                            }
                        }
                    }
                } label: {
                    HStack(spacing: 3) {
                        Image(systemName: "globe")
                            .font(.system(size: 9.5, weight: .semibold))
                        Text(state.language.shortCode)
                            .font(.system(size: 9.5, weight: .bold, design: .monospaced))
                    }
                    .padding(.horizontal, 7)
                    .padding(.vertical, 3.5)
                    .background(Color.primary.opacity(0.08), in: Capsule())
                }
                .menuStyle(.borderlessButton)
                .fixedSize()
            }

            // Accessibility permission banner (only shown if not yet granted)
            if !state.axTrusted {
                VStack(alignment: .leading, spacing: 6) {
                    Text(t.axNeededDesc)
                        .font(.system(size: 10.5))
                        .foregroundColor(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                    Button {
                        state.requestAccessibilityPermission()
                    } label: {
                        HStack(spacing: 5) {
                            Image(systemName: "lock.open.fill")
                                .font(.system(size: 10.5))
                            Text(t.axNeededTitle)
                                .font(.system(size: 11, weight: .semibold))
                        }
                        .foregroundColor(.white)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 6)
                        .background(Color.accentColor, in: RoundedRectangle(cornerRadius: 8, style: .continuous))
                    }
                    .buttonStyle(.plain)
                }
                .padding(9)
                .background(Color.orange.opacity(0.12), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                .overlay(RoundedRectangle(cornerRadius: 10, style: .continuous).strokeBorder(Color.orange.opacity(0.35), lineWidth: 1))
            }

            // 1. Running Menu Bar Apps with checkboxes
            VStack(alignment: .leading, spacing: 7) {
                HStack {
                    Text(t.menuBarAppsHeader)
                        .font(.system(size: 11.5, weight: .semibold))
                        .foregroundColor(.secondary)
                    Spacer()
                    if hiddenCount > 0 {
                        Button {
                            state.togglePeekHidden()
                        } label: {
                            Text(state.isPeekingHidden ? t.hideAgainBtn : "\(t.peekHiddenBtn) (\(hiddenCount))")
                                .font(.system(size: 10, weight: .semibold))
                                .foregroundColor(state.isPeekingHidden ? .orange : .accentColor)
                                .padding(.horizontal, 7)
                                .padding(.vertical, 2.5)
                                .background((state.isPeekingHidden ? Color.orange : Color.accentColor).opacity(0.14), in: Capsule())
                        }
                        .buttonStyle(.plain)
                    }
                }

                if state.detectedApps.isEmpty {
                    Text(t.noAppsDetected)
                        .font(.system(size: 11))
                        .foregroundColor(.secondary)
                        .frame(maxWidth: .infinity, alignment: .center)
                        .padding(.vertical, 10)
                } else {
                    ScrollView(.vertical, showsIndicators: false) {
                        VStack(spacing: 4) {
                            ForEach(state.detectedApps) { entry in
                                let visible = !state.hiddenAppIDs.contains(entry.id)
                                Button {
                                    state.toggleApp(entry)
                                } label: {
                                    HStack(spacing: 8) {
                                        Image(nsImage: entry.icon)
                                            .resizable()
                                            .interpolation(.high)
                                            .frame(width: 18, height: 18)
                                            .opacity(visible ? 1.0 : 0.45)

                                        Text(entry.displayName)
                                            .font(.system(size: 12, weight: .medium))
                                            .foregroundColor(visible ? .primary : .secondary)
                                            .lineLimit(1)

                                        Spacer()

                                        if !visible {
                                            Text(t.hiddenBadge)
                                                .font(.system(size: 9.5, weight: .semibold))
                                                .foregroundColor(.secondary)
                                                .padding(.horizontal, 5.5)
                                                .padding(.vertical, 1.5)
                                                .background(Color.primary.opacity(0.08), in: Capsule())
                                        }

                                        Image(systemName: visible ? "checkmark.circle.fill" : "circle")
                                            .font(.system(size: 15, weight: .semibold))
                                            .foregroundColor(visible ? .accentColor : .secondary.opacity(0.5))
                                    }
                                    .padding(.horizontal, 8)
                                    .padding(.vertical, 5.5)
                                    .background(
                                        Color.primary.opacity(visible ? (isDark ? 0.05 : 0.035) : 0.015),
                                        in: RoundedRectangle(cornerRadius: 8, style: .continuous)
                                    )
                                }
                                .buttonStyle(.plain)
                                .disabled(state.isMovingIcon)
                            }
                        }
                    }
                    .frame(maxHeight: 190)
                }
            }
            .padding(9)
            .background(Color.primary.opacity(isDark ? 0.06 : 0.045), in: RoundedRectangle(cornerRadius: 11, style: .continuous))

            // 2. Transparent Menu Bar
            VStack(alignment: .leading, spacing: 7) {
                Toggle(isOn: $state.transparentBarEnabled) {
                    Label(t.transparentBarTitle, systemImage: "menubar.rectangle")
                        .font(.system(size: 12, weight: .semibold))
                }
                .toggleStyle(.switch)
                .controlSize(.small)

                if state.transparentBarEnabled {
                    HStack(spacing: 8) {
                        Text(t.tintLabel)
                            .font(.system(size: 11, weight: .medium))
                            .foregroundColor(.secondary)
                        Slider(value: $state.barTintOpacity, in: 0.0...0.40)
                            .controlSize(.mini)
                        Text("\(Int(round(state.barTintOpacity * 100)))%")
                            .font(.system(size: 10, weight: .semibold, design: .monospaced))
                            .foregroundColor(.secondary)
                            .frame(width: 28, alignment: .trailing)
                    }
                }
            }
            .padding(9)
            .background(Color.primary.opacity(isDark ? 0.06 : 0.045), in: RoundedRectangle(cornerRadius: 11, style: .continuous))

            // 3. Footer
            HStack(spacing: 8) {
                Toggle(isOn: Binding(
                    get: { state.launchAtLogin },
                    set: { state.setLaunchAtLogin($0) }
                )) {
                    Text(t.launchAtLogin)
                        .font(.system(size: 11, weight: .medium))
                        .foregroundColor(.secondary)
                }
                .toggleStyle(.checkbox)
                .controlSize(.small)

                Spacer()

                Button {
                    state.refreshAXStatus()
                    state.scanMenuBarApps()
                    state.transparentBar.forceRefresh()
                } label: {
                    Image(systemName: "arrow.clockwise")
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundColor(.secondary)
                        .padding(5)
                        .background(Color.primary.opacity(0.07), in: RoundedRectangle(cornerRadius: 6))
                }
                .buttonStyle(.plain)
                .help(t.refreshBarBtn)

                Button {
                    NSApp.terminate(nil)
                } label: {
                    Text(t.quitBtn)
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundColor(.red.opacity(0.85))
                        .padding(.horizontal, 8)
                        .padding(.vertical, 4)
                        .background(Color.red.opacity(0.11), in: RoundedRectangle(cornerRadius: 6))
                }
                .buttonStyle(.plain)
            }
        }
        .padding(12)
        .frame(width: 292)
    }
}

final class VeilAppDelegate: NSObject, NSApplicationDelegate {
    let state = VeilState()
    private var popover: NSPopover?
    private var clickOutsideMonitor: Any?

    func applicationDidFinishLaunching(_ notification: Notification) {
        NSApp.setActivationPolicy(.accessory)

        let pop = NSPopover()
        pop.behavior = .transient
        pop.animates = true
        pop.contentViewController = NSHostingController(rootView: VeilPopoverView(state: state))
        self.popover = pop

        state.onTogglePopover = { [weak self] button in
            self?.togglePopover(relativeTo: button)
        }
        state.setup()
    }

    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        state.refreshAXStatus()
        state.scanMenuBarApps()
        state.transparentBar.forceRefresh()
        return false
    }

    private func togglePopover(relativeTo button: NSStatusBarButton) {
        guard let pop = popover else { return }
        if pop.isShown {
            closePopover()
        } else {
            NSApp.activate(ignoringOtherApps: true)
            pop.show(relativeTo: button.bounds, of: button, preferredEdge: .minY)
            clickOutsideMonitor = NSEvent.addGlobalMonitorForEvents(matching: [.leftMouseDown, .rightMouseDown]) { [weak self] _ in
                self?.closePopover()
            }
        }
    }

    private func closePopover() {
        popover?.performClose(nil)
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
