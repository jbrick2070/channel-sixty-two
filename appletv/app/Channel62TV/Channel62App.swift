import SwiftUI

@main
struct Channel62App: App {
    init() {
        // Films keep their captions after a nap. Not in a view: an open film covers those.
        NotificationCenter.default.addObserver(forName: UIApplication.willEnterForegroundNotification, object: nil, queue: nil) { _ in
            Task { await CaptionServer.shared.wake() }
        }
    }
    var body: some Scene { WindowGroup { RootView().preferredColorScheme(.dark) } }
}

struct RootView: View {
    @AppStorage("introSeen") private var seen = false
    @AppStorage("introEveryStart") private var everyStart = false
    @State private var showing = false
    @State private var decided = false
    @State private var logo = StationLogo.Place.corner
    @State private var browsing = false      // a film, the dial, or further down on Home
    @Environment(\.scenePhase) private var phase
    private let store = FeedStore.shared

    var body: some View {
        if let feed = store.feed {
            // The intro and the logo lie on top, so they can't move anything on Home.
            HomeView(feed: feed, browsing: $browsing) { showing = true }.disabled(showing).accessibilityHidden(showing).overlay {
                if showing {
                    IntroView(feed: store.own ?? feed, logo: $logo) {
                        store.busy = false      // a waiting list goes in first, so Home selects a film that's there
                        showing = false
                        seen = true
                        if logo != .corner { withAnimation(UIAccessibility.isReduceMotionEnabled ? nil : .snappy(duration: 0.4)) { logo = .corner } }
                    }
                }
            }
            .overlay { StationLogo(place: logo) }
            .onAppear {
                guard !decided else { return }
                decided = true
                // Once, on the first normal start. Never by itself with VoiceOver on, or when videos shouldn't start by themselves.
                #if DEBUG
                let wanted = !UserDefaults.standard.bool(forKey: "introSkip")   // test builds play it every time
                #else
                let wanted = !seen || everyStart
                #endif
                showing = wanted && !UIAccessibility.isVoiceOverRunning && UIAccessibility.isVideoAutoplayEnabled
            }
            .onChange(of: showing || browsing, initial: true) { _, busy in store.busy = busy }
            .task(id: phase) {
                guard phase == .active else { return }
                while !Task.isCancelled {
                    let answered = await store.refresh()
                    try? await Task.sleep(for: .seconds(answered ? 600 : 30))
                }
            }
        } else {
            Text("The catalog couldn’t be read.")
        }
    }
}
