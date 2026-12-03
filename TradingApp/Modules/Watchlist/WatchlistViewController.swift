import RxCocoa
import RxSwift
import UIKit

final class WatchlistViewController: UIViewController, WatchlistViewProtocol {

    private let presenter: WatchlistPresenterProtocol
    private let disposeBag = DisposeBag()

    private let tableView = UITableView(frame: .zero, style: .plain)
    private let refreshControl = UIRefreshControl()
    private let emptyStateView = MeridianEmptyStateView()
    private let statusHeaderView = UIView()
    private let statusTag = MeridianTagView()

    private var dataSource: UITableViewDiffableDataSource<Int, String>!
    private var viewModelsBySymbol: [String: WatchlistRowViewModel] = [:]

    init(presenter: WatchlistPresenterProtocol) {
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
        title = "Watchlist"
        view.backgroundColor = Theme.Color.surfaceGround

        let addButton = UIBarButtonItem(
            image: UIImage(systemName: "plus"),
            style: .plain,
            target: nil,
            action: nil
        )
        addButton.accessibilityLabel = "Add ticker to watchlist"
        addButton.accessibilityIdentifier = "watchlist_add_button"
        navigationItem.rightBarButtonItem = addButton

        addButton.rx.tap
            .subscribe(onNext: { [weak self] in
                TactileFeedback.impact(.light)
                self?.presenter.didTapAddButton()
            })
            .disposed(by: disposeBag)

        statusTag.configure(text: "Simulated · Live", intent: .success, showDot: true)
        statusHeaderView.backgroundColor = Theme.Color.surfaceGround
        statusHeaderView.addSubview(statusTag)
        statusTag.translatesAutoresizingMaskIntoConstraints = false
        NSLayoutConstraint.activate([
            statusTag.leadingAnchor.constraint(equalTo: statusHeaderView.leadingAnchor, constant: Theme.Space.s4),
            statusTag.topAnchor.constraint(equalTo: statusHeaderView.topAnchor, constant: Theme.Space.s2),
            statusTag.bottomAnchor.constraint(equalTo: statusHeaderView.bottomAnchor, constant: -Theme.Space.s2)
        ])
        statusHeaderView.frame = CGRect(x: 0, y: 0, width: 320, height: 40)

        tableView.backgroundColor = Theme.Color.surfaceGround
        tableView.separatorColor = Theme.Color.borderSubtle
        tableView.separatorInset = UIEdgeInsets(top: 0, left: Theme.Space.s4, bottom: 0, right: Theme.Space.s4)
        tableView.rowHeight = UITableView.automaticDimension
        tableView.estimatedRowHeight = 62
        tableView.tableHeaderView = statusHeaderView
        tableView.tableFooterView = UIView()
        tableView.register(WatchlistCell.self, forCellReuseIdentifier: WatchlistCell.reuseIdentifier)
        tableView.delegate = self
        tableView.dragInteractionEnabled = true
        tableView.dragDelegate = self
        tableView.dropDelegate = self

        refreshControl.tintColor = Theme.Color.accent
        refreshControl.attributedTitle = NSAttributedString(
            string: "Pull to reset trading day",
            attributes: [.foregroundColor: Theme.Color.textSecondary, .font: Theme.Font.small]
        )
        tableView.refreshControl = refreshControl

        view.addSubview(tableView)
        tableView.pinToSafeArea(of: view)

        emptyStateView.configure(
            title: "No tickers in watchlist",
            message: "Add symbols from the simulated market to monitor live prices and charts.",
            actionTitle: "Add Ticker",
            actionIdentifier: "watchlist_empty_add_button"
        ) { [weak self] in
            self?.presenter.didTapAddButton()
        }
        emptyStateView.isHidden = true
        view.addSubview(emptyStateView)
        emptyStateView.pinToSafeArea(of: view)
    }

    private func configureDataSource() {
        dataSource = UITableViewDiffableDataSource<Int, String>(tableView: tableView) { [weak self] tableView, indexPath, symbol in
            guard let cell = tableView.dequeueReusableCell(
                withIdentifier: WatchlistCell.reuseIdentifier,
                for: indexPath
            ) as? WatchlistCell else {
                return UITableViewCell()
            }
            if let vm = self?.viewModelsBySymbol[symbol] {
                cell.configure(with: vm, animateFlash: false)
            }
            return cell
        }
        dataSource.defaultRowAnimation = .fade
    }

