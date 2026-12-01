import UIKit

/// Custom 4x3 numeric keypad for entering share quantities without the system keyboard.
final class KeypadView: UIView {

    var onKeyTap: ((KeypadInput) -> Void)?

    override init(frame: CGRect) {
        super.init(frame: frame)
        setup()
    }

    required init?(coder: NSCoder) {
        super.init(coder: coder)
        setup()
    }

    private func setup() {
        let rows: [[(title: String, input: KeypadInput, id: String)]] = [
            [("1", .digit("1"), "keypad_key_1"), ("2", .digit("2"), "keypad_key_2"), ("3", .digit("3"), "keypad_key_3")],
            [("4", .digit("4"), "keypad_key_4"), ("5", .digit("5"), "keypad_key_5"), ("6", .digit("6"), "keypad_key_6")],
            [("7", .digit("7"), "keypad_key_7"), ("8", .digit("8"), "keypad_key_8"), ("9", .digit("9"), "keypad_key_9")],
            [(".", .decimalPoint, "keypad_key_decimal"), ("0", .digit("0"), "keypad_key_0"), ("⌫", .backspace, "keypad_key_backspace")]
        ]

        let mainStack = UIStackView()
        mainStack.axis = .vertical
        mainStack.distribution = .fillEqually
        mainStack.spacing = Theme.Space.s1

        for row in rows {
            let rowStack = UIStackView()
            rowStack.axis = .horizontal
            rowStack.distribution = .fillEqually
            rowStack.spacing = Theme.Space.s1

            for item in row {
                let btn = KeypadKeyButton(title: item.title, input: item.input)
                btn.accessibilityIdentifier = item.id
                btn.accessibilityLabel = item.title == "⌫" ? "Delete" : (item.title == "." ? "Decimal point" : item.title)
                btn.addTarget(self, action: #selector(didTapKey(_:)), for: .touchUpInside)
                rowStack.addArrangedSubview(btn)
            }
            mainStack.addArrangedSubview(rowStack)
        }

        addSubview(mainStack)
        mainStack.pinEdges(to: self)
    }

    @objc private func didTapKey(_ sender: KeypadKeyButton) {
        onKeyTap?(sender.input)
    }
}

private final class KeypadKeyButton: UIButton {
    let input: KeypadInput

    init(title: String, input: KeypadInput) {
        self.input = input
        super.init(frame: .zero)
        setTitle(title, for: .normal)
        titleLabel?.font = Theme.Font.keypadDigit
        titleLabel?.adjustsFontForContentSizeCategory = true
        setTitleColor(Theme.Color.textPrimary, for: .normal)
        backgroundColor = Theme.Color.surfaceRaised
        layer.cornerRadius = Theme.Radius.sm
        layer.borderWidth = Theme.Border.hairline
        layer.borderColor = Theme.Color.borderDefault.resolvedColor(with: traitCollection).cgColor
        heightAnchor.constraint(greaterThanOrEqualToConstant: 44).isActive = true

        registerForTraitChanges([UITraitUserInterfaceStyle.self]) { (self: KeypadKeyButton, _) in
            self.layer.borderColor = Theme.Color.borderDefault.resolvedColor(with: self.traitCollection).cgColor
        }
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    override func point(inside point: CGPoint, with event: UIEvent?) -> Bool {
        TactilePhysics.expandedHitBounds(for: bounds).contains(point)
    }

    override func touchesBegan(_ touches: Set<UITouch>, with event: UIEvent?) {
        TactileFeedback.prepareImpact(.light)
        TactileFeedback.impact(.light, intensity: 0.75)
        super.touchesBegan(touches, with: event)
    }

    override var isHighlighted: Bool {
        didSet {
            guard isHighlighted != oldValue else { return }
            backgroundColor = isHighlighted ? Theme.Color.surfacePressed : Theme.Color.surfaceRaised
            animateTactilePress(isPressed: isHighlighted, pressedScale: 0.955, pressedAlpha: 0.96)
        }
    }
}
