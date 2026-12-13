import AppKit

/// Shown under the search field only while the user is searching.
final class FilterStrip: FlippedView {
    private let scopes = ClipFilter.allCases
    private var buttons = [NSButton]()
    private(set) var selection: ClipFilter = .all
    var onChange: (() -> Void)?

    override init(frame: NSRect) {
        super.init(frame: frame)
        wantsLayer = true
        for (index, scope) in scopes.enumerated() {
            let button = NSButton(title: scope.rawValue, target: self, action: #selector(pick(_:)))
            button.tag = index
            button.isBordered = false
            button.wantsLayer = true
            button.layer?.cornerRadius = 7
            button.setAccessibilityLabel("Filter by " + scope.rawValue)
            addSubview(button)
            buttons.append(button)
        }
        updateColors()
    }

    required init?(coder: NSCoder) { fatalError() }

    override func layout() {
        super.layout()
        var x: CGFloat = 0
        let scale = min(1, bounds.width / 245)
        for (button, width) in zip(buttons, [41, 52, 58, 79]) {
            let w = floor(CGFloat(width) * scale)
            button.frame = NSRect(x: x, y: 0, width: w, height: 28)
            x += w + 4
        }
    }

    override func viewDidChangeEffectiveAppearance() {
        super.viewDidChangeEffectiveAppearance()
        updateColors()
    }

    func updateColors() {
        let dark = effectiveAppearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua
        let accent = Card.accent(dark)
        let regular = dark ? NSColor(white: 0.77, alpha: 1) : NSColor(white: 0.26, alpha: 1)
        for (scope, button) in zip(scopes, buttons) {
            let active = selection == scope
            button.layer?.backgroundColor = active ? accent.withAlphaComponent(0.14).cgColor : nil
            let style = NSMutableParagraphStyle()
            style.alignment = .center
            button.attributedTitle = NSAttributedString(string: scope.rawValue, attributes: [
                .font: NSFont.systemFont(ofSize: 12, weight: .medium),
                .foregroundColor: active ? accent : regular,
                .paragraphStyle: style
            ])
            button.setAccessibilityValue(active ? "Selected" : "Not selected")
        }
    }

    func reset() {
        guard selection != .all else { return }
        selection = .all
        updateColors()
    }

    @objc private func pick(_ sender: NSButton) {
        selection = scopes[sender.tag]
        updateColors()
        onChange?()
    }
}
