import AppKit

/// Zone details: every planet in a quadrant (where you are, by default) with all of each zone's ratings in the game's
/// own words, coloured by how they compare across the galaxy, plus your standing with the owner, the owner's
/// conflicts, and the rumors and contacts you know there.
final class PlacesViewController: NSObject, NSSearchFieldDelegate {
    let view = NSView()
    var onFocusBack: (() -> Void)?

    private var formatter: PlaceFormatter?
    private var names = Names()
    private var playerRegion = 0
    /// The quadrant picked by hand; nil follows the player.
    private var pickedRegion: Int?

    private let quadrantPopup = NSPopUpButton(frame: .zero, pullsDown: false)
    private let searchField = NSSearchField()
    private let scrollView = NSScrollView()
    private let stack = NSStackView()
    private let document = FlippedView()
    private let empty = NSTextField(wrappingLabelWithString: "")

    override init() {
        super.init()
        build()
    }

    func update(formatter: PlaceFormatter, names: Names, playerRegion: Int) {
        let regionChanged = self.playerRegion != playerRegion
        self.formatter = formatter
        self.names = names
        self.playerRegion = playerRegion
        rebuildQuadrantPopup()
        if regionChanged || pickedRegion == nil || stack.arrangedSubviews.isEmpty { reload() }
    }

    func focusSearch() {
        view.window?.makeFirstResponder(searchField)
    }

    private func build() {
        view.wantsLayer = true
        view.layer?.backgroundColor = Theme.panelBackground.cgColor
        quadrantPopup.controlSize = .small
        quadrantPopup.font = .systemFont(ofSize: 11)
        quadrantPopup.target = self
        quadrantPopup.action = #selector(quadrantPicked)
        searchField.placeholderString = "Find a planet or zone"
        searchField.controlSize = .small
        searchField.font = .systemFont(ofSize: 11.5)
        searchField.delegate = self
        searchField.target = self
        searchField.action = #selector(searched)
        let bar = NSStackView(views: [quadrantPopup, searchField])
        bar.spacing = 8
        bar.edgeInsets = NSEdgeInsets(top: 8, left: 10, bottom: 8, right: 10)
        searchField.setContentHuggingPriority(.defaultLow, for: .horizontal)

        stack.orientation = .vertical
        stack.alignment = .leading
        stack.spacing = 10
        stack.edgeInsets = NSEdgeInsets(top: 4, left: 10, bottom: 14, right: 10)
        stack.translatesAutoresizingMaskIntoConstraints = false
        document.addSubview(stack)
        document.translatesAutoresizingMaskIntoConstraints = false
        scrollView.documentView = document
        scrollView.hasVerticalScroller = true
        scrollView.drawsBackground = true
        scrollView.backgroundColor = Theme.panelBackground
        NSLayoutConstraint.activate([
            stack.topAnchor.constraint(equalTo: document.topAnchor),
            stack.leadingAnchor.constraint(equalTo: document.leadingAnchor),
            stack.trailingAnchor.constraint(equalTo: document.trailingAnchor),
            stack.bottomAnchor.constraint(equalTo: document.bottomAnchor),
            document.widthAnchor.constraint(equalTo: scrollView.contentView.widthAnchor),
        ])

        empty.font = .systemFont(ofSize: 12)
        empty.textColor = Theme.textSecondary

        for v in [bar, scrollView] {
            v.translatesAutoresizingMaskIntoConstraints = false
            view.addSubview(v)
        }
        NSLayoutConstraint.activate([
            bar.topAnchor.constraint(equalTo: view.topAnchor),
            bar.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            bar.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            scrollView.topAnchor.constraint(equalTo: bar.bottomAnchor),
            scrollView.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            scrollView.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            scrollView.bottomAnchor.constraint(equalTo: view.bottomAnchor),
        ])
    }

    private func rebuildQuadrantPopup() {
        let regions = names.quadrants.keys.sorted { (names.quadrants[$0] ?? "") < (names.quadrants[$1] ?? "") }
        let here = names.quadrant(playerRegion).map { "Where you are: \($0)" } ?? "Where you are"
        let titles = [here] + regions.map { names.quadrants[$0] ?? "Quadrant \($0)" }
        if quadrantPopup.itemTitles != titles {
            quadrantPopup.removeAllItems()
            quadrantPopup.addItems(withTitles: titles)
            for (i, r) in regions.enumerated() { quadrantPopup.item(at: i + 1)?.tag = r }
            quadrantPopup.menu?.insertItem(.separator(), at: 1)
        }
        if let p = pickedRegion { quadrantPopup.selectItem(withTag: p) } else { quadrantPopup.selectItem(at: 0) }
    }

