#if os(iOS)
import SwiftUI
import UIKit

/// The now-playing artwork card that can skip tracks with a horizontal swipe:
/// left for the next song, right for the previous one. A tap still opens the
/// album. The card follows the finger, flies out on a committed swipe and the
/// new song's card slides in from the other side.
///
/// The gestures are UIKit recognizers rather than a SwiftUI `DragGesture`:
/// the pan only begins when the drag is mostly horizontal, so a vertical drag
/// started on the cover still reaches the sheet's own swipe-to-dismiss.
// CUSTOM: coda02-port — allow the full player surface to own directional swipes without disabling artwork taps.
struct NowPlayingArtworkSwipe<Content: View>: View {
    let cardWidth: CGFloat
    let canGoPrevious: Bool
    var allowsTrackSwipes = true
    let onOpen: (() -> Void)?
    let onPrevious: () -> Void
    let onNext: () -> Void
    @ViewBuilder let content: () -> Content

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var offset: CGFloat = 0
    @State private var isSettling = false

    var body: some View {
        content()
            .overlay {
                ArtworkSwipeGestureSurface(
                    isEnabled: !isSettling,
                    allowsSwipe: allowsTrackSwipes,
                    onTap: onOpen,
                    onChanged: dragChanged,
                    onEnded: dragEnded
                )
                .accessibilityHidden(true)
            }
            .scaleEffect(1 - min(0.06, abs(offset) / max(cardWidth, 1) * 0.08))
            .opacity(Double(max(0, 1 - abs(offset) / max(cardWidth * 1.15, 1))))
            .offset(x: offset)
            .accessibilityElement(children: .ignore)
            .accessibilityAddTraits(onOpen == nil ? [] : .isButton)
            .accessibilityAction { onOpen?() }
            .accessibilityAction(named: Text("下一首")) { onNext() }
            .accessibilityAction(named: Text("上一首")) { if canGoPrevious { onPrevious() } }
    }

    private var travel: CGFloat { cardWidth + 80 }

    private func dragChanged(_ dx: CGFloat) {
        guard !isSettling else { return }
        // No previous song: resist like a scroll view at its edge.
        offset = dx > 0 && !canGoPrevious ? dx * 0.3 : dx
    }

    private func dragEnded(_ dx: CGFloat, _ vx: CGFloat) {
        guard !isSettling else { return }
        let projected = dx + vx * 0.2
        let threshold = min(110, cardWidth * 0.3)
        let commits = dx != 0
            && (abs(dx) > threshold || (abs(projected) > cardWidth * 0.55 && (vx < 0) == (dx < 0)))
        let direction: CGFloat = dx < 0 ? -1 : 1
        guard commits, direction < 0 || canGoPrevious else {
            withAnimation(.spring(response: 0.38, dampingFraction: 0.78)) { offset = 0 }
            return
        }
        let action = direction < 0 ? onNext : onPrevious
        UIImpactFeedbackGenerator(style: .light).impactOccurred()
        isSettling = true
        if reduceMotion {
            action()
            withAnimation(.easeOut(duration: 0.2)) { offset = 0 }
            isSettling = false
            return
        }
        let outDuration = 0.18
        withAnimation(.easeIn(duration: outDuration)) { offset = direction * travel }
        DispatchQueue.main.asyncAfter(deadline: .now() + outDuration) {
            action()
            var jump = Transaction()
            jump.disablesAnimations = true
            withTransaction(jump) { offset = -direction * travel }
            DispatchQueue.main.async {
                withAnimation(.spring(response: 0.46, dampingFraction: 0.86)) { offset = 0 }
                isSettling = false
            }
        }
    }
}

/// Tap and horizontal pan recognizers over the artwork card.
private struct ArtworkSwipeGestureSurface: UIViewRepresentable {
    var isEnabled: Bool
    var allowsSwipe: Bool
    var onTap: (() -> Void)?
    var onChanged: (CGFloat) -> Void
    var onEnded: (CGFloat, CGFloat) -> Void

    func makeCoordinator() -> Coordinator { Coordinator(parent: self) }

