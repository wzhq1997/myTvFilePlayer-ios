import UIKit

/// 与 Android 版同一套视觉语言：深灰底 + 灰卡片 + 蓝色选中。
enum Theme {

    static let bg = UIColor(red: 0.10, green: 0.10, blue: 0.11, alpha: 1)
    static let card = UIColor(red: 0.20, green: 0.21, blue: 0.22, alpha: 1)
    static let cardDeep = UIColor(red: 0.15, green: 0.16, blue: 0.17, alpha: 1)
    static let selected = UIColor(red: 0.11, green: 0.44, blue: 0.85, alpha: 1)
    static let text = UIColor(white: 0.93, alpha: 1)
    static let sub = UIColor(white: 0.62, alpha: 1)
    static let hint = UIColor(white: 0.45, alpha: 1)
    static let accent = UIColor(red: 0.29, green: 0.62, blue: 0.98, alpha: 1)
    static let hairline = UIColor(white: 1, alpha: 0.08)

    static func font(_ size: CGFloat, _ weight: UIFont.Weight = .regular) -> UIFont {
        return UIFont.systemFont(ofSize: size, weight: weight)
    }

    static func roundRect(_ r: CGRect, radius: CGFloat) -> UIBezierPath {
        return UIBezierPath(roundedRect: r, cornerRadius: radius)
    }
}

/// 代码画的小图标（iOS 12 没有 SF Symbols）。
final class MediaIconView: UIView {

    enum Kind {
        case folder
        case video
        case audio
        case image
    }

    var kind: Kind = .video {
        didSet { setNeedsDisplay() }
    }

    override init(frame: CGRect) {
        super.init(frame: frame)
        backgroundColor = .clear
        isOpaque = false
        contentMode = .redraw
    }

    required init?(coder: NSCoder) {
        super.init(coder: coder)
        backgroundColor = .clear
        isOpaque = false
        contentMode = .redraw
    }

    override func draw(_ rect: CGRect) {
        guard let ctx = UIGraphicsGetCurrentContext() else { return }
        let s = min(rect.width, rect.height)
        let ox = (rect.width - s) / 2
        let oy = (rect.height - s) / 2
        let box = CGRect(x: ox, y: oy, width: s, height: s)

        // 蓝色圆角底
        ctx.setFillColor(Theme.accent.cgColor)
        Theme.roundRect(box, radius: s * 0.24).fill()

        ctx.setFillColor(UIColor.white.cgColor)
        switch kind {
        case .folder:
            // 文件夹：上窄下宽两个圆角矩形
            let w = s * 0.56
            let h = s * 0.40
            let x = ox + (s - w) / 2
            let y = oy + (s - h) / 2 + s * 0.02
            let tab = CGRect(x: x, y: y - s * 0.07, width: w * 0.42, height: s * 0.10)
            Theme.roundRect(tab, radius: s * 0.03).fill()
            Theme.roundRect(CGRect(x: x, y: y, width: w, height: h), radius: s * 0.06).fill()
        case .video, .audio, .image:
            // 播放三角
            let w = s * 0.34
            let h = s * 0.40
            let cx = ox + s / 2
            let cy = oy + s / 2
            let path = UIBezierPath()
            path.move(to: CGPoint(x: cx - w * 0.40, y: cy - h / 2))
            path.addLine(to: CGPoint(x: cx + w * 0.62, y: cy))
            path.addLine(to: CGPoint(x: cx - w * 0.40, y: cy + h / 2))
            path.close()
            path.fill()
        }
    }
}
