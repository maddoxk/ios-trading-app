import RxCocoa
import RxSwift
import UIKit

private enum PortfolioSection: Int, CaseIterable {
    case summary
    case equalWeight
    case allocation
    case positions
    case openOrders
    case alerts
    case orders
}

private enum PortfolioItem: Hashable {
    case summary
    case equalWeight
    case allocation
    case position(String)
    case emptyPositions
    case pendingOrder(UUID)
    case priceAlert(UUID)
    case order(UUID)
    case emptyOrders
}

final class PortfolioSectionSupplementaryView: UICollectionReusableView {
    static let reuseIdentifier = "PortfolioSectionSupplementaryView"
    private let header = AppSectionHeaderView()

    override init(frame: CGRect) {
        super.init(frame: frame)
        addSubview(header)
        header.pinEdges(to: self)
    }

    required init?(coder: NSCoder) {
        super.init(coder: coder)
    }

    func configure(title: String, count: String?, info: GlossaryKey? = nil, onInfoTap: ((GlossaryKey) -> Void)? = nil) {
        header.configure(title: title, count: count, info: info)
        header.onInfoTap = onInfoTap
    }
}

final class PortfolioEmptyCalloutCell: UICollectionViewCell {
    static let reuseIdentifier = "PortfolioEmptyCalloutCell"

    private let callout = AppCalloutView()
    private lazy var browseButton = AppButton(title: "Browse Watchlist", variant: .secondary)
    private var onTapAction: (() -> Void)?

    override init(frame: CGRect) {
        super.init(frame: frame)
        browseButton.addTarget(self, action: #selector(didTapBrowse), for: .touchUpInside)

        let stack = UIStackView(arrangedSubviews: [callout, browseButton])
        stack.axis = .vertical
        stack.spacing = Theme.Space.s2
        contentView.addSubview(stack)
        stack.pinEdges(to: contentView)
    }

    required init?(coder: NSCoder) {
        super.init(coder: coder)
    }

    func configure(title: String, message: String, showBrowseButton: Bool, onTap: (() -> Void)? = nil) {
        callout.configure(severity: .info, title: title, message: message)
        browseButton.isHidden = !showBrowseButton
        onTapAction = onTap
    }

    @objc private func didTapBrowse() {
        onTapAction?()
    }
}

final class PortfolioViewController: UIViewController, PortfolioViewProtocol {

    private let presenter: PortfolioPresenterProtocol
    private let disposeBag = DisposeBag()

    @IBOutlet private var collectionView: UICollectionView!
    private var dataSource: UICollectionViewDiffableDataSource<PortfolioSection, PortfolioItem>!

    private var latestSummary: PortfolioSummaryViewModel?
    private var latestAllocation: PortfolioAllocationViewModel?
    private var latestEqualWeight: EqualWeightComparisonViewModel?
    private var positionsBySymbol: [String: PortfolioPositionViewModel] = [:]
    private var pendingOrdersById: [UUID: PortfolioPendingOrderViewModel] = [:]
    private var alertsById: [UUID: PortfolioAlertViewModel] = [:]
    private var ordersById: [UUID: PortfolioOrderViewModel] = [:]

    private var positionOrder: [String] = []
    private var pendingOrderIds: [UUID] = []
    private var alertIds: [UUID] = []
    private var orderIds: [UUID] = []

    init?(coder: NSCoder, presenter: PortfolioPresenterProtocol) {
        self.presenter = presenter
        super.init(coder: coder)
    }

    required init?(coder: NSCoder) {
        fatalError("Use init(coder:presenter:)")
    }

    override func viewDidLoad() {
        super.viewDidLoad()
        setupUI()
        configureDataSource()
        bind()
    }

