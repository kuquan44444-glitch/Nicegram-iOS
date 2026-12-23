import Foundation
import NGLocalization

public func l(_ key: String) -> String {
    let code = ng_getTgLangCode()
    let table = "NiceLocalizable"

    let enString = localizationBundle(code: "en")?.localizedString(
        forKey: key,
        value: key,
        table: table
    ) ?? key

    let candidates = code.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        ? Locale.preferredLanguages.flatMap(localizationCandidates)
        : localizationCandidates(code)

    let missing = "__NicegramMissingLocalization__"
    for candidate in candidates {
        if let localized = localizationBundle(code: candidate)?.localizedString(
            forKey: key,
            value: missing,
            table: table
        ), localized != missing {
            return localized
        }
    }
    return enString
}

public func l(_ key: String, with args: CVarArg...) -> String {
    return String(format: l(key), args)
}

// Telegram language-pack identifiers are not necessarily the resource bundle IDs.
// Keep the original code first, so existing custom language bundles retain precedence.
private func localizationCandidates(_ code: String) -> [String] {
    let trimmed = code.trimmingCharacters(in: .whitespacesAndNewlines)
    guard !trimmed.isEmpty else { return [] }
    let normalized = trimmed.replacingOccurrences(of: "_", with: "-").lowercased()
    let base = normalized.hasSuffix("-raw") ? String(normalized.dropLast(4)) : normalized
    var candidates = [trimmed, base]
    if base == "zhcncc" || base == "zh-cn" || base == "zh-sg" || base.hasPrefix("zh-hans") {
        candidates.append("zh-hans")
    } else if base == "taiwan" || base == "zh-tw" || base == "zh-hk" || base == "zh-mo" || base.hasPrefix("zh-hant") {
        candidates.append("zh-hant")
    } else if let language = base.split(separator: "-").first, language != "zh" {
        candidates.append(String(language))
    }
    var seen = Set<String>()
    return candidates.filter { seen.insert($0).inserted }
}

private func localizationBundle(code: String) -> Bundle? {
    if let path = Bundle.main.path(forResource: code, ofType: "lproj") {
        return Bundle(path: path)
    }
    return nil
}
