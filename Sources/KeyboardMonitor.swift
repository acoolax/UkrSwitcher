import ApplicationServices
import Carbon
import Cocoa

private let ukrSwitcherMagicTag: Int64 = 0x554B5253

final class KeyboardMonitor {
    static let shared = KeyboardMonitor()

    private var eventTap: CFMachPort?
    private var runLoopSource: CFRunLoopSource?

    private var wordBuffer: String = ""
    private var suppressedUntilBoundary: Bool = false
    private var optionTapPending: Bool = false
    private var optionTapStartTime: Date?

    private struct LastSwitch {
        let originalWord: String
        let convertedWord: String
        let originalLayout: LayoutKind
        let boundary: String
        let timestamp: Date
    }

    private struct LastTyped {
        let word: String
        let boundary: String
        let layout: LayoutKind
        let timestamp: Date
    }

    private var lastAutoSwitch: LastSwitch?
    private var lastTypedWord: LastTyped?
    private var appLayouts: [String: LayoutKind] = [:]
    private var workspaceObserver: NSObjectProtocol?

    private init() {
        setupAppSwitchObserver()
    }

    var isRunning: Bool {
        eventTap != nil
    }

    func start() {
        guard eventTap == nil else { return }

        let mask = (1 << CGEventType.keyDown.rawValue) | (1 << CGEventType.flagsChanged.rawValue)
        let selfPtr = Unmanaged.passUnretained(self).toOpaque()

        guard let tap = CGEvent.tapCreate(
            tap: .cgSessionEventTap,
            place: .headInsertEventTap,
            options: .defaultTap,
            eventsOfInterest: CGEventMask(mask),
            callback: { proxy, type, event, userInfo in
                guard let userInfo = userInfo else {
                    return Unmanaged.passUnretained(event)
                }
                let monitor = Unmanaged<KeyboardMonitor>.fromOpaque(userInfo).takeUnretainedValue()
                return monitor.handleEvent(proxy: proxy, type: type, event: event)
            },
            userInfo: selfPtr
        ) else {
            return
        }

        eventTap = tap
        let source = CFMachPortCreateRunLoopSource(kCFAllocatorDefault, tap, 0)
        runLoopSource = source
        CFRunLoopAddSource(CFRunLoopGetMain(), source, .commonModes)
        CGEvent.tapEnable(tap: tap, enable: true)
    }

    func stop() {
        if let source = runLoopSource {
            CFRunLoopRemoveSource(CFRunLoopGetMain(), source, .commonModes)
            runLoopSource = nil
        }
        if let tap = eventTap {
            CGEvent.tapEnable(tap: tap, enable: false)
            eventTap = nil
        }
        wordBuffer = ""
    }

    private func setupAppSwitchObserver() {
        workspaceObserver = NSWorkspace.shared.notificationCenter.addObserver(
            forName: NSWorkspace.didActivateApplicationNotification,
            object: nil,
            queue: .main
        ) { [weak self] note in
            guard let self = self else { return }
            self.wordBuffer = ""
            self.suppressedUntilBoundary = false

            if Settings.shared.rememberLayoutPerApp,
               let app = note.userInfo?[NSWorkspace.applicationUserInfoKey] as? NSRunningApplication,
               let bundleID = app.bundleIdentifier {
                if let saved = self.appLayouts[bundleID] {
                    LayoutManager.shared.switchTo(saved)
                }
            }
        }
    }

    private func currentAppBundleID() -> String? {
        NSWorkspace.shared.frontmostApplication?.bundleIdentifier
    }

