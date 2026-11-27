import UIKit

/// 第二屏：目录浏览（网格）+ 分页加载。
final class BrowseVC: UIViewController,
                      UICollectionViewDataSource,
                      UICollectionViewDelegate,
                      UICollectionViewDelegateFlowLayout {

    private let server: DlnaServer
    private let objectId: String
    private var pathTitles: [String]

    private var items: [MediaItem] = []
    private var totalMatches = 0
    private var loading = false
    private var reachedEnd = false
    private let pageSize = 100

    private var collection: UICollectionView!
    private let titleLabel = UILabel()
    private let countLabel = UILabel()
    private let footerHint = UILabel()

    init(server: DlnaServer, objectId: String, pathTitles: [String]) {
        self.server = server
        self.objectId = objectId
        self.pathTitles = pathTitles
        super.init(nibName: nil, bundle: nil)
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = Theme.bg
        setupTitle()
        setupViews()
        load(reset: true)
    }

    override var preferredStatusBarStyle: UIStatusBarStyle {
        return .lightContent
    }

    private func setupTitle() {
        titleLabel.text = pathTitles.last ?? server.friendlyName
        titleLabel.textColor = Theme.text
        titleLabel.font = Theme.font(15, .semibold)
        titleLabel.textAlignment = .center
        titleLabel.lineBreakMode = .byTruncatingMiddle

        countLabel.textColor = Theme.sub
        countLabel.font = Theme.font(10)
        countLabel.textAlignment = .center
        countLabel.text = "读取中…"

        let box = UIView(frame: CGRect(x: 0, y: 0, width: 220, height: 40))
        titleLabel.frame = CGRect(x: 0, y: 0, width: 220, height: 22)
        countLabel.frame = CGRect(x: 0, y: 21, width: 220, height: 14)
        box.addSubview(titleLabel)
        box.addSubview(countLabel)
        navigationItem.titleView = box
    }

    private func setupViews() {
        let layout = UICollectionViewFlowLayout()
        layout.minimumLineSpacing = 10
        layout.minimumInteritemSpacing = 10
        layout.sectionInset = UIEdgeInsets(top: 10, left: 12, bottom: 10, right: 12)

        collection = UICollectionView(frame: .zero, collectionViewLayout: layout)
        collection.backgroundColor = .clear
        collection.alwaysBounceVertical = true
        collection.indicatorStyle = .white
        collection.dataSource = self
        collection.delegate = self
        collection.register(CardCell.self, forCellWithReuseIdentifier: CardCell.reuseId)

        let refresh = UIRefreshControl()
        refresh.tintColor = Theme.sub
        refresh.addTarget(self, action: #selector(onPull), for: .valueChanged)
        collection.refreshControl = refresh

        footerHint.textColor = Theme.hint
        footerHint.font = Theme.font(11)
        footerHint.textAlignment = .center

        view.addSubview(collection)
        view.addSubview(footerHint)
    }

    override func viewDidLayoutSubviews() {
        super.viewDidLayoutSubviews()
        let w = view.bounds.width
        let h = view.bounds.height
        let top: CGFloat = 0
        let bottomInset: CGFloat = view.safeAreaInsets.bottom
        let footerH: CGFloat = 22
        footerHint.frame = CGRect(x: 8, y: h - bottomInset - footerH, width: w - 16, height: footerH)
        collection.frame = CGRect(x: 0, y: top, width: w, height: footerHint.frame.minY)
    }

    // MARK: - 数据

    private var hasParentRow: Bool {
        return pathTitles.count > 1
    }

    private func numberOfMediaRows() -> Int {
        return items.count + (hasParentRow ? 1 : 0)
    }

    private func item(at indexPath: IndexPath) -> MediaItem? {
        let i = indexPath.item - (hasParentRow ? 1 : 0)
        if i < 0 || i >= items.count { return nil }
        return items[i]
    }

    private func playable() -> [MediaItem] {
        return items.filter { $0.isVideo || $0.isAudio }
    }

    @objc private func onPull() {
        reachedEnd = false
        load(reset: true)
    }

    private func load(reset: Bool) {
        if loading { return }
        if !reset && reachedEnd { return }
        loading = true
        updateFooter()

        let start = reset ? 0 : items.count
        Async.work { [weak self] in
            guard let self = self else { return }
            let result = UpnpClient.browse(self.server, objectId: self.objectId,
                                           startIndex: start, requestCount: self.pageSize)
            Async.main {
                self.loading = false
                if let rc = self.collection.refreshControl, rc.isRefreshing {
                    rc.endRefreshing()
                }
                guard let r = result else {
                    self.footerHint.text = "读取失败：下拉重试"
                    return
                }
                self.totalMatches = r.totalMatches
                var merged = reset ? [MediaItem]() : self.items
                merged.append(contentsOf: r.items)
                // 服务器返回顺序不可信，整体按自然序重排
                self.items = MediaItem.sorted(merged)
                if r.numberReturned <= 0 || r.items.isEmpty {
                    self.reachedEnd = true
                }
                if self.items.count >= self.totalMatches && self.totalMatches > 0 {
                    self.reachedEnd = true
                }
                self.collection.reloadData()
                self.updateHeader()
                self.updateFooter()
            }
        }
    }

    private func updateHeader() {
        if items.isEmpty {
            countLabel.text = "空目录"
            return
        }
        var media = 0
        for it in items where !it.isContainer { media += 1 }
        if media > 0 {
            countLabel.text = "共 \(items.count) 项（\(media) 个媒体，按名称排序）"
        } else {
            countLabel.text = "共 \(items.count) 项（全是目录）"
        }
    }

    private func updateFooter() {
        if loading {
            footerHint.text = "正在读取…"
            return
        }
        if items.isEmpty {
            footerHint.text = pathTitles.count > 1 ? "这个目录是空的" : ""
            return
        }
        if !reachedEnd {
            footerHint.text = "已加载 \(items.count)/\(totalMatches) · 上滑加载更多"
        } else {
            footerHint.text = "点按打开或播放 · 播放中左右 ±30 秒、上下换集"
        }
    }

    // MARK: - 点击

    private func open(_ item: MediaItem) {
        if item.isContainer {
            let vc = BrowseVC(server: server, objectId: item.id,
                              pathTitles: pathTitles + [item.title])
            navigationController?.pushViewController(vc, animated: true)
            return
        }
        if item.isImage {
            toast("暂不支持播放图片，只能浏览")
            return
        }
        let list = playable()
        guard let idx = list.firstIndex(where: { $0.id == item.id }) else {
            toast("这一项没有可播放地址")
            return
        }
        let vc = PlayerVC(playlist: list, index: idx, dirTitle: pathTitles.last ?? "")
        vc.modalPresentationStyle = .fullScreen
        vc.modalTransitionStyle = .crossDissolve
        present(vc, animated: true, completion: nil)
    }

    private func toast(_ s: String) {
        let label = UILabel()
        label.text = s
        label.textColor = .white
        label.font = Theme.font(13)
        label.textAlignment = .center
        label.backgroundColor = UIColor(white: 0, alpha: 0.8)
        label.numberOfLines = 2
        label.layer.cornerRadius = 8
        label.layer.masksToBounds = true
        let w = view.bounds.width - 80
        label.frame = CGRect(x: 40, y: view.bounds.height - 150, width: w, height: 40)
        label.alpha = 0
        view.addSubview(label)
        UIView.animate(withDuration: 0.2, animations: {
            label.alpha = 1
        }, completion: { _ in
            UIView.animate(withDuration: 0.3, delay: 1.2, options: [], animations: {
                label.alpha = 0
            }, completion: { _ in
                label.removeFromSuperview()
            })
        })
    }

    // MARK: - UICollectionView

    func collectionView(_ collectionView: UICollectionView, numberOfItemsInSection section: Int) -> Int {
        return numberOfMediaRows()
    }

    func collectionView(_ collectionView: UICollectionView,
                        cellForItemAt indexPath: IndexPath) -> UICollectionViewCell {
        let cell = collectionView.dequeueReusableCell(withReuseIdentifier: CardCell.reuseId,
                                                     for: indexPath) as! CardCell
        if hasParentRow && indexPath.item == 0 {
            cell.bindAction(title: "… 返回上一级", subtitle: "", kind: .folder)
            return cell
        }
        if let item = item(at: indexPath) {
            cell.bind(item, subtitle: subtitle(of: item))
        }
        return cell
    }

    func collectionView(_ collectionView: UICollectionView, didSelectItemAt indexPath: IndexPath) {
        collectionView.deselectItem(at: indexPath, animated: false)
        if hasParentRow && indexPath.item == 0 {
            navigationController?.popViewController(animated: true)
            return
        }
        if let item = item(at: indexPath) {
            open(item)
        }
    }

    func collectionView(_ collectionView: UICollectionView,
                        layout collectionViewLayout: UICollectionViewLayout,
                        sizeForItemAt indexPath: IndexPath) -> CGSize {
        let w = collectionView.bounds.width
        let side: CGFloat = 12
        let gap: CGFloat = 10
        let cols: CGFloat = w > 500 ? 5 : 3
        let cellW = floor((w - side * 2 - gap * (cols - 1)) / cols)
        return CGSize(width: cellW, height: 116)
    }

    func scrollViewDidScroll(_ scrollView: UIScrollView) {
        if loading || reachedEnd { return }
        let offset = scrollView.contentOffset.y
        let visible = scrollView.bounds.height
        let total = scrollView.contentSize.height
        if total > 0 && offset + visible > total - 240 {
            load(reset: false)
        }
    }

    private func subtitle(of item: MediaItem) -> String {
        if item.isContainer {
            return item.childCount > 0 ? "目录 \(item.childCount) 项" : "目录"
        }
        var parts: [String] = []
        if item.isVideo {
            parts.append("视频")
        } else if item.isAudio {
            parts.append("音频")
        } else if item.isImage {
            parts.append("图片")
        } else {
            parts.append("文件")
        }
        if item.durationMs > 0 {
            parts.append(Util.formatTime(item.durationMs))
        }
        let size = Util.formatSize(item.size)
        if !size.isEmpty {
            parts.append(size)
        }
        let resume = Prefs.position(for: item.resUrl)
        if resume > 0 {
            parts.append("上次 \(Util.formatTime(resume))")
        }
        return parts.joined(separator: " · ")
    }
}