    private func setupUI() {
        title = "Portfolio"
        view.backgroundColor = Theme.Color.surfaceGround

        let practiceAccountItem = UIBarButtonItem(
            image: UIImage(systemName: "gearshape"),
            primaryAction: UIAction { [weak self] _ in
                TactileFeedback.selection()
                self?.presenter.didTapPracticeAccount()
            }
        )
        practiceAccountItem.accessibilityLabel = "Practice account settings"
        practiceAccountItem.accessibilityIdentifier = "portfolio_practice_account_button"
        practiceAccountItem.largeContentSizeImage = UIImage(systemName: "gearshape")
        navigationItem.rightBarButtonItem = practiceAccountItem

        collectionView.collectionViewLayout = makeLayout()
        collectionView.backgroundColor = Theme.Color.surfaceGround
        collectionView.alwaysBounceVertical = true
        collectionView.delegate = self

        collectionView.register(PortfolioHeaderCell.self, forCellWithReuseIdentifier: PortfolioHeaderCell.reuseIdentifier)
        collectionView.register(PortfolioEqualWeightCell.self, forCellWithReuseIdentifier: PortfolioEqualWeightCell.reuseIdentifier)
        collectionView.register(PortfolioAllocationCell.self, forCellWithReuseIdentifier: PortfolioAllocationCell.reuseIdentifier)
        collectionView.register(PortfolioPositionCell.self, forCellWithReuseIdentifier: PortfolioPositionCell.reuseIdentifier)
        collectionView.register(PortfolioPendingOrderCell.self, forCellWithReuseIdentifier: PortfolioPendingOrderCell.reuseIdentifier)
        collectionView.register(PortfolioAlertCell.self, forCellWithReuseIdentifier: PortfolioAlertCell.reuseIdentifier)
        collectionView.register(PortfolioOrderCell.self, forCellWithReuseIdentifier: PortfolioOrderCell.reuseIdentifier)
        collectionView.register(PortfolioEmptyCalloutCell.self, forCellWithReuseIdentifier: PortfolioEmptyCalloutCell.reuseIdentifier)
        collectionView.register(
            PortfolioSectionSupplementaryView.self,
            forSupplementaryViewOfKind: UICollectionView.elementKindSectionHeader,
            withReuseIdentifier: PortfolioSectionSupplementaryView.reuseIdentifier
        )

    }

    private func makeLayout() -> UICollectionViewCompositionalLayout {
        UICollectionViewCompositionalLayout { [weak self] sectionIndex, _ in
            guard let self else { return nil }
            let sections = self.dataSource.snapshot().sectionIdentifiers
            guard sections.indices.contains(sectionIndex) else { return nil }
            let section = sections[sectionIndex]

            let itemSize = NSCollectionLayoutSize(
                widthDimension: .fractionalWidth(1.0),
                heightDimension: .estimated(Self.estimatedHeight(for: section))
            )
            let item = NSCollectionLayoutItem(layoutSize: itemSize)
            let groupSize = NSCollectionLayoutSize(
                widthDimension: .fractionalWidth(1.0),
                heightDimension: .estimated(Self.estimatedHeight(for: section))
            )
            let group = NSCollectionLayoutGroup.vertical(layoutSize: groupSize, subitems: [item])

            let layoutSection = NSCollectionLayoutSection(group: group)
            layoutSection.interGroupSpacing = Theme.Space.s2
            layoutSection.contentInsets = NSDirectionalEdgeInsets(
                top: section == .summary ? Theme.Space.s3 : Theme.Space.s1,
                leading: Theme.Space.s4,
                bottom: Theme.Space.s3,
                trailing: Theme.Space.s4
            )

            if section != .summary {
                let headerSize = NSCollectionLayoutSize(
                    widthDimension: .fractionalWidth(1.0),
                    heightDimension: .estimated(32)
                )
                let header = NSCollectionLayoutBoundarySupplementaryItem(
                    layoutSize: headerSize,
                    elementKind: UICollectionView.elementKindSectionHeader,
                    alignment: .top
                )
                layoutSection.boundarySupplementaryItems = [header]
            }
            return layoutSection
        }
    }

    private static func estimatedHeight(for section: PortfolioSection) -> CGFloat {
        switch section {
        case .summary: return 260
        case .equalWeight: return 140
        case .allocation: return 160
        case .positions: return 120
        default: return 72
        }
    }

