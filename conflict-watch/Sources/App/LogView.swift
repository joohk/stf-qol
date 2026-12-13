import AppKit

protocol LogViewDelegate: AnyObject {
    func logView(_ v: LogViewController, showConflict id: Int)
    func logView(_ v: LogViewController, filterChanged filter: LogFilter)
    func logViewReadToEnd(_ v: LogViewController)
    func logViewWantsFocusBack(_ v: LogViewController)
}

/// The event log: a filter bar, the lines grouped by day, and a footer.
final class LogViewController: NSObject, NSTableViewDataSource, NSTableViewDelegate, NSSearchFieldDelegate, NSMenuDelegate {
    weak var delegate: LogViewDelegate?
    let view = LayoutView()
    private var lastWidth: CGFloat = 0

    // Data
    private(set) var entries: [LogEntry] = []
    private var names = Names()
    private var standings: [Int: Standing] = [:]
    private var currentDay = 0
    /// Where the player had read up to when the panel was opened: decides the divider and the new dots.
    private var shownMarker = ReadMarker()
    private(set) var filter = LogFilter()

    private enum Row {
        case day(Int)
        case divider(Int)
        case entry(LogEntry, isNew: Bool)
    }
    private var rows: [Row] = []
    private var heightCache: [String: CGFloat] = [:]

    // Views
    private let presetPopup = NSPopUpButton(frame: .zero, pullsDown: false)
    private let searchField = NSSearchField()
    private let chipBar = ChipBar()
    private let factionPopup = NSPopUpButton(frame: .zero, pullsDown: false)
    private let daysPopup = NSPopUpButton(frame: .zero, pullsDown: false)
    private let scrollView = NSScrollView()
    private let table = FocusFreeTableView()
    private let pill = NSButton(title: "", target: nil, action: nil)
    private let footer = NSTextField(labelWithString: "")
    private let clearButton = NSButton(title: "Clear filters", target: nil, action: nil)
    private let newestButton = NSButton(title: "Newest \u{2193}", target: nil, action: nil)
    private var pillCount = 0
    private var readTimer: Timer?
    private var hoverRow = -1

    override init() {
        super.init()
        build()
    }

    // MARK: - Input

    /// New data from the save.
    func update(entries: [LogEntry], names: Names, standings: [Int: Standing], currentDay: Int, marker: ReadMarker) {
        let wasAtBottom = isAtBottom || rows.isEmpty
        let anchor = topVisibleKey()
        let oldVisibleKeys = Set(rows.compactMap { if case .entry(let e, _) = $0 { return e.key } else { return nil } })
        self.entries = entries
        self.names = names
        self.standings = standings
        self.currentDay = currentDay
        if shownMarker.ids.isEmpty && shownMarker.seenCount == 0 { shownMarker = marker }
        shownMarker = shownMarker.clamped(to: entries)
        heightCache.removeAll()
        rebuildRows()
        rebuildFactionPopup()
        table.reloadData()
        if wasAtBottom {
            scrollToBottom()
        } else {
            restore(anchor)
            let added = rows.reduce(0) { n, r in
                if case .entry(let e, _) = r, !oldVisibleKeys.contains(e.key) { return n + 1 }
                return n
            }
            if added > 0 {
                pillCount += added
                showPill()
            }
        }
        refreshChips()
        refreshFooter()
        scheduleReadCheck()
    }

    /// The panel was opened: freeze where the "new" divider goes until it's closed again.
    func panelOpened(marker: ReadMarker) {
        shownMarker = marker.clamped(to: entries)
        rebuildRows()
        table.reloadData()
        if let i = rows.firstIndex(where: { if case .divider = $0 { return true } else { return false } }) {
            table.scrollRowToVisible(i)
        } else {
            scrollToBottom()
        }
        refreshChips()
        refreshFooter()
        scheduleReadCheck()
    }

    func setFilter(_ f: LogFilter) {
        var f = f
        f.text = searchField.stringValue
        filter = f
        applyFilter(keepPosition: true)
    }

    func focusSearch() {
        view.window?.makeFirstResponder(searchField)
    }

    var newCount: Int {
        entries.filter { shownMarker.isNew($0) && filter.matches($0, currentDay: currentDay, standings: standings, isNew: true, names: names) }.count
    }

    // MARK: - Building the view

    /// Keeps the one column as wide as the table, and row heights right for that width.
    private func fitColumn() {
        let w = scrollView.contentSize.width
        guard w > 0, abs(w - lastWidth) > 0.5 else { return }
        lastWidth = w
        table.tableColumns.first?.width = w
        heightCache.removeAll()
        table.noteHeightOfRows(withIndexesChanged: IndexSet(integersIn: 0..<rows.count))
        table.reloadData()
        if isAtBottom || rows.isEmpty { scrollToBottom() }
    }

