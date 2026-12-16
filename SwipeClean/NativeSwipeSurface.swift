import SwiftUI
import UIKit
import UIKit.UIGestureRecognizerSubclass

// Observe the same single touch as UIKit. Never synthesize a pan or commit
// from a tap. The window stays fixed while the hosted card rotates.
@MainActor
private final class CardPan: UIPanGestureRecognizer {
    private weak var finger: UITouch?
    private weak var surface: UIWindow?
    private var origin = CGPoint.zero
    private var startTime: TimeInterval = 0
    private(set) var duration: CGFloat = 0
    private(set) var delta: CGPoint?
    private(set) var peak: CGFloat = 0

    override func touchesBegan(_ touches: Set<UITouch>, with event: UIEvent) {
        if state == .possible, finger == nil, touches.count == 1,
           let touch = touches.first, let window = view?.window {
            finger = touch
            surface = window
            origin = touch.location(in: window)
            startTime = touch.timestamp
        } else {
            surface = nil
            delta = nil
        }
        super.touchesBegan(touches, with: event)
    }
    private func sample(_ touches: Set<UITouch>) {
        guard let finger, touches.contains(finger), let surface, surface === view?.window else { return }
        let point = finger.location(in: surface)
        let x = point.x - origin.x
        if abs(x) > abs(peak) { peak = x }
        delta = CGPoint(x: x, y: point.y - origin.y)
        duration = CGFloat(finger.timestamp - startTime)
    }
    override func touchesMoved(_ touches: Set<UITouch>, with event: UIEvent) {
        sample(touches)
        super.touchesMoved(touches, with: event)
    }
    override func touchesEnded(_ touches: Set<UITouch>, with event: UIEvent) {
        sample(touches)
        super.touchesEnded(touches, with: event)
    }
    override func reset() {
        super.reset()
        finger = nil
        surface = nil
        delta = nil
        duration = 0
        peak = 0
    }
    func stroke(in container: UIView) -> CGPoint {
        let pan = translation(in: container)
        guard let delta, abs(delta.x) >= 1.4 * abs(delta.y),
              abs(pan.y) < 18 || abs(pan.x) >= abs(pan.y),
              abs(pan.x) < 5 || delta.x * pan.x >= 0 else { return pan }
        return delta
    }
}

enum SwipeMotionAction: Hashable, CaseIterable {
    case keep, delete, favorite, unfavorite
    var horizontal: Bool { self == .keep || self == .delete }
    var symbol: String {
        switch self { case .keep: "checkmark"; case .delete: "xmark"; case .favorite: "heart.fill"; case .unfavorite: "heart.slash" }
    }
    var color: UIColor {
        switch self {
        case .keep: UIColor(red: 72/255.0, green: 86/255.0, blue: 217/255.0, alpha: 1)
        case .delete: .systemRed
        case .favorite: .systemPink
        case .unfavorite: .systemGray
        }
    }
}

