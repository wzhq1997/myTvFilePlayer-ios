import UIKit

/// 网格卡片：图标 + 标题（2 行）+ 副标题。与 Android 版卡片一致。
final class CardCell: UICollectionViewCell {

    static let reuseId = "CardCell"

    let icon = MediaIconView()
    let titleLabel = UILabel()
    let subLabel = UILabel()

    override init(frame: CGRect) {
        super.init(frame: frame)
        setup()
    }

    required init?(coder: NSCoder) {
        super.init(coder: coder)
        setup()
    }

    private func setup() {
        contentView.backgroundColor = Theme.card
        contentView.layer.cornerRadius = 10
        contentView.layer.masksToBounds = true

        titleLabel.textColor = Theme.text
        titleLabel.font = Theme.font(13)
        titleLabel.numberOfLines = 2
        titleLabel.textAlignment = .center
        titleLabel.lineBreakMode = .byTruncatingTail

        subLabel.textColor = Theme.sub
        subLabel.font = Theme.font(10)
        subLabel.numberOfLines = 1
        subLabel.textAlignment = .center
        subLabel.lineBreakMode = .byTruncatingTail

        contentView.addSubview(icon)
        contentView.addSubview(titleLabel)
        contentView.addSubview(subLabel)
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        let w = contentView.bounds.width
        let iconSide: CGFloat = 34
        icon.frame = CGRect(x: (w - iconSide) / 2, y: 14, width: iconSide, height: iconSide)
        titleLabel.frame = CGRect(x: 7, y: icon.frame.maxY + 7, width: w - 14, height: 34)
        subLabel.frame = CGRect(x: 5, y: titleLabel.frame.maxY + 1, width: w - 10, height: 14)
    }

    override var isHighlighted: Bool {
        didSet {
            contentView.backgroundColor = isHighlighted ? Theme.selected : Theme.card
        }
    }

    func bind(_ item: MediaItem, subtitle: String) {
        titleLabel.text = item.title
        subLabel.text = subtitle
        icon.kind = item.isContainer ? .folder : (item.isVideo ? .video : (item.isAudio ? .audio : .image))
    }

    func bindAction(title: String, subtitle: String, kind: MediaIconView.Kind) {
        titleLabel.text = title
        subLabel.text = subtitle
        icon.kind = kind
    }
}