    private func build() {
        view.onLayout = { [weak self] in self?.fitColumn() }
        view.wantsLayer = true
        view.layer?.backgroundColor = Theme.panelBackground.cgColor

        for p in [presetPopup, factionPopup, daysPopup] {
            p.controlSize = .small
            p.font = .systemFont(ofSize: 11)
            p.target = self
            p.isBordered = true
        }
        presetPopup.action = #selector(presetPicked)
        rebuildPresetPopup()
        factionPopup.action = #selector(factionPicked)
        daysPopup.action = #selector(daysPicked)
        daysPopup.addItems(withTitles: ["All days", "Last 7 days", "Last 30 days", "Last 100 days"])

        searchField.placeholderString = "Search the log"
        searchField.controlSize = .small
        searchField.font = .systemFont(ofSize: 11.5)
        searchField.delegate = self
        searchField.target = self
        searchField.action = #selector(searchChanged)
        searchField.sendsSearchStringImmediately = false

        chipBar.onToggle = { [weak self] kind, solo in self?.chipToggled(kind, solo: solo) }

        let row1 = NSStackView(views: [presetPopup, searchField])
        row1.spacing = 8
        searchField.setContentHuggingPriority(.defaultLow, for: .horizontal)
        let row3 = NSStackView(views: [factionPopup, daysPopup, NSView()])
        row3.spacing = 8
        let header = NSStackView(views: [row1, chipBar, row3])
        header.orientation = .vertical
        header.alignment = .leading
        header.spacing = 6
        header.edgeInsets = NSEdgeInsets(top: 8, left: 10, bottom: 6, right: 10)
        for v in [row1, chipBar, row3] {
            v.translatesAutoresizingMaskIntoConstraints = false
            v.widthAnchor.constraint(equalTo: header.widthAnchor, constant: -20).isActive = true
        }

        let column = NSTableColumn(identifier: .init("line"))
        column.resizingMask = .autoresizingMask
        table.addTableColumn(column)
        table.headerView = nil
        table.dataSource = self
        table.delegate = self
        table.backgroundColor = Theme.panelBackground
        table.floatsGroupRows = true
        table.intercellSpacing = NSSize(width: 0, height: 0)
        table.selectionHighlightStyle = .none
        table.columnAutoresizingStyle = .uniformColumnAutoresizingStyle
        table.target = self
        table.doubleAction = #selector(rowDoubleClicked)
        table.style = .plain
        let menu = NSMenu()
        menu.delegate = self
        table.menu = menu
        table.onHover = { [weak self] row in self?.hovered(row) }

        scrollView.documentView = table
        scrollView.hasVerticalScroller = true
        scrollView.drawsBackground = true
        scrollView.backgroundColor = Theme.panelBackground
        scrollView.automaticallyAdjustsContentInsets = false
        scrollView.contentView.postsBoundsChangedNotifications = true
        NotificationCenter.default.addObserver(self, selector: #selector(scrolled), name: NSView.boundsDidChangeNotification,
                                               object: scrollView.contentView)

        pill.bezelStyle = .rounded
        pill.controlSize = .small
        pill.font = .systemFont(ofSize: 11, weight: .semibold)
        pill.target = self
        pill.action = #selector(jumpToNewest)
        pill.isHidden = true

        footer.font = .systemFont(ofSize: 10.5)
        footer.textColor = Theme.textMeta
        footer.lineBreakMode = .byTruncatingTail
        footer.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        for b in [clearButton, newestButton] {
            b.bezelStyle = .inline
            b.controlSize = .small
            b.font = .systemFont(ofSize: 10.5)
            b.target = self
        }
        clearButton.action = #selector(clearFilters)
        newestButton.action = #selector(jumpToNewest)
        let footerRow = NSStackView(views: [footer, clearButton, newestButton])
        footerRow.spacing = 6
        footerRow.edgeInsets = NSEdgeInsets(top: 4, left: 10, bottom: 5, right: 8)

        for v in [header, scrollView, footerRow, pill] {
            v.translatesAutoresizingMaskIntoConstraints = false
            view.addSubview(v)
        }
        NSLayoutConstraint.activate([
            header.topAnchor.constraint(equalTo: view.topAnchor),
            header.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            header.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            scrollView.topAnchor.constraint(equalTo: header.bottomAnchor),
            scrollView.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            scrollView.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            scrollView.bottomAnchor.constraint(equalTo: footerRow.topAnchor),
            footerRow.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            footerRow.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            footerRow.bottomAnchor.constraint(equalTo: view.bottomAnchor),
            pill.trailingAnchor.constraint(equalTo: scrollView.trailingAnchor, constant: -18),
            pill.bottomAnchor.constraint(equalTo: scrollView.bottomAnchor, constant: -10),
        ])
        refreshChips()
        refreshFooter()
    }

    private func rebuildPresetPopup() {
        presetPopup.removeAllItems()
        presetPopup.addItems(withTitles: LogFilter.presets.map(\.name))
        presetPopup.addItem(withTitle: "Custom view")
        presetPopup.lastItem?.isEnabled = false
        syncControls()
    }

