import Foundation

final class LanguageDetector {
    static let shared = LanguageDetector()

    private var sessionExceptions: Set<String> = []

    private let enToUk: [Character: Character] = [
        "q": "й", "w": "ц", "e": "у", "r": "к", "t": "е", "y": "н", "u": "г", "i": "ш", "o": "щ", "p": "з", "[": "х", "]": "ї",
        "a": "ф", "s": "і", "d": "в", "f": "а", "g": "п", "h": "р", "j": "о", "k": "л", "l": "д", ";": "ж", "'": "є",
        "z": "я", "x": "ч", "c": "с", "v": "м", "b": "и", "n": "т", "m": "ь", ",": "б", ".": "ю", "/": ".",
        "`": "'", "\\": "ґ",
        "Q": "Й", "W": "Ц", "E": "У", "R": "К", "T": "Е", "Y": "Н", "U": "Г", "I": "Ш", "O": "Щ", "P": "З", "{": "Х", "}": "Ї",
        "A": "Ф", "S": "І", "D": "В", "F": "А", "G": "П", "H": "Р", "J": "О", "K": "Л", "L": "Д", ":": "Ж", "\"": "Є",
        "Z": "Я", "X": "Ч", "C": "С", "V": "М", "B": "И", "N": "Т", "M": "Ь", "<": "Б", ">": "Ю",
        "~": "₴", "|": "Ґ"
    ]

    private lazy var ukToEn: [Character: Character] = {
        var map: [Character: Character] = [:]
        for (k, v) in enToUk {
            if map[v] == nil {
                map[v] = k
            }
        }
        // Additional Apple Ukrainian layout mappings
        map["’"] = "`"
        return map
    }()

    private let ukVowels: Set<Character> = Set("аеєиіїоуюяАЕЄИІЇОУЮЯ")
    private let enVowels: Set<Character> = Set("aeiouyAEIOUY")

    private let commonEnglishWords: Set<String> = [
        "the", "and", "for", "are", "but", "not", "you", "all", "can", "had", "her", "was", "one", "our", "out",
        "day", "get", "has", "him", "his", "how", "man", "new", "now", "old", "see", "two", "way", "who", "boy",
        "did", "its", "let", "put", "say", "she", "too", "use", "that", "with", "have", "this", "will", "your",
        "from", "they", "know", "want", "been", "good", "much", "some", "time", "very", "when", "come", "here",
        "just", "like", "long", "make", "many", "more", "only", "over", "such", "take", "than", "them", "well",
        "were", "what", "work", "year", "back", "call", "came", "each", "even", "find", "give", "hand", "high",
        "keep", "last", "left", "life", "live", "look", "made", "most", "move", "must", "name", "need", "next",
        "open", "part", "play", "said", "same", "seem", "show", "side", "tell", "turn", "used", "week", "went",
        "word", "about", "after", "again", "being", "could", "every", "first", "found", "great", "house", "large",
        "might", "never", "other", "place", "point", "right", "small", "sound", "still", "study", "their", "there",
        "these", "thing", "think", "those", "three", "under", "water", "where", "which", "while", "world", "would",
        "write", "hello", "thanks", "thank", "please", "sorry", "yes", "yeah", "okay", "sure", "true", "false",
        "null", "void", "func", "class", "struct", "enum", "import", "return", "print", "test", "code", "file",
        "data", "user", "home", "page", "link", "list", "view", "edit", "save", "done", "help", "info", "apps",
        "mac", "macos", "apple", "swift", "xcode", "git", "push", "pull", "commit", "branch", "merge", "build",
        "start", "stop", "run", "exit", "quit", "open", "close", "copy", "paste", "undo", "redo", "type", "text"
    ]

