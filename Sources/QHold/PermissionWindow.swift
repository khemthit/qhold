import SwiftUI

/// Explains why QHold needs its permission and how to give it.
@MainActor
final class PermissionWindow {
    private let panel = NSPanel(
        contentRect: .zero, styleMask: [.titled, .closable, .nonactivatingPanel], backing: .buffered, defer: true)

    init() {
        panel.title = "QHold"
        // The steps are followed in System Settings, so they stay in view above it, whichever space it opens on.
        panel.level = .floating
        panel.collectionBehavior = [.canJoinAllSpaces, .canJoinAllApplications, .fullScreenAuxiliary]
        // A click or a drag leaves the keyboard in System Settings. QHold could otherwise keep it after closing.
        panel.becomesKeyOnlyIfNeeded = true
        panel.hidesOnDeactivate = false
        panel.isReleasedWhenClosed = false
    }

    /// Away from the switches in the window of System Settings: they are on the right, in Arabic and Hebrew on the left.
    static func topLeft(width: CGFloat, in area: NSRect, language: String? = Locale.preferredLanguages.first) -> NSPoint {
        let isMirrored = ["ar", "he"].contains(language?.prefix(2))
        return NSPoint(x: isMirrored ? area.maxX - width - 24 : area.minX + 24, y: area.maxY - 24)
    }

    /// `isLimited`: QHold was allowed to control chosen apps only.
    func show(isLimited: Bool) {
        let guide = AccessGuide(version: ProcessInfo.processInfo.operatingSystemVersion, isLimited: isLimited)
        let content = NSHostingView(rootView: PermissionView(guide: guide, openSettings: Access.request))
        panel.contentView = content
        panel.setContentSize(content.fittingSize)
        if !panel.isVisible, let area = NSScreen.main?.visibleFrame {
            panel.setFrameTopLeftPoint(Self.topLeft(width: panel.frame.width, in: area))
        }
        // Without taking the keyboard from the app in front.
        panel.orderFrontRegardless()
    }

    /// Takes the keyboard, which a panel can do without making QHold the active app.
    func focus() {
        if panel.isVisible { panel.makeKey() }
    }

    func close() {
        panel.close()
    }
}

struct PermissionView: View {
    let guide: AccessGuide
    let openSettings: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            Text(guide.isLimited ? "QHold needs access to all apps" : "QHold needs your permission")
                .font(.title2.bold())
            Text(reason)
            Grid(alignment: .leadingFirstTextBaseline, horizontalSpacing: 8, verticalSpacing: 8) {
                ForEach(Array(guide.steps.enumerated()), id: \.offset) { index, step in
                    GridRow {
                        Text("\(index + 1).").monospacedDigit().foregroundStyle(.secondary)
                        Text(step)
                    }
                }
            }
            Text("QHold then starts by itself within a few seconds. If it does not, quit it from the menu bar and open it again.")
                .foregroundStyle(.secondary)
            Button("Open System Settings", action: openSettings)
                .keyboardShortcut(.defaultAction)
                .controlSize(.large)
                .frame(maxWidth: .infinity, alignment: .trailing)
        }
        .fixedSize(horizontal: false, vertical: true)
        .padding(24)
        .frame(width: 440)
    }

    private var reason: String {
        guide.isLimited
            ? "QHold was allowed to control chosen apps only. macOS then sends it no key presses, so ⌘Q still quits at once."
            : "To hold back ⌘Q, QHold has to see key presses before other apps do, and macOS asks you to allow that. "
                + "QHold acts on ⌘Q alone. It never stores, logs or sends what you type."
    }
}