// Aggregate callback cadence during gestures only; no image identifiers or recording.
@MainActor
final class SwipeFrameMetrics {
    static let shared = SwipeFrameMetrics()
    private var samples = 0
    private var late = 0
    private var maxGap: Double = 0
    private(set) var panBegins = 0
    private(set) var transitionBlocked = 0
    private(set) var permissionBlocked = 0
    private(set) var shortGestures = 0
    private(set) var cancelledGestures = 0
    private(set) var horizontalCommits = 0
    private(set) var controllerCreations = 0
    func began() { panBegins += 1 }
    func blockedTransition() { transitionBlocked += 1 }
    func blockedPermission() { permissionBlocked += 1 }
    var rawTiny = 0, rawLonger = 0, fullStrokeAccepted = 0
    var tiny = 0, medium = 0, long = 0, vertical = 0, recovered = 0
    var snapshotMax = 0, commitMax = 0, promotionMax = 0
    func tooShort(horizontal: Bool, distance: CGFloat) {
        shortGestures += 1
        if !horizontal { vertical += 1 }
        else if distance < 18 { tiny += 1 }
        else if distance < 40 { medium += 1 }
        else { long += 1 }
    }
    func cancelled() { cancelledGestures += 1 }
    func committed() { horizontalCommits += 1 }
    func created() { controllerCreations += 1 }
    func record(gap: Double, expected: Double) {
        guard gap > 0, expected > 0 else { return }
        samples += 1
        if gap > expected * 1.5 { late += 1 }
        maxGap = max(maxGap, gap)
    }
    var report: String {
        "Motion callback samples: \(samples), late: \(late), max gap: \(Int(maxGap * 1000)) ms\nPans: \(panBegins), committed: \(horizontalCommits), short: \(shortGestures), cancelled: \(cancelledGestures)\nBlocked by transition: \(transitionBlocked), permission: \(permissionBlocked), controllers created: \(controllerCreations)\nShort X (<18/18-39/40+ pt): \(tiny)/\(medium)/\(long), vertical: \(vertical), extra flicks: \(recovered)\nMax ms snapshot/commit/await promotion: \(snapshotMax)/\(commitMax)/\(promotionMax)\nPan X <18 / raw X >=18 among those / accepted via raw: \(rawTiny)/\(rawLonger)/\(fullStrokeAccepted)"
    }
}

@MainActor
final class SwipeMotionDriver: ObservableObject {
    fileprivate var request: ((SwipeMotionAction) -> Void)?
    fileprivate var cancelRequest: (() -> Void)?
    func perform(_ action: SwipeMotionAction) { request?(action) }
    func cancel() { cancelRequest?() }
}

/// Native gesture transforms never mutate SwiftUI state on every pan sample.
/// The card's content is hosted once; UIKit/Core Animation animates its layer.
struct NativeSwipeSurface<Content: View>: UIViewControllerRepresentable {
    let driver: SwipeMotionDriver
    let reverse: Bool
    let threshold: Double
    let reduceMotion: Bool
    let renderKey: String
    let assetID: String
    let allowed: (SwipeMotionAction) -> Bool
    let commit: (SwipeMotionAction) -> Bool
    let doubleTap: () -> Void
    @ViewBuilder let content: () -> Content

    func makeUIViewController(context: Context) -> NativeSwipeController<Content> {
        let controller = NativeSwipeController(content: content())
        configure(controller)
        controller.renderKey = renderKey
        controller.assetID = assetID
        return controller
    }
    func updateUIViewController(_ controller: NativeSwipeController<Content>, context: Context) {
        configure(controller)
        if controller.assetID != assetID {
            controller.assetID = assetID
            controller.renderKey = renderKey
            controller.promote(content())
        } else if controller.renderKey != renderKey {
            controller.renderKey = renderKey
            controller.updateContent(content())
        }
    }
    private func configure(_ controller: NativeSwipeController<Content>) {
        controller.reverse = reverse
        controller.threshold = CGFloat(threshold)
        controller.reduceMotion = reduceMotion
        controller.allowed = allowed
        controller.commit = commit
        controller.doubleTap = doubleTap
        driver.request = { [weak controller] action in controller?.perform(action) }
        driver.cancelRequest = { [weak controller] in controller?.cancelMotion() }
    }
    static func dismantleUIViewController(_ controller: NativeSwipeController<Content>, coordinator: ()) {
        controller.tearDown()
    }
}

@MainActor
final class NativeSwipeController<Content: View>: UIViewController, UIGestureRecognizerDelegate {
    private let host: UIHostingController<AnyView>
    private let moving = UIView()
    private let feedback = UIImageView()
    private let haptic = UIImpactFeedbackGenerator(style: .medium)
    private var animator: UIViewPropertyAnimator?
    private var displayLink: CADisplayLink?
    private var lastFrameTime: CFTimeInterval?
    private var exiting = false
    private var panning = false
    private var translation = CGPoint.zero
    private var touchStart: TimeInterval = 0
    private var peakX: CGFloat = 0
    private var awaitingPromotion: TimeInterval?
    private var panOrigin = CGPoint.zero
    private var panPermissions = Set<SwipeMotionAction>()
    private var feedbackAction: SwipeMotionAction?
    private var feedbackAllowed = false
    private var generation = 0
    private var pendingContent: Content?
    var renderKey = ""
    var assetID = ""
    private weak var swipePan: UIPanGestureRecognizer?
    var reverse = false
    var threshold: CGFloat = 90
    var reduceMotion = false
    var allowed: (SwipeMotionAction) -> Bool = { _ in false }
    var commit: (SwipeMotionAction) -> Bool = { _ in false }
    var doubleTap: () -> Void = {}