    private func handleEvent(proxy: CGEventTapProxy, type: CGEventType, event: CGEvent) -> Unmanaged<CGEvent>? {
        if type == .tapDisabledByTimeout || type == .tapDisabledByUserInput {
            if let tap = eventTap {
                CGEvent.tapEnable(tap: tap, enable: true)
            }
            return Unmanaged.passUnretained(event)
        }

        if type == .flagsChanged {
            let keyCode = event.getIntegerValueField(.keyboardEventKeycode)
            let flags = event.flags
            let optionDown = flags.contains(.maskAlternate)
            let otherModifiers = flags.contains(.maskCommand) || flags.contains(.maskControl) || flags.contains(.maskShift)

            if optionDown && !otherModifiers && (keyCode == 0x3A || keyCode == 0x3D) {
                optionTapPending = true
                optionTapStartTime = Date()
            } else if !optionDown && optionTapPending {
                optionTapPending = false
                if !otherModifiers, let start = optionTapStartTime, Date().timeIntervalSince(start) < 0.45 {
                    DispatchQueue.main.async { [weak self] in
                        self?.convertSelectionOrUndo()
                    }
                }
            } else if otherModifiers {
                optionTapPending = false
            }
            return Unmanaged.passUnretained(event)
        }

        guard type == .keyDown else {
            return Unmanaged.passUnretained(event)
        }

        // Ignore our own synthetic events
        if event.getIntegerValueField(.eventSourceUserData) == ukrSwitcherMagicTag {
            return Unmanaged.passUnretained(event)
        }

        optionTapPending = false

        // Ignore password fields / secure input
        if IsSecureEventInputEnabled() {
            wordBuffer = ""
            return Unmanaged.passUnretained(event)
        }

        let keyCode = event.getIntegerValueField(.keyboardEventKeycode)
        let flags = event.flags

        let hasCtrlOpt = flags.contains(.maskControl) && flags.contains(.maskAlternate) && !flags.contains(.maskCommand)
        if hasCtrlOpt {
            if keyCode == 6 { // Z -> Undo last auto-switch or convert selection
                DispatchQueue.main.async { [weak self] in
                    self?.convertSelectionOrUndo()
                }
                return nil
            }
            if keyCode == 1 { // S -> Toggle auto-switch
                DispatchQueue.main.async {
                    Settings.shared.autoSwitchEnabled.toggle()
                }
                return nil
            }
            if keyCode == 8 { // C -> Change case of selection
                DispatchQueue.main.async { [weak self] in
                    self?.changeSelectionCase()
                }
                return nil
            }
        }

        // Ignore if disabled for frontmost app
        if let bundleID = currentAppBundleID(),
           Settings.shared.disabledBundleIDs.contains(bundleID) {
            wordBuffer = ""
            return Unmanaged.passUnretained(event)
        }

        if Settings.shared.rememberLayoutPerApp, let bundleID = currentAppBundleID() {
            appLayouts[bundleID] = LayoutManager.shared.currentLayoutKind()
        }

        guard Settings.shared.autoSwitchEnabled else {
            wordBuffer = ""
            return Unmanaged.passUnretained(event)
        }

        // Command / Control / Option shortcuts reset buffer
        if flags.contains(.maskCommand) || flags.contains(.maskControl) || flags.contains(.maskAlternate) {
            wordBuffer = ""
            return Unmanaged.passUnretained(event)
        }

        // Arrow keys
        if keyCode == 0x7B || keyCode == 0x7C || keyCode == 0x7D || keyCode == 0x7E {
            wordBuffer = ""
            if Settings.shared.dontSwitchOnArrows {
                suppressedUntilBoundary = true
            }
            return Unmanaged.passUnretained(event)
        }

        // Backspace
        if keyCode == 0x33 {
            if Settings.shared.dontSwitchOnBackspace {
                wordBuffer = ""
                suppressedUntilBoundary = true
            } else if !wordBuffer.isEmpty {
                wordBuffer.removeLast()
            }
            return Unmanaged.passUnretained(event)
        }

        // Forward Delete / Escape
        if keyCode == 0x75 || keyCode == 0x35 {
            wordBuffer = ""
            suppressedUntilBoundary = false
            return Unmanaged.passUnretained(event)
        }

        // Tab or Return/Enter
        let isTabOrEnter = (keyCode == 0x30 || keyCode == 0x24 || keyCode == 0x4C)
        let isSpace = (keyCode == 0x31)

        if isTabOrEnter || isSpace {
            if isTabOrEnter && Settings.shared.dontSwitchOnTabEnter {
                wordBuffer = ""
                suppressedUntilBoundary = false
                return Unmanaged.passUnretained(event)
            }

            let word = wordBuffer
            wordBuffer = ""
            let wasSuppressed = suppressedUntilBoundary
            suppressedUntilBoundary = false

            guard !wasSuppressed, !word.isEmpty else {
                return Unmanaged.passUnretained(event)
            }

            let currentLayout = LayoutManager.shared.currentLayoutKind()
            if let decision = LanguageDetector.shared.shouldSwitch(word: word, currentLayout: currentLayout) {
                let boundaryChar: String
                if isSpace {
                    boundaryChar = " "
                } else if keyCode == 0x30 {
                    boundaryChar = "\t"
                } else {
                    boundaryChar = "\n"
                }

                lastAutoSwitch = LastSwitch(
                    originalWord: word,
                    convertedWord: decision.converted,
                    originalLayout: currentLayout,
                    boundary: boundaryChar,
                    timestamp: Date()
                )

                DispatchQueue.main.async { [weak self] in
                    self?.replaceTypedWord(
                        count: word.count,
                        with: decision.converted,
                        boundary: boundaryChar,
                        targetLayout: decision.target
                    )
                    SoundManager.shared.play(.autoSwitch)
                }
                return nil
            }

            let boundaryChar = isSpace ? " " : (keyCode == 0x30 ? "\t" : "\n")
            lastTypedWord = LastTyped(word: word, boundary: boundaryChar, layout: currentLayout, timestamp: Date())

            return Unmanaged.passUnretained(event)
        }

        // Regular character
        let charStr = unicodeString(from: event)
        guard !charStr.isEmpty else {
            return Unmanaged.passUnretained(event)
        }

        if !suppressedUntilBoundary {
            if wordBuffer.count < 64 {
                wordBuffer.append(charStr)
            } else {
                wordBuffer = ""
            }
        }

        return Unmanaged.passUnretained(event)
    }