    private let commonUkrainianWords: Set<String> = [
        "привіт", "добре", "дякую", "будь", "ласка", "можна", "треба", "буде", "було", "бути", "має", "маю",
        "може", "можу", "знаю", "хочу", "дуже", "тільки", "також", "тому", "якщо", "коли", "куди", "звідки",
        "чому", "навіщо", "хто", "що", "який", "яка", "яке", "які", "цей", "ця", "це", "ці", "той", "та", "те",
        "він", "вона", "воно", "вони", "ми", "ви", "ти", "мене", "тебе", "його", "її", "їх", "нас", "вас",
        "мені", "тобі", "йому", "їй", "нам", "вам", "їм", "собі", "себе", "мій", "моя", "моє", "мої", "твій",
        "наш", "ваш", "свій", "всі", "весь", "вся", "все", "ще", "вже", "тут", "там", "зараз", "потім", "завжди",
        "ніколи", "часто", "іноді", "швидко", "повільно", "багато", "мало", "більше", "менше", "краще", "гірше",
        "гарно", "чудово", "супер", "клас", "нормально", "погано", "правда", "звичайно", "звісно", "мабуть",
        "напевно", "можливо", "давай", "давайте", "ходімо", "пішли", "пока", "бувай", "папа", "привіт", "вітаю",
        "ранок", "день", "вечір", "ніч", "сьогодні", "вчора", "завтра", "тиждень", "місяць", "рік", "час", "хвилин",
        "робота", "дім", "місто", "країна", "україна", "київ", "львів", "одеса", "харків", "дніпро", "мова",
        "слово", "текст", "лист", "повідомлення", "програма", "додаток", "комп", "ноутбук", "телефон", "екран",
        "кнопка", "вікно", "файл", "папка", "пошук", "сайт", "інтернет", "пошта", "новини", "питання", "відповідь",
        "проблема", "рішення", "ідея", "план", "список", "таблиця", "дані", "код", "помилка", "успіх", "результат",
        "люблю", "любов", "життя", "світ", "людина", "люди", "друг", "друзі", "сім", "родина", "мама", "тато",
        "для", "про", "при", "під", "над", "між", "через", "після", "перед", "біля", "коло", "без", "від", "до",
        "на", "за", "по", "не", "ні", "так", "але", "або", "хоча", "бо", "щоб", "ніж", "як", "від", "зі", "із"
    ]

    private let impossibleEnSequences: [String] = [
        "ghb", "zrb", "zrc", "lfdf", "lj,", "cjh", "crj", "vty", "nfr", "gjx", "jcn", "cgf",
        "lzv", "czr", "ndj", "gtht", "ghj", "zry", "vtys", "nt,t", "djy", "dsy", "dsh", "xfc",
        "rjk", "gjr", "lj,h", "pyf", "rjy", "cj,", "vj;", "njuj", "wtq", "wt", "z[", "d]",
        "k.,", "l.,", "crjht", "gjrf", "l.,k", "lj,ht", "ghbdsn", "lfdfq", "zrbq", "oj"
    ]

    private let enCommonBigrams: Set<String> = [
        "th", "he", "in", "er", "an", "re", "on", "at", "en", "nd", "ti", "es", "or", "te", "of",
        "ed", "is", "it", "al", "ar", "st", "to", "nt", "ng", "se", "ha", "as", "ou", "io", "le",
        "ve", "co", "me", "de", "hi", "ri", "ro", "ic", "ne", "ea", "ra", "ce", "li", "ch", "ll",
        "be", "ma", "si", "om", "ur", "ca", "el", "ta", "la", "ns", "ge", "lo", "os", "pe", "ec",
        "pr", "wi", "wh", "wo", "ho", "yo", "my", "no", "so", "do", "go", "up", "by", "if", "we"
    ]

    private let ukCommonBigrams: Set<String> = [
        "на", "по", "ст", "ро", "но", "ен", "ня", "ти", "ов", "ра", "пр", "ко", "то", "ни", "ос",
        "ва", "та", "за", "не", "від", "до", "ля", "ін", "іс", "ви", "ри", "ал", "ан", "ре", "ор",
        "ак", "ат", "ер", "ес", "ет", "ий", "их", "ій", "ім", "іт", "ка", "ки", "ла", "ле", "ли",
        "ло", "ма", "ме", "ми", "мо", "об", "од", "ож", "ок", "ол", "ом", "он", "оп", "от", "оч",
        "па", "пе", "пи", "пі", "при", "про", "са", "се", "си", "сі", "ск", "сл", "см", "сн", "со",
        "сп", "су", "тв", "те", "тр", "ту", "ув", "уд", "ук", "ул", "ум", "ун", "уп", "ур", "ут",
        "ця", "ць", "ча", "че", "чи", "чі", "ша", "ши", "шл", "ще", "що", "юч", "яв", "як", "ям",
        "ян", "яс", "ят", "бо", "бу", "ві", "во", "вс", "га", "го", "да", "де", "ди", "ді", "дн",
        "ду", "жа", "же", "жи", "жу", "зі", "зн", "зо", "зу", "їх", "її", "єт", "єю", "ть", "ся"
    ]

    private init() {}

    func addSessionException(_ word: String) {
        sessionExceptions.insert(word.lowercased())
    }

    func clearSessionExceptions() {
        sessionExceptions.removeAll()
    }

    func convertToUkrainian(_ text: String) -> String {
        String(text.map { enToUk[$0] ?? $0 })
    }