    @objc private func quadrantPicked() {
        let i = quadrantPopup.indexOfSelectedItem
        pickedRegion = i <= 0 ? nil : quadrantPopup.selectedItem?.tag
        searchField.stringValue = ""
        reload()
    }

    @objc private func searched() { reload() }

    func control(_ control: NSControl, textView: NSTextView, doCommandBy selector: Selector) -> Bool {
        if selector == #selector(NSResponder.insertNewline(_:)) { onFocusBack?(); return true }
        if selector == #selector(NSResponder.cancelOperation(_:)) {
            if searchField.stringValue.isEmpty { onFocusBack?() } else { searchField.stringValue = ""; reload() }
            return true
        }
        return false
    }

    private func reload() {
        stack.arrangedSubviews.forEach { $0.removeFromSuperview() }
        guard let f = formatter, !f.galaxy.isEmpty else {
            empty.stringValue = "No galaxy map yet. Load a campaign in the game's Mods build."
            stack.addArrangedSubview(empty)
            return
        }
        let query = searchField.stringValue.trimmingCharacters(in: .whitespaces)
        let planets: [Planet]
        var header: String
        if !query.isEmpty {
            planets = Array(f.galaxy.search(query).prefix(12))
            header = planets.isEmpty ? "Nothing named \u{201C}\(query)\u{201D}" : "Found \(planets.count == 12 ? "12+" : String(planets.count))"
        } else {
            let region = pickedRegion ?? playerRegion
            planets = f.galaxy.planets(inRegion: region)
            header = names.quadrant(region) ?? "Quadrant \(region)"
            if pickedRegion == nil { header += " (you are here)" }
        }
        let title = NSTextField(labelWithString: header.uppercased())
        title.font = .systemFont(ofSize: 10.5, weight: .semibold)
        title.textColor = NSColor(white: 1, alpha: 0.55)
        stack.addArrangedSubview(title)
        stack.addArrangedSubview(Self.legend())
        if query.isEmpty {
            for note in f.quadrantNotes(pickedRegion ?? playerRegion) {
                stack.addArrangedSubview(NoteLabel(note))
            }
        }
        for p in planets {
            let card = PlanetCardView(card: f.card(for: p), quadrant: query.isEmpty ? nil : names.quadrant(p.regionId))
            stack.addArrangedSubview(card)
            card.widthAnchor.constraint(equalTo: stack.widthAnchor, constant: -20).isActive = true
        }
        if planets.isEmpty && query.isEmpty {
            empty.stringValue = "No planets known in this quadrant."
            stack.addArrangedSubview(empty)
        }
        document.scroll(.zero)
    }
}

extension PlacesViewController {
    /// The words are the game's own; the colours compare each rating with every zone in the galaxy.
    static func legend() -> NSTextField {
        let a = NSMutableAttributedString(string: "Words are the game's. Colours compare with the whole galaxy: ",
                                          attributes: [.font: NSFont.systemFont(ofSize: 10.5), .foregroundColor: Theme.textMeta])
        for (text, q) in [("top third", Galaxy.Quality.good), (" \u{00B7} ", nil), ("bottom third", .poor), (" \u{00B7} ", nil),
                          ("dangerous", .bad), (" \u{00B7} ", nil), ("law, military, government: high", .high)] as [(String, Galaxy.Quality?)] {
            a.append(NSAttributedString(string: text, attributes: [
                .font: NSFont.systemFont(ofSize: 10.5, weight: q == nil ? .regular : .semibold),
                .foregroundColor: q.map(Theme.color) ?? Theme.textMeta,
            ]))
        }
        let l = NSTextField(labelWithAttributedString: a)
        l.lineBreakMode = .byWordWrapping
        l.maximumNumberOfLines = 2
        l.preferredMaxLayoutWidth = 480
        return l
    }
}

final class FlippedView: NSView {
    override var isFlipped: Bool { true }
}

