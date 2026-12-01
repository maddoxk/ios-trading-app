import RxCocoa
import RxSwift
import UIKit

/// Modal sheet allowing the user to search and add tickers from the simulated universe.
final class WatchlistAddViewController: UIViewController {

    private let presenter: WatchlistPresenterProtocol
    private let disposeBag = DisposeBag()

    private let tableView = UITableView(frame: .zero, style: .plain)
    private let searchController = UISearchController(searchResultsController: nil)
    private var items: [WatchlistUniverseItem] = []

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
        bind()
    }

    private func setupUI() {
        title = "Add Ticker"
        view.backgroundColor = Theme.Color.surfaceGround

        navigationItem.rightBarButtonItem = UIBarButtonItem(
            title: "Done",
            style: .done,
            target: self,
            action: #selector(didTapDone)
        )

        searchController.obscuresBackgroundDuringPresentation = false
        searchController.searchBar.placeholder = "Search symbol, company, or sector"
        searchController.searchBar.searchTextField.backgroundColor = Theme.Color.surfaceField
        searchController.searchBar.searchTextField.textColor = Theme.Color.textPrimary
        navigationItem.searchController = searchController
        navigationItem.hidesSearchBarWhenScrolling = false
        definesPresentationContext = true

        tableView.backgroundColor = Theme.Color.surfaceGround
        tableView.separatorColor = Theme.Color.borderSubtle
        tableView.register(UITableViewCell.self, forCellReuseIdentifier: "UniverseCell")
        tableView.dataSource = self
        tableView.delegate = self
        view.addSubview(tableView)
        tableView.pinToSafeArea(of: view)
    }

    private func bind() {
        searchController.searchBar.rx.text.orEmpty
            .distinctUntilChanged()
            .subscribe(onNext: { [weak self] query in
                self?.presenter.updateSearchQuery(query)
            })
            .disposed(by: disposeBag)

        presenter.universeItemsDriver
            .drive(onNext: { [weak self] items in
                self?.items = items
                self?.tableView.reloadData()
            })
            .disposed(by: disposeBag)
    }

    @objc private func didTapDone() {
        presenter.updateSearchQuery("")
        dismiss(animated: true)
    }
}

extension WatchlistAddViewController: UITableViewDataSource, UITableViewDelegate {

    func tableView(_ tableView: UITableView, numberOfRowsInSection section: Int) -> Int {
        items.count
    }

    func tableView(_ tableView: UITableView, cellForRowAt indexPath: IndexPath) -> UITableViewCell {
        let cell = tableView.dequeueReusableCell(withIdentifier: "UniverseCell", for: indexPath)
        let item = items[indexPath.row]

        var config = cell.defaultContentConfiguration()
        config.text = "\(item.symbol) · \(item.name)"
        config.textProperties.font = Theme.Font.title
        config.textProperties.color = Theme.Color.textPrimary
        config.secondaryText = item.sector
        config.secondaryTextProperties.font = Theme.Font.small
        config.secondaryTextProperties.color = Theme.Color.textSecondary
        cell.contentConfiguration = config

        cell.backgroundColor = Theme.Color.surfacePanel
        cell.selectionStyle = item.isInWatchlist ? .none : .default

        let tag = MeridianTagView()
        if item.isInWatchlist {
            tag.configure(text: "Tracked", intent: .success, showDot: true)
        } else {
            tag.configure(text: "Add", intent: .neutral, showDot: false)
        }
        tag.sizeToFit()
        let fitting = tag.systemLayoutSizeFitting(UIView.layoutFittingCompressedSize)
        tag.frame = CGRect(origin: .zero, size: fitting)
        cell.accessoryView = tag
        cell.accessibilityIdentifier = "universe_cell_\(item.symbol)"

        return cell
    }

    func tableView(_ tableView: UITableView, didSelectRowAt indexPath: IndexPath) {
        tableView.deselectRow(at: indexPath, animated: true)
        let item = items[indexPath.row]
        guard !item.isInWatchlist else { return }
        TactileFeedback.notify(.success)
        presenter.didAddTicker(symbol: item.symbol)
    }
}
