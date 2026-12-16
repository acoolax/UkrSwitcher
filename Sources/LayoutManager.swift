import Carbon
import Cocoa

enum LayoutKind: Equatable {
    case ukrainian
    case english
    case other
}

final class LayoutManager {
    static let shared = LayoutManager()

    private init() {}

    func currentLayoutKind() -> LayoutKind {
        guard let current = TISCopyCurrentKeyboardInputSource()?.takeRetainedValue() else {
            return .other
        }
        return classify(source: current)
    }

    func currentLayoutShortTitle() -> String {
        switch currentLayoutKind() {
        case .ukrainian: return "UA"
        case .english: return "EN"
        case .other: return "??"
        }
    }

    func hasRequiredLayouts() -> (hasUkrainian: Bool, hasEnglish: Bool) {
        let sources = selectableKeyboardLayouts()
        let hasUk = sources.contains { classify(source: $0) == .ukrainian }
        let hasEn = sources.contains { classify(source: $0) == .english }
        return (hasUk, hasEn)
    }

    @discardableResult
    func switchTo(_ target: LayoutKind) -> Bool {
        guard target != .other else { return false }
        let sources = selectableKeyboardLayouts()
        // Prefer Ukrainian-PC if multiple Ukrainian layouts are enabled, otherwise first match
        if target == .ukrainian {
            if let pc = sources.first(where: { sourceID($0).lowercased().contains("ukrainian-pc") }) {
                return TISSelectInputSource(pc) == noErr
            }
        }
        if target == .english {
            if let abc = sources.first(where: {
                let id = sourceID($0).lowercased()
                return id.hasSuffix(".abc") || id.hasSuffix(".us")
            }) {
                return TISSelectInputSource(abc) == noErr
            }
        }
        guard let match = sources.first(where: { classify(source: $0) == target }) else {
            return false
        }
        return TISSelectInputSource(match) == noErr
    }

    func toggleLayout() {
        let current = currentLayoutKind()
        if current == .ukrainian {
            if switchTo(.english) {
                SoundManager.shared.play(.enLayout)
            }
        } else {
            if switchTo(.ukrainian) {
                SoundManager.shared.play(.ukLayout)
            }
        }
    }

    private func selectableKeyboardLayouts() -> [TISInputSource] {
        let filter: [CFString: Any] = [
            kTISPropertyInputSourceCategory: kTISCategoryKeyboardInputSource as Any,
            kTISPropertyInputSourceIsSelectCapable: true
        ]
        guard let cfList = TISCreateInputSourceList(filter as CFDictionary, false)?.takeRetainedValue() as? [TISInputSource] else {
            return []
        }
        return cfList
    }

    private func classify(source: TISInputSource) -> LayoutKind {
        let id = sourceID(source).lowercased()
        if id.contains("ukrainian") {
            return .ukrainian
        }
        if let langsRef = TISGetInputSourceProperty(source, kTISPropertyInputSourceLanguages) {
            let langs = Unmanaged<CFArray>.fromOpaque(langsRef).takeUnretainedValue() as? [String] ?? []
            if langs.contains(where: { $0.hasPrefix("uk") }) {
                return .ukrainian
            }
            if langs.contains(where: { $0.hasPrefix("en") }) {
                return .english
            }
        }
        if id.contains(".abc") || id.contains(".us") || id.contains("english") || id.contains("british") {
            return .english
        }
        return .other
    }

    private func sourceID(_ source: TISInputSource) -> String {
        guard let ptr = TISGetInputSourceProperty(source, kTISPropertyInputSourceID) else {
            return ""
        }
        return Unmanaged<CFString>.fromOpaque(ptr).takeUnretainedValue() as String
    }
}