    init(content: Content) { host = UIHostingController(rootView: AnyView(content)); super.init(nibName: nil, bundle: nil) }
    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    override func viewDidLoad() {
        super.viewDidLoad()
        SwipeFrameMetrics.shared.created()
        view.backgroundColor = .clear
        view.clipsToBounds = true
        moving.backgroundColor = .clear
        moving.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(moving)
        NSLayoutConstraint.activate([
            moving.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            moving.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            moving.topAnchor.constraint(equalTo: view.topAnchor),
            moving.bottomAnchor.constraint(equalTo: view.bottomAnchor)
        ])
        addChild(host)
        host.view.backgroundColor = .clear
        host.view.translatesAutoresizingMaskIntoConstraints = false
        moving.addSubview(host.view)
        NSLayoutConstraint.activate([
            host.view.leadingAnchor.constraint(equalTo: moving.leadingAnchor),
            host.view.trailingAnchor.constraint(equalTo: moving.trailingAnchor),
            host.view.topAnchor.constraint(equalTo: moving.topAnchor),
            host.view.bottomAnchor.constraint(equalTo: moving.bottomAnchor)
        ])
        host.didMove(toParent: self)
        moving.layer.cornerRadius = 26
        moving.layer.cornerCurve = .continuous
        feedback.translatesAutoresizingMaskIntoConstraints = false
        feedback.contentMode = .scaleAspectFit
        feedback.isUserInteractionEnabled = false
        feedback.isAccessibilityElement = false
        feedback.alpha = 0
        moving.addSubview(feedback)
        NSLayoutConstraint.activate([
            feedback.centerXAnchor.constraint(equalTo: moving.centerXAnchor),
            feedback.centerYAnchor.constraint(equalTo: moving.centerYAnchor),
            feedback.widthAnchor.constraint(equalToConstant: 76),
            feedback.heightAnchor.constraint(equalToConstant: 76)
        ])
        let pan = CardPan(target: self, action: #selector(drag(_:)))
        pan.maximumNumberOfTouches = 1
        pan.cancelsTouchesInView = true
        pan.delaysTouchesBegan = false
        pan.delaysTouchesEnded = false
        swipePan = pan
        pan.delegate = self
        view.addGestureRecognizer(pan)
        let tap = UITapGestureRecognizer(target: self, action: #selector(tapped(_:)))
        tap.numberOfTapsRequired = 2
        tap.delegate = self
        tap.cancelsTouchesInView = false
        view.addGestureRecognizer(tap)
        tap.require(toFail: pan)
        haptic.prepare()
    }
    func updateContent(_ content: Content) {
        // Keep a drag's render tree stable, then apply the latest metadata.
        if panning || exiting { pendingContent = content }
        else { host.rootView = AnyView(content) }
    }
    private func applyPendingContent() {
        if let content = pendingContent { pendingContent = nil; host.rootView = AnyView(content) }
    }
    /// Keep the same gesture recognizer/controller across every promoted asset.
    func promote(_ content: Content) {
        if let start = awaitingPromotion {
            let metrics = SwipeFrameMetrics.shared
            metrics.promotionMax = max(metrics.promotionMax, Int((CACurrentMediaTime() - start) * 1000))
        }
        cancelMotion()
        UIView.performWithoutAnimation {
            host.rootView = AnyView(content)
            moving.transform = .identity
            view.setNeedsLayout()
        }
    }
    func gestureRecognizerShouldBegin(_ gestureRecognizer: UIGestureRecognizer) -> Bool {
        if exiting {
            if gestureRecognizer === swipePan { SwipeFrameMetrics.shared.blockedTransition() }
            return false
        }
        return true
    }
    func gestureRecognizer(_ gestureRecognizer: UIGestureRecognizer, shouldReceive touch: UITouch) -> Bool {
        // A drag may start on a play button or media action. UIKit cancels
        // the button's touch only after the pan actually recognizes.
        if gestureRecognizer === swipePan {
            if swipePan?.state == .possible { touchStart = touch.timestamp }
            // Touch-down may precede promotion. Validate when the pan recognizes.
            return true
        }
        guard !exiting else { return false }
        var hit = touch.view
        while let node = hit {
            if node is UIControl { return false }
            if node === view { break }
            hit = node.superview
        }
        return true
    }
    func gestureRecognizer(_ gestureRecognizer: UIGestureRecognizer, shouldRecognizeSimultaneouslyWith otherGestureRecognizer: UIGestureRecognizer) -> Bool {
        // Permit the card pan to coexist with descendant tap recognizers;
        // don't compete with navigation or gestures outside this card.
        guard gestureRecognizer === swipePan,
              otherGestureRecognizer is UITapGestureRecognizer,
              otherGestureRecognizer.view !== view,
              let otherView = otherGestureRecognizer.view,
              otherView.isDescendant(of: moving) else { return false }
        return true
    }
    @objc private func tapped(_ gesture: UITapGestureRecognizer) {
        if !exiting && !panning { doubleTap() }
    }
    private func direction(_ point: CGPoint) -> SwipeMotionAction? {
        guard max(abs(point.x), abs(point.y)) > 9 else { return nil }
        if abs(point.x) >= abs(point.y) { return (point.x > 0) != reverse ? .keep : .delete }
        return point.y < 0 ? .favorite : .unfavorite
    }
    private func transform(_ point: CGPoint) -> CGAffineTransform {
        let rotation = reduceMotion ? 0 : max(-0.30, min(0.30, point.x / 900))
        return CGAffineTransform(translationX: point.x, y: point.y).rotated(by: rotation)
    }
    private func showFeedback(_ action: SwipeMotionAction?, amount: CGFloat) {
        let color = action?.color ?? .clear
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        moving.layer.borderWidth = action == nil ? 0 : 4
        moving.layer.borderColor = color.withAlphaComponent(amount).cgColor
        CATransaction.commit()
        guard let action else { feedback.alpha = 0; feedbackAction = nil; return }
        let permitted = panning ? panPermissions.contains(action) : allowed(action)
        if feedbackAction != action || feedbackAllowed != permitted {
            feedbackAction = action; feedbackAllowed = permitted
            feedback.image = UIImage(systemName: permitted ? action.symbol : "lock.fill", withConfiguration: UIImage.SymbolConfiguration(pointSize: 68, weight: .bold))
            feedback.tintColor = color
        }
        feedback.alpha = amount
        feedback.transform = CGAffineTransform(scaleX: max(0.35, amount), y: max(0.35, amount))
    }
    private func startFrameSampling() {
        guard displayLink == nil else { return }
        lastFrameTime = nil
        let link = CADisplayLink(target: self, selector: #selector(sampleFrame(_:)))
        link.add(to: .main, forMode: .common)
        displayLink = link
    }
    private func stopFrameSampling() {
        displayLink?.invalidate(); displayLink = nil; lastFrameTime = nil
    }
    @objc private func sampleFrame(_ link: CADisplayLink) {
        if let lastFrameTime {
            SwipeFrameMetrics.shared.record(gap: link.timestamp - lastFrameTime, expected: link.targetTimestamp - link.timestamp)
        }
        lastFrameTime = link.timestamp
    }
    @objc private func drag(_ gesture: CardPan) {
        guard !exiting else { return }
        switch gesture.state {
        case .began:
            peakX = gesture.stroke(in: view).x
            SwipeFrameMetrics.shared.began()
            let currentTransform = moving.layer.presentation()?.affineTransform() ?? moving.transform
            generation += 1
            animator?.stopAnimation(true); animator = nil
            moving.transform = currentTransform
            panOrigin = CGPoint(x: currentTransform.tx, y: currentTransform.ty)
            panPermissions = Set(SwipeMotionAction.allCases.filter { allowed($0) })
            panning = true
            startFrameSampling()
            haptic.prepare()
            fallthrough
        case .changed:
            let p = gesture.stroke(in: view)
            guard panning else { return }
            if abs(p.x) > abs(peakX) { peakX = p.x }
            let action = direction(p)
            if abs(p.x) >= abs(p.y) { translation = CGPoint(x: panOrigin.x + p.x, y: panOrigin.y + p.y * 0.12) }
            else if let action, panPermissions.contains(action) { translation = CGPoint(x: panOrigin.x, y: panOrigin.y + p.y * 0.45) }
            else { translation = panOrigin }
            moving.transform = transform(translation)
            let visibleAction = action.flatMap { $0.horizontal || panPermissions.contains($0) ? $0 : nil }
            showFeedback(visibleAction, amount: min(1, max(abs(p.x), abs(p.y)) / 100))
        case .ended:
            guard panning else { return }
            panning = false
            let p = gesture.stroke(in: view)
            let v = gesture.velocity(in: view)
            let horizontal = abs(p.x) >= abs(p.y)
            let distance = horizontal ? abs(p.x) : abs(p.y)
            let flick = horizontal
                ? distance >= 18 && p.x * v.x > 0 && abs(v.x) > 650 && abs(v.x) > abs(v.y)
                : distance > 24 && abs(v.y) > 650
            // Lift-off velocity may be zero. Use the whole stroke, including
            // travel before UIKit recognized the pan, and reject reversals.
            let elapsed = gesture.duration > 0 ? gesture.duration : CGFloat(ProcessInfo.processInfo.systemUptime - touchStart)
            let sustained = horizontal && distance >= max(18, threshold * 0.22)
                && distance >= abs(p.y) * 1.4 && elapsed > 0 && elapsed <= 0.20
                && distance >= elapsed * 300 && p.x * v.x >= 0
                && (abs(peakX) < 10 || (p.x * peakX > 0 && distance + 6 >= abs(peakX)))
            let smallPan = abs(gesture.translation(in: view).x) < 18 && horizontal
            if smallPan {
                SwipeFrameMetrics.shared.rawTiny += 1
                if distance >= 18 { SwipeFrameMetrics.shared.rawLonger += 1 }
            }
            let extra = sustained && !flick && distance < threshold
            if let action = direction(p), distance >= threshold || flick || sustained {
                if allowed(action) {
                    if horizontal && gesture.delta == p && distance >= 18 && distance < threshold {
                        let peak = gesture.peak
                        guard abs(peak) < 10 || (peak * p.x > 0 && distance + 6 >= abs(peak)) else {
                            SwipeFrameMetrics.shared.tooShort(horizontal: true, distance: distance)
                            springBack()
                            return
                        }
                    }
                    if smallPan && distance >= 18 {
                        SwipeFrameMetrics.shared.fullStrokeAccepted += 1
                    }
                    if extra { SwipeFrameMetrics.shared.recovered += 1 }
                    animate(action, velocity: v)
                }
                else { SwipeFrameMetrics.shared.blockedPermission(); springBack() }
            } else { SwipeFrameMetrics.shared.tooShort(horizontal: horizontal, distance: distance); springBack() }
        case .cancelled, .failed:
            SwipeFrameMetrics.shared.cancelled()
            panning = false; springBack()
        default: break
        }
    }
    func perform(_ action: SwipeMotionAction) {
        guard isViewLoaded, !exiting, !panning, allowed(action) else { return }
        animate(action, velocity: .zero)
    }
    private func animate(_ action: SwipeMotionAction, velocity: CGPoint) {
        guard !exiting, allowed(action) else { springBack(); return }
        animator?.stopAnimation(true); animator = nil
        generation += 1
        let token = generation
        exiting = true
        startFrameSampling()
        haptic.impactOccurred()
        showFeedback(action, amount: 1)
        if reduceMotion {
            complete(action, token: token)
            return
        }
        if action.horizontal {
            let sign: CGFloat = (action == .keep) != reverse ? 1 : -1
            let distance = max(view.bounds.width * 1.5, 480)
            let target = CGPoint(x: sign * distance, y: translation.y * 0.3)
            let remaining = max(1, abs(target.x - translation.x))
            let speed = max(1800, abs(velocity.x))
            let duration = max(0.12, min(0.22, remaining / speed))
            // Only the outgoing pixels animate. Promotion resets the live host
            // and its gesture state without waiting for the flight to finish.
            let start = CACurrentMediaTime()
            let flight = moving.snapshotView(afterScreenUpdates: false)
            let metrics = SwipeFrameMetrics.shared
            metrics.snapshotMax = max(metrics.snapshotMax, Int((CACurrentMediaTime() - start) * 1000))
            flight?.bounds = moving.bounds
            flight?.center = moving.center
            flight?.transform = moving.transform
            guard complete(action, token: token), let flight else { return }
            flight.isUserInteractionEnabled = false
            flight.accessibilityElementsHidden = true
            view.addSubview(flight)
            let destination = transform(target)
            UIView.animate(withDuration: Double(duration), delay: 0,
                           options: [.curveEaseOut, .allowUserInteraction]) {
                flight.transform = destination
            } completion: { _ in
                flight.removeFromSuperview()
            }
        } else {
            let next = UIViewPropertyAnimator(duration: 0.28, dampingRatio: 0.78) { [weak self] in
                self?.moving.transform = .identity
                self?.feedback.alpha = 0
            }
            animator = next
            next.addCompletion { [weak self] position in
                guard let self, self.generation == token else { return }
                if position == .end { self.complete(action, token: token) }
                else { self.springBack() }
            }
            next.startAnimation()
        }
    }
    @discardableResult
    private func complete(_ action: SwipeMotionAction, token: Int) -> Bool {
        guard token == generation, exiting else { return false }
        animator = nil
        stopFrameSampling()
        let start = CACurrentMediaTime()
        let accepted = commit(action)
        let metrics = SwipeFrameMetrics.shared
        metrics.commitMax = max(metrics.commitMax, Int((CACurrentMediaTime() - start) * 1000))
        if accepted && action.horizontal {
            // The next asset is promoted in this same controller.
            if generation == token { awaitingPromotion = CACurrentMediaTime() }
            SwipeFrameMetrics.shared.committed()
            return true
        }
        exiting = false
        if !action.horizontal {
            translation = .zero; moving.transform = .identity
            showFeedback(nil, amount: 0); applyPendingContent()
        } else { springBack() }
        return accepted
    }
    private func springBack() {
        generation += 1
        animator?.stopAnimation(true); animator = nil
        exiting = false; panning = false; translation = .zero
        showFeedback(nil, amount: 0)
        applyPendingContent()
        if reduceMotion { moving.transform = .identity; stopFrameSampling(); return }
        let token = generation
        let next = UIViewPropertyAnimator(duration: 0.27, dampingRatio: 0.82) { [weak self] in self?.moving.transform = .identity }
        animator = next
        next.addCompletion { [weak self] _ in
            guard let self, self.generation == token else { return }
            self.animator = nil
            self.stopFrameSampling()
        }
        next.startAnimation()
    }
    func tearDown() {
        cancelMotion()
        allowed = { _ in false }; commit = { _ in false }; doubleTap = {}
        host.rootView = AnyView(EmptyView())
        if host.parent != nil {
            host.willMove(toParent: nil); host.view.removeFromSuperview(); host.removeFromParent()
        }
    }
    func cancelMotion() {
        awaitingPromotion = nil
        stopFrameSampling()
        generation += 1
        animator?.stopAnimation(true); animator = nil
        exiting = false; panning = false; translation = .zero
        if isViewLoaded { moving.transform = .identity; showFeedback(nil, amount: 0) }
        pendingContent = nil
    }
}
