import UIKit

/// 第一屏：服务器列表 + 手动添加 IP。
final class ServerListVC: UIViewController, UITableViewDataSource, UITableViewDelegate {

    private let hintLabel = UILabel()
    private let table = UITableView(frame: .zero, style: .plain)
    private let footerView = UIView()
    private let rescanButton = UIButton(type: .system)
    private let manualButton = UIButton(type: .system)

    private var servers: [DlnaServer] = []
    private var scanning = false
    private var didAutoScan = false

    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = Theme.bg
        title = "DLNA 播放器"
        setupNav()
        setupViews()
    }

    override func viewWillAppear(_ animated: Bool) {
        super.viewWillAppear(animated)
        navigationController?.setNavigationBarHidden(false, animated: animated)
    }

    override func viewDidAppear(_ animated: Bool) {
        super.viewDidAppear(animated)
        if !didAutoScan {
            didAutoScan = true
            scan()
        }
    }

    override var preferredStatusBarStyle: UIStatusBarStyle {
        return .lightContent
    }

    private func setupNav() {
        guard let nav = navigationController?.navigationBar else { return }
        nav.barStyle = .black
        nav.isTranslucent = true
        nav.tintColor = Theme.accent
        nav.titleTextAttributes = [NSAttributedString.Key.foregroundColor: Theme.text]
        nav.setBackgroundImage(UIImage(), for: .default)
        nav.shadowImage = UIImage()
        nav.backIndicatorImage = UIImage()
        nav.backIndicatorTransitionMaskImage = UIImage()
    }

    private func setupViews() {
        hintLabel.textColor = Theme.sub
        hintLabel.font = Theme.font(13)
        hintLabel.numberOfLines = 2
        hintLabel.text = "准备搜索局域网内的 DLNA 服务器…"

        table.backgroundColor = .clear
        table.separatorColor = Theme.hairline
        table.separatorInset = UIEdgeInsets(top: 0, left: 16, bottom: 0, right: 16)
        table.indicatorStyle = .white
        table.dataSource = self
        table.delegate = self
        table.rowHeight = 56

        footerView.backgroundColor = .clear

        styleButton(rescanButton, title: "重新搜索", filled: true)
        styleButton(manualButton, title: "手动输入 IP", filled: false)
        rescanButton.addTarget(self, action: #selector(onRescan), for: .touchUpInside)
        manualButton.addTarget(self, action: #selector(onManual), for: .touchUpInside)

        view.addSubview(hintLabel)
        view.addSubview(table)
        view.addSubview(footerView)
        footerView.addSubview(rescanButton)
        footerView.addSubview(manualButton)
    }

    private func styleButton(_ b: UIButton, title: String, filled: Bool) {
        b.setTitle(title, for: .normal)
        b.titleLabel?.font = Theme.font(15, .medium)
        b.layer.cornerRadius = 9
        b.layer.masksToBounds = true
        if filled {
            b.backgroundColor = Theme.selected
            b.setTitleColor(.white, for: .normal)
        } else {
            b.backgroundColor = Theme.card
            b.setTitleColor(Theme.text, for: .normal)
        }
    }

    override func viewDidLayoutSubviews() {
        super.viewDidLayoutSubviews()
        let w = view.bounds.width
        let h = view.bounds.height
        var top: CGFloat = 8
        if let nav = navigationController, !nav.isNavigationBarHidden {
            top += nav.navigationBar.frame.maxY
        } else {
            top += view.safeAreaInsets.top
        }
        hintLabel.frame = CGRect(x: 16, y: top, width: w - 32, height: 36)
        let footerH: CGFloat = 54
        footerView.frame = CGRect(x: 0, y: h - view.safeAreaInsets.bottom - footerH, width: w, height: footerH)
        let bw = (w - 32 - 12) / 2
        rescanButton.frame = CGRect(x: 16, y: 4, width: bw, height: 44)
        manualButton.frame = CGRect(x: 16 + bw + 12, y: 4, width: bw, height: 44)
        table.frame = CGRect(x: 0, y: hintLabel.frame.maxY + 6, width: w,
                             height: footerView.frame.minY - (hintLabel.frame.maxY + 6) - 6)
        table.contentInset = UIEdgeInsets(top: 0, left: 0, bottom: 8, right: 0)
    }

    // MARK: - 扫描

    @objc private func onRescan() {
        scan()
    }

    private func scan() {
        if scanning { return }
        scanning = true
        servers = []
        table.reloadData()
        hintLabel.text = "正在搜索局域网内的 DLNA 服务器…"
        Async.work { [weak self] in
            let found = Ssdp.discover(timeout: 6)
            Async.main {
                guard let self = self else { return }
                self.scanning = false
                self.servers = found
                self.table.reloadData()
                if found.isEmpty {
                    self.hintLabel.text = "没找到媒体服务器。确认手机和 NAS 在同一网段，再点「重新搜索」。"
                } else {
                    self.hintLabel.text = "找到 \(found.count) 个服务器"
                    if found.count == 1 {
                        self.open(found[0])
                    }
                }
            }
        }
    }

    // MARK: - 手动 IP

    @objc private func onManual() {
        let alert = UIAlertController(title: "手动添加服务器",
                                      message: "输入 NAS 地址，例如 192.168.3.33:8200",
                                      preferredStyle: .alert)
        alert.addTextField { tf in
            tf.placeholder = "192.168.3.33:8200"
            tf.keyboardType = .numbersAndPunctuation
            tf.autocapitalizationType = .none
            tf.autocorrectionType = .no
        }
        alert.addAction(UIAlertAction(title: "取消", style: .cancel, handler: nil))
        alert.addAction(UIAlertAction(title: "连接", style: .default) { [weak self, weak alert] _ in
            let text = alert?.textFields?.first?.text ?? ""
            self?.connect(manual: text)
        })
        present(alert, animated: true, completion: nil)
    }

    private func connect(manual raw: String) {
        var text = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        if text.isEmpty { return }
        if !text.lowercased().hasPrefix("http") {
            text = "http://" + text
        }
        if !text.contains("rootDesc") && !text.contains("desc") {
            if text.hasSuffix("/") {
                text += "rootDesc.xml"
            } else {
                text += "/rootDesc.xml"
            }
        }
        let url = text
        hintLabel.text = "正在连接 \(url)…"
        Async.work { [weak self] in
            let server = UpnpClient.loadDescription(url)
            Async.main {
                guard let self = self else { return }
                if let s = server {
                    self.servers = [s]
                    self.table.reloadData()
                    self.hintLabel.text = "已连接 \(s.friendlyName)"
                    self.open(s)
                } else {
                    self.hintLabel.text = "连不上 \(url)。确认地址和端口，或改用自动搜索。"
                }
            }
        }
    }

    private func open(_ server: DlnaServer) {
        Prefs.setLastServer(server.controlUrl)
        let vc = BrowseVC(server: server, objectId: "0", pathTitles: [server.friendlyName])
        navigationController?.pushViewController(vc, animated: true)
    }

    // MARK: - 表格

    func tableView(_ tableView: UITableView, numberOfRowsInSection section: Int) -> Int {
        return servers.count
    }

    func tableView(_ tableView: UITableView, cellForRowAt indexPath: IndexPath) -> UITableViewCell {
        let id = "server"
        var cell = tableView.dequeueReusableCell(withIdentifier: id)
        if cell == nil {
            cell = UITableViewCell(style: .subtitle, reuseIdentifier: id)
            cell?.backgroundColor = Theme.card
            cell?.textLabel?.textColor = Theme.text
            cell?.textLabel?.font = Theme.font(16, .medium)
            cell?.detailTextLabel?.textColor = Theme.sub
            cell?.detailTextLabel?.font = Theme.font(12)
            let sel = UIView()
            sel.backgroundColor = Theme.cardDeep
            cell?.selectedBackgroundView = sel
        }
        let s = servers[indexPath.row]
        cell?.textLabel?.text = s.friendlyName
        var sub = s.modelName
        if let host = URL(string: s.location)?.host {
            sub = sub.isEmpty ? host : "\(sub) · \(host)"
        }
        cell?.detailTextLabel?.text = sub
        cell?.accessoryType = .disclosureIndicator
        return cell!
    }

    func tableView(_ tableView: UITableView, didSelectRowAt indexPath: IndexPath) {
        tableView.deselectRow(at: indexPath, animated: true)
        open(servers[indexPath.row])
    }
}