    private func rebuildFactionPopup() {
        let ids = names.factions.keys.sorted { names.faction($0) < names.faction($1) }
        let titles = ["Factions: any", "Factions I have ties to"] + ids.map { names.faction($0) }
        if factionPopup.itemTitles != titles {
            factionPopup.removeAllItems()
            factionPopup.addItems(withTitles: titles)
            for (i, id) in ids.enumerated() { factionPopup.item(at: i + 2)?.tag = id }
            factionPopup.menu?.insertItem(.separator(), at: 2)
        }
        syncControls()
    }

    private func syncControls() {
        if let name = filter.presetName, let i = LogFilter.presets.firstIndex(where: { $0.name == name }) {
            presetPopup.selectItem(at: i)
        } else {
            presetPopup.selectItem(at: presetPopup.numberOfItems - 1)
        }
        switch filter.faction {
        case .any: factionPopup.selectItem(at: 0)
        case .ties: factionPopup.selectItem(at: 1)
        case .one(let id): factionPopup.selectItem(withTag: id)
        }
        switch filter.lastDays {
        case 7: daysPopup.selectItem(at: 1)
        case 30: daysPopup.selectItem(at: 2)
        case 100: daysPopup.selectItem(at: 3)
        default: daysPopup.selectItem(at: 0)
        }
    }

    // MARK: - Rows

    private func rebuildRows() {
        var out: [Row] = []
        var lastDay: Int?
        var dividerPlaced = false
        for e in entries {
            let isNew = shownMarker.isNew(e)
            guard filter.matches(e, currentDay: currentDay, standings: standings, isNew: isNew, names: names) else { continue }
            if isNew && !dividerPlaced {
                let n = entries.filter { shownMarker.isNew($0) && filter.matches($0, currentDay: currentDay, standings: standings, isNew: true, names: names) }.count
                out.append(.divider(n))
                dividerPlaced = true
                lastDay = nil
            }
            if e.day != lastDay {
                out.append(.day(e.day))
                lastDay = e.day
            }
            out.append(.entry(e, isNew: isNew))
        }
        rows = out
    }

    private func applyFilter(keepPosition: Bool) {
        let anchor = topVisibleKey()
        let wasAtBottom = isAtBottom
        heightCache.removeAll()
        rebuildRows()
        table.reloadData()
        if wasAtBottom || !keepPosition { scrollToBottom() } else { restore(anchor) }
        syncControls()
        refreshChips()
        refreshFooter()
        delegate?.logView(self, filterChanged: filter)
    }

    // MARK: - Table

    func numberOfRows(in tableView: NSTableView) -> Int { rows.count }

    func tableView(_ tableView: NSTableView, isGroupRow row: Int) -> Bool {
        if case .day = rows[row] { return true }
        return false
    }

    func tableView(_ tableView: NSTableView, heightOfRow row: Int) -> CGFloat {
        switch rows[row] {
        case .day: return 24
        case .divider: return 26
        case .entry(let e, _):
            let w = max(200, lastWidth > 0 ? lastWidth : tableView.bounds.width)
            let key = "\(e.key)@\(Int(w))#\(filter.text)"
            if let h = heightCache[key] { return h }
            let h = LogCellView.height(for: e, width: w, names: names, ties: tiesSet, search: filter.text)
            heightCache[key] = h
            return h
        }
    }

    func tableView(_ tableView: NSTableView, rowViewForRow row: Int) -> NSTableRowView? {
        let v = PlainRowView()
        if case .day = rows[row] { v.isDayRow = true }
        return v
    }

    func tableView(_ tableView: NSTableView, viewFor tableColumn: NSTableColumn?, row: Int) -> NSView? {
        switch rows[row] {
        case .day(let d):
            let v = DayHeaderView()
            v.day = d
            v.ago = currentDay - d
            return v
        case .divider(let n):
            let v = DividerView()
            v.count = n
            return v
        case .entry(let e, let isNew):
            let v = LogCellView()
            v.configure(e, isNew: isNew, names: names, ties: tiesSet, search: filter.text, hovered: row == hoverRow)
            return v
        }
    }

    func tableViewColumnDidResize(_ notification: Notification) {
        heightCache.removeAll()
        table.noteHeightOfRows(withIndexesChanged: IndexSet(integersIn: 0..<rows.count))
    }

    private var tiesSet: Set<Int> {
        Set(standings.values.filter(\.isNotable).map(\.factionId))
    }

    // MARK: - Scrolling, new lines and reading

    private var isAtBottom: Bool {
        let clip = scrollView.contentView
        return clip.bounds.maxY >= table.bounds.height - 8
    }

    private func scrollToBottom() {
        guard !rows.isEmpty else { return }
        table.scrollRowToVisible(rows.count - 1)
        pillCount = 0
        pill.isHidden = true
    }