    func makeUIView(context: Context) -> UIView {
        let view = UIView()
        view.backgroundColor = .clear
        view.isAccessibilityElement = false
        view.accessibilityElementsHidden = true
        let pan = UIPanGestureRecognizer(target: context.coordinator,
                                         action: #selector(Coordinator.handlePan(_:)))
        pan.delegate = context.coordinator
        let tap = UITapGestureRecognizer(target: context.coordinator,
                                         action: #selector(Coordinator.handleTap(_:)))
        tap.require(toFail: pan)
        view.addGestureRecognizer(pan)
        view.addGestureRecognizer(tap)
        return view
    }

    func updateUIView(_ view: UIView, context: Context) {
        context.coordinator.parent = self
    }

    final class Coordinator: NSObject, UIGestureRecognizerDelegate {
        var parent: ArtworkSwipeGestureSurface

        init(parent: ArtworkSwipeGestureSurface) { self.parent = parent }

        @objc func handleTap(_ gesture: UITapGestureRecognizer) {
            guard gesture.state == .ended, parent.isEnabled else { return }
            parent.onTap?()
        }

        @objc func handlePan(_ gesture: UIPanGestureRecognizer) {
            // Window coordinates: the card itself moves with the finger.
            let dx = gesture.translation(in: nil).x
            switch gesture.state {
            case .changed:
                parent.onChanged(dx)
            case .ended:
                parent.onEnded(dx, gesture.velocity(in: nil).x)
            case .cancelled, .failed:
                parent.onEnded(0, 0)
            default:
                break
            }
        }

        func gestureRecognizerShouldBegin(_ gesture: UIGestureRecognizer) -> Bool {
            guard let pan = gesture as? UIPanGestureRecognizer else { return true }
            guard parent.isEnabled, parent.allowsSwipe else { return false }
            let velocity = pan.velocity(in: nil)
            return abs(velocity.x) > abs(velocity.y) * 1.2
        }
    }
}

// CUSTOM: coda02-port — artwork taps remain active when full-screen player gestures handle directional swipes.
struct NowPlayingArtworkGesture<Content: View>: View {
    let cardWidth: CGFloat
    let allowsTrackSwipes: Bool
    var allowsDirectionalSwipes = true
    let canGoPrevious: Bool
    @Binding var artworkOffset: CGSize
    let onOpen: () -> Void
    let onSwipeUp: () -> Void
    let onDismiss: () -> Void
    let onPrevious: () -> Void
    let onNext: () -> Void
    @ViewBuilder let content: () -> Content

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var isSettling = false

    var body: some View {
        content()
            .overlay {
                ArtworkDirectionalGestureSurface(
                    isEnabled: !isSettling,
                    allowsTrackSwipes: allowsTrackSwipes,
                    allowsDirectionalSwipes: allowsDirectionalSwipes,
                    onTap: onOpen,
                    onSwipeUp: onSwipeUp,
                    onChanged: dragChanged,
                    onEnded: dragEnded
                )
                .accessibilityHidden(true)
            }
            .scaleEffect(1 - min(0.06, abs(artworkOffset.width) / max(cardWidth, 1) * 0.08))
            .opacity(Double(max(0, 1 - abs(artworkOffset.width) / max(cardWidth * 1.15, 1))))
            .offset(artworkOffset)
            .accessibilityElement(children: .ignore)
            .accessibilityAddTraits(.isButton)
            .accessibilityAction { onOpen() }
            .accessibilityAction(named: Text("显示歌词")) { onSwipeUp() }
            .accessibilityAction(named: Text("下一首")) {
                if allowsTrackSwipes { onNext() }
            }
            .accessibilityAction(named: Text("上一首")) {
                if allowsTrackSwipes && canGoPrevious { onPrevious() }
            }
    }

    private var travel: CGFloat { cardWidth + 80 }

    private func dragChanged(_ dx: CGFloat, _ dy: CGFloat) {
        guard !isSettling else { return }
        if abs(dx) > abs(dy), allowsTrackSwipes {
            artworkOffset = CGSize(width: dx > 0 && !canGoPrevious ? dx * 0.3 : dx, height: 0)
        } else {
            artworkOffset = CGSize(width: 0, height: dy < 0 ? dy * 0.35 : dy * 0.55)
        }
    }

    private func dragEnded(_ dx: CGFloat, _ dy: CGFloat, _ velocityX: CGFloat, _ velocityY: CGFloat) {
        guard !isSettling else { return }
        if abs(dx) > abs(dy), allowsTrackSwipes {
            finishTrackSwipe(dx: dx, velocity: velocityX)
            return
        }

        if dy < 0 {
            let predictedTranslation = dy + velocityY * 0.25
            guard NowPlayingPresentationMetrics.shouldOpenLyrics(
                translation: dy,
                predictedTranslation: predictedTranslation
            ) else {
                withAnimation(reduceMotion ? nil : .spring(response: 0.38, dampingFraction: 0.86)) {
                    artworkOffset = .zero
                }
                return
            }

            UIImpactFeedbackGenerator(style: .light).impactOccurred()
            onSwipeUp()
            withAnimation(reduceMotion ? nil : .spring(response: 0.38, dampingFraction: 0.86)) {
                artworkOffset = .zero
            }
            return
        }

        let predictedTranslation = dy + velocityY * 0.25
        guard NowPlayingPresentationMetrics.shouldDismiss(
            translation: dy,
            predictedTranslation: predictedTranslation
        ) else {
            withAnimation(reduceMotion ? nil : .spring(response: 0.38, dampingFraction: 0.86)) {
                artworkOffset = .zero
            }
            return
        }

        isSettling = true
        UIImpactFeedbackGenerator(style: .light).impactOccurred()
        onDismiss()
    }

    private func finishTrackSwipe(dx: CGFloat, velocity: CGFloat) {
        let projected = dx + velocity * 0.2
        let threshold = min(110, cardWidth * 0.3)
        let commits = dx != 0
            && (abs(dx) > threshold
                || (abs(projected) > cardWidth * 0.55 && (velocity < 0) == (dx < 0)))
        let direction: CGFloat = dx < 0 ? -1 : 1
        guard commits, direction < 0 || canGoPrevious else {
            withAnimation(.spring(response: 0.38, dampingFraction: 0.78)) { artworkOffset = .zero }
            return
        }

        let action = direction < 0 ? onNext : onPrevious
        UIImpactFeedbackGenerator(style: .light).impactOccurred()
        isSettling = true
        if reduceMotion {
            action()
            withAnimation(.easeOut(duration: 0.2)) { artworkOffset = .zero }
            isSettling = false
            return
        }

        let outDuration = 0.18
        withAnimation(.easeIn(duration: outDuration)) {
            artworkOffset = CGSize(width: direction * travel, height: 0)
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + outDuration) {
            action()
            var jump = Transaction()
            jump.disablesAnimations = true
            withTransaction(jump) { artworkOffset = CGSize(width: -direction * travel, height: 0) }
            DispatchQueue.main.async {
                withAnimation(.spring(response: 0.46, dampingFraction: 0.86)) { artworkOffset = .zero }
                isSettling = false
            }
        }
    }
}

private struct ArtworkDirectionalGestureSurface: UIViewRepresentable {
    var isEnabled: Bool
    var allowsTrackSwipes: Bool
    var allowsDirectionalSwipes: Bool
    var onTap: () -> Void
    var onSwipeUp: () -> Void
    var onChanged: (CGFloat, CGFloat) -> Void
    var onEnded: (CGFloat, CGFloat, CGFloat, CGFloat) -> Void

    func makeCoordinator() -> Coordinator { Coordinator(parent: self) }

    func makeUIView(context: Context) -> UIView {
        let view = UIView()
        view.backgroundColor = .clear
        view.isAccessibilityElement = false
        view.accessibilityElementsHidden = true

        let pan = UIPanGestureRecognizer(target: context.coordinator, action: #selector(Coordinator.handlePan(_:)))
        pan.delegate = context.coordinator
        let tap = UITapGestureRecognizer(target: context.coordinator, action: #selector(Coordinator.handleTap(_:)))
        tap.require(toFail: pan)
        view.addGestureRecognizer(pan)
        view.addGestureRecognizer(tap)
        return view
    }

    func updateUIView(_ view: UIView, context: Context) {
        context.coordinator.parent = self
    }

    final class Coordinator: NSObject, UIGestureRecognizerDelegate {
        var parent: ArtworkDirectionalGestureSurface

        init(parent: ArtworkDirectionalGestureSurface) { self.parent = parent }

        @objc func handleTap(_ gesture: UITapGestureRecognizer) {
            guard gesture.state == .ended, parent.isEnabled else { return }
            parent.onTap()
        }

        @objc func handlePan(_ gesture: UIPanGestureRecognizer) {
            let translation = gesture.translation(in: nil)
            let velocity = gesture.velocity(in: nil)
            switch gesture.state {
            case .changed:
                parent.onChanged(translation.x, translation.y)
            case .ended:
                parent.onEnded(translation.x, translation.y, velocity.x, velocity.y)
            case .cancelled, .failed:
                parent.onEnded(0, 0, 0, 0)
            default:
                break
            }
        }

        func gestureRecognizerShouldBegin(_ gesture: UIGestureRecognizer) -> Bool {
            guard let pan = gesture as? UIPanGestureRecognizer,
                  parent.isEnabled, parent.allowsDirectionalSwipes else { return false }
            let velocity = pan.velocity(in: nil)
            let isHorizontalSwipe = parent.allowsTrackSwipes
                && abs(velocity.x) > abs(velocity.y) * 1.2
            let isDownwardSwipe = velocity.y > 0 && velocity.y > abs(velocity.x) * 1.2
            let isUpwardSwipe = parent.allowsTrackSwipes
                && velocity.y < 0 && abs(velocity.y) > abs(velocity.x) * 1.2
            return isHorizontalSwipe || isDownwardSwipe || isUpwardSwipe
        }
    }
}
#endif
