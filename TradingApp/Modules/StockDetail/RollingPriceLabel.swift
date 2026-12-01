import UIKit

/// Hero price label that animates each changed digit with a `CATransition` push.
final class RollingPriceLabel: UIView {

    private let stackView = UIStackView()
    private var characterLabels: [UILabel] = []
    private var currentText: String = ""
    private var currentValue: Decimal = .zero

    override init(frame: CGRect) {
        super.init(frame: frame)
        setup()
    }

    required init?(coder: NSCoder) {
        super.init(coder: coder)
        setup()
    }

    private func setup() {
        stackView.axis = .horizontal
        stackView.alignment = .firstBaseline
        stackView.spacing = 0
        addSubview(stackView)
        stackView.pinEdges(to: self)
        isAccessibilityElement = true
    }

    func setPrice(text: String, numericValue: Decimal, animated: Bool = true) {
        let isIncreasing = numericValue >= currentValue
        currentValue = numericValue

        guard text != currentText else { return }
        let oldChars = Array(currentText)
        let newChars = Array(text)
        currentText = text

        if oldChars.count != newChars.count {
            rebuildLabels(for: newChars)
            return
        }

        for (index, newChar) in newChars.enumerated() {
            let label = characterLabels[index]
            let charString = String(newChar)
            if oldChars[index] != newChar {
                if animated {
                    let transition = CATransition()
                    transition.type = .push
                    transition.subtype = isIncreasing ? .fromTop : .fromBottom
                    transition.duration = 0.18
                    transition.timingFunction = CAMediaTimingFunction(name: .easeOut)
                    label.layer.add(transition, forKey: "digitRoll")
                }
                label.text = charString
            }
        }
    }

    private func rebuildLabels(for chars: [Character]) {
        characterLabels.forEach { $0.removeFromSuperview() }
        characterLabels.removeAll()

        for ch in chars {
            let label = UILabel()
            label.font = Theme.Font.priceHero
            label.textColor = Theme.Color.textPrimary
            label.adjustsFontForContentSizeCategory = true
            label.text = String(ch)
            label.setContentHuggingPriority(.required, for: .horizontal)
            label.setContentCompressionResistancePriority(.required, for: .horizontal)
            stackView.addArrangedSubview(label)
            characterLabels.append(label)
        }
    }
}
