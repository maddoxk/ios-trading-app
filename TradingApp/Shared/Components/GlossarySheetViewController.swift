import UIKit

/// Compact "What's this?" sheet: term title, one-line definition, and an example.
///
/// Built in code. It's presented with a custom detent sized to its content, so it grows with
/// Dynamic Type up to the largest detent the container allows, and scrolls past that.
/// It can stack on top of another sheet (the Trade form) without touching that sheet's state.
final class GlossarySheetViewController: UIViewController {

    static let detentIdentifier = UISheetPresentationController.Detent.Identifier("glossary")

    private let term: GlossaryTerm
    private let exampleText: String

    private let scrollView = UIScrollView()
    private let contentStack = UIStackView()
    private let titleLabel = UILabel()
    private let definitionLabel = UILabel()
    private let examplePanel = AppPanelView()
    private let exampleCaption = UILabel()
    private let exampleLabel = UILabel()
    private lazy var doneButton = AppButton(title: "Done", variant: .secondary)

    private static let contentInsets = NSDirectionalEdgeInsets(
        top: Theme.Space.s6,
        leading: Theme.Space.s4,
        bottom: Theme.Space.s4,
        trailing: Theme.Space.s4
    )

    /// Last height reported to the detent, so layout passes only invalidate it when it really changes.
    private var lastFittingHeight: CGFloat = 0

    init(term: GlossaryTerm, context: GlossaryExampleContext) {
        self.term = term
        self.exampleText = term.example(context: context)
        super.init(nibName: nil, bundle: nil)
    }

    required init?(coder: NSCoder) {
        fatalError("Use init(term:context:)")
    }

    /// A sheet configured with its content-sized detent and grabber, ready to present.
    static func makeSheet(for key: GlossaryKey, context: GlossaryExampleContext) -> GlossarySheetViewController {
        let sheetVC = GlossarySheetViewController(term: Glossary.term(key), context: context)
        sheetVC.modalPresentationStyle = .pageSheet
        if let sheet = sheetVC.sheetPresentationController {
            let fitted = UISheetPresentationController.Detent.custom(identifier: detentIdentifier) { [weak sheetVC] context in
                let height = sheetVC?.fittingHeight(maxHeight: context.maximumDetentValue) ?? context.maximumDetentValue
                return min(height, context.maximumDetentValue)
            }
            sheet.detents = [fitted]
            sheet.selectedDetentIdentifier = detentIdentifier
            sheet.prefersGrabberVisible = true
            sheet.prefersEdgeAttachedInCompactHeight = true
            sheet.widthFollowsPreferredContentSizeWhenEdgeAttached = true
        }
        return sheetVC
    }

    override func viewDidLoad() {
        super.viewDidLoad()
        setupUI()
        registerForTraitChanges([UITraitPreferredContentSizeCategory.self]) { (self: GlossarySheetViewController, _) in
            self.view.setNeedsLayout()
        }
    }

    override func viewDidLayoutSubviews() {
        super.viewDidLayoutSubviews()
        // Re-fit the detent once real widths are known and whenever Dynamic Type changes.
        let height = fittingHeight(maxHeight: .greatestFiniteMagnitude)
        guard abs(height - lastFittingHeight) > 0.5 else { return }
        lastFittingHeight = height
        guard let sheet = sheetPresentationController else { return }
        if UIAccessibility.isReduceMotionEnabled || viewIfLoaded?.window == nil {
            sheet.invalidateDetents()
        } else {
            sheet.animateChanges { sheet.invalidateDetents() }
        }
    }

    override func viewDidAppear(_ animated: Bool) {
        super.viewDidAppear(animated)
        UIAccessibility.post(notification: .screenChanged, argument: titleLabel)
    }

    override func accessibilityPerformEscape() -> Bool {
        close()
        return true
    }

    // MARK: - Layout