    private func topVisibleKey() -> (key: String, offset: CGFloat)? {
        let visible = table.rows(in: scrollView.contentView.bounds)
        guard visible.length > 0 else { return nil }
        for r in visible.location..<(visible.location + visible.length) where r < rows.count {
            if case .entry(let e, _) = rows[r] {
                return (e.key, table.rect(ofRow: r).minY - scrollView.contentView.bounds.minY)
            }
        }
        return nil
    }

    private func restore(_ anchor: (key: String, offset: CGFloat)?) {
        guard let anchor else { return }
        let target = rows.firstIndex { if case .entry(let e, _) = $0 { return e.key == anchor.key } else { return false } }
            ?? nearestRow(toKey: anchor.key)
        guard let r = target else { return }
        let y = table.rect(ofRow: r).minY - anchor.offset
        scrollView.contentView.scroll(to: NSPoint(x: 0, y: max(0, y)))
        scrollView.reflectScrolledClipView(scrollView.contentView)
    }

    private func nearestRow(toKey key: String) -> Int? {
        guard let day = entries.first(where: { $0.key == key })?.day else { return nil }
        return rows.firstIndex { if case .entry(let e, _) = $0 { return e.day >= day } else { return false } }
    }

    @objc private func scrolled() {
        if isAtBottom {
            pillCount = 0
            pill.isHidden = true
            scheduleReadCheck()
        }
    }

    private func showPill() {
        pill.title = "\u{2193} \(pillCount) new"
        pill.isHidden = false
    }

    /// Lines count as read once the newest has been on screen for 2 seconds.
    private func scheduleReadCheck() {
        readTimer?.invalidate()
        guard view.window?.isVisible == true, isAtBottom else { return }
        readTimer = Timer.scheduledTimer(withTimeInterval: 2, repeats: false) { [weak self] _ in
            guard let self, self.view.window?.isVisible == true, self.isAtBottom else { return }
            self.delegate?.logViewReadToEnd(self)
        }
    }

    @objc private func jumpToNewest() { scrollToBottom() }

    // MARK: - Hover, clicks, context menu

    private func hovered(_ row: Int) {
        guard row != hoverRow else { return }
        let old = hoverRow
        hoverRow = row
        for r in [old, row] where r >= 0 && r < rows.count {
            if let v = table.view(atColumn: 0, row: r, makeIfNecessary: false) as? LogCellView { v.hovered = (r == row) }
        }
        refreshFooter()
    }

    @objc private func rowDoubleClicked() {
        let r = table.clickedRow
        guard r >= 0, r < rows.count, case .entry(let e, _) = rows[r], let id = e.conflictId else { return }
        delegate?.logView(self, showConflict: id)
    }