    func convertToEnglish(_ text: String) -> String {
        String(text.map { ukToEn[$0] ?? $0 })
    }

    func convertText(_ text: String) -> (converted: String, targetLayout: LayoutKind) {
        var cyrillicCount = 0
        var latinCount = 0
        for scalar in text.unicodeScalars {
            if (0x0400...0x04FF).contains(scalar.value) {
                cyrillicCount += 1
            } else if (0x0041...0x005A).contains(scalar.value) || (0x0061...0x007A).contains(scalar.value) {
                latinCount += 1
            }
        }
        if cyrillicCount >= latinCount {
            return (convertToEnglish(text), .english)
        } else {
            return (convertToUkrainian(text), .ukrainian)
        }
    }

    func shouldSwitch(word: String, currentLayout: LayoutKind) -> (target: LayoutKind, converted: String)? {
        guard currentLayout != .other else { return nil }
        guard word.count >= 2 else { return nil }
        if Settings.shared.matchesException(word) { return nil }
        if sessionExceptions.contains(word.lowercased()) { return nil }

        // Ignore words containing digits or @ / ://
        if word.contains(where: { $0.isNumber }) || word.contains("@") || word.contains("://") {
            return nil
        }

        let lower = word.lowercased()

        if currentLayout == .english {
            if commonEnglishWords.contains(lower) {
                return nil
            }
            let uk = convertToUkrainian(word)
            let ukLower = uk.lowercased()
            // Must actually change something and produce Cyrillic letters
            guard uk != word, ukLower.contains(where: { ukVowels.contains($0) || ($0 >= "а" && $0 <= "я") || $0 == "і" || $0 == "ї" || $0 == "є" || $0 == "ґ" }) else {
                return nil
            }
            if commonUkrainianWords.contains(ukLower) {
                return (.ukrainian, uk)
            }
            // Check if word has Ukrainian-mapped punctuation inside letters (e.g. `,` `.` `;` `'` `[` `]`)
            let hasMappedPunct = lower.contains(where: { ";'[],.".contains($0) })
            if hasMappedPunct && ukLower.contains(where: { ukVowels.contains($0) }) {
                return (.ukrainian, uk)
            }
            // Check impossible English sequences
            if impossibleEnSequences.contains(where: { lower.contains($0) }) && ukLower.contains(where: { ukVowels.contains($0) }) {
                return (.ukrainian, uk)
            }
            // Bigram comparison
            let enScore = englishScore(lower)
            let ukScore = ukrainianScore(ukLower)
            if ukScore >= 2 && enScore <= 0 {
                return (.ukrainian, uk)
            }
            if ukScore - enScore >= 2 {
                return (.ukrainian, uk)
            }
            return nil
        } else {
            // Current layout is Ukrainian
            if commonUkrainianWords.contains(lower) {
                return nil
            }
            let en = convertToEnglish(word)
            let enLower = en.lowercased()
            guard en != word, enLower.contains(where: { ($0 >= "a" && $0 <= "z") }) else {
                return nil
            }
            if commonEnglishWords.contains(enLower) {
                return (.english, en)
            }
            // Impossible Ukrainian start with 'ь' (mapped from 'm')
            if lower.hasPrefix("ь") && enLower.contains(where: { enVowels.contains($0) }) {
                return (.english, en)
            }
            let ukScore = ukrainianScore(lower)
            let enScore = englishScore(enLower)
            if enScore >= 2 && ukScore <= 0 {
                return (.english, en)
            }
            if enScore - ukScore >= 2 {
                return (.english, en)
            }
            return nil
        }
    }

    private func englishScore(_ word: String) -> Int {
        let chars = Array(word)
        var score = 0
        let hasVowel = chars.contains { enVowels.contains($0) }
        if !hasVowel && chars.count >= 3 {
            score -= 3
        }
        for i in 0..<(chars.count - 1) {
            let pair = String([chars[i], chars[i + 1]])
            if enCommonBigrams.contains(pair) {
                score += 1
            }
        }
        // Penalize non-letter punctuation in English words
        if chars.contains(where: { ";'[],.".contains($0) }) {
            score -= 3
        }
        return score
    }

    private func ukrainianScore(_ word: String) -> Int {
        let chars = Array(word)
        var score = 0
        let hasVowel = chars.contains { ukVowels.contains($0) }
        if !hasVowel && chars.count >= 3 {
            score -= 3
        }
        for i in 0..<(chars.count - 1) {
            let pair = String([chars[i], chars[i + 1]])
            if ukCommonBigrams.contains(pair) {
                score += 1
            }
        }
        if chars.first == "ь" {
            score -= 3
        }
        return score
    }
}