    private func bind() {
        presenter.rowsDriver
            .drive(onNext: { [weak self] rows in
                self?.apply(rows: rows)
            })
            .disposed(by: disposeBag)

        presenter.isEmptyDriver
            .drive(onNext: { [weak self] isEmpty in
                self?.emptyStateView.isHidden = !isEmpty
                self?.tableView.isHidden = isEmpty
            })
            .disposed(by: disposeBag)

        refreshControl.rx.controlEvent(.valueChanged)
            .subscribe(onNext: { [weak self] in
                TactileFeedback.impact(.light)
                self?.presenter.didPullToRefresh()
                self?.refreshControl.endRefreshing()
            })
            .disposed(by: disposeBag)
    }

    private func apply(rows: [WatchlistRowViewModel]) {
        let symbols = rows.map(\.symbol)
        let currentSymbols = dataSource.snapshot().itemIdentifiers
        for vm in rows {
            viewModelsBySymbol[vm.symbol] = vm
        }

        if symbols != currentSymbols {
            var snapshot = NSDiffableDataSourceSnapshot<Int, String>()
            snapshot.appendSections([0])
            snapshot.appendItems(symbols, toSection: 0)
            dataSource.apply(snapshot, animatingDifferences: !currentSymbols.isEmpty)
        } else {
            // Update visible cells directly so CABasicAnimation price flashes play smoothly without row reloads.
            for indexPath in tableView.indexPathsForVisibleRows ?? [] {
                guard let symbol = dataSource.itemIdentifier(for: indexPath),
                      let vm = viewModelsBySymbol[symbol],
                      let cell = tableView.cellForRow(at: indexPath) as? WatchlistCell else { continue }
                cell.configure(with: vm, animateFlash: true)
            }
        }
    }
}

extension WatchlistViewController: UITableViewDragDelegate, UITableViewDropDelegate {

    func tableView(
        _ tableView: UITableView,
        itemsForBeginning session: UIDragSession,
        at indexPath: IndexPath
    ) -> [UIDragItem] {
        guard let symbol = dataSource.itemIdentifier(for: indexPath) else { return [] }
        TactileFeedback.impact(.light)
        let provider = NSItemProvider(object: symbol as NSString)
        let item = UIDragItem(itemProvider: provider)
        item.localObject = symbol
        return [item]
    }

    func tableView(
        _ tableView: UITableView,
        dropSessionDidUpdate session: UIDropSession,
        withDestinationIndexPath destinationIndexPath: IndexPath?
    ) -> UITableViewDropProposal {
        guard tableView.hasActiveDrag else {
            return UITableViewDropProposal(operation: .forbidden)
        }
        return UITableViewDropProposal(operation: .move, intent: .insertAtDestinationIndexPath)
    }

    func tableView(_ tableView: UITableView, performDropWith coordinator: UITableViewDropCoordinator) {
        guard let destinationIndexPath = coordinator.destinationIndexPath,
              let dragItem = coordinator.items.first,
              let sourceIndexPath = dragItem.sourceIndexPath,
              let movedSymbol = dataSource.itemIdentifier(for: sourceIndexPath) else {
            return
        }

        var snapshot = dataSource.snapshot()
        var items = snapshot.itemIdentifiers
        guard sourceIndexPath.row < items.count, destinationIndexPath.row <= items.count else { return }

        items.remove(at: sourceIndexPath.row)
        let targetIndex = min(destinationIndexPath.row, items.count)
        items.insert(movedSymbol, at: targetIndex)

        snapshot.deleteAllItems()
        snapshot.appendSections([0])
        snapshot.appendItems(items, toSection: 0)
        dataSource.apply(snapshot, animatingDifferences: true)

        TactileFeedback.selection()
        presenter.didReorderTickers(symbols: items)
        coordinator.drop(dragItem.dragItem, toRowAt: IndexPath(row: targetIndex, section: 0))
    }
}

extension WatchlistViewController: UITableViewDelegate {

    func tableView(_ tableView: UITableView, didSelectRowAt indexPath: IndexPath) {
        tableView.deselectRow(at: indexPath, animated: true)
        guard let symbol = dataSource.itemIdentifier(for: indexPath) else { return }
        TactileFeedback.selection()
        presenter.didSelectTicker(symbol: symbol)
    }

    func tableView(
        _ tableView: UITableView,
        trailingSwipeActionsConfigurationForRowAt indexPath: IndexPath
    ) -> UISwipeActionsConfiguration? {
        guard let symbol = dataSource.itemIdentifier(for: indexPath) else { return nil }
        let removeAction = UIContextualAction(style: .destructive, title: "Remove") { [weak self] _, _, completion in
            TactileFeedback.impact(.medium)
            self?.presenter.didRemoveTicker(symbol: symbol)
            completion(true)
        }
        removeAction.backgroundColor = Theme.Color.actionDanger
        return UISwipeActionsConfiguration(actions: [removeAction])
    }
}
