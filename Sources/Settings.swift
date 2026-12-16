import Foundation

enum MatchType: String, Codable, CaseIterable {
    case exact = "exact"
    case prefix = "prefix"
    case contains = "contains"

    var localizedTitle: String {
        switch self {
        case .exact: return "Повністю збігається"
        case .prefix: return "Починається з"
        case .contains: return "Містить"
        }
    }
}

struct ExceptionRule: Codable, Equatable {
    var pattern: String
    var matchType: MatchType
    var caseSensitive: Bool
    var enabled: Bool
}

final class Settings {
    static let shared = Settings()
    static let changedNotification = Notification.Name("UkrSwitcherSettingsChanged")

    private let defaults = UserDefaults.standard

    private enum Keys {
        static let autoSwitchEnabled = "autoSwitchEnabled"
        static let soundEnabled = "soundEnabled"
        static let soundOnAutoSwitch = "soundOnAutoSwitch"
        static let soundOnReverse = "soundOnReverse"
        static let soundOnConvertSelection = "soundOnConvertSelection"
        static let soundOnLayoutChange = "soundOnLayoutChange"
        static let dontSwitchOnTabEnter = "dontSwitchOnTabEnter"
        static let dontSwitchOnArrows = "dontSwitchOnArrows"
        static let dontSwitchOnBackspace = "dontSwitchOnBackspace"
        static let rememberLayoutPerApp = "rememberLayoutPerApp"
        static let switchLayoutOnConvertSelection = "switchLayoutOnConvertSelection"
        static let disabledBundleIDs = "disabledBundleIDs"
        static let exceptionRules = "exceptionRules"
        static let launchAtLogin = "launchAtLogin"
    }

    private init() {
        registerDefaults()
    }

    private func registerDefaults() {
        let defaultRules: [ExceptionRule] = [
            ExceptionRule(pattern: "http", matchType: .prefix, caseSensitive: false, enabled: true),
            ExceptionRule(pattern: "https", matchType: .prefix, caseSensitive: false, enabled: true),
            ExceptionRule(pattern: "www.", matchType: .prefix, caseSensitive: false, enabled: true),
            ExceptionRule(pattern: "ssh", matchType: .exact, caseSensitive: false, enabled: true),
            ExceptionRule(pattern: "git", matchType: .exact, caseSensitive: false, enabled: true),
            ExceptionRule(pattern: "sudo", matchType: .exact, caseSensitive: false, enabled: true),
            ExceptionRule(pattern: "npm", matchType: .exact, caseSensitive: false, enabled: true),
            ExceptionRule(pattern: "brew", matchType: .exact, caseSensitive: false, enabled: true),
            ExceptionRule(pattern: "localhost", matchType: .exact, caseSensitive: false, enabled: true)
        ]

        let rulesData = (try? JSONEncoder().encode(defaultRules)) ?? Data()

        defaults.register(defaults: [
            Keys.autoSwitchEnabled: true,
            Keys.soundEnabled: true,
            Keys.soundOnAutoSwitch: true,
            Keys.soundOnReverse: true,
            Keys.soundOnConvertSelection: true,
            Keys.soundOnLayoutChange: false,
            Keys.dontSwitchOnTabEnter: true,
            Keys.dontSwitchOnArrows: true,
            Keys.dontSwitchOnBackspace: false,
            Keys.rememberLayoutPerApp: false,
            Keys.switchLayoutOnConvertSelection: true,
            Keys.disabledBundleIDs: [
                "com.1password.1password",
                "com.agilebits.onepassword7"
            ],
            Keys.exceptionRules: rulesData,
            Keys.launchAtLogin: false
        ])
    }

    var autoSwitchEnabled: Bool {
        get { defaults.bool(forKey: Keys.autoSwitchEnabled) }
        set { defaults.set(newValue, forKey: Keys.autoSwitchEnabled); notify() }
    }

    var soundEnabled: Bool {
        get { defaults.bool(forKey: Keys.soundEnabled) }
        set { defaults.set(newValue, forKey: Keys.soundEnabled); notify() }
    }

    var soundOnAutoSwitch: Bool {
        get { defaults.bool(forKey: Keys.soundOnAutoSwitch) }
        set { defaults.set(newValue, forKey: Keys.soundOnAutoSwitch); notify() }
    }

    var soundOnReverse: Bool {
        get { defaults.bool(forKey: Keys.soundOnReverse) }
        set { defaults.set(newValue, forKey: Keys.soundOnReverse); notify() }
    }

