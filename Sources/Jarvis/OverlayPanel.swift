import AppKit
import SwiftUI

/// The floating "listening" pill near the bottom of the screen. It never takes focus,
/// so your keystrokes keep going to the app you're dictating into.
final class OverlayPanel: NSPanel {
    init(controller: DictationController) {
        super.init(
            contentRect: NSRect(x: 0, y: 0, width: 460, height: 64),
            styleMask: [.nonactivatingPanel, .borderless],
            backing: .buffered,
            defer: true
        )
        isFloatingPanel = true
        level = .statusBar
        backgroundColor = .clear
        isOpaque = false
        hasShadow = true
        ignoresMouseEvents = true
        hidesOnDeactivate = false
        collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary]
        contentView = NSHostingView(rootView: OverlayView(controller: controller))
    }

    override var canBecomeKey: Bool { false }
    override var canBecomeMain: Bool { false }

    func showAtBottomCenter() {
        let screen = NSScreen.screens.first { $0.frame.contains(NSEvent.mouseLocation) } ?? NSScreen.main
        guard let vf = screen?.visibleFrame else { return }
        setFrameOrigin(NSPoint(x: vf.midX - frame.width / 2, y: vf.minY + 48))
        orderFrontRegardless()
    }
}

private struct OverlayView: View {
    @ObservedObject var controller: DictationController

    var body: some View {
        HStack(spacing: 12) {
            LevelBars(level: controller.level, active: controller.state == .listening)
                .frame(width: 34, height: 22)
            Text(caption)
                .font(.system(size: 14, weight: .medium))
                .foregroundStyle(.white)
                .lineLimit(1)
                .truncationMode(.head)
                .frame(maxWidth: .infinity, alignment: .leading)
        }
        .padding(.horizontal, 16)
        .frame(width: 460, height: 48)
        .background(Capsule().fill(Color.black.opacity(0.82)))
        .overlay(Capsule().strokeBorder(Color.white.opacity(0.12)))
        .padding(8)
    }

    private var caption: String {
        let t = controller.transcript.text
        if !t.isEmpty { return t }
        switch controller.state {
        case .starting: return "Starting…"
        case .finishing: return "Finishing…"
        default: return "Listening…"
        }
    }
}

private struct LevelBars: View {
    var level: Float
    var active: Bool
    private let weights: [Float] = [0.55, 0.85, 1.0, 0.75, 0.5]

    var body: some View {
        HStack(alignment: .center, spacing: 3) {
            ForEach(weights.indices, id: \.self) { i in
                Capsule()
                    .fill(active ? Color.red : Color.gray)
                    .frame(width: 4, height: max(4, CGFloat(level * weights[i]) * 22))
            }
        }
        .animation(.easeOut(duration: 0.08), value: level)
    }
}
