import Cocoa

final class PreferencesWindowController: NSWindowController, NSTableViewDataSource, NSTableViewDelegate {
    static let shared = PreferencesWindowController()

    private var tabView: NSTabView!

    // General tab
    private var autoSwitchCheck: NSButton!
    private var launchAtLoginCheck: NSButton!
    private var rememberLayoutCheck: NSButton!
    private var switchOnConvertCheck: NSButton!

    // Rules tab
    private var dontTabEnterCheck: NSButton!
    private var dontArrowsCheck: NSButton!
    private var dontBackspaceCheck: NSButton!
    private var rulesTable: NSTableView!

    // Apps tab
    private var appsTable: NSTableView!

    // Sounds tab
    private var soundEnabledCheck: NSButton!
    private var soundAutoSwitchCheck: NSButton!
    private var soundReverseCheck: NSButton!
    private var soundConvertCheck: NSButton!
    private var soundLayoutChangeCheck: NSButton!

    private init() {
        let window = NSWindow(
            contentRect: NSRect(x: 0, y: 0, width: 560, height: 420),
            styleMask: [.titled, .closable, .miniaturizable],
            backing: .buffered,
            defer: false
        )
        window.title = "Налаштування UkrSwitcher"
        window.center()
        window.isReleasedWhenClosed = false
        super.init(window: window)
        setupUI()
        loadValues()
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    func showWindowAndActivate() {
        loadValues()
        window?.center()
        showWindow(nil)
        NSApp.activate(ignoringOtherApps: true)
    }

    private func setupUI() {
        guard let contentView = window?.contentView else { return }

        tabView = NSTabView(frame: NSRect(x: 16, y: 16, width: 528, height: 388))
        tabView.autoresizingMask = [.width, .height]

        tabView.addTabViewItem(makeGeneralTab())
        tabView.addTabViewItem(makeRulesTab())
        tabView.addTabViewItem(makeAppsTab())
        tabView.addTabViewItem(makeSoundsTab())
        tabView.addTabViewItem(makeAboutTab())

        contentView.addSubview(tabView)
    }

    // MARK: - Tabs

    private func makeGeneralTab() -> NSTabViewItem {
        let item = NSTabViewItem(identifier: "general")
        item.label = "Загальні"
        let view = NSView(frame: NSRect(x: 0, y: 0, width: 500, height: 340))

        autoSwitchCheck = makeCheckbox("Перемикати розкладку автоматично", y: 290, action: #selector(generalChanged))
        launchAtLoginCheck = makeCheckbox("Запускати UkrSwitcher при вході в macOS", y: 258, action: #selector(generalChanged))
        rememberLayoutCheck = makeCheckbox("Запам'ятовувати розкладку окремо для кожної програми", y: 226, action: #selector(generalChanged))
        switchOnConvertCheck = makeCheckbox("Перемикати розкладку після конвертації виділеного тексту", y: 194, action: #selector(generalChanged))

        let box = NSBox(frame: NSRect(x: 20, y: 30, width: 460, height: 140))
        box.title = "Гарячі клавіші"
        let boxContent = NSView(frame: NSRect(x: 0, y: 0, width: 440, height: 110))

        let hotkeysText = """
        ⌥ (Alt)  —  Скасувати автоперемикання або конвертувати виділений текст (також ⌃⌥Z)
        ⌃⌥C  —  Змінити регістр виділеного тексту (ВЕЛИКІ / малі / Як у реченні)
        ⌃⌥S  —  Увімкнути / вимкнути автоматичне перемикання
        """
        let label = NSTextField(wrappingLabelWithString: hotkeysText)
        label.frame = NSRect(x: 14, y: 12, width: 420, height: 88)
        label.font = NSFont.systemFont(ofSize: 12)
        boxContent.addSubview(label)
        box.contentView = boxContent

        view.addSubview(autoSwitchCheck)
        view.addSubview(launchAtLoginCheck)
        view.addSubview(rememberLayoutCheck)
        view.addSubview(switchOnConvertCheck)
        view.addSubview(box)

        item.view = view
        return item
    }

    private func makeRulesTab() -> NSTabViewItem {
        let item = NSTabViewItem(identifier: "rules")
        item.label = "Правила"
        let view = NSView(frame: NSRect(x: 0, y: 0, width: 500, height: 340))

        dontTabEnterCheck = makeCheckbox("Не перемикати розкладку по клавішах Tab та Enter", y: 300, action: #selector(rulesChanged))
        dontArrowsCheck = makeCheckbox("Не перемикати розкладку, якщо натискалися клавіші-стрілки", y: 272, action: #selector(rulesChanged))
        dontBackspaceCheck = makeCheckbox("Не перемикати розкладку, якщо натискалася клавіша Backspace", y: 244, action: #selector(rulesChanged))

        let titleLabel = NSTextField(labelWithString: "Слова та префікси-винятки (автоперемикання не спрацьовує):")
        titleLabel.frame = NSRect(x: 20, y: 212, width: 460, height: 20)

        let scroll = NSScrollView(frame: NSRect(x: 20, y: 56, width: 460, height: 150))
        scroll.hasVerticalScroller = true
        scroll.borderType = .bezelBorder

        rulesTable = NSTableView(frame: scroll.bounds)
        rulesTable.tag = 1
        rulesTable.dataSource = self
        rulesTable.delegate = self

        let colPattern = NSTableColumn(identifier: NSUserInterfaceItemIdentifier("pattern"))
        colPattern.title = "Слово / префікс"
        colPattern.width = 250
        let colType = NSTableColumn(identifier: NSUserInterfaceItemIdentifier("type"))
        colType.title = "Умова"
        colType.width = 180

        rulesTable.addTableColumn(colPattern)
        rulesTable.addTableColumn(colType)
        scroll.documentView = rulesTable

        let addBtn = NSButton(title: "+ Додати правило", target: self, action: #selector(addRuleClicked))
        addBtn.frame = NSRect(x: 20, y: 18, width: 150, height: 28)
        addBtn.bezelStyle = .rounded

        let removeBtn = NSButton(title: "Видалити", target: self, action: #selector(removeRuleClicked))
        removeBtn.frame = NSRect(x: 180, y: 18, width: 100, height: 28)
        removeBtn.bezelStyle = .rounded

        view.addSubview(dontTabEnterCheck)
        view.addSubview(dontArrowsCheck)
        view.addSubview(dontBackspaceCheck)
        view.addSubview(titleLabel)
        view.addSubview(scroll)
        view.addSubview(addBtn)
        view.addSubview(removeBtn)

        item.view = view
        return item
    }

    private func makeAppsTab() -> NSTabViewItem {
        let item = NSTabViewItem(identifier: "apps")
        item.label = "Програми"
        let view = NSView(frame: NSRect(x: 0, y: 0, width: 500, height: 340))

        let desc = NSTextField(wrappingLabelWithString: "Додайте програми, у яких автоматичне перемикання розкладки буде вимкнено:")
        desc.frame = NSRect(x: 20, y: 292, width: 460, height: 34)

        let scroll = NSScrollView(frame: NSRect(x: 20, y: 56, width: 460, height: 226))
        scroll.hasVerticalScroller = true
        scroll.borderType = .bezelBorder

        appsTable = NSTableView(frame: scroll.bounds)
        appsTable.tag = 2
        appsTable.dataSource = self
        appsTable.delegate = self

        let colApp = NSTableColumn(identifier: NSUserInterfaceItemIdentifier("bundleID"))
        colApp.title = "Ідентифікатор програми (Bundle ID)"
        colApp.width = 430
        appsTable.addTableColumn(colApp)
        scroll.documentView = appsTable

        let addBtn = NSButton(title: "+ Вибрати програму…", target: self, action: #selector(addAppClicked))
        addBtn.frame = NSRect(x: 20, y: 18, width: 170, height: 28)
        addBtn.bezelStyle = .rounded

        let removeBtn = NSButton(title: "Видалити", target: self, action: #selector(removeAppClicked))
        removeBtn.frame = NSRect(x: 200, y: 18, width: 100, height: 28)
        removeBtn.bezelStyle = .rounded

        view.addSubview(desc)
        view.addSubview(scroll)
        view.addSubview(addBtn)
        view.addSubview(removeBtn)

        item.view = view
        return item
    }

    private func makeSoundsTab() -> NSTabViewItem {
        let item = NSTabViewItem(identifier: "sounds")
        item.label = "Звуки"
        let view = NSView(frame: NSRect(x: 0, y: 0, width: 500, height: 340))

        soundEnabledCheck = makeCheckbox("Використовувати звукові ефекти", y: 290, action: #selector(soundsChanged))

        let label = NSTextField(labelWithString: "Озвучувати події:")
        label.frame = NSRect(x: 20, y: 250, width: 200, height: 20)

        soundAutoSwitchCheck = makeCheckbox("Автоматичне перемикання розкладки", y: 218, x: 40, action: #selector(soundsChanged))
        soundReverseCheck = makeCheckbox("Скасування автоперемикання", y: 190, x: 40, action: #selector(soundsChanged))
        soundConvertCheck = makeCheckbox("Конвертація виділеного тексту", y: 162, x: 40, action: #selector(soundsChanged))
        soundLayoutChangeCheck = makeCheckbox("Ручне перемикання розкладки (UA / EN)", y: 134, x: 40, action: #selector(soundsChanged))

        let testBtn = NSButton(title: "Перевірити звук", target: self, action: #selector(testSoundClicked))
        testBtn.frame = NSRect(x: 40, y: 86, width: 150, height: 28)
        testBtn.bezelStyle = .rounded

        view.addSubview(soundEnabledCheck)
        view.addSubview(label)
        view.addSubview(soundAutoSwitchCheck)
        view.addSubview(soundReverseCheck)
        view.addSubview(soundConvertCheck)
        view.addSubview(soundLayoutChangeCheck)
        view.addSubview(testBtn)

        item.view = view
        return item
    }

    private func makeAboutTab() -> NSTabViewItem {
        let item = NSTabViewItem(identifier: "about")
        item.label = "Про програму"
        let view = NSView(frame: NSRect(x: 0, y: 0, width: 500, height: 340))

        let title = NSTextField(labelWithString: "UkrSwitcher")
        title.font = NSFont.boldSystemFont(ofSize: 22)
        title.frame = NSRect(x: 20, y: 265, width: 460, height: 30)
        title.alignment = .center

        let version = NSTextField(labelWithString: "Версія 1.0 • Український перемикач розкладки для macOS")
        version.font = NSFont.systemFont(ofSize: 13)
        version.textColor = .secondaryLabelColor
        version.frame = NSRect(x: 20, y: 238, width: 460, height: 22)
        version.alignment = .center

        let infoText = """
        Автоматичне та ручне перемикання розкладки між українською (UA) та англійською (EN).

        • Працює повністю локально на вашому Mac
        • Без інтеграцій зі сторонніми пошуковиками, телеметрії та реклами
        • Підтримка гарячих клавіш для скасування, конвертації виділеного тексту та зміни регістру
        """
        let info = NSTextField(wrappingLabelWithString: infoText)
        info.frame = NSRect(x: 40, y: 90, width: 420, height: 130)
        info.font = NSFont.systemFont(ofSize: 12.5)

        view.addSubview(title)
        view.addSubview(version)
        view.addSubview(info)

        item.view = view
        return item
    }

    private func makeCheckbox(_ title: String, y: CGFloat, x: CGFloat = 20, action: Selector) -> NSButton {
        let btn = NSButton(checkboxWithTitle: title, target: self, action: action)
        btn.frame = NSRect(x: x, y: y, width: 460 - x, height: 22)
        return btn
    }

    // MARK: - Load & Save

    private func loadValues() {
        let s = Settings.shared
        autoSwitchCheck.state = s.autoSwitchEnabled ? .on : .off
        launchAtLoginCheck.state = s.launchAtLogin ? .on : .off
        rememberLayoutCheck.state = s.rememberLayoutPerApp ? .on : .off
        switchOnConvertCheck.state = s.switchLayoutOnConvertSelection ? .on : .off

        dontTabEnterCheck.state = s.dontSwitchOnTabEnter ? .on : .off
        dontArrowsCheck.state = s.dontSwitchOnArrows ? .on : .off
        dontBackspaceCheck.state = s.dontSwitchOnBackspace ? .on : .off

        soundEnabledCheck.state = s.soundEnabled ? .on : .off
        soundAutoSwitchCheck.state = s.soundOnAutoSwitch ? .on : .off
        soundReverseCheck.state = s.soundOnReverse ? .on : .off
        soundConvertCheck.state = s.soundOnConvertSelection ? .on : .off
        soundLayoutChangeCheck.state = s.soundOnLayoutChange ? .on : .off

        updateSoundCheckboxesEnabled()
        rulesTable.reloadData()
        appsTable.reloadData()
    }

    private func updateSoundCheckboxesEnabled() {
        let enabled = (soundEnabledCheck.state == .on)
        soundAutoSwitchCheck.isEnabled = enabled
        soundReverseCheck.isEnabled = enabled
        soundConvertCheck.isEnabled = enabled
        soundLayoutChangeCheck.isEnabled = enabled
    }

    @objc private func generalChanged() {
        let s = Settings.shared
        s.autoSwitchEnabled = (autoSwitchCheck.state == .on)
        s.launchAtLogin = (launchAtLoginCheck.state == .on)
        s.rememberLayoutPerApp = (rememberLayoutCheck.state == .on)
        s.switchLayoutOnConvertSelection = (switchOnConvertCheck.state == .on)
    }

    @objc private func rulesChanged() {
        let s = Settings.shared
        s.dontSwitchOnTabEnter = (dontTabEnterCheck.state == .on)
        s.dontSwitchOnArrows = (dontArrowsCheck.state == .on)
        s.dontSwitchOnBackspace = (dontBackspaceCheck.state == .on)
    }

    @objc private func soundsChanged() {
        let s = Settings.shared
        s.soundEnabled = (soundEnabledCheck.state == .on)
        s.soundOnAutoSwitch = (soundAutoSwitchCheck.state == .on)
        s.soundOnReverse = (soundReverseCheck.state == .on)
        s.soundOnConvertSelection = (soundConvertCheck.state == .on)
        s.soundOnLayoutChange = (soundLayoutChangeCheck.state == .on)
        updateSoundCheckboxesEnabled()
    }

    @objc private func testSoundClicked() {
        SoundManager.shared.playRaw("switch")
    }

    @objc private func addRuleClicked() {
        let alert = NSAlert()
        alert.messageText = "Додати правило-виняток"
        alert.informativeText = "Введіть слово або префікс, при наборі якого розкладка не буде перемикатися автоматично:"
        alert.addButton(withTitle: "Додати")
        alert.addButton(withTitle: "Скасувати")

        let stack = NSView(frame: NSRect(x: 0, y: 0, width: 280, height: 60))
        let input = NSTextField(frame: NSRect(x: 0, y: 32, width: 280, height: 24))
        input.placeholderString = "Наприклад: docker"

        let popup = NSPopUpButton(frame: NSRect(x: 0, y: 0, width: 280, height: 26))
        for type in MatchType.allCases {
            popup.addItem(withTitle: type.localizedTitle)
        }

        stack.addSubview(input)
        stack.addSubview(popup)
        alert.accessoryView = stack

        if alert.runModal() == .alertFirstButtonReturn {
            let pattern = input.stringValue.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !pattern.isEmpty else { return }
            let idx = popup.indexOfSelectedItem
            let type = MatchType.allCases[max(0, min(idx, MatchType.allCases.count - 1))]
            var rules = Settings.shared.exceptionRules
            rules.append(ExceptionRule(pattern: pattern, matchType: type, caseSensitive: false, enabled: true))
            Settings.shared.exceptionRules = rules
            rulesTable.reloadData()
        }
    }

    @objc private func removeRuleClicked() {
        let row = rulesTable.selectedRow
        guard row >= 0 else { return }
        var rules = Settings.shared.exceptionRules
        guard row < rules.count else { return }
        rules.remove(at: row)
        Settings.shared.exceptionRules = rules
        rulesTable.reloadData()
    }

    @objc private func addAppClicked() {
        let panel = NSOpenPanel()
        panel.title = "Виберіть програму"
        panel.allowedContentTypes = [.application]
        panel.directoryURL = URL(fileURLWithPath: "/Applications")
        panel.allowsMultipleSelection = false

        if panel.runModal() == .OK, let url = panel.url,
           let bundle = Bundle(url: url),
           let bundleID = bundle.bundleIdentifier {
            var list = Settings.shared.disabledBundleIDs
            if !list.contains(bundleID) {
                list.append(bundleID)
                Settings.shared.disabledBundleIDs = list
                appsTable.reloadData()
            }
        }
    }

    @objc private func removeAppClicked() {
        let row = appsTable.selectedRow
        guard row >= 0 else { return }
        var list = Settings.shared.disabledBundleIDs
        guard row < list.count else { return }
        list.remove(at: row)
        Settings.shared.disabledBundleIDs = list
        appsTable.reloadData()
    }

    // MARK: - NSTableViewDataSource / Delegate

    func numberOfRows(in tableView: NSTableView) -> Int {
        if tableView.tag == 1 {
            return Settings.shared.exceptionRules.count
        } else {
            return Settings.shared.disabledBundleIDs.count
        }
    }

    func tableView(_ tableView: NSTableView, objectValueFor tableColumn: NSTableColumn?, row: Int) -> Any? {
        if tableView.tag == 1 {
            let rules = Settings.shared.exceptionRules
            guard row < rules.count else { return nil }
            let rule = rules[row]
            if tableColumn?.identifier.rawValue == "pattern" {
                return rule.pattern
            } else {
                return rule.matchType.localizedTitle
            }
        } else {
            let apps = Settings.shared.disabledBundleIDs
            guard row < apps.count else { return nil }
            return apps[row]
        }
    }
}
