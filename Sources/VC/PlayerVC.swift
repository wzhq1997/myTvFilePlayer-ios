import UIKit
import AVFoundation

/// 第三屏：AVPlayer 播放 + 手势。
/// 手势：单击显隐控件 / 双击暂停 / 左右滑 ±30 秒 / 上下滑换集。
final class PlayerVC: UIViewController,
                      UITableViewDataSource,
                      UITableViewDelegate,
                      UIGestureRecognizerDelegate {

    private let playlist: [MediaItem]
    private var index: Int
    private let dirTitle: String

    private var player: AVPlayer?
    private var playerLayer: AVPlayerLayer?
    private var timeObserver: Any?

    private let topBar = UIView()
    private let closeButton = UIButton(type: .system)
    private let titleLabel = UILabel()
    private let subLabel = UILabel()
    private let listButton = UIButton(type: .system)

    private let bottomBar = UIView()
    private let slider = UISlider()
    private let timeLabel = UILabel()
    private let playButton = UIButton(type: .system)

    private let centerHint = UILabel()
    private let spinner = UIActivityIndicatorView(style: .whiteLarge)

    private let listPanel = UIView()
    private var listTable: UITableView!

    private var controlsVisible = true
    private var listVisible = false
    private var isScrubbing = false
    private var startedPlayback = false
    private var didFail = false
    private var hintTimer: Timer?

    init(playlist: [MediaItem], index: Int, dirTitle: String) {
        self.playlist = playlist
        self.index = index
        self.dirTitle = dirTitle
        super.init(nibName: nil, bundle: nil)
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    deinit {
        NotificationCenter.default.removeObserver(self)
        if let t = timeObserver, let p = player {
            p.removeTimeObserver(t)
        }
        hintTimer?.invalidate()
    }

    // MARK: - 生命周期

    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = .black
        setupControls()
        setupGestures()
        setupListPanel()
        NotificationCenter.default.addObserver(self, selector: #selector(onItemEnd(_:)),
                                               name: .AVPlayerItemDidPlayToEndTime, object: nil)
        NotificationCenter.default.addObserver(self, selector: #selector(onItemFailed(_:)),
                                               name: .AVPlayerItemFailedToPlayToEndTime, object: nil)
        playAt(index, autoStart: false)
    }

    override func viewDidAppear(_ animated: Bool) {
        super.viewDidAppear(animated)
        player?.play()
    }

    override func viewWillDisappear(_ animated: Bool) {
        super.viewWillDisappear(animated)
        saveResume()
        player?.pause()
    }

    override var prefersStatusBarHidden: Bool {
        return !controlsVisible
    }

    override var preferredStatusBarStyle: UIStatusBarStyle {
        return .lightContent
    }

    override func viewDidLayoutSubviews() {
        super.viewDidLayoutSubviews()
        let w = view.bounds.width
        let h = view.bounds.height
        playerLayer?.frame = view.bounds

        var topInset: CGFloat = view.safeAreaInsets.top
        let bottomInset: CGFloat = view.safeAreaInsets.bottom
        if topInset < 20 { topInset = 20 }

        topBar.frame = CGRect(x: 0, y: 0, width: w, height: topInset + 56)
        closeButton.frame = CGRect(x: 8, y: topInset + 6, width: 44, height: 44)
        listButton.frame = CGRect(x: w - 52, y: topInset + 6, width: 44, height: 44)
        titleLabel.frame = CGRect(x: 56, y: topInset + 4, width: w - 112, height: 22)
        subLabel.frame = CGRect(x: 56, y: topInset + 26, width: w - 112, height: 16)

        let barH: CGFloat = bottomInset + 76
        bottomBar.frame = CGRect(x: 0, y: h - barH, width: w, height: barH)
        playButton.frame = CGRect(x: 8, y: bottomBar.bounds.height - bottomInset - 52, width: 44, height: 44)
        timeLabel.frame = CGRect(x: 56, y: bottomBar.bounds.height - bottomInset - 46, width: 130, height: 32)
        slider.frame = CGRect(x: 190, y: bottomBar.bounds.height - bottomInset - 40, width: w - 190 - 16, height: 20)

        spinner.center = CGPoint(x: w / 2, y: h / 2)
        centerHint.frame = CGRect(x: 40, y: h / 2 - 90, width: w - 80, height: 40)

        let panelH = min(h * 0.6, 460)
        let targetY = listVisible ? h - panelH : h
        listPanel.frame = CGRect(x: 0, y: targetY, width: w, height: panelH)
        listTable.frame = CGRect(x: 0, y: 44, width: w, height: panelH - 44)
    }

    // MARK: - 控件

    private func setupControls() {
        topBar.backgroundColor = UIColor(white: 0, alpha: 0.55)
        bottomBar.backgroundColor = UIColor(white: 0, alpha: 0.55)

        closeButton.setTitle("✕", for: .normal)
        closeButton.setTitleColor(.white, for: .normal)
        closeButton.titleLabel?.font = Theme.font(20, .medium)
        closeButton.addTarget(self, action: #selector(onClose), for: .touchUpInside)

        listButton.setTitle("☰", for: .normal)
        listButton.setTitleColor(.white, for: .normal)
        listButton.titleLabel?.font = Theme.font(20, .medium)
        listButton.addTarget(self, action: #selector(onToggleList), for: .touchUpInside)

        titleLabel.textColor = .white
        titleLabel.font = Theme.font(14, .medium)
        titleLabel.numberOfLines = 1
        titleLabel.lineBreakMode = .byTruncatingMiddle

        subLabel.textColor = UIColor(white: 0.75, alpha: 1)
        subLabel.font = Theme.font(11)
        subLabel.numberOfLines = 1

        slider.minimumTrackTintColor = Theme.accent
        slider.maximumTrackTintColor = UIColor(white: 1, alpha: 0.25)
        slider.minimumValue = 0
        slider.maximumValue = 1
        slider.value = 0
        slider.addTarget(self, action: #selector(onSliderDown), for: .touchDown)
        slider.addTarget(self, action: #selector(onSliderUp), for: [.touchUpInside, .touchUpOutside, .touchCancel])

        timeLabel.textColor = .white
        timeLabel.font = Theme.font(12)
        timeLabel.textAlignment = .left

        playButton.setTitle("暂停", for: .normal)
        playButton.setTitleColor(.white, for: .normal)
        playButton.titleLabel?.font = Theme.font(13, .medium)
        playButton.addTarget(self, action: #selector(onTogglePlay), for: .touchUpInside)

        spinner.color = .white
        spinner.hidesWhenStopped = true

        centerHint.textColor = .white
        centerHint.font = Theme.font(15, .medium)
        centerHint.textAlignment = .center
        centerHint.backgroundColor = UIColor(white: 0, alpha: 0.6)
        centerHint.layer.cornerRadius = 8
        centerHint.layer.masksToBounds = true
        centerHint.alpha = 0

        topBar.addSubview(closeButton)
        topBar.addSubview(titleLabel)
        topBar.addSubview(subLabel)
        topBar.addSubview(listButton)
        bottomBar.addSubview(playButton)
        bottomBar.addSubview(timeLabel)
        bottomBar.addSubview(slider)

        view.addSubview(topBar)
        view.addSubview(bottomBar)
        view.addSubview(spinner)
        view.addSubview(centerHint)
    }

    private func setupGestures() {
        let single = UITapGestureRecognizer(target: self, action: #selector(onSingleTap))
        single.delegate = self
        let double = UITapGestureRecognizer(target: self, action: #selector(onDoubleTap))
        double.numberOfTapsRequired = 2
        double.delegate = self
        single.require(toFail: double)

        let pan = UIPanGestureRecognizer(target: self, action: #selector(onPan(_:)))
        pan.delegate = self

        view.addGestureRecognizer(single)
        view.addGestureRecognizer(double)
        view.addGestureRecognizer(pan)
    }

    private func setupListPanel() {
        listPanel.backgroundColor = UIColor(red: 0.11, green: 0.12, blue: 0.13, alpha: 1)
        listPanel.layer.cornerRadius = 14
        listPanel.layer.maskedCorners = [.layerMinXMinYCorner, .layerMaxXMinYCorner]

        let head = UILabel(frame: CGRect(x: 16, y: 12, width: 200, height: 24))
        head.text = "播放列表"
        head.textColor = Theme.text
        head.font = Theme.font(15, .medium)
        head.tag = 101
        listPanel.addSubview(head)

        listTable = UITableView(frame: .zero, style: .plain)
        listTable.backgroundColor = .clear
        listTable.separatorColor = Theme.hairline
        listTable.indicatorStyle = .white
        listTable.dataSource = self
        listTable.delegate = self
        listTable.rowHeight = 48
        listPanel.addSubview(listTable)
        view.addSubview(listPanel)
    }

    // MARK: - 播放

    private func playAt(_ i: Int, autoStart: Bool) {
        if i < 0 || i >= playlist.count { return }
        if index != i || player?.currentItem == nil {
            saveResume()
        }
        index = i
        startedPlayback = false
        didFail = false

        let item = playlist[i]
        titleLabel.text = item.title
        subLabel.text = subTitle(item)
        timeLabel.text = "正在加载…"
        slider.value = 0
        spinner.startAnimating()
        spinner.isHidden = false

        guard let url = URL(string: item.resUrl) else {
            showHint("地址无效")
            return
        }
        let playerItem = AVPlayerItem(url: url)

        if let p = player {
            p.replaceCurrentItem(with: playerItem)
            p.play()
        } else {
            let p = AVPlayer(playerItem: playerItem)
            p.actionAtItemEnd = .pause
            player = p
            let layer = AVPlayerLayer(player: p)
            layer.videoGravity = .resizeAspect
            layer.frame = view.bounds
            view.layer.insertSublayer(layer, at: 0)
            playerLayer = layer
            addTimeObserver(p)
            p.play()
        }
        listTable.reloadData()
        scrollListToCurrent()
    }

    private func addTimeObserver(_ p: AVPlayer) {
        let interval = CMTime(seconds: 0.4, preferredTimescale: 600)
        timeObserver = p.addPeriodicTimeObserver(forInterval: interval, queue: .main) { [weak self] _ in
            self?.tick()
        }
    }

    private func tick() {
        guard let p = player, let item = p.currentItem else { return }
        switch item.status {
        case .failed:
            if !didFail {
                didFail = true
                spinner.stopAnimating()
                onPlaybackFailed(item)
            }
        case .readyToPlay:
            if !startedPlayback {
                startedPlayback = true
                spinner.stopAnimating()
                let resume = Prefs.position(for: playlist[index].resUrl)
                if resume > 0 && resume < 24 * 3600 * 1000 {
                    p.seek(to: CMTime(seconds: Double(resume) / 1000.0, preferredTimescale: 600))
                    showHint("从 \(Util.formatTime(resume)) 继续")
                }
                p.play()
                updatePlayButton()
            }
            updateProgress()
        default:
            updateProgress()
        }
    }

    private func updateProgress() {
        guard let p = player, let item = p.currentItem else { return }
        let cur = CMTimeGetSeconds(p.currentTime())
        let dur = CMTimeGetSeconds(item.duration)
        if cur.isFinite && cur >= 0 {
            timeLabel.text = Util.formatTime(Int(cur * 1000))
        }
        if dur.isFinite && dur > 0 {
            if !isScrubbing {
                slider.value = Float(cur / dur)
            }
            timeLabel.text = Util.formatTime(Int(cur * 1000)) + " / " + Util.formatTime(Int(dur * 1000))
        }
    }

    private func onPlaybackFailed(_ item: AVPlayerItem) {
        let msg = item.error?.localizedDescription ?? "未知错误"
        showHint("播放失败：\(msg)")
        DispatchQueue.main.asyncAfter(deadline: .now() + 2.5) { [weak self] in
            guard let self = self else { return }
            if self.index + 1 < self.playlist.count {
                self.playAt(self.index + 1, autoStart: true)
            }
        }
    }

    @objc private func onItemEnd(_ note: Notification) {
        guard let obj = note.object as? AVPlayerItem, obj === player?.currentItem else { return }
        Prefs.clear(url: playlist[index].resUrl)
        if index + 1 < playlist.count {
            playAt(index + 1, autoStart: true)
        } else {
            showHint("播放完毕")
            updatePlayButton()
        }
    }

    @objc private func onItemFailed(_ note: Notification) {
        guard let obj = note.object as? AVPlayerItem, obj === player?.currentItem else { return }
        onPlaybackFailed(obj)
    }

    private func saveResume() {
        guard let p = player, let item = p.currentItem, index < playlist.count else { return }
        let cur = CMTimeGetSeconds(p.currentTime())
        let dur = CMTimeGetSeconds(item.duration)
        guard cur.isFinite, dur.isFinite, cur > 0 else { return }
        Prefs.save(url: playlist[index].resUrl,
                   positionMs: Int(cur * 1000),
                   durationMs: Int(dur * 1000))
    }

    private func subTitle(_ item: MediaItem) -> String {
        var parts: [String] = []
        if !dirTitle.isEmpty {
            parts.append(dirTitle)
        }
        parts.append("第 \(index + 1)/\(playlist.count) 集")
        if item.durationMs > 0 {
            parts.append(Util.formatTime(item.durationMs))
        }
        return parts.joined(separator: " · ")
    }

    // MARK: - 交互

    @objc private func onClose() {
        saveResume()
        player?.pause()
        dismiss(animated: true, completion: nil)
    }

    @objc private func onTogglePlay() {
        guard let p = player else { return }
        if p.rate > 0 {
            p.pause()
        } else {
            if let item = p.currentItem, item.status == .readyToPlay {
                p.play()
            }
        }
        updatePlayButton()
    }

    private func updatePlayButton() {
        let playing = (player?.rate ?? 0) > 0
        playButton.setTitle(playing ? "暂停" : "播放", for: .normal)
    }

    @objc private func onSliderDown() {
        isScrubbing = true
    }

    @objc private func onSliderUp() {
        guard let p = player, let item = p.currentItem else {
            isScrubbing = false
            return
        }
        let dur = CMTimeGetSeconds(item.duration)
        if dur.isFinite && dur > 0 {
            let target = Double(slider.value) * dur
            p.seek(to: CMTime(seconds: target, preferredTimescale: 600))
        }
        isScrubbing = false
    }

    @objc private func onSingleTap() {
        controlsVisible = !controlsVisible
        UIView.animate(withDuration: 0.2, animations: {
            self.topBar.alpha = self.controlsVisible ? 1 : 0
            self.bottomBar.alpha = self.controlsVisible ? 1 : 0
        })
        setNeedsStatusBarAppearanceUpdate()
    }

    @objc private func onDoubleTap() {
        onTogglePlay()
        showHint((player?.rate ?? 0) > 0 ? "播放" : "暂停")
    }

    @objc private func onPan(_ g: UIPanGestureRecognizer) {
        let t = g.translation(in: view)
        if g.state == .ended {
            if abs(t.x) > abs(t.y) {
                if abs(t.x) > 40 {
                    seek(by: t.x > 0 ? 30 : -30)
                }
            } else {
                if t.y < -40 {
                    if index + 1 < playlist.count {
                        playAt(index + 1, autoStart: true)
                        showHint("下一集 \(index + 1)/\(playlist.count)")
                    } else {
                        showHint("已经是最后一集")
                    }
                } else if t.y > 40 {
                    if index > 0 {
                        playAt(index - 1, autoStart: true)
                        showHint("上一集 \(index + 1)/\(playlist.count)")
                    } else {
                        showHint("已经是第一集")
                    }
                }
            }
            g.setTranslation(.zero, in: view)
        }
    }

    private func seek(by seconds: Double) {
        guard let p = player, let item = p.currentItem else { return }
        let cur = CMTimeGetSeconds(p.currentTime())
        var target = (cur.isFinite ? cur : 0) + seconds
        let dur = CMTimeGetSeconds(item.duration)
        if dur.isFinite && dur > 0 {
            target = min(max(0, target), max(0, dur - 0.5))
        } else {
            target = max(0, target)
        }
        p.seek(to: CMTime(seconds: target, preferredTimescale: 600))
        showHint((seconds > 0 ? "＋" : "－") + "30 秒")
    }

    @objc private func onToggleList() {
        listVisible = !listVisible
        listTable.reloadData()
        scrollListToCurrent()
        let h = view.bounds.height
        let w = view.bounds.width
        let panelH = min(h * 0.6, 460)
        UIView.animate(withDuration: 0.25, animations: {
            self.listPanel.frame = CGRect(x: 0, y: self.listVisible ? h - panelH : h,
                                          width: w, height: panelH)
        })
    }

    private func scrollListToCurrent() {
        if index >= 0 && index < playlist.count {
            listTable.scrollToRow(at: IndexPath(row: index, section: 0), at: .middle, animated: false)
        }
    }

    private func showHint(_ text: String) {
        centerHint.text = text
        centerHint.alpha = 1
        hintTimer?.invalidate()
        hintTimer = Timer.scheduledTimer(withTimeInterval: 1.2, repeats: false) { [weak self] _ in
            UIView.animate(withDuration: 0.3, animations: {
                self?.centerHint.alpha = 0
            })
        }
    }

    // MARK: - 手势优先级：别抢 UISlider / UIButton

    func gestureRecognizer(_ gestureRecognizer: UIGestureRecognizer,
                           shouldReceive touch: UITouch) -> Bool {
        if let v = touch.view {
            if v is UIControl { return false }
            if v.superview is UITableViewCell { return false }
            if v.isInside(listPanel) { return false }
            if v.isInside(topBar) || v.isInside(bottomBar) { return false }
        }
        return true
    }

    // MARK: - 播放列表

    func tableView(_ tableView: UITableView, numberOfRowsInSection section: Int) -> Int {
        return playlist.count
    }

    func tableView(_ tableView: UITableView, cellForRowAt indexPath: IndexPath) -> UITableViewCell {
        let id = "pl"
        var cell = tableView.dequeueReusableCell(withIdentifier: id)
        if cell == nil {
            cell = UITableViewCell(style: .subtitle, reuseIdentifier: id)
            cell?.backgroundColor = .clear
            cell?.textLabel?.textColor = Theme.text
            cell?.textLabel?.font = Theme.font(13)
            cell?.detailTextLabel?.textColor = Theme.sub
            cell?.detailTextLabel?.font = Theme.font(10)
            let sel = UIView()
            sel.backgroundColor = UIColor(white: 1, alpha: 0.06)
            cell?.selectedBackgroundView = sel
        }
        let item = playlist[indexPath.row]
        cell?.textLabel?.text = "\(indexPath.row + 1). \(item.title)"
        var sub: [String] = []
        if item.durationMs > 0 { sub.append(Util.formatTime(item.durationMs)) }
        let size = Util.formatSize(item.size)
        if !size.isEmpty { sub.append(size) }
        cell?.detailTextLabel?.text = sub.joined(separator: " · ")
        cell?.textLabel?.textColor = indexPath.row == index ? Theme.accent : Theme.text
        return cell!
    }

    func tableView(_ tableView: UITableView, didSelectRowAt indexPath: IndexPath) {
        tableView.deselectRow(at: indexPath, animated: false)
        if indexPath.row != index {
            playAt(indexPath.row, autoStart: true)
        }
        onToggleList()
    }
}

private extension UIView {
    /// 自己是否位于 other 的子树里（不含相等判断以外的情况）
    func isInside(_ other: UIView) -> Bool {
        var v: UIView? = self
        while let cur = v {
            if cur === other { return true }
            v = cur.superview
        }
        return false
    }
}
