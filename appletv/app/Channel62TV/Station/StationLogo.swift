import SwiftUI

/// The 62½ in the corner, on every screen: the intro, Home and every film.
struct StationLogo: View {
    enum Place: Equatable { case corner, cardHidden, card }
    var place = Place.corner
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    static let picture = Image(uiImage: UIImage(named: "logo.png") ?? UIImage())
    private static let corner = CGRect(x: 1760, y: 56, width: 104, height: 48)
    /// Exactly where the logo is on the test card, so the two can trade places unnoticed.
    private static let onCard = CGRect(x: 534, y: 281, width: 913, height: 415)

    var body: some View {
        // A slow drift of a few points, so it never wears into an OLED screen.
        TimelineView(.periodic(from: .now, by: 20)) { tick in
            let box = place == .corner ? Self.corner : Self.onCard, minutes = tick.date.timeIntervalSince1970 / 60
            let still = reduceMotion || place != .corner
            Self.picture.resizable()
                .shadow(color: .black.opacity(place == .corner ? 0.5 : 0), radius: 3)
                .frame(width: box.width, height: box.height)
                .position(x: box.midX + (still ? 0 : 4 * sin(minutes)), y: box.midY + (still ? 0 : 4 * cos(minutes * 0.7)))
                .opacity(place == .corner ? 0.72 : place == .card ? 1 : 0)
        }
        .frame(width: 1920, height: 1080)
        .ignoresSafeArea()
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}
