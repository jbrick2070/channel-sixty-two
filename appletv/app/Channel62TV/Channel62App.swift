import SwiftUI

@main
struct Channel62App: App {
    var body: some Scene { WindowGroup { RootView().preferredColorScheme(.dark) } }
}

struct RootView: View {
    @AppStorage("introSeen") private var seen = false
    @AppStorage("introEveryStart") private var everyStart = false
    @State private var showing = false
    @State private var decided = false
    @State private var logo = StationLogo.Place.corner
    private let feed = Feed.bundled()

    var body: some View {
        if let feed {
            // The intro and the logo lie on top, so they can't move anything on Home.
            HomeView(feed: feed) { showing = true }.disabled(showing).overlay {
                if showing {
                    IntroView(feed: feed, logo: $logo) {
                        showing = false
                        seen = true
                        if logo != .corner { withAnimation(.snappy(duration: 0.4)) { logo = .corner } }
                    }
                }
            }
            .overlay { StationLogo(place: logo) }
            .onAppear {
                guard !decided else { return }
                decided = true
                // Once, on the first normal start. Never by itself with VoiceOver on.
                #if DEBUG
                let wanted = !UserDefaults.standard.bool(forKey: "introSkip")   // test builds play it every time
                #else
                let wanted = !seen || everyStart
                #endif
                showing = wanted && !UIAccessibility.isVoiceOverRunning
            }
        } else {
            Text("The catalog couldn’t be read.")
        }
    }
}