    private func configureDataSource() {
        dataSource = UICollectionViewDiffableDataSource<PortfolioSection, PortfolioItem>(
            collectionView: collectionView
        ) { [weak self] collectionView, indexPath, item in
            guard let self else { return UICollectionViewCell() }
            switch item {
            case .summary:
                let cell = collectionView.dequeueReusableCell(
                    withReuseIdentifier: PortfolioHeaderCell.reuseIdentifier,
                    for: indexPath
                ) as! PortfolioHeaderCell
                if let summary = self.latestSummary {
                    cell.configure(with: summary)
                }
                cell.onInfoTap = { [weak self] key in
                    self?.presenter.didTapInfo(key)
                }
                return cell

            case .equalWeight:
                let cell = collectionView.dequeueReusableCell(
                    withReuseIdentifier: PortfolioEqualWeightCell.reuseIdentifier,
                    for: indexPath
                ) as! PortfolioEqualWeightCell
                if let comparison = self.latestEqualWeight {
                    cell.configure(with: comparison)
                }
                return cell

            case .allocation:
                let cell = collectionView.dequeueReusableCell(
                    withReuseIdentifier: PortfolioAllocationCell.reuseIdentifier,
                    for: indexPath
                ) as! PortfolioAllocationCell
                if let allocation = self.latestAllocation {
                    cell.configure(with: allocation)
                }
                return cell

            case .position(let symbol):
                let cell = collectionView.dequeueReusableCell(
                    withReuseIdentifier: PortfolioPositionCell.reuseIdentifier,
                    for: indexPath
                ) as! PortfolioPositionCell
                if let vm = self.positionsBySymbol[symbol] {
                    cell.configure(with: vm)
                }
                return cell

            case .emptyPositions:
                let cell = collectionView.dequeueReusableCell(
                    withReuseIdentifier: PortfolioEmptyCalloutCell.reuseIdentifier,
                    for: indexPath
                ) as! PortfolioEmptyCalloutCell
                cell.configure(
                    title: "No open positions",
                    message: "Buy shares from the Watchlist to track live value and P&L here.",
                    showBrowseButton: true
                ) { [weak self] in
                    self?.presenter.didTapBrowseWatchlist()
                }
                return cell

            case .pendingOrder(let id):
                let cell = collectionView.dequeueReusableCell(
                    withReuseIdentifier: PortfolioPendingOrderCell.reuseIdentifier,
                    for: indexPath
                ) as! PortfolioPendingOrderCell
                if let vm = self.pendingOrdersById[id] {
                    cell.configure(with: vm) { [weak self] in
                        self?.presenter.cancelLimitOrder(id: id)
                    }
                }
                return cell

            case .priceAlert(let id):
                let cell = collectionView.dequeueReusableCell(
                    withReuseIdentifier: PortfolioAlertCell.reuseIdentifier,
                    for: indexPath
                ) as! PortfolioAlertCell
                if let vm = self.alertsById[id] {
                    cell.configure(with: vm) { [weak self] in
                        self?.presenter.deletePriceAlert(id: id)
                    }
                }
                return cell

            case .order(let id):
                let cell = collectionView.dequeueReusableCell(
                    withReuseIdentifier: PortfolioOrderCell.reuseIdentifier,
                    for: indexPath
                ) as! PortfolioOrderCell
                if let vm = self.ordersById[id] {
                    cell.configure(with: vm)
                }
                return cell

            case .emptyOrders:
                let cell = collectionView.dequeueReusableCell(
                    withReuseIdentifier: PortfolioEmptyCalloutCell.reuseIdentifier,
                    for: indexPath
                ) as! PortfolioEmptyCalloutCell
                cell.configure(
                    title: "No order history",
                    message: "Filled market orders are recorded in this append-only ledger.",
                    showBrowseButton: false
                )
                return cell
            }
        }

        dataSource.supplementaryViewProvider = { [weak self] collectionView, kind, indexPath in
            guard let self,
                  kind == UICollectionView.elementKindSectionHeader,
                  let view = collectionView.dequeueReusableSupplementaryView(
                    ofKind: kind,
                    withReuseIdentifier: PortfolioSectionSupplementaryView.reuseIdentifier,
                    for: indexPath
                  ) as? PortfolioSectionSupplementaryView else {
                return UICollectionReusableView()
            }
            let sections = self.dataSource.snapshot().sectionIdentifiers
            guard sections.indices.contains(indexPath.section) else { return view }
            switch sections[indexPath.section] {
            case .summary:
                break
            case .equalWeight:
                view.configure(title: EqualWeightCopy.title, count: nil, info: .equalWeightComparison) { [weak self] key in
                    self?.presenter.didTapInfo(key)
                }
            case .allocation:
                view.configure(title: "Diversification", count: nil, info: .diversification) { [weak self] key in
                    self?.presenter.didTapInfo(key)
                }
            case .positions:
                // One explainer for gain/loss and average cost, instead of a button on every row.
                view.configure(
                    title: "Positions",
                    count: "\(self.positionOrder.count)",
                    info: .positionGainLoss
                ) { [weak self] key in
                    self?.presenter.didTapInfo(key)
                }
            case .openOrders:
                view.configure(title: "Open Limit Orders", count: "\(self.pendingOrderIds.count)")
            case .alerts:
                view.configure(title: "Price Alerts", count: "\(self.alertIds.count)")
            case .orders:
                view.configure(title: "Order History", count: "\(self.orderIds.count)")
            }
            return view
        }
    }