    func menuNeedsUpdate(_ menu: NSMenu) {
        menu.removeAllItems()
        let r = table.clickedRow
        guard r >= 0, r < rows.count, case .entry(let e, _) = rows[r] else { return }
        menu.addItem(item("Copy", #selector(copyLine(_:)), e.key))
        menu.addItem(item("Copy visible lines", #selector(copyVisible), nil))
        if let id = e.conflictId {
            menu.addItem(.separator())
            let show = item("Show this conflict", #selector(showConflictFromMenu(_:)), nil)
            show.tag = id
            menu.addItem(show)
        }
        menu.addItem(.separator())
        menu.addItem(item("Only \(e.kind.label)", #selector(onlyKind(_:)), e.kind.rawValue))
        menu.addItem(item("Hide \(e.kind.label)", #selector(hideKind(_:)), e.kind.rawValue))
        for f in e.factions.sorted() {
            let i = item("Only lines about \(names.faction(f))", #selector(onlyFaction(_:)), nil)
            i.tag = f
            menu.addItem(i)
        }
    }

    private func item(_ title: String, _ sel: Selector, _ obj: Any?) -> NSMenuItem {
        let i = NSMenuItem(title: title, action: sel, keyEquivalent: "")
        i.target = self
        i.representedObject = obj
        return i
    }

    private func plainText(_ e: LogEntry) -> String {
        var parts = ["Day \(e.day)"]
        if let t = e.title { parts.append(t) }
        if let s = e.subtitle { parts.append(s) }
        if let d = e.detail { parts.append(d) }
        parts.append(e.text)
        return parts.joined(separator: " \u{2014} ")
    }

    @objc private func copyLine(_ sender: NSMenuItem) {
        guard let key = sender.representedObject as? String, let e = entries.first(where: { $0.key == key }) else { return }
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(plainText(e), forType: .string)
    }

    @objc private func copyVisible() {
        let text = rows.compactMap { r -> String? in if case .entry(let e, _) = r { return plainText(e) } else { return nil } }
            .joined(separator: "\n")
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(text, forType: .string)
    }

    @objc private func showConflictFromMenu(_ sender: NSMenuItem) {
        delegate?.logView(self, showConflict: sender.tag)
    }

    @objc private func onlyKind(_ sender: NSMenuItem) {
        guard let k = (sender.representedObject as? String).flatMap(LogKind.init(rawValue:)) else { return }
        filter.hiddenKinds = Set(LogKind.allCases).subtracting([k])
        applyFilter(keepPosition: true)
    }

    @objc private func hideKind(_ sender: NSMenuItem) {
        guard let k = (sender.representedObject as? String).flatMap(LogKind.init(rawValue:)) else { return }
        filter.hiddenKinds.insert(k)
        applyFilter(keepPosition: true)
    }

    @objc private func onlyFaction(_ sender: NSMenuItem) {
        filter.faction = .one(sender.tag)
        applyFilter(keepPosition: true)
    }

    // MARK: - Filter controls

    @objc private func presetPicked() {
        let i = presetPopup.indexOfSelectedItem
        guard i >= 0, i < LogFilter.presets.count else { return }
        var f = LogFilter.presets[i].filter
        f.text = filter.text
        filter = f
        applyFilter(keepPosition: false)
    }

    @objc private func factionPicked() {
        let i = factionPopup.indexOfSelectedItem
        filter.faction = i <= 0 ? .any : (i == 1 ? .ties : .one(factionPopup.selectedItem?.tag ?? 0))
        applyFilter(keepPosition: true)
    }

    @objc private func daysPicked() {
        filter.lastDays = [nil, 7, 30, 100][max(0, min(3, daysPopup.indexOfSelectedItem))]
        applyFilter(keepPosition: true)
    }

    @objc private func searchChanged() {
        filter.text = searchField.stringValue.trimmingCharacters(in: .whitespaces)
        applyFilter(keepPosition: false)
    }

    private func chipToggled(_ kind: LogKind, solo: Bool) {
        if solo {
            let onlyThis = Set(LogKind.allCases).subtracting([kind])
            filter.hiddenKinds = filter.hiddenKinds == onlyThis ? [] : onlyThis
        } else if filter.hiddenKinds.contains(kind) {
            filter.hiddenKinds.remove(kind)
        } else {
            filter.hiddenKinds.insert(kind)
        }
        applyFilter(keepPosition: true)
    }

    @objc private func clearFilters() {
        searchField.stringValue = ""
        filter = LogFilter()
        applyFilter(keepPosition: false)
    }

    /// Return keeps the search and hands the keyboard back to the game; Esc clears it, a second Esc hands back.
    func control(_ control: NSControl, textView: NSTextView, doCommandBy selector: Selector) -> Bool {
        if selector == #selector(NSResponder.insertNewline(_:)) {
            delegate?.logViewWantsFocusBack(self)
            return true
        }
        if selector == #selector(NSResponder.cancelOperation(_:)) {
            if searchField.stringValue.isEmpty {
                delegate?.logViewWantsFocusBack(self)
            } else {
                searchField.stringValue = ""
                searchChanged()
            }
            return true
        }
        return false
    }

    private func refreshChips() {
        let present = Set(entries.map(\.kind))
        let kinds = LogKind.allCases.filter { $0 != .other || present.contains(.other) }
        chipBar.set(kinds.map { k in
            let n = entries.filter { $0.kind == k && shownMarker.isNew($0) }.count
            return ChipBar.Chip(kind: k, on: !filter.hiddenKinds.contains(k), newCount: n, color: chipColor(k))
        })
    }

    private func chipColor(_ k: LogKind) -> NSColor {
        k == .conflicts ? Accent.war.color : Theme.color(k.accent)
    }

    private func refreshFooter() {
        if hoverRow >= 0, hoverRow < rows.count, case .entry(let e, _) = rows[hoverRow] {
            let ago = currentDay - e.day
            var parts = ["Day \(e.day)" + (ago > 0 ? " (\(ago) days ago)" : "")]
            if e.title != nil { parts.append(e.text) } else if !e.factions.isEmpty {
                parts.append(e.factions.sorted().map { names.faction($0) }.joined(separator: ", "))
            }
            footer.stringValue = parts.joined(separator: " \u{00B7} ")
            footer.toolTip = e.text
            return
        }
        let shown = rows.reduce(0) { n, r in if case .entry = r { return n + 1 } else { return n } }
        let summary = filter.summary(names: names)
        footer.stringValue = "\(shown) of \(entries.count) lines" + (summary.isEmpty ? "" : " \u{00B7} \(summary)")
        footer.toolTip = nil
        clearButton.isHidden = filter.isDefault && filter.text.isEmpty
        if shown == 0 && !entries.isEmpty {
            footer.stringValue = "No lines match \u{00B7} \(summary)"
        }
    }
}

// MARK: - Rows and cells

/// A container that reports its layout passes.
final class LayoutView: NSView {
    var onLayout: (() -> Void)?
    override func layout() {
        super.layout()
        onLayout?()
    }
}

/// A table that never takes the keyboard from the game: clicks, scrolling and the context menu work without it.
final class FocusFreeTableView: NSTableView {
    var onHover: ((Int) -> Void)?
    override var needsPanelToBecomeKey: Bool { false }
    override var acceptsFirstResponder: Bool { false }
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }

    override func updateTrackingAreas() {
        super.updateTrackingAreas()
        trackingAreas.filter { $0.owner === self }.forEach(removeTrackingArea)
        addTrackingArea(NSTrackingArea(rect: bounds, options: [.mouseMoved, .mouseEnteredAndExited, .activeAlways, .inVisibleRect],
                                       owner: self, userInfo: nil))
    }

    override func mouseMoved(with event: NSEvent) {
        onHover?(row(at: convert(event.locationInWindow, from: nil)))
    }

    override func mouseExited(with event: NSEvent) {
        onHover?(-1)
    }
}

final class PlainRowView: NSTableRowView {
    var isDayRow = false
    override func drawBackground(in dirtyRect: NSRect) {
        (isDayRow ? Theme.panelBackground.withAlphaComponent(0.96) : Theme.panelBackground).setFill()
        dirtyRect.fill()
    }
    override func drawSelection(in dirtyRect: NSRect) {}
}

final class DayHeaderView: NSView {
    var day = 0
    var ago = 0
    override func draw(_ dirtyRect: NSRect) {
        let left = NSAttributedString(string: "DAY \(day)", attributes: [
            .font: NSFont.systemFont(ofSize: 10.5, weight: .semibold), .foregroundColor: NSColor(white: 1, alpha: 0.55), .kern: 0.6,
        ])
        left.draw(at: NSPoint(x: 12, y: (bounds.height - left.size().height) / 2))
        let agoText = ago <= 0 ? "today" : (ago == 1 ? "yesterday" : "\(ago) days ago")
        let right = NSAttributedString(string: agoText, attributes: [
            .font: NSFont.systemFont(ofSize: 10.5), .foregroundColor: Theme.textMeta,
        ])
        right.draw(at: NSPoint(x: bounds.width - right.size().width - 14, y: (bounds.height - right.size().height) / 2))
        Theme.separator.setFill()
        NSRect(x: 10, y: 0, width: bounds.width - 20, height: 1).fill()
    }
}

final class DividerView: NSView {
    var count = 0
    override func draw(_ dirtyRect: NSRect) {
        let text = NSAttributedString(string: " \(count) new since you last looked ", attributes: [
            .font: NSFont.systemFont(ofSize: 10.5, weight: .semibold), .foregroundColor: Theme.newDot,
        ])
        let size = text.size()
        let y = bounds.midY
        Theme.newDot.withAlphaComponent(0.5).setFill()
        let x0 = (bounds.width - size.width) / 2
        NSRect(x: 12, y: y, width: max(0, x0 - 16), height: 1).fill()
        NSRect(x: x0 + size.width + 4, y: y, width: max(0, bounds.width - x0 - size.width - 16), height: 1).fill()
        text.draw(at: NSPoint(x: x0, y: y - size.height / 2))
    }
}

/// One log line. Headlines get a card with a thick coloured edge, normal lines a thin edge, quiet lines are dimmed.
final class LogCellView: NSView {
    private var entry: LogEntry?
    private var isNew = false
    private var names = Names()
    private var ties: Set<Int> = []
    private var search = ""
    var hovered = false { didSet { needsDisplay = true } }

    override var isFlipped: Bool { true }

    func configure(_ e: LogEntry, isNew: Bool, names: Names, ties: Set<Int>, search: String, hovered: Bool) {
        entry = e
        self.isNew = isNew
        self.names = names
        self.ties = ties
        self.search = search
        self.hovered = hovered
        needsDisplay = true
    }

    private static let outer = NSEdgeInsets(top: 2, left: 10, bottom: 2, right: 10)
    private static func textLeft(_ tier: LogTier) -> CGFloat { tier == .headline ? 44 : 40 }
    private static let textRightPad: CGFloat = 22

    static func blocks(for e: LogEntry, names: Names, ties: Set<Int>, search: String) -> [NSAttributedString] {
        let accent = Theme.color(e.accent)
        var out: [NSAttributedString] = []
        if let title = e.title {
            out.append(LogText.plain(title, font: .systemFont(ofSize: 12.5, weight: .bold),
                                     color: accent.blended(withFraction: 0.25, of: .white) ?? accent, search: search))
            if let sub = e.subtitle {
                out.append(LogText.highlighted(sub, factions: e.factions, names: names, ties: ties, search: search,
                                               font: .systemFont(ofSize: 12, weight: .semibold), color: Theme.textPrimary))
            }
            if let d = e.detail {
                out.append(LogText.plain(d, font: .systemFont(ofSize: 11), color: Theme.textSecondary, search: search))
            }
        } else {
            let quiet = e.tier == .quiet
            var text = e.text
            if let label = e.unknownLabel { text = "\(label): \(text)" }
            out.append(LogText.highlighted(text, factions: e.factions, names: names, ties: ties, search: search,
                                           font: .systemFont(ofSize: quiet ? 11.5 : 12.5),
                                           color: quiet ? Theme.textQuiet : Theme.textBody))
        }
        return out
    }

    static func height(for e: LogEntry, width: CGFloat, names: Names, ties: Set<Int>, search: String) -> CGFloat {
        let w = width - outer.left - outer.right - textLeft(e.tier) - textRightPad
        var h: CGFloat = 0
        for (i, b) in blocks(for: e, names: names, ties: ties, search: search).enumerated() {
            h += ceil(b.boundingRect(with: NSSize(width: max(80, w), height: 10_000), options: [.usesLineFragmentOrigin, .usesFontLeading]).height)
            if i > 0 { h += 1 }
        }
        let pad: CGFloat = e.tier == .headline ? 16 : (e.tier == .quiet ? 6 : 10)
        return ceil(h + pad + outer.top + outer.bottom)
    }

    override func draw(_ dirtyRect: NSRect) {
        guard let e = entry else { return }
        let accent = Theme.color(e.accent)
        let box = NSRect(x: Self.outer.left, y: Self.outer.top, width: bounds.width - Self.outer.left - Self.outer.right,
                         height: bounds.height - Self.outer.top - Self.outer.bottom)
        switch e.tier {
        case .headline:
            let card = NSBezierPath(roundedRect: box, xRadius: 8, yRadius: 8)
            (hovered ? Theme.cardRaised : Theme.card).setFill()
            card.fill()
            NSGraphicsContext.saveGraphicsState()
            card.addClip()
            accent.setFill()
            NSRect(x: box.minX, y: box.minY, width: 5, height: box.height).fill()
            NSGraphicsContext.restoreGraphicsState()
        case .normal:
            if hovered {
                Theme.card.setFill()
                NSBezierPath(roundedRect: box, xRadius: 6, yRadius: 6).fill()
            }
            accent.withAlphaComponent(0.85).setFill()
            NSBezierPath(roundedRect: NSRect(x: box.minX, y: box.minY + 3, width: 3, height: box.height - 6), xRadius: 1.5, yRadius: 1.5).fill()
        case .quiet:
            if hovered {
                Theme.card.setFill()
                NSBezierPath(roundedRect: box, xRadius: 6, yRadius: 6).fill()
            }
        }
        // Ties marker in the gutter.
        if e.factions.contains(where: ties.contains) || e.kind.isCaptain {
            let d = NSBezierPath()
            let c = NSPoint(x: 5, y: box.minY + 12)
            d.move(to: NSPoint(x: c.x, y: c.y - 3)); d.line(to: NSPoint(x: c.x + 3, y: c.y))
            d.line(to: NSPoint(x: c.x, y: c.y + 3)); d.line(to: NSPoint(x: c.x - 3, y: c.y)); d.close()
            Theme.teal.withAlphaComponent(e.kind.isCaptain ? 0.5 : 1).setFill()
            d.fill()
        }
        let iconColor = e.tier == .quiet ? accent.withAlphaComponent(0.55) : accent
        let iconSize: CGFloat = e.tier == .quiet ? 11 : 13
        if let icon = Theme.tinted(e.symbol, iconColor, size: iconSize) {
            let x = box.minX + (e.tier == .headline ? 13 : 11)
            let y = box.minY + (e.tier == .headline ? 8 : (e.tier == .quiet ? 3 : 5))
            icon.draw(in: NSRect(x: x, y: y, width: min(18, icon.size.width), height: min(18, icon.size.height)),
                      from: .zero, operation: .sourceOver, fraction: 1, respectFlipped: true, hints: nil)
        }
        let x = box.minX + Self.textLeft(e.tier)
        let w = box.width - Self.textLeft(e.tier) - Self.textRightPad
        var y = box.minY + (e.tier == .headline ? 7 : (e.tier == .quiet ? 2 : 4))
        for b in Self.blocks(for: e, names: names, ties: ties, search: search) {
            let r = b.boundingRect(with: NSSize(width: max(80, w), height: 10_000), options: [.usesLineFragmentOrigin, .usesFontLeading])
            b.draw(with: NSRect(x: x, y: y, width: w, height: ceil(r.height)), options: [.usesLineFragmentOrigin, .usesFontLeading])
            y += ceil(r.height) + 1
        }
        if isNew {
            Theme.newDot.setFill()
            NSBezierPath(ovalIn: NSRect(x: box.maxX - 12, y: box.minY + 9, width: 6, height: 6)).fill()
        }
    }
}

/// Builds a line's text with the factions in it emphasised (in teal when you have ties to them) and search hits
/// marked.
enum LogText {
    static func plain(_ s: String, font: NSFont, color: NSColor, search: String) -> NSAttributedString {
        let a = NSMutableAttributedString(string: s, attributes: [.font: font, .foregroundColor: color, .paragraphStyle: para])
        mark(a, search: search)
        return a
    }

    static func highlighted(_ s: String, factions: Set<Int>, names: Names, ties: Set<Int>, search: String,
                            font: NSFont, color: NSColor) -> NSAttributedString {
        let a = NSMutableAttributedString(string: s, attributes: [.font: font, .foregroundColor: color, .paragraphStyle: para])
        let ns = s as NSString
        var taken: [NSRange] = []
        let bold = NSFont.systemFont(ofSize: font.pointSize, weight: .semibold)
        let pairs = factions.flatMap { f in names.variants(f).map { (f, $0) } }.sorted { $0.1.count > $1.1.count }
        for (f, v) in pairs {
            var from = 0
            while from < ns.length {
                let r = ns.range(of: v, options: [], range: NSRange(location: from, length: ns.length - from))
                if r.location == NSNotFound { break }
                if !taken.contains(where: { NSIntersectionRange($0, r).length > 0 }) {
                    a.addAttribute(.font, value: bold, range: r)
                    a.addAttribute(.foregroundColor, value: ties.contains(f) ? Theme.teal : Theme.textPrimary, range: r)
                    taken.append(r)
                }
                from = r.location + r.length
            }
        }
        mark(a, search: search)
        return a
    }

    private static let para: NSParagraphStyle = {
        let p = NSMutableParagraphStyle()
        p.lineBreakMode = .byWordWrapping
        p.lineSpacing = 1
        return p
    }()

    private static func mark(_ a: NSMutableAttributedString, search: String) {
        let ns = a.string as NSString
        for w in search.split(separator: " ").map(String.init) where !w.isEmpty {
            var from = 0
            while from < ns.length {
                let r = ns.range(of: w, options: [.caseInsensitive, .diacriticInsensitive], range: NSRange(location: from, length: ns.length - from))
                if r.location == NSNotFound { break }
                a.addAttribute(.backgroundColor, value: NSColor.systemYellow.withAlphaComponent(0.35), range: r)
                from = r.location + r.length
            }
        }
    }
}

// MARK: - Kind chips

/// Toggle chips for the kinds of line. Click toggles; ⌥-click shows only that kind (again: all).
final class ChipBar: NSView {
    struct Chip {
        var kind: LogKind
        var on: Bool
        var newCount: Int
        var color: NSColor
    }

    var onToggle: ((LogKind, Bool) -> Void)?
    private var chips: [Chip] = []
    private var frames: [NSRect] = []
    private var height: CGFloat = 24

    override var isFlipped: Bool { true }
    override var intrinsicContentSize: NSSize { NSSize(width: NSView.noIntrinsicMetric, height: height) }
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }

    func set(_ chips: [Chip]) {
        self.chips = chips
        relayout()
    }

    override func layout() {
        super.layout()
        relayout()
    }

    private static let font = NSFont.systemFont(ofSize: 11, weight: .medium)

    private func label(_ c: Chip) -> String {
        c.newCount > 0 ? "\(c.kind.label) \(c.newCount)" : c.kind.label
    }

    private func relayout() {
        var x: CGFloat = 0, y: CGFloat = 0
        frames = []
        let maxW = max(200, bounds.width)
        for c in chips {
            let w = ceil((label(c) as NSString).size(withAttributes: [.font: Self.font]).width) + 26
            if x + w > maxW, x > 0 { x = 0; y += 26 }
            frames.append(NSRect(x: x, y: y, width: w, height: 22))
            x += w + 6
        }
        let h = (frames.last?.maxY ?? 22) + 2
        if h != height {
            height = h
            invalidateIntrinsicContentSize()
        }
        needsDisplay = true
    }

    override func draw(_ dirtyRect: NSRect) {
        for (c, f) in zip(chips, frames) {
            let path = NSBezierPath(roundedRect: f.insetBy(dx: 0.5, dy: 0.5), xRadius: 11, yRadius: 11)
            if c.on {
                c.color.withAlphaComponent(0.22).setFill()
                path.fill()
                c.color.withAlphaComponent(0.7).setStroke()
            } else {
                NSColor(white: 1, alpha: 0.18).setStroke()
            }
            path.lineWidth = 1
            path.stroke()
            (c.on ? c.color : NSColor(white: 1, alpha: 0.25)).setFill()
            NSBezierPath(ovalIn: NSRect(x: f.minX + 9, y: f.midY - 3, width: 6, height: 6)).fill()
            let text = NSAttributedString(string: label(c), attributes: [
                .font: Self.font, .foregroundColor: c.on ? Theme.textPrimary : Theme.textQuiet,
            ])
            text.draw(at: NSPoint(x: f.minX + 19, y: f.midY - text.size().height / 2))
        }
    }

    override func mouseDown(with event: NSEvent) {
        let p = convert(event.locationInWindow, from: nil)
        guard let i = frames.firstIndex(where: { $0.contains(p) }) else { return }
        onToggle?(chips[i].kind, event.modifierFlags.contains(.option))
    }
}