/// A planet: its name, kind and danger, then each zone.
final class PlanetCardView: NSView {
    init(card: PlanetCard, quadrant: String?) {
        super.init(frame: .zero)
        let v = NSStackView()
        v.orientation = .vertical
        v.alignment = .leading
        v.spacing = 6
        v.edgeInsets = NSEdgeInsets(top: 10, left: 12, bottom: 10, right: 12)
        v.translatesAutoresizingMaskIntoConstraints = false

        let name = NSTextField(labelWithString: card.title)
        name.font = .systemFont(ofSize: 14, weight: .bold)
        name.textColor = Theme.textPrimary
        var headerViews: [NSView] = [name]
        if card.landed {
            let badge = NSTextField(labelWithString: "LANDED")
            badge.font = .systemFont(ofSize: 9, weight: .bold)
            badge.textColor = Theme.teal
            headerViews.append(badge)
        }
        if let q = quadrant {
            let ql = NSTextField(labelWithString: q)
            ql.font = .systemFont(ofSize: 11)
            ql.textColor = Theme.textMeta
            headerViews.append(ql)
        }
        let header = NSStackView(views: headerViews)
        header.spacing = 8
        header.alignment = .firstBaseline
        v.addArrangedSubview(header)
        let sub = NSTextField(labelWithString: card.subtitle)
        sub.font = .systemFont(ofSize: 11)
        sub.textColor = Theme.textSecondary
        v.addArrangedSubview(sub)
        for n in card.notes { v.addArrangedSubview(NoteLabel(n)) }
        for z in card.zones {
            let zv = ZoneCardView(z)
            v.addArrangedSubview(zv)
            zv.widthAnchor.constraint(equalTo: v.widthAnchor, constant: -24).isActive = true
        }
        addSubview(v)
        NSLayoutConstraint.activate([
            v.topAnchor.constraint(equalTo: topAnchor), v.bottomAnchor.constraint(equalTo: bottomAnchor),
            v.leadingAnchor.constraint(equalTo: leadingAnchor), v.trailingAnchor.constraint(equalTo: trailingAnchor),
        ])
    }

    required init?(coder: NSCoder) { fatalError("not used") }

    override func draw(_ dirtyRect: NSRect) {
        let path = NSBezierPath(roundedRect: bounds.insetBy(dx: 0.5, dy: 0.5), xRadius: 10, yRadius: 10)
        Theme.card.setFill()
        path.fill()
        Theme.separator.setStroke()
        path.stroke()
    }
}

/// A zone: name and label as in the game's tooltip, every nonzero rating, then notes.
final class ZoneCardView: NSView {
    private static let zoneNameColor = NSColor(calibratedRed: 0.95, green: 0.85, blue: 0.36, alpha: 1)
    private static let labelColor = NSColor(calibratedRed: 0.56, green: 0.71, blue: 0.91, alpha: 1)

    init(_ z: ZoneCard) {
        super.init(frame: .zero)
        let v = NSStackView()
        v.orientation = .vertical
        v.alignment = .leading
        v.spacing = 4
        v.edgeInsets = NSEdgeInsets(top: 8, left: 10, bottom: 8, right: 10)
        v.translatesAutoresizingMaskIntoConstraints = false

        let name = NSTextField(labelWithString: z.title)
        name.font = .systemFont(ofSize: 12.5, weight: .semibold)
        name.textColor = Self.zoneNameColor
        let label = NSTextField(labelWithString: z.subtitle)
        label.font = .systemFont(ofSize: 11.5)
        label.textColor = Self.labelColor
        let head = NSStackView(views: [name, label])
        head.spacing = 8
        head.alignment = .firstBaseline
        v.addArrangedSubview(head)

        // Ratings in two columns.
        let grid = NSGridView(numberOfColumns: 2, rows: 0)
        grid.columnSpacing = 14
        grid.rowSpacing = 2
        var i = 0
        while i < z.stats.count {
            let left = StatView(z.stats[i])
            let right: NSView = i + 1 < z.stats.count ? StatView(z.stats[i + 1]) : NSView()
            grid.addRow(with: [left, right])
            i += 2
        }
        if z.stats.isEmpty {
            let none = NSTextField(labelWithString: "No ratings")
            none.font = .systemFont(ofSize: 11)
            none.textColor = Theme.textMeta
            v.addArrangedSubview(none)
        } else {
            v.addArrangedSubview(grid)
        }
        for n in z.notes { v.addArrangedSubview(NoteLabel(n)) }
        addSubview(v)
        NSLayoutConstraint.activate([
            v.topAnchor.constraint(equalTo: topAnchor), v.bottomAnchor.constraint(equalTo: bottomAnchor),
            v.leadingAnchor.constraint(equalTo: leadingAnchor), v.trailingAnchor.constraint(equalTo: trailingAnchor),
        ])
    }