    private func bind() {
        Driver.combineLatest(
            presenter.summaryDriver,
            presenter.positionsDriver,
            presenter.pendingOrdersDriver,
            presenter.alertsDriver,
            presenter.ordersDriver
        )
        .drive(onNext: { [weak self] summary, positions, pendingOrders, alerts, orders in
            self?.apply(
                summary: summary,
                positions: positions,
                pendingOrders: pendingOrders,
                alerts: alerts,
                orders: orders
            )
        })
        .disposed(by: disposeBag)

        // Same snapshots as the summary, delivered right after it on main, so both totals match.
        presenter.equalWeightDriver
            .drive(onNext: { [weak self] comparison in
                self?.applyEqualWeight(comparison)
            })
            .disposed(by: disposeBag)

        // Separate from the 500 ms stream above: the presenter throttles this to about 1 s.
        presenter.allocationDriver
            .drive(onNext: { [weak self] allocation in
                self?.applyAllocation(allocation)
            })
            .disposed(by: disposeBag)
    }

    /// Updates the diversification card in place. When the card's height can change (a slice
    /// added or removed, new insight copy), the item is reconfigured so self-sizing re-runs;
    /// it is never deleted and re-inserted, and the rest of the list is untouched.
    private func applyAllocation(_ allocation: PortfolioAllocationViewModel) {
        let previous = latestAllocation
        latestAllocation = allocation
        guard let indexPath = dataSource.indexPath(for: .allocation) else { return }

        let heightMayChange = previous?.slices.count != allocation.slices.count
            || previous?.insightText != allocation.insightText
        if heightMayChange {
            var snapshot = dataSource.snapshot()
            snapshot.reconfigureItems([.allocation])
            dataSource.apply(snapshot, animatingDifferences: false)
        } else {
            (collectionView.cellForItem(at: indexPath) as? PortfolioAllocationCell)?.configure(with: allocation)
        }
    }

    /// Updates the comparison card in place. When its height can change (values appearing or
    /// going away, or text that may wrap differently), the item is reconfigured so self-sizing
    /// re-runs; otherwise only the digits change.
    private func applyEqualWeight(_ comparison: EqualWeightComparisonViewModel) {
        let previous = latestEqualWeight
        latestEqualWeight = comparison
        guard let indexPath = dataSource.indexPath(for: .equalWeight) else { return }

        let heightMayChange = previous?.message != comparison.message
            || previous?.values?.referenceLabel != comparison.values?.referenceLabel
            || previous?.values?.actualText.count != comparison.values?.actualText.count
            || previous?.values?.referenceText.count != comparison.values?.referenceText.count
        if heightMayChange {
            var snapshot = dataSource.snapshot()
            snapshot.reconfigureItems([.equalWeight])
            dataSource.apply(snapshot, animatingDifferences: false)
        } else {
            (collectionView.cellForItem(at: indexPath) as? PortfolioEqualWeightCell)?.configure(with: comparison)
        }
    }