    private func unicodeString(from event: CGEvent) -> String {
        var length = 0
        var buffer = [UniChar](repeating: 0, count: 8)
        event.keyboardGetUnicodeString(maxStringLength: 8, actualStringLength: &length, unicodeString: &buffer)
        guard length > 0 else { return "" }
        return String(utf16CodeUnits: buffer, count: length)
    }

    private func replaceTypedWord(count: Int, with replacement: String, boundary: String, targetLayout: LayoutKind) {
        sendBackspaces(count: count)
        LayoutManager.shared.switchTo(targetLayout)
        sendUnicodeString(replacement)
        if boundary == "\n" {
            sendVirtualKey(0x24)
        } else if boundary == "\t" {
            sendVirtualKey(0x30)
        } else if !boundary.isEmpty {
            sendUnicodeString(boundary)
        }
    }

    func convertSelectionOrUndo() {
        // Never touch password fields / secure input
        if IsSecureEventInputEnabled() { return }

        // 1. Undo a recent auto-switch
        if let last = lastAutoSwitch,
           Date().timeIntervalSince(last.timestamp) < 15.0,
           wordBuffer.isEmpty {
            lastAutoSwitch = nil
            LanguageDetector.shared.addSessionException(last.originalWord)
            let totalToDelete = last.convertedWord.count + (last.boundary.isEmpty ? 0 : 1)
            sendBackspaces(count: totalToDelete)
            LayoutManager.shared.switchTo(last.originalLayout)
            sendUnicodeString(last.originalWord)
            if last.boundary == "\n" {
                sendVirtualKey(0x24)
            } else if last.boundary == "\t" {
                sendVirtualKey(0x30)
            } else if !last.boundary.isEmpty {
                sendUnicodeString(last.boundary)
            }
            lastTypedWord = LastTyped(
                word: last.originalWord,
                boundary: last.boundary,
                layout: last.originalLayout,
                timestamp: Date()
            )
            SoundManager.shared.play(.reverse)
            return
        }

        // 2. If user is currently typing a word, convert it in place and keep it in lastTypedWord for repeat Alt
        if !wordBuffer.isEmpty {
            let word = wordBuffer
            wordBuffer = ""
            let result = LanguageDetector.shared.convertText(word)
            sendBackspaces(count: word.count)
            LayoutManager.shared.switchTo(result.targetLayout)
            sendUnicodeString(result.converted)
            lastTypedWord = LastTyped(
                word: result.converted,
                boundary: "",
                layout: result.targetLayout,
                timestamp: Date()
            )
            SoundManager.shared.play(.replace)
            return
        }

        // 3. Otherwise convert selected text via clipboard
        transformSelection { text in
            let result = LanguageDetector.shared.convertText(text)
            if Settings.shared.switchLayoutOnConvertSelection {
                LayoutManager.shared.switchTo(result.targetLayout)
            }
            SoundManager.shared.play(.replace)
            return result.converted
        }
    }

