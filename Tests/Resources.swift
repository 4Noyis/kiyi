import Foundation

@main
struct CheckResources {
    // Keep the instructions in sync with the labels users actually see.
    private static func checkGuidance(_ labels: [String: String], language: String) {
        let actions = [
            "Start Kıyı with Auto and wait for Proxy on.": ["Start", "Proxy on"],
            "If a check fails, open Details and choose Retest.": ["Details", "Retest"],
            "Proxy connection failed. Stop and restart Kıyı’s proxy.": ["Stop", "Start"],
            "Discord checks timed out. Wait a moment and retest.": ["Retest"]
        ]
        for (key, controls) in actions {
            guard let text = labels[key] else { fatalError("Missing guidance in \(language) / \(key)") }
            var remaining = text[...]
            for control in controls {
                guard let title = labels[control], let range = remaining.range(of: title) else {
                    fatalError("Missing or misplaced \(control) in \(language) / \(key)")
                }
                remaining = remaining[range.upperBound...]
            }
        }
    }

    static func main() throws {
        let root = Bundle.main.resourceURL!
        let languages: Set<String> = ["en", "tr", "ru", "de", "fr", "es", "pt-PT", "zh-Hans"]
        precondition(Bundle.main.developmentLocalization == "en")
        precondition(Set(Bundle.main.localizations) == languages)
        func strings(_ language: String, _ table: String = "Localizable") throws -> [String: String] {
            let path = root.appendingPathComponent("\(language).lproj/\(table).strings")
            let data = try Data(contentsOf: path)
            let entries = try PropertyListDecoder().decode([String: String].self, from: data)
            // Source tables keep one quoted entry per line. A dictionary alone hides duplicates.
            let lines = String(decoding: data, as: UTF8.self).split(separator: "\n")
            let count = lines.filter { $0.trimmingCharacters(in: .whitespaces).hasPrefix("\"") }.count
            precondition(count == entries.count, "Duplicate or malformed entry in \(path)")
            return entries
        }
        if let language = ProcessInfo.processInfo.environment["KIYI_TEST_LANGUAGE"] {
            let bundle = Bundle.main
            precondition(bundle.preferredLocalizations.first == language, "Expected \(language), got \(bundle.preferredLocalizations)")
            for table in ["Localizable", "AppShortcuts"] {
                for (key, value) in try strings(language, table) {
                    precondition(bundle.localizedString(forKey: key, value: nil, table: table) == value,
                                 "Unexpected translation for \(language) / \(key)")
                }
            }
            print("OK: \(bundle.preferredLocalizations.first!) for \(UserDefaults.standard.stringArray(forKey: "AppleLanguages") ?? [])")
            return
        }
        let english = try strings("en")
        let phrases = try strings("en", "AppShortcuts")
        precondition(phrases.count == 3 && english["Start"] == "Start")
        let tokens = ["⌘Q", "⌘D", "⌘R", "15", "18743", "Discord", "DNS", "HTTPS", "Auto", "UDP", "WebSocket", "Apple"]
        for language in languages.sorted() {
            let labels = try strings(language)
            let localized = try strings(language, "AppShortcuts")
            precondition(labels.keys == english.keys && localized.keys == phrases.keys, "Key mismatch in \(language)")
            checkGuidance(labels, language: language)
            for (key, value) in labels {
                precondition(!value.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty, "Empty \(language) / \(key)")
                for token in tokens where key.contains(token) {
                    precondition(value.contains(token), "Missing \(token) in \(language) / \(key)")
                }
            }
            for text in Array(localized.keys) + Array(localized.values) {
                precondition(text.components(separatedBy: "$" + "{applicationName}").count == 2,
                             "Invalid application name placeholder in \(language)")
            }
        }
        let metadata = root.appendingPathComponent("Metadata.appintents/extract.actionsdata")
        let bytes = try Data(contentsOf: metadata)
        let expected = Set(["StartProxyIntent", "StopProxyIntent", "ProxyStatusIntent"])
        guard let data = try JSONSerialization.jsonObject(with: bytes) as? [String: Any],
              let actions = data["actions"] as? [String: Any],
              let shortcuts = data["autoShortcuts"] as? [[String: Any]]
        else { fatalError("Missing shortcut metadata") }
        precondition(Set(actions.keys) == expected)
        precondition(Set(shortcuts.compactMap { $0["actionIdentifier"] as? String }) == expected)
        for item in shortcuts {
            let templates = item["phraseTemplates"] as? [[String: Any]]
            guard let phrase = templates?.first?["key"] as? String, phrases[phrase] != nil else {
                fatalError("Missing localized phrase")
            }
        }
        print("OK: three packaged App Intents, shortcuts and localized phrases")
        print("OK: \(english.count) labels and \(phrases.count) shortcuts in each of \(languages.count) languages")
    }
}
