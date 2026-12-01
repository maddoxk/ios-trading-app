import RxCocoa
import RxSwift
import UIKit

private enum PortfolioSection: Int, CaseIterable {
    case summary
    case positions
    case orders
}

private enum PortfolioItem: Hashable {
    case summary
    case position(String)
    case emptyPositions
    case order(UUID)
    case emptyOrders
}

final class PortfolioSectionSupplementaryView: UICollectionReusableView {
    static let reuseIdentifier = "PortfolioSectionSupplementaryView"
    private let header = MeridianSectionHeaderView()

    override init(frame: CGRect) {
        super.init(frame: frame)
        addSubview(header)
        header.pinEdges(to: self)
    }

    required init?(coder: NSCoder) {
        super.init(coder: coder)
    }

    func configure(title: String, count: String?) {
        header.configure(title: title, count: count)
    }
}

final class PortfolioEmptyCalloutCell: UICollectionViewCell {
    static let reuseIdentifier = "PortfolioEmptyCalloutCell"

    private let callout = MeridianCalloutView()
    private lazy var browseButton = MeridianButton(title: "Browse Watchlist", variant: .secondary)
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

    private var collectionView: UICollectionView!
    private var dataSource: UICollectionViewDiffableDataSource<PortfolioSection, PortfolioItem>!

    private var latestSummary: PortfolioSummaryViewModel?
    private var positionsBySymbol: [String: PortfolioPositionViewModel] = [:]
    private var ordersById: [UUID: PortfolioOrderViewModel] = [:]
    private var positionOrder: [String] = []
    private var orderIds: [UUID] = []

    init(presenter: PortfolioPresenterProtocol) {
        self.presenter = presenter
        super.init(nibName: nil, bundle: nil)
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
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

        collectionView = UICollectionView(frame: .zero, collectionViewLayout: makeLayout())
        collectionView.backgroundColor = Theme.Color.surfaceGround
        collectionView.alwaysBounceVertical = true
        collectionView.delegate = self

        collectionView.register(PortfolioHeaderCell.self, forCellWithReuseIdentifier: PortfolioHeaderCell.reuseIdentifier)
        collectionView.register(PortfolioPositionCell.self, forCellWithReuseIdentifier: PortfolioPositionCell.reuseIdentifier)
        collectionView.register(PortfolioOrderCell.self, forCellWithReuseIdentifier: PortfolioOrderCell.reuseIdentifier)
        collectionView.register(PortfolioEmptyCalloutCell.self, forCellWithReuseIdentifier: PortfolioEmptyCalloutCell.reuseIdentifier)
        collectionView.register(
            PortfolioSectionSupplementaryView.self,
            forSupplementaryViewOfKind: UICollectionView.elementKindSectionHeader,
            withReuseIdentifier: PortfolioSectionSupplementaryView.reuseIdentifier
        )

        view.addSubview(collectionView)
        collectionView.pinToSafeArea(of: view)
    }

    private func makeLayout() -> UICollectionViewCompositionalLayout {
        UICollectionViewCompositionalLayout { sectionIndex, _ in
            guard let section = PortfolioSection(rawValue: sectionIndex) else { return nil }
            let itemSize = NSCollectionLayoutSize(
                widthDimension: .fractionalWidth(1.0),
                heightDimension: .estimated(section == .summary ? 260 : 72)
            )
            let item = NSCollectionLayoutItem(layoutSize: itemSize)
            let groupSize = NSCollectionLayoutSize(
                widthDimension: .fractionalWidth(1.0),
                heightDimension: .estimated(section == .summary ? 260 : 72)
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
            guard kind == UICollectionView.elementKindSectionHeader,
                  let section = PortfolioSection(rawValue: indexPath.section),
                  let view = collectionView.dequeueReusableSupplementaryView(
                    ofKind: kind,
                    withReuseIdentifier: PortfolioSectionSupplementaryView.reuseIdentifier,
                    for: indexPath
                  ) as? PortfolioSectionSupplementaryView else {
                return UICollectionReusableView()
            }
            switch section {
            case .summary:
                break
            case .positions:
                let count = self?.positionOrder.count ?? 0
                view.configure(title: "Positions", count: "\(count)")
            case .orders:
                let count = self?.orderIds.count ?? 0
                view.configure(title: "Order History", count: "\(count)")
            }
            return view
        }
    }

    private func bind() {
        Driver.combineLatest(
            presenter.summaryDriver,
            presenter.positionsDriver,
            presenter.ordersDriver
        )
        .drive(onNext: { [weak self] summary, positions, orders in
            self?.apply(summary: summary, positions: positions, orders: orders)
        })
        .disposed(by: disposeBag)
    }

    private func apply(
        summary: PortfolioSummaryViewModel,
        positions: [PortfolioPositionViewModel],
        orders: [PortfolioOrderViewModel]
    ) {
        latestSummary = summary
        positionsBySymbol = Dictionary(uniqueKeysWithValues: positions.map { ($0.symbol, $0) })
        ordersById = Dictionary(uniqueKeysWithValues: orders.map { ($0.id, $0) })

        let newPositionSymbols = positions.map(\.symbol)
        let newOrderIds = orders.map(\.id)
        let structureChanged = newPositionSymbols != positionOrder
            || newOrderIds != orderIds
            || dataSource.snapshot().sectionIdentifiers.isEmpty

        positionOrder = newPositionSymbols
        orderIds = newOrderIds

        if structureChanged {
            var snapshot = NSDiffableDataSourceSnapshot<PortfolioSection, PortfolioItem>()
            snapshot.appendSections([.summary, .positions, .orders])
            snapshot.appendItems([.summary], toSection: .summary)
            snapshot.appendItems(
                newPositionSymbols.isEmpty ? [.emptyPositions] : newPositionSymbols.map { .position($0) },
                toSection: .positions
            )
            snapshot.appendItems(
                newOrderIds.isEmpty ? [.emptyOrders] : newOrderIds.map { .order($0) },
                toSection: .orders
            )
            dataSource.apply(snapshot, animatingDifferences: false)
        } else {
            // Live tick update: update visible cells directly without layout jumps.
            for indexPath in collectionView.indexPathsForVisibleItems {
                guard let item = dataSource.itemIdentifier(for: indexPath) else { continue }
                switch item {
                case .summary:
                    (collectionView.cellForItem(at: indexPath) as? PortfolioHeaderCell)?.configure(with: summary)
                case .position(let symbol):
                    if let vm = positionsBySymbol[symbol] {
                        (collectionView.cellForItem(at: indexPath) as? PortfolioPositionCell)?.configure(with: vm)
                    }
                case .order, .emptyPositions, .emptyOrders:
                    break
                }
            }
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