    func changeSelectionCase() {
        transformSelection { text in
            let upper = text.uppercased()
            let lower = text.lowercased()
            if text == upper {
                return lower
            } else if text == lower {
                return text.capitalized
            } else {
                return upper
            }
        }
    }

    private func transformSelection(_ transform: @escaping (String) -> String) {
        // Also covers case change, which falls back to retyping the last word
        if IsSecureEventInputEnabled() { return }

        let pasteboard = NSPasteboard.general
        let previousContents = pasteboard.string(forType: .string)
        let previousChangeCount = pasteboard.changeCount

        // Send Cmd+C
        sendVirtualKey(0x08, flags: .maskCommand)

        DispatchQueue.main.asyncAfter(deadline: .now() + 0.12) {
            guard pasteboard.changeCount != previousChangeCount,
                  let selected = pasteboard.string(forType: .string),
                  !selected.isEmpty else {
                // Fallback: convert lastTypedWord if recent and nothing was selected
                if let lastTyped = self.lastTypedWord,
                   Date().timeIntervalSince(lastTyped.timestamp) < 30.0 {
                    let result = LanguageDetector.shared.convertText(lastTyped.word)
                    let totalToDelete = lastTyped.word.count + (lastTyped.boundary.isEmpty ? 0 : 1)
                    self.sendBackspaces(count: totalToDelete)
                    LayoutManager.shared.switchTo(result.targetLayout)
                    self.sendUnicodeString(result.converted)
                    if lastTyped.boundary == "\n" {
                        self.sendVirtualKey(0x24)
                    } else if lastTyped.boundary == "\t" {
                        self.sendVirtualKey(0x30)
                    } else if !lastTyped.boundary.isEmpty {
                        self.sendUnicodeString(lastTyped.boundary)
                    }
                    self.lastTypedWord = LastTyped(
                        word: result.converted,
                        boundary: lastTyped.boundary,
                        layout: result.targetLayout,
                        timestamp: Date()
                    )
                    SoundManager.shared.play(.replace)
                }
                return
            }

            let transformed = transform(selected)
            pasteboard.clearContents()
            pasteboard.setString(transformed, forType: .string)

            // Send Cmd+V
            self.sendVirtualKey(0x09, flags: .maskCommand)

            // Restore previous clipboard after paste completes
            if let prev = previousContents {
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.15) {
                    pasteboard.clearContents()
                    pasteboard.setString(prev, forType: .string)
                }
            }
        }
    }

    private func sendBackspaces(count: Int) {
        guard count > 0 else { return }
        for _ in 0..<count {
            sendVirtualKey(0x33)
        }
    }

    private func sendVirtualKey(_ keyCode: CGKeyCode, flags: CGEventFlags = []) {
        let source = CGEventSource(stateID: .hidSystemState)
        if let down = CGEvent(keyboardEventSource: source, virtualKey: keyCode, keyDown: true),
           let up = CGEvent(keyboardEventSource: source, virtualKey: keyCode, keyDown: false) {
            down.flags = flags
            up.flags = flags
            down.setIntegerValueField(.eventSourceUserData, value: ukrSwitcherMagicTag)
            up.setIntegerValueField(.eventSourceUserData, value: ukrSwitcherMagicTag)
            down.post(tap: .cgAnnotatedSessionEventTap)
            up.post(tap: .cgAnnotatedSessionEventTap)
        }
    }

    private func sendUnicodeString(_ string: String) {
        let source = CGEventSource(stateID: .hidSystemState)
        for char in string {
            let utf16 = Array(String(char).utf16)
            if let down = CGEvent(keyboardEventSource: source, virtualKey: 0, keyDown: true),
               let up = CGEvent(keyboardEventSource: source, virtualKey: 0, keyDown: false) {
                down.keyboardSetUnicodeString(stringLength: utf16.count, unicodeString: utf16)
                up.keyboardSetUnicodeString(stringLength: utf16.count, unicodeString: utf16)
                down.setIntegerValueField(.eventSourceUserData, value: ukrSwitcherMagicTag)
                up.setIntegerValueField(.eventSourceUserData, value: ukrSwitcherMagicTag)
                down.post(tap: .cgAnnotatedSessionEventTap)
                up.post(tap: .cgAnnotatedSessionEventTap)
            }
        }
    }
}