    var soundOnConvertSelection: Bool {
        get { defaults.bool(forKey: Keys.soundOnConvertSelection) }
        set { defaults.set(newValue, forKey: Keys.soundOnConvertSelection); notify() }
    }

    var soundOnLayoutChange: Bool {
        get { defaults.bool(forKey: Keys.soundOnLayoutChange) }
        set { defaults.set(newValue, forKey: Keys.soundOnLayoutChange); notify() }
    }

    var dontSwitchOnTabEnter: Bool {
        get { defaults.bool(forKey: Keys.dontSwitchOnTabEnter) }
        set { defaults.set(newValue, forKey: Keys.dontSwitchOnTabEnter); notify() }
    }

    var dontSwitchOnArrows: Bool {
        get { defaults.bool(forKey: Keys.dontSwitchOnArrows) }
        set { defaults.set(newValue, forKey: Keys.dontSwitchOnArrows); notify() }
    }

    var dontSwitchOnBackspace: Bool {
        get { defaults.bool(forKey: Keys.dontSwitchOnBackspace) }
        set { defaults.set(newValue, forKey: Keys.dontSwitchOnBackspace); notify() }
    }

    var rememberLayoutPerApp: Bool {
        get { defaults.bool(forKey: Keys.rememberLayoutPerApp) }
        set { defaults.set(newValue, forKey: Keys.rememberLayoutPerApp); notify() }
    }

    var switchLayoutOnConvertSelection: Bool {
        get { defaults.bool(forKey: Keys.switchLayoutOnConvertSelection) }
        set { defaults.set(newValue, forKey: Keys.switchLayoutOnConvertSelection); notify() }
    }

    var disabledBundleIDs: [String] {
        get { defaults.stringArray(forKey: Keys.disabledBundleIDs) ?? [] }
        set { defaults.set(newValue, forKey: Keys.disabledBundleIDs); notify() }
    }

    var exceptionRules: [ExceptionRule] {
        get {
            guard let data = defaults.data(forKey: Keys.exceptionRules),
                  let rules = try? JSONDecoder().decode([ExceptionRule].self, from: data) else {
                return []
            }
            return rules
        }
        set {
            if let data = try? JSONEncoder().encode(newValue) {
                defaults.set(data, forKey: Keys.exceptionRules)
                notify()
            }
        }
    }

    var launchAtLogin: Bool {
        get { defaults.bool(forKey: Keys.launchAtLogin) }
        set {
            defaults.set(newValue, forKey: Keys.launchAtLogin)
            updateLaunchAgent(enabled: newValue)
            notify()
        }
    }

    func matchesException(_ word: String) -> Bool {
        for rule in exceptionRules where rule.enabled && !rule.pattern.isEmpty {
            let candidate = rule.caseSensitive ? word : word.lowercased()
            let pattern = rule.caseSensitive ? rule.pattern : rule.pattern.lowercased()
            switch rule.matchType {
            case .exact:
                if candidate == pattern { return true }
            case .prefix:
                if candidate.hasPrefix(pattern) { return true }
            case .contains:
                if candidate.contains(pattern) { return true }
            }
        }
        return false
    }

    private func updateLaunchAgent(enabled: Bool) {
        let fm = FileManager.default
        guard let home = fm.homeDirectoryForCurrentUser as URL? else { return }
        let agentsDir = home.appendingPathComponent("Library/LaunchAgents")
        let plistURL = agentsDir.appendingPathComponent("com.ukrswitcher.app.plist")

        if !enabled {
            try? fm.removeItem(at: plistURL)
            return
        }

        let execPath = Bundle.main.executablePath ?? "/Applications/UkrSwitcher.app/Contents/MacOS/UkrSwitcher"
        try? fm.createDirectory(at: agentsDir, withIntermediateDirectories: true)

        let plistContent = """
        <?xml version="1.0" encoding="UTF-8"?>
        <!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
        <plist version="1.0">
        <dict>
            <key>Label</key>
            <string>com.ukrswitcher.app</string>
            <key>ProgramArguments</key>
            <array>
                <string>\(execPath)</string>
            </array>
            <key>RunAtLoad</key>
            <true/>
            <key>KeepAlive</key>
            <false/>
        </dict>
        </plist>
        """
        try? plistContent.write(to: plistURL, atomically: true, encoding: .utf8)
    }

    private func notify() {
        NotificationCenter.default.post(name: Settings.changedNotification, object: nil)
    }
}
