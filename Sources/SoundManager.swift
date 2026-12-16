import Cocoa

enum SoundEvent: String {
    case autoSwitch = "switch"
    case reverse = "reverse"
    case replace = "replace"
    case misprint = "misprint"
    case ukLayout = "uk"
    case enLayout = "en"
}

final class SoundManager {
    static let shared = SoundManager()
    private var cache: [String: NSSound] = [:]

    private init() {}

    func play(_ event: SoundEvent) {
        let s = Settings.shared
        guard s.soundEnabled else { return }

        switch event {
        case .autoSwitch:
            guard s.soundOnAutoSwitch else { return }
        case .reverse:
            guard s.soundOnReverse else { return }
        case .replace:
            guard s.soundOnConvertSelection else { return }
        case .ukLayout, .enLayout:
            guard s.soundOnLayoutChange else { return }
        case .misprint:
            break
        }

        playRaw(event.rawValue)
    }

    func playRaw(_ name: String) {
        if let cached = cache[name] {
            cached.stop()
            cached.play()
            return
        }
        guard let url = Bundle.main.url(forResource: name, withExtension: "wav", subdirectory: "sounds"),
              let sound = NSSound(contentsOf: url, byReference: true) else {
            return
        }
        cache[name] = sound
        sound.play()
    }
}
