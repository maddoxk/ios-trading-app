import RxCocoa
import RxSwift
import UIKit

/// First-run welcome: three swipeable pages (practice money, how a trade works, the ⓘ explainers),
/// with Skip on every page and Next / Start Practicing below.
///
/// Built in code like `PracticeAccountViewController`, so each page can scroll and re-flow at
/// accessibility text sizes.
final class OnboardingViewController: UIViewController, OnboardingViewProtocol, UIScrollViewDelegate,
    UIGestureRecognizerDelegate {

    private let presenter: OnboardingPresenterProtocol
    private let disposeBag = DisposeBag()

    private lazy var skipButton = AppButton(title: OnboardingCopy.skipTitle, variant: .minimal)
    private let pager = UIScrollView()
    /// Sees a touch-and-release on the pager that never becomes a drag. Such a touch can stop the
    /// Next slide without any scroll-view callback, so the slide is finished (and confirmed) on release.
    private lazy var pagerTouchWatcher: UILongPressGestureRecognizer = {
        let watcher = UILongPressGestureRecognizer(target: self, action: #selector(pagerTouchChanged(_:)))
        watcher.minimumPressDuration = 0
        watcher.cancelsTouchesInView = false
        watcher.delaysTouchesEnded = false
        watcher.delegate = self
        return watcher
    }()
    private let pagesStack = UIStackView()
    private var pageViews: [OnboardingPageView] = []
    private let pageControl = OnboardingPageControl()
    private lazy var primaryButton = AppButton(title: OnboardingCopy.nextTitle, variant: .primary)

    private var lastState: OnboardingViewState?
    /// Width the pager was last laid out at, so rotation and split view keep the current page.
    private var lastPagerWidth: CGFloat = 0

    init(presenter: OnboardingPresenterProtocol) {
        self.presenter = presenter
        super.init(nibName: nil, bundle: nil)
    }

    required init?(coder: NSCoder) {
        fatalError("Use init(presenter:)")
    }

    override func viewDidLoad() {
        super.viewDidLoad()
        setupUI()
        bind()
    }

    override func viewDidAppear(_ animated: Bool) {
        super.viewDidAppear(animated)
        if let page = currentPageView {
            page.flashScrollIndicators()
            UIAccessibility.post(notification: .screenChanged, argument: page.titleLabel)
        }
    }

    override func viewDidLayoutSubviews() {
        super.viewDidLayoutSubviews()
        let width = pager.bounds.width
        guard width > 0, abs(width - lastPagerWidth) > 0.5 else { return }
        lastPagerWidth = width
        pager.contentOffset = CGPoint(x: CGFloat(lastState?.currentPage ?? 0) * width, y: 0)
    }

    // MARK: - Layout

    private func setupUI() {
        view.backgroundColor = Theme.Color.surfaceGround
        view.accessibilityIdentifier = "onboarding_screen"

        skipButton.accessibilityIdentifier = "onboarding_skip"
        skipButton.accessibilityHint = OnboardingCopy.skipHint
        skipButton.addTarget(self, action: #selector(didTapSkip), for: .touchUpInside)

        // Pages are laid out left to right in every language, matching the content offset math.
        pager.semanticContentAttribute = .forceLeftToRight
        pagesStack.semanticContentAttribute = .forceLeftToRight
        pager.isPagingEnabled = true
        pager.showsHorizontalScrollIndicator = false
        pager.showsVerticalScrollIndicator = false
        pager.alwaysBounceVertical = false
        pager.contentInsetAdjustmentBehavior = .never
        pager.delegate = self
        pager.addGestureRecognizer(pagerTouchWatcher)
        pager.accessibilityIdentifier = "onboarding_pager"

        pagesStack.axis = .horizontal
        pagesStack.distribution = .fillEqually
        pagesStack.alignment = .fill
        pagesStack.translatesAutoresizingMaskIntoConstraints = false
        pager.addSubview(pagesStack)

        for _ in 0..<OnboardingPresenter.pageCount {
            let page = OnboardingPageView()
            pageViews.append(page)
            pagesStack.addArrangedSubview(page)
            page.widthAnchor.constraint(equalTo: pager.frameLayoutGuide.widthAnchor).isActive = true
        }

        pageControl.numberOfPages = OnboardingPresenter.pageCount
        pageControl.currentPageIndicatorTintColor = Theme.Color.accent
        // textSecondary keeps the inactive dots at 3:1 or better against the background.
        pageControl.pageIndicatorTintColor = Theme.Color.textSecondary
        pageControl.hidesForSinglePage = true
        pageControl.accessibilityIdentifier = "onboarding_page_control"
        pageControl.addTarget(self, action: #selector(pageControlChanged), for: .valueChanged)

        primaryButton.accessibilityIdentifier = "onboarding_next"
        primaryButton.addTarget(self, action: #selector(didTapPrimary), for: .touchUpInside)

        let bottomStack = UIStackView(arrangedSubviews: [pageControl, primaryButton])
        bottomStack.axis = .vertical
        bottomStack.alignment = .fill
        bottomStack.spacing = Theme.Space.s3

        [skipButton, pager, bottomStack].forEach {
            $0.translatesAutoresizingMaskIntoConstraints = false
            view.addSubview($0)
        }

        let safe = view.safeAreaLayoutGuide
        NSLayoutConstraint.activate([
            skipButton.topAnchor.constraint(equalTo: safe.topAnchor, constant: Theme.Space.s2),
            skipButton.trailingAnchor.constraint(equalTo: safe.trailingAnchor, constant: -Theme.Space.s3),
            skipButton.leadingAnchor.constraint(greaterThanOrEqualTo: safe.leadingAnchor, constant: Theme.Space.s4),

            pager.topAnchor.constraint(equalTo: skipButton.bottomAnchor),
            pager.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            pager.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            pager.bottomAnchor.constraint(equalTo: bottomStack.topAnchor, constant: -Theme.Space.s3),

            pagesStack.topAnchor.constraint(equalTo: pager.contentLayoutGuide.topAnchor),
            pagesStack.leadingAnchor.constraint(equalTo: pager.contentLayoutGuide.leadingAnchor),
            pagesStack.trailingAnchor.constraint(equalTo: pager.contentLayoutGuide.trailingAnchor),
            pagesStack.bottomAnchor.constraint(equalTo: pager.contentLayoutGuide.bottomAnchor),
            pagesStack.heightAnchor.constraint(equalTo: pager.frameLayoutGuide.heightAnchor),

            bottomStack.leadingAnchor.constraint(equalTo: safe.leadingAnchor, constant: Theme.Space.s6),
            bottomStack.trailingAnchor.constraint(equalTo: safe.trailingAnchor, constant: -Theme.Space.s6),
            bottomStack.bottomAnchor.constraint(equalTo: safe.bottomAnchor, constant: -Theme.Space.s4),
            primaryButton.heightAnchor.constraint(greaterThanOrEqualToConstant: 50)
        ])

        // VoiceOver order: the page (title, body), page control, then Skip and Next.
        view.accessibilityElements = [pager, pageControl, skipButton, primaryButton]
    }

    // MARK: - Binding

    private func bind() {
        presenter.viewState
            .drive(onNext: { [weak self] state in
                self?.apply(state)
            })
            .disposed(by: disposeBag)
    }

    private func apply(_ state: OnboardingViewState) {
        let previous = lastState
        lastState = state

        for (pageView, page) in zip(pageViews, state.pages) {
            pageView.configure(with: page)
        }
        // Only the visible page is reachable by VoiceOver, so its reading order stays on one page.
        for (index, pageView) in pageViews.enumerated() {
            pageView.accessibilityElementsHidden = index != state.currentPage
        }

        pageControl.currentPage = state.currentPage
        pageControl.spokenValue = state.pageAccessibilityValue

        primaryButton.setTitle(state.primaryTitle, for: .normal)
        primaryButton.accessibilityIdentifier = state.primaryAccessibilityIdentifier

        guard let previous, previous.currentPage != state.currentPage else { return }
        scrollToPage(state.currentPage)
        if let page = currentPageView {
            page.flashScrollIndicators()
            UIAccessibility.post(notification: .layoutChanged, argument: page.titleLabel)
        }
    }

    private var currentPageView: OnboardingPageView? {
        guard let index = lastState?.currentPage, pageViews.indices.contains(index) else { return nil }
        return pageViews[index]
    }

    /// Slides to the page, or crossfades when Reduce Motion is on. A swipe that already landed there is a no-op.
    /// Every path tells the presenter once the page is on screen, which re-enables Next.
    private func scrollToPage(_ index: Int) {
        let width = pager.bounds.width
        let target = CGPoint(x: CGFloat(index) * width, y: 0)
        guard width > 0, abs(pager.contentOffset.x - target.x) > 0.5 else {
            // Already there. Confirm on the next turn so the presenter isn't re-entered mid-render,
            // and only if no newer page change (a Next tap in the same turn) has happened since.
            DispatchQueue.main.async { [weak self] in
                guard let self, self.lastState?.currentPage == index else { return }
                self.presenter.didShowPage(index)
            }
            return
        }
        pageViews[index].scrollToTop()

        if UIAccessibility.isReduceMotionEnabled {
            UIView.transition(
                with: pager,
                duration: 0.25,
                options: [.transitionCrossDissolve, .allowUserInteraction, .beginFromCurrentState],
                animations: { self.pager.setContentOffset(target, animated: false) },
                completion: { [weak self] _ in self?.presenter.didShowPage(index) }
            )
        } else {
            // The system scroll animation stops as soon as the user touches the pager; the drag that
            // follows reports where it lands. Otherwise `scrollViewDidEndScrollingAnimation` confirms.
            pager.setContentOffset(target, animated: true)
        }
    }

    // MARK: - Actions

    @objc private func didTapSkip() {
        presenter.didTapSkip()
    }

    @objc private func didTapPrimary() {
        presenter.didTapPrimary()
    }

    @objc private func pageControlChanged() {
        TactileFeedback.selection()
        presenter.didShowPage(pageControl.currentPage)
    }

    /// A touch that lifted without dragging: finish sliding to the page the presenter is on.
    /// Drags are left to the scroll-view callbacks below.
    @objc private func pagerTouchChanged(_ watcher: UILongPressGestureRecognizer) {
        guard watcher.state == .ended || watcher.state == .cancelled else { return }
        // Let a drag that ends with this touch report first.
        DispatchQueue.main.async { [weak self] in
            guard let self, !self.pager.isDragging, !self.pager.isDecelerating,
                  let index = self.lastState?.currentPage else { return }
            let target = CGPoint(x: CGFloat(index) * self.pager.bounds.width, y: 0)
            if abs(self.pager.contentOffset.x - target.x) > 0.5 {
                self.pager.setContentOffset(target, animated: true) // ends in scrollViewDidEndScrollingAnimation
            } else {
                self.reportSettledPage(of: self.pager, isUserSwipe: false)
            }
        }
    }

    func gestureRecognizer(
        _ gestureRecognizer: UIGestureRecognizer,
        shouldRecognizeSimultaneouslyWith otherGestureRecognizer: UIGestureRecognizer
    ) -> Bool {
        gestureRecognizer === pagerTouchWatcher
    }

    // MARK: - UIScrollViewDelegate

    func scrollViewWillBeginDragging(_ scrollView: UIScrollView) {
        TactileFeedback.prepareSelection()
    }

    func scrollViewDidEndDecelerating(_ scrollView: UIScrollView) {
        reportSettledPage(of: scrollView)
    }

    func scrollViewDidEndDragging(_ scrollView: UIScrollView, willDecelerate decelerate: Bool) {
        guard !decelerate else { return }
        reportSettledPage(of: scrollView)
    }

    /// The Next slide finished.
    func scrollViewDidEndScrollingAnimation(_ scrollView: UIScrollView) {
        reportSettledPage(of: scrollView, isUserSwipe: false)
    }

    /// Always reports the page (that's what re-enables Next), but only clicks when a swipe changed it.
    private func reportSettledPage(of scrollView: UIScrollView, isUserSwipe: Bool = true) {
        let width = scrollView.bounds.width
        guard width > 0 else { return }
        let index = Int((scrollView.contentOffset.x / width).rounded())
        if isUserSwipe, index != lastState?.currentPage {
            TactileFeedback.selection()
        }
        presenter.didShowPage(index)
    }
}

/// Page control that VoiceOver reads as "Page 2 of 3". VoiceOver users can also swipe up or down
/// on it to change pages, which UIPageControl reports as a value change.
private final class OnboardingPageControl: UIPageControl {
    var spokenValue: String?

    override var accessibilityValue: String? {
        get { spokenValue ?? super.accessibilityValue }
        set { spokenValue = newValue }
    }
}