    private func setupUI() {
        view.backgroundColor = Theme.Color.surfaceGround
        view.accessibilityIdentifier = "glossary_sheet_\(term.key.rawValue)"

        titleLabel.font = Theme.Font.heading
        titleLabel.textColor = Theme.Color.textPrimary
        titleLabel.adjustsFontForContentSizeCategory = true
        titleLabel.numberOfLines = 0
        titleLabel.text = term.title
        titleLabel.accessibilityTraits.insert(.header)
        titleLabel.accessibilityIdentifier = "glossary_title"

        definitionLabel.font = Theme.Font.body
        definitionLabel.textColor = Theme.Color.textPrimary
        definitionLabel.adjustsFontForContentSizeCategory = true
        definitionLabel.numberOfLines = 0
        definitionLabel.text = term.definition
        definitionLabel.accessibilityIdentifier = "glossary_definition"

        exampleCaption.adjustsFontForContentSizeCategory = true
        exampleCaption.attributedText = NSAttributedString(
            string: "EXAMPLE",
            attributes: [.kern: 0.7, .font: Theme.Font.label, .foregroundColor: Theme.Color.textSecondary]
        )
        exampleCaption.accessibilityLabel = "Example"

        exampleLabel.font = Theme.Font.body
        exampleLabel.textColor = Theme.Color.textPrimary
        exampleLabel.adjustsFontForContentSizeCategory = true
        exampleLabel.numberOfLines = 0
        exampleLabel.text = exampleText
        exampleLabel.accessibilityIdentifier = "glossary_example"

        let exampleStack = UIStackView(arrangedSubviews: [exampleCaption, exampleLabel])
        exampleStack.axis = .vertical
        exampleStack.spacing = Theme.Space.s1
        examplePanel.addSubview(exampleStack)
        exampleStack.pinEdges(
            to: examplePanel,
            insets: UIEdgeInsets(top: Theme.Space.s3, left: Theme.Space.s3, bottom: Theme.Space.s3, right: Theme.Space.s3)
        )
        // Read "Example, <text>" as one VoiceOver stop.
        examplePanel.isAccessibilityElement = true
        examplePanel.accessibilityLabel = "Example. \(exampleText)"

        doneButton.accessibilityIdentifier = "glossary_done_button"
        doneButton.addTarget(self, action: #selector(didTapDone), for: .touchUpInside)

        contentStack.axis = .vertical
        contentStack.spacing = Theme.Space.s3
        contentStack.setCustomSpacing(Theme.Space.s2, after: titleLabel)
        contentStack.setCustomSpacing(Theme.Space.s4, after: examplePanel)
        [titleLabel, definitionLabel, examplePanel, doneButton].forEach(contentStack.addArrangedSubview)

        scrollView.alwaysBounceVertical = false
        scrollView.showsHorizontalScrollIndicator = false
        view.addSubview(scrollView)
        scrollView.pinEdges(to: view)
        scrollView.addSubview(contentStack)
        contentStack.translatesAutoresizingMaskIntoConstraints = false
        let insets = Self.contentInsets
        NSLayoutConstraint.activate([
            contentStack.topAnchor.constraint(equalTo: scrollView.contentLayoutGuide.topAnchor, constant: insets.top),
            contentStack.leadingAnchor.constraint(equalTo: scrollView.contentLayoutGuide.leadingAnchor, constant: insets.leading),
            contentStack.trailingAnchor.constraint(equalTo: scrollView.contentLayoutGuide.trailingAnchor, constant: -insets.trailing),
            contentStack.bottomAnchor.constraint(equalTo: scrollView.contentLayoutGuide.bottomAnchor, constant: -insets.bottom),
            contentStack.widthAnchor.constraint(
                equalTo: scrollView.frameLayoutGuide.widthAnchor,
                constant: -(insets.leading + insets.trailing)
            )
        ])
    }

    /// Height the content needs at the current width and text size (the sheet detent excludes the
    /// bottom safe area, so it isn't added here).
    func fittingHeight(maxHeight: CGFloat) -> CGFloat {
        loadViewIfNeeded()
        let insets = Self.contentInsets
        let width = (view.bounds.width > 0 ? view.bounds.width : fallbackWidth) - insets.leading - insets.trailing
        let content = contentStack.systemLayoutSizeFitting(
            CGSize(width: max(width, 1), height: UIView.layoutFittingCompressedSize.height),
            withHorizontalFittingPriority: .required,
            verticalFittingPriority: .fittingSizeLevel
        )
        return min(ceil(content.height + insets.top + insets.bottom), maxHeight)
    }

    /// Before the sheet is laid out, measure against the window the sheet will appear in.
    private var fallbackWidth: CGFloat {
        let windowScene = UIApplication.shared.connectedScenes.first { $0.activationState == .foregroundActive } as? UIWindowScene
        return windowScene?.keyWindow?.bounds.width ?? 390
    }

    // MARK: - Actions

    @objc private func didTapDone() {
        close()
    }

    private func close() {
        // Dismisses only this sheet; a Trade form underneath keeps its keypad state.
        dismiss(animated: true)
    }
}

/// Shared router helper so every module presents the explainer the same way.
enum GlossaryRouting {
    static func present(_ key: GlossaryKey, context: GlossaryExampleContext, from presenter: UIViewController?) {
        guard let presenter, presenter.presentedViewController == nil else { return }
        presenter.present(GlossarySheetViewController.makeSheet(for: key, context: context), animated: true)
    }
}