    required init?(coder: NSCoder) { fatalError("not used") }

    override func draw(_ dirtyRect: NSRect) {
        let path = NSBezierPath(roundedRect: bounds.insetBy(dx: 0.5, dy: 0.5), xRadius: 7, yRadius: 7)
        Theme.cardRaised.setFill()
        path.fill()
    }
}

/// "Starport  5 Good  ■■■■■□□□□□"
final class StatView: NSView {
    private let chip: StatChip
    init(_ chip: StatChip) {
        self.chip = chip
        super.init(frame: NSRect(x: 0, y: 0, width: 210, height: 17))
        translatesAutoresizingMaskIntoConstraints = false
        widthAnchor.constraint(equalToConstant: 210).isActive = true
        heightAnchor.constraint(equalToConstant: 17).isActive = true
        toolTip = "\(chip.label) \(chip.value)" + (chip.word.map { ": \($0)" } ?? "")
    }

    required init?(coder: NSCoder) { fatalError("not used") }
    override var isFlipped: Bool { true }

    override func draw(_ dirtyRect: NSRect) {
        let color = Theme.color(chip.quality)
        let label = NSAttributedString(string: chip.label, attributes: [.font: NSFont.systemFont(ofSize: 11), .foregroundColor: Theme.textSecondary])
        label.draw(at: NSPoint(x: 0, y: 1))
        let value = NSAttributedString(string: "\(chip.value)", attributes: [
            .font: NSFont.monospacedDigitSystemFont(ofSize: 11.5, weight: .bold), .foregroundColor: color,
        ])
        value.draw(at: NSPoint(x: 70, y: 0.5))
        if let w = chip.word {
            let word = NSAttributedString(string: w, attributes: [.font: NSFont.systemFont(ofSize: 10.5), .foregroundColor: color.withAlphaComponent(0.85)])
            word.draw(with: NSRect(x: 90, y: 1.5, width: 80, height: 14), options: [.usesLineFragmentOrigin, .truncatesLastVisibleLine])
        }
        // Ten pips, the 0-10 scale most ratings use (economy runs higher: its pips fill at 10).
        let filled = min(10, max(0, chip.value))
        for p in 0..<10 {
            let r = NSRect(x: 172 + CGFloat(p) * 3.8, y: 5, width: 2.8, height: 7)
            (p < filled ? color : NSColor(white: 1, alpha: 0.12)).setFill()
            NSBezierPath(roundedRect: r, xRadius: 1, yRadius: 1).fill()
        }
    }
}

/// A note under a zone or planet, with an icon for its kind.
final class NoteLabel: NSStackView {
    init(_ note: PlaceNote) {
        super.init(frame: .zero)
        let (symbol, color): (String, NSColor) = {
            switch note.kind {
            case .standing: return ("person.crop.circle", Theme.teal)
            case .wanted: return ("exclamationmark.triangle.fill", Theme.wanted)
            case .conflict: return ("flag.2.crossed.fill", Accent.war.color)
            case .alliance: return ("link", Accent.alliance.color)
            case .rumor: return ("ear", Theme.slate)
            case .contact: return ("person.fill", Theme.textSecondary)
            }
        }()
        let icon = NSImageView(image: Theme.tinted(symbol, color, size: 10) ?? NSImage())
        icon.translatesAutoresizingMaskIntoConstraints = false
        icon.widthAnchor.constraint(equalToConstant: 14).isActive = true
        let text = NSTextField(wrappingLabelWithString: note.text)
        text.font = .systemFont(ofSize: 11)
        text.textColor = note.kind == .wanted ? Theme.wanted : Theme.textBody
        text.preferredMaxLayoutWidth = 420
        addArrangedSubview(icon)
        addArrangedSubview(text)
        spacing = 4
        alignment = .top
    }

    required init?(coder: NSCoder) { fatalError("not used") }
}
