import SwiftUI

/// The channel's words in the viewer's language. The app's own are in Localizable.xcstrings, the feed's in Channel.xcstrings.
enum Words {
    /// A row's name, a label or a description from the feed. What the feed got after this version of the app stays as it is.
    static func of(_ text: String) -> String { text.isEmpty ? "" : Bundle.main.localizedString(forKey: text, value: text, table: "Channel") }

    static func megahertz(_ number: Double, digits: Int = 2) -> String { number.formatted(.number.precision(.fractionLength(digits))) }
}

extension Film {
    var about: String { Words.of(summary) }

    /// What's under the title: how long it is, what's spoken, what kind of film it is, and which captions it has.
    var facts: [String] { [lengthLabel, Words.of(language), Words.of(category), captionNote].filter { !$0.isEmpty } }

    /// "Captions: English, Spanish". With many languages, only how many.
    var captionNote: String {
        var names: [String] = []
        for tag in captions.map(\.tag) {
            let name = tag.hasPrefix("zh-") ? Locale.current.localizedString(forIdentifier: tag) : Locale.current.localizedString(forLanguageCode: String(tag.prefix { $0 != "-" }))
            if let name, !names.contains(name) { names.append(name) }
        }
        if names.isEmpty { return "" }
        return names.count > 3 ? String(localized: "Captions in \(names.count) languages") : String(localized: "Captions: \(names.formatted(.list(type: .and, width: .narrow)))")
    }

    /// The film for VoiceOver: short, so browsing stays quick. "3:42" would be read as two numbers, and nobody needs the seconds.
    var spoken: String {
        guard let seconds else { return title }
        let length = seconds < 60 ? Duration.seconds(seconds.rounded()).formatted(.units(allowed: [.seconds], width: .wide))
            : Duration.seconds((seconds / 60).rounded() * 60).formatted(.units(allowed: [.hours, .minutes], width: .wide))
        return title + ", " + length
    }

    /// What VoiceOver adds after a pause: one sentence at most. All of it is under More Content.
    var spokenHint: String {
        var first = about
        about.enumerateSubstrings(in: about.startIndex..., options: .bySentences) { sentence, _, _, stop in if let sentence { first = sentence.trimmingCharacters(in: .whitespaces) }; stop = true }
        return first.count <= 140 ? first : ""
    }
}

/// A size in points that grows with the text size from the Apple TV's Settings.
private struct Grows: ViewModifier {
    @ScaledMetric private var size: Double
    private let weight: Font.Weight, design: Font.Design
    init(_ size: Double, _ weight: Font.Weight, _ design: Font.Design, like style: Font.TextStyle) {
        _size = ScaledMetric(wrappedValue: size, relativeTo: style)
        (self.weight, self.design) = (weight, design)
    }
    func body(content: Content) -> some View { content.font(.system(size: size, weight: weight, design: design)) }
}

extension View {
    func grows(_ size: Double, _ weight: Font.Weight, _ design: Font.Design = .default, like style: Font.TextStyle = .body) -> some View {
        modifier(Grows(size, weight, design, like: style))
    }
}
