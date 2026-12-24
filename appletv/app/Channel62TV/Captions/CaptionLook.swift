import CoreText
import MediaAccessibility
import SwiftUI

/// How the dial's captions look: white on the channel's purple, or exactly the way the viewer set captions up in the Apple TV's Settings.
/// In opened films, Apple's player does this.
struct CaptionLook {
    var words = Color.white, box = Theme.captionBox, size = 44.0, own: CTFontDescriptor?

    var font: Font { own.map { Font(CTFontCreateWithFontDescriptor($0, size, nil)) } ?? .system(size: size, weight: .semibold) }
    /// Without a box, a shadow keeps the words apart from the picture.
    var bare: Bool { box == .clear }

    static var now: CaptionLook {
        guard CaptionFile.viewerHasStyle else { return CaptionLook() }
        func color(_ color: CGColor, _ opacity: Double) -> Color { opacity > 0 ? Color(cgColor: color).opacity(opacity) : .clear }
        let behind = color(MACaptionAppearanceCopyBackgroundColor(.user, nil).takeRetainedValue(), MACaptionAppearanceGetBackgroundOpacity(.user, nil))
        let window = color(MACaptionAppearanceCopyWindowColor(.user, nil).takeRetainedValue(), MACaptionAppearanceGetWindowOpacity(.user, nil))
        return CaptionLook(
            words: color(MACaptionAppearanceCopyForegroundColor(.user, nil).takeRetainedValue(), MACaptionAppearanceGetForegroundOpacity(.user, nil)),
            box: behind == .clear ? window : behind,
            size: 44 * MACaptionAppearanceGetRelativeCharacterSize(.user, nil),
            own: MACaptionAppearanceCopyFontDescriptorForStyle(.user, nil, .default).takeRetainedValue())
    }
}
