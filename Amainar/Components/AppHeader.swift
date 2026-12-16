import AppKit
import AVFoundation
import SwiftUI

/// Amainar's icon beside a large title and what goes under it: the onboarding window and Settings › About.
struct AppHeader<Detail: View>: View {
    private static var iconSize: CGFloat { 96 }
    let title: String
    @ViewBuilder var detail: Detail

    var body: some View {
        HStack(spacing: 20) {
            AnimatedIcon()
                .frame(width: Self.iconSize, height: Self.iconSize)
                // The icon's rounded shape sits 100/1024 inside its canvas: lay out the shape, not the canvas, so it
                // lines up with the content and the spacing is measured from its edge.
                .padding(.horizontal, -Self.iconSize * 100 / 1024)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .font(.largeTitle.bold())
                    .accessibilityAddTraits(.isHeader)
                detail
            }
            Spacer(minLength: 0)
        }
    }
}

/// The app icon as a looping video, already rounded and shadowed like the icon itself. It plays only while it's
/// on screen, and holds one frame with Reduce Motion.
private struct AnimatedIcon: NSViewRepresentable {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    func makeNSView(context: Context) -> IconPlayerView { IconPlayerView() }

    func updateNSView(_ view: IconPlayerView, context: Context) { view.reduceMotion = reduceMotion }
}

private final class IconPlayerView: NSView {
    /// Frame 228 of the 240 (24 fps): the pose shown with Reduce Motion.
    private static let stillFrame = CMTime(value: 227, timescale: 24)
    private let player = AVQueuePlayer()
    private var looper: AVPlayerLooper?

    var reduceMotion = false {
        didSet { if reduceMotion != oldValue { update() } }
    }

    init() {
        super.init(frame: .zero)
        player.isMuted = true
        player.preventsDisplaySleepDuringVideoPlayback = false
        if let url = Bundle.main.url(forResource: "IconAnimation", withExtension: "mov") {
            looper = AVPlayerLooper(player: player, templateItem: AVPlayerItem(url: url))
        }
        let layer = AVPlayerLayer(player: player)
        layer.videoGravity = .resizeAspect
        self.layer = layer
        wantsLayer = true
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    override func viewWillMove(toWindow newWindow: NSWindow?) {
        NotificationCenter.default.removeObserver(self, name: NSWindow.didChangeOcclusionStateNotification, object: window)
    }

    override func viewDidMoveToWindow() {
        guard let window else { return update() }
        NotificationCenter.default.addObserver(
            self, selector: #selector(update), name: NSWindow.didChangeOcclusionStateNotification, object: window
        )
        update()
    }

    override func viewDidHide() { update() }
    override func viewDidUnhide() { update() }

    /// Settings keeps its panes and window when hidden or closed: pause there rather than decode for nobody.
    @objc private func update() {
        if reduceMotion {
            player.pause()
            player.seek(to: Self.stillFrame, toleranceBefore: .zero, toleranceAfter: .zero)
        } else if window?.occlusionState.contains(.visible) == true, !isHiddenOrHasHiddenAncestor {
            player.play()
        } else {
            player.pause()
        }
    }
}
