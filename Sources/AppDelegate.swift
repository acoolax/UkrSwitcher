import ApplicationServices
import Carbon
import Cocoa

final class AppDelegate: NSObject, NSApplicationDelegate {
    private var statusItem: NSStatusItem!
    private var autoSwitchMenuItem: NSMenuItem!
    private var accessibilityMenuItem: NSMenuItem!
    private var accessibilityTimer: Timer?

    func applicationDidFinishLaunching(_ notification: Notification) {
        setupStatusItem()
        setupObservers()
        checkLayouts()
        ensureAccessibilityAndStart()
    }

    func applicationWillTerminate(_ notification: Notification) {
        KeyboardMonitor.shared.stop()
        accessibilityTimer?.invalidate()
    }

    private func setupStatusItem() {
        statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
        updateStatusButton()

        let menu = NSMenu()

        autoSwitchMenuItem = NSMenuItem(
            title: "Перемикати розкладку автоматично",
            action: #selector(toggleAutoSwitch),
            keyEquivalent: ""
        )
        autoSwitchMenuItem.target = self
        autoSwitchMenuItem.state = Settings.shared.autoSwitchEnabled ? .on : .off
        menu.addItem(autoSwitchMenuItem)

        let switchNowItem = NSMenuItem(
            title: "Змінити розкладку (UA ↔ EN)",
            action: #selector(manualToggleLayout),
            keyEquivalent: ""
        )
        switchNowItem.target = self
        menu.addItem(switchNowItem)

        let convertItem = NSMenuItem(
            title: "Конвертувати виділений текст (⌥)",
            action: #selector(convertSelection),
            keyEquivalent: ""
        )
        convertItem.target = self
        menu.addItem(convertItem)

        let caseItem = NSMenuItem(
            title: "Змінити регістр виділеного (⌃⌥C)",
            action: #selector(changeCase),
            keyEquivalent: ""
        )
        caseItem.target = self
        menu.addItem(caseItem)

        menu.addItem(NSMenuItem.separator())

        accessibilityMenuItem = NSMenuItem(
            title: "Надати доступ до Керування (Accessibility)…",
            action: #selector(requestAccessibility),
            keyEquivalent: ""
        )
        accessibilityMenuItem.target = self
        accessibilityMenuItem.isHidden = AXIsProcessTrusted()
        menu.addItem(accessibilityMenuItem)

        let prefsItem = NSMenuItem(
            title: "Налаштування…",
            action: #selector(openPreferences),
            keyEquivalent: ","
        )
        prefsItem.target = self
        menu.addItem(prefsItem)

        menu.addItem(NSMenuItem.separator())

        let quitItem = NSMenuItem(
            title: "Вийти з UkrSwitcher",
            action: #selector(quitApp),
            keyEquivalent: "q"
        )
        quitItem.target = self
        menu.addItem(quitItem)

        statusItem.menu = menu
    }

    private func setupObservers() {
        NotificationCenter.default.addObserver(
            self,
            selector: #selector(settingsChanged),
            name: Settings.changedNotification,
            object: nil
        )

        DistributedNotificationCenter.default().addObserver(
            self,
            selector: #selector(inputSourceChanged),
            name: NSNotification.Name(kTISNotifySelectedKeyboardInputSourceChanged as String),
            object: nil
        )
    }

    @objc private func settingsChanged() {
        autoSwitchMenuItem?.state = Settings.shared.autoSwitchEnabled ? .on : .off
        updateStatusButton()
    }

    @objc private func inputSourceChanged() {
        DispatchQueue.main.async { [weak self] in
            self?.updateStatusButton()
        }
    }

    private func updateStatusButton() {
        guard let button = statusItem?.button else { return }
        let code = LayoutManager.shared.currentLayoutShortTitle()
        let enabled = Settings.shared.autoSwitchEnabled
        let trusted = AXIsProcessTrusted()
        if !trusted {
            button.title = "\(code)⚠"
        } else {
            button.title = enabled ? code : "\(code)✕"
        }
        button.toolTip = enabled
            ? "UkrSwitcher: автоперемикання увімкнено (\(code))"
            : "UkrSwitcher: автоперемикання вимкнено"
    }

    private func ensureAccessibilityAndStart() {
        if AXIsProcessTrusted() {
            accessibilityMenuItem?.isHidden = true
            KeyboardMonitor.shared.start()
            return
        }

        let options = [kAXTrustedCheckOptionPrompt.takeUnretainedValue() as String: true] as CFDictionary
        _ = AXIsProcessTrustedWithOptions(options)

        accessibilityTimer = Timer.scheduledTimer(withTimeInterval: 1.5, repeats: true) { [weak self] timer in
            if AXIsProcessTrusted() {
                timer.invalidate()
                self?.accessibilityTimer = nil
                self?.accessibilityMenuItem?.isHidden = true
                KeyboardMonitor.shared.start()
            }
        }
    }

    private func checkLayouts() {
        let status = LayoutManager.shared.hasRequiredLayouts()
        if !status.hasUkrainian || !status.hasEnglish {
            let alert = NSAlert()
            alert.messageText = "Перевірка розкладок клавіатури"
            alert.informativeText = "Для роботи UkrSwitcher потрібно, щоб у macOS були додані українська та англійська (ABC / США) розкладки.\n\nВідкрийте «Системні налаштування → Клавіатура → Джерела вводу» та додайте відсутню розкладку."
            alert.addButton(withTitle: "Зрозуміло")
            alert.runModal()
        }
    }

    @objc private func toggleAutoSwitch() {
        Settings.shared.autoSwitchEnabled.toggle()
    }

    @objc private func manualToggleLayout() {
        LayoutManager.shared.toggleLayout()
        updateStatusButton()
    }

    @objc private func convertSelection() {
        KeyboardMonitor.shared.convertSelectionOrUndo()
    }

    @objc private func changeCase() {
        KeyboardMonitor.shared.changeSelectionCase()
    }

    @objc private func requestAccessibility() {
        let options = [kAXTrustedCheckOptionPrompt.takeUnretainedValue() as String: true] as CFDictionary
        _ = AXIsProcessTrustedWithOptions(options)
        if let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility") {
            NSWorkspace.shared.open(url)
        }
    }

    @objc private func openPreferences() {
        PreferencesWindowController.shared.showWindowAndActivate()
    }

    @objc private func quitApp() {
        NSApp.terminate(nil)
    }
}