    private func apply(
        summary: PortfolioSummaryViewModel,
        positions: [PortfolioPositionViewModel],
        pendingOrders: [PortfolioPendingOrderViewModel],
        alerts: [PortfolioAlertViewModel],
        orders: [PortfolioOrderViewModel]
    ) {
        // Most ticks only change digits in place. When a line may wrap to a new height (the
        // realized line after a fill or reset, the Today line appearing, disappearing or changing
        // length), the item is reconfigured instead so self-sizing runs again. Checked on its own
        // because `combineLatest` can deliver the new summary one emission before the new lists.
        let summaryHeightMayChange = latestSummary.map {
            $0.realizedText != summary.realizedText || $0.todayText?.count != summary.todayText?.count
        } ?? false
        let resizedPositions = positions.filter { vm in
            guard let old = positionsBySymbol[vm.symbol] else { return false }
            return old.todayText?.count != vm.todayText?.count || old.pnlText.count != vm.pnlText.count
        }.map { PortfolioItem.position($0.symbol) }
        latestSummary = summary
        positionsBySymbol = Dictionary(uniqueKeysWithValues: positions.map { ($0.symbol, $0) })
        pendingOrdersById = Dictionary(uniqueKeysWithValues: pendingOrders.map { ($0.id, $0) })
        alertsById = Dictionary(uniqueKeysWithValues: alerts.map { ($0.id, $0) })
        ordersById = Dictionary(uniqueKeysWithValues: orders.map { ($0.id, $0) })

        let newPositionSymbols = positions.map(\.symbol)
        let newPendingIds = pendingOrders.map(\.id)
        let newAlertIds = alerts.map(\.id)
        let newOrderIds = orders.map(\.id)

        let structureChanged = newPositionSymbols != positionOrder
            || newPendingIds != pendingOrderIds
            || newAlertIds != alertIds
            || newOrderIds != orderIds
            || dataSource.snapshot().sectionIdentifiers.isEmpty

        positionOrder = newPositionSymbols
        pendingOrderIds = newPendingIds
        alertIds = newAlertIds
        orderIds = newOrderIds

        if structureChanged {
            var snapshot = NSDiffableDataSourceSnapshot<PortfolioSection, PortfolioItem>()
            var activeSections: [PortfolioSection] = [.summary, .equalWeight, .allocation, .positions]
            if !newPendingIds.isEmpty { activeSections.append(.openOrders) }
            if !newAlertIds.isEmpty { activeSections.append(.alerts) }
            activeSections.append(.orders)

            snapshot.appendSections(activeSections)
            snapshot.appendItems([.summary], toSection: .summary)
            snapshot.appendItems([.equalWeight], toSection: .equalWeight)
            snapshot.appendItems([.allocation], toSection: .allocation)
            snapshot.appendItems(
                newPositionSymbols.isEmpty ? [.emptyPositions] : newPositionSymbols.map { .position($0) },
                toSection: .positions
            )
            if !newPendingIds.isEmpty {
                snapshot.appendItems(newPendingIds.map { .pendingOrder($0) }, toSection: .openOrders)
            }
            if !newAlertIds.isEmpty {
                snapshot.appendItems(newAlertIds.map { .priceAlert($0) }, toSection: .alerts)
            }
            snapshot.appendItems(
                newOrderIds.isEmpty ? [.emptyOrders] : newOrderIds.map { .order($0) },
                toSection: .orders
            )
            dataSource.apply(snapshot, animatingDifferences: false)
        } else {
            for indexPath in collectionView.indexPathsForVisibleItems {
                guard let item = dataSource.itemIdentifier(for: indexPath) else { continue }
                switch item {
                case .summary:
                    (collectionView.cellForItem(at: indexPath) as? PortfolioHeaderCell)?.configure(with: summary)
                case .position(let symbol):
                    if let vm = positionsBySymbol[symbol] {
                        (collectionView.cellForItem(at: indexPath) as? PortfolioPositionCell)?.configure(with: vm)
                    }
                case .equalWeight, .allocation, .pendingOrder, .priceAlert, .order, .emptyPositions, .emptyOrders:
                    break
                }
            }
        }

        // Also after a structural apply: items kept from the old snapshot aren't reloaded by it.
        let resized = (summaryHeightMayChange ? [PortfolioItem.summary] : []) + resizedPositions
        if !resized.isEmpty {
            var snapshot = dataSource.snapshot()
            snapshot.reconfigureItems(resized)
            dataSource.apply(snapshot, animatingDifferences: false)
        }
    }
}

extension PortfolioViewController: UICollectionViewDelegate {
    func collectionView(_ collectionView: UICollectionView, didSelectItemAt indexPath: IndexPath) {
        guard case .position(let symbol) = dataSource.itemIdentifier(for: indexPath) else { return }
        TactileFeedback.selection()
        presenter.didSelectPosition(symbol: symbol)
    }
}
