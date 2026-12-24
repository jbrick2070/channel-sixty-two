# Channel 62 for Apple TV: feature decisions

Written 2026-12-22. Every checklist item from the brief, plus live broadcasting.

**What "Verified" means here.** *Yes* means the feature was confirmed in Apple's current documentation or in the tvOS 27.3 developer kit on the Mac mini. It does **not** mean it has run on an Apple TV; nothing has. *UNVERIFIED* means don't rely on it until its story proves it. Effort: S small, M medium, L large.

**In short:** 55 features ship in the first release. 4 aren't possible on Apple TV with today's catalog, and 2 aren't needed. iPhone, iPad and Mac versions come after. Analytics are left out on purpose. Other ideas that were checked and dropped are at the end.

## App Store requirements

| Feature | Decision | API and entitlement | Effort | Risk | Acceptance test | Verified |
|---|---|---|---|---|---|---|
| Privacy policy | Ship in v1 | None. The text also goes into a separate Apple TV Privacy Policy field | S | Today's page mentions only Roku | Policy opens inside the app; the field is filled in | Yes: [guideline 5.1.1](https://developer.apple.com/app-store/review/guidelines/), [App information](https://developer.apple.com/help/app-store-connect/reference/app-information/app-information/) |
| Privacy label | Ship in v1 | None. Expected answer: Data Not Collected | S | Bunny and GitHub see viewers' internet addresses. How long they keep them must be checked first | Label matches the policy | UNVERIFIED until the hosts' logs are checked: [Privacy details](https://developer.apple.com/app-store/app-privacy-details/) |
| Privacy manifest | Ship in v1 | `PrivacyInfo.xcprivacy`, reasons `CA92.1` and `1C8F.1` | S | Upload rejected without it | Xcode's privacy report shows nothing missing | Yes: [Privacy manifest](https://developer.apple.com/documentation/bundleresources/privacy-manifest-files) |
| Age rating | Ship in v1 | None | S | Films contain mixed content, so Jeffrey must answer | Answers recorded for each question | Yes: [Age rating](https://developer.apple.com/help/app-store-connect/manage-app-information/set-an-app-age-rating/) |
| Content rights statement | Ship in v1 | None | M | **High.** Kept in private notes | Every flagged title has a decision | Yes: [guideline 5.2](https://developer.apple.com/app-store/review/guidelines/) |
| Layered app icon | Ship in v1 | Asset catalog, 800x480 px, 2 to 5 layers | S | Small text is unreadable | Depth visible on a real TV | Yes: [tvOS design](https://developer.apple.com/design/human-interface-guidelines/designing-for-tvos) |
| Top Shelf still image | Ship in v1 | Asset catalog, 2320x720 pt | S | None | Shows when the feed can't load | Yes: [Top Shelf](https://developer.apple.com/documentation/tvservices) |
| Screenshots | Ship in v1 | 1920x1080 or 3840x2160 | S | Titles without cleared rights | Seven language sets | Yes: [Sizes](https://developer.apple.com/help/app-store-connect/reference/app-information/screenshot-specifications/) |
| App preview video | Ship in v1 | 1920x1080, 15 to 30 s, footage from the app itself | S | Rights again | Plays on the store page | Yes: [Preview sizes](https://developer.apple.com/help/app-store-connect/reference/app-information/app-preview-specifications/), [About previews](https://developer.apple.com/app-store/app-previews/) |
| Minimum functionality | Ship in v1 | None | S | An app that only lists videos can be refused | Captions, resume, search, Top Shelf and live all work | Yes: [guideline 4.2](https://developer.apple.com/app-store/review/guidelines/) |
| No placeholder content | Ship in v1 | None | S | The Roku STANDBY card | No standby or empty card anywhere | Yes: [guideline 2.1](https://developer.apple.com/app-store/review/guidelines/) |
| Accurate store text | Ship in v1 | None | S | Naming other platforms; hidden features | Review notes list everything, live included | Yes: [guideline 2.3](https://developer.apple.com/app-store/review/guidelines/) |

## Native Apple TV experience

| Feature | Decision | API and entitlement | Effort | Risk | Acceptance test | Verified |
|---|---|---|---|---|---|---|
| Focus and tilting posters | Ship in v1 | SwiftUI system card style | M | Focus lost on a feed refresh | Focus map in DESIGN.md holds | Yes, compiled against the developer kit |
| Tabs from the feed | Ship in v1 | `TabView` with [`sidebarAdaptable`](https://developer.apple.com/documentation/swiftui/tabviewstyle/sidebaradaptable) | M | Too many sections later | A seventh section appears with no code change | Yes, compiled |
| Apple's player | Ship in v1 | [`AVPlayerViewController`](https://developer.apple.com/documentation/avkit/avplayerviewcontroller) | M | None known | Transport, info and subtitles all work | Yes |
| Remote touch scrubbing | Ship in v1 | Built into the player | S | None | Swiping moves through the film | Yes: [tvOS playback](https://developer.apple.com/documentation/avkit/customizing-the-tvos-playback-experience) |
| Info and Up Next tabs | Ship in v1 | `externalMetadata`, `customInfoViewControllers` | S | None | Title, art and the row appear | Yes |
| AirPlay to speakers | Ship in v1 | Built into the player | S | Sound delay | Plays on a HomePod in time with the picture | UNVERIFIED on a device |
| Resume | Ship in v1 | `UserDefaults`, then iCloud | M | The same film under three IDs | One film shows the same progress in every row | Yes |
| Watch Everything | Ship in v1 | Own queue on `AVPlayer` | M | One bad video stops the run | 143 videos, each once, bad ones skipped | Yes |
| Autoplay next | Ship in v1 | [`AVContentProposal`](https://developer.apple.com/documentation/avkit/avcontentproposalviewcontroller) | M | None | Next one is offered and starts | Yes, compiled |
| Now Playing and remote commands | Ship in v1 | Supplied by the player, or [`MPNowPlayingSession`](https://developer.apple.com/documentation/mediaplayer/mpnowplayingsession) | S | None | iPhone remote shows the title and can pause | UNVERIFIED that the player alone is enough |
| Picture in Picture | Ship in v1 | `allowsPictureInPicturePlayback`, background audio | S | None | A drama keeps playing while browsing | Yes: [Picture in Picture on tvOS](https://developer.apple.com/documentation/avkit/adopting-picture-in-picture-playback-in-tvos) |
| Playback speed | Ship in v1 | Apple's own menu, on by default | S | None | 1.5 times speed works with captions | Yes, in the developer kit |
| Matching the TV to the film's frame rate | Ship in v1 | `appliesPreferredDisplayCriteriaAutomatically` | S | Follows the viewer's own TV setting | A 24-frame film switches the TV to 24 | Yes, compiled. UNVERIFIED on a TV |
| Extra player buttons | Ship in v1 | `transportBarCustomMenuItems`, `infoViewActions` | S | None | My List, Share, Channels and From the Beginning work while playing | Yes, compiled |
| 4K and HDR | Not possible | None | – | Upscaled video sold as 4K would be misleading | – | Yes: all 142 Bunny videos were checked. 89 reach 1080p, 52 reach 720p, and one is 282x352. None is HDR. New 4K uploads would work without an app change |
| **Live broadcast** | Ship in v1 | HLS address in the feed, system player | M | New provider; reviewers can't see it when off air | Card appears within 90 s of starting OBS | Player: yes. Provider's on-air check: UNVERIFIED, [Cloudflare](https://developers.cloudflare.com/stream/stream-live/watch-live-stream/) |

## The station

| Feature | Decision | API and entitlement | Effort | Risk | Acceptance test | Verified |
|---|---|---|---|---|---|---|
| Always-on channels | Ship in v1 | Worked out from the clock and the feed. No server | M | A feed change while someone is watching | Two Apple TVs show the same second | **Built in the simulator** as the dial (`app/Channel62TV/Dial`). UNVERIFIED on a real Apple TV |
| Exact time for the channels | Ship in v1 | One request to [NIST's time servers](https://tf.nist.gov/tf-cgi/servers.cgi) per start | S | Some networks block it. NIST allows one request every 4 s at most | Works with and without an answer | Yes: it answered the PC in 67 ms, and the code compiled |
| Swipe to change channel | Ship in v1 | `skipToNextChannel` | S | Apple made it for live streams | Ten flips, no blank screen | Compiled. **UNVERIFIED with recorded films.** The dial does this job now with its own slide |
| Guide: now and next | Ship in v1 | SwiftUI | M | Scrolling speed on old Apple TVs | Four hours, 11 channels, smooth | Not built |
| Station ident between films | Ship in v1 | `AVPlayerInterstitialEvent` | S | Annoying if it plays too often | Only between films on a channel | Yes, compiled |
| My List | Ship in v1 | iCloud key-value storage | S | None | Same list on a second Apple TV | Yes |
| NEW marks, and a number on the app icon | Ship in v1 | `addedAt` in the feed, [`setBadgeCount`](https://developer.apple.com/documentation/usernotifications/unusernotificationcenter), background refresh | S | The number needs the viewer's permission, so it's off by default | Mark goes away once opened | Yes, compiled |
| The intro | Ship in v1 | [INTRO.md](INTRO.md) | L | It must never keep anyone from a film | Five-person test; any button skips | Built, runs in the simulator |

## Languages

| Feature | Decision | API and entitlement | Effort | Risk | Acceptance test | Verified |
|---|---|---|---|---|---|---|
| All 140 caption tracks in the system menu | Ship in v1 | Generated HLS playlists | L | Missing file stops playback | All tracks listed; timing within 0.1 s | Yes on macOS ([spike](spikes/caption-wrapper/README.md)). UNVERIFIED on tvOS |
| Correct language tags | Ship in v1 | BCP-47, from the file code | S | Two Chinese scripts share one code in the feed | `zh-Hans` and `zh-Hant` are separate choices | Yes on macOS |
| Captions choose themselves | Ship in v1 | Audio language in the playlist | S | Wrong `audioLanguage` | English viewer gets English on the Russian film | Yes on macOS. UNVERIFIED on tvOS |
| Forced captions | Not needed | `FORCED=YES`, ready in the `kind` field | S | – | – | No track in the feed is marked as forced |
| Captions for deaf viewers (SDH) | Ship in v1, for eight films | `kind: "sdh"` in the feed | M | Someone has to write the sounds in. Calling today's tracks SDH would be untrue | A marked track shows as SDH | Yes: [HLS](https://developer.apple.com/documentation/http-live-streaming) |
| Viewer's own caption style | Ship in v1 | Automatic with the system player | S | None | Changing the style in Apple TV settings changes our captions | Yes: [MediaAccessibility](https://developer.apple.com/documentation/mediaaccessibility) |
| App in nine languages | Built 2026-12-23 | [String Catalogs](https://developer.apple.com/documentation/xcode/localizing-and-varying-text-with-a-string-catalog) | M | Long German words | Nothing missing or cut off | Yes, in the simulator |
| Right-to-left layout | Not needed | Leading and trailing layout | S | – | Pseudo-language test shows no broken screen | Yes |
| Store page in seven languages | Ship in v1 | None | M | Mistakes in translation | Each checked by a second reader | Yes |
| Choosing an audio track | Not possible | None | – | Each video has one audio track | – | Yes: no Bunny playlist offers a second one. Other-language versions are separate films |

## Apple platform features

| Feature | Decision | API and entitlement | Effort | Risk | Acceptance test | Verified |
|---|---|---|---|---|---|---|
| Top Shelf: continue watching and featured | Ship in v1 | [`TVTopShelfCarouselContent`](https://developer.apple.com/documentation/tvservices/tvtopshelfcarouselcontent), App Group | M | Wrong person's history | Picks change from the feed alone | Yes, compiled |
| Top Shelf: moving previews | Ship in v1 | `previewVideoURL` | M | Clips have to be cut and cleared | A preview starts by itself | Yes, compiled |
| Siri: "play … on Channel 62" | Ship in v1 | `.video.playContent` and [MediaIntents](https://developer.apple.com/documentation/mediaintents), tvOS 27.3 or later | M | New, and leaves out older Apple TVs | Siri plays three named films | Yes that it exists. UNVERIFIED how well it matches our titles |
| Links with the Roku IDs | Ship in v1 | `channel62://` address | S | None | All 224 IDs open | Yes |
| Web links that open the app, and a QR code to share | Ship in v1 | [Associated Domains](https://developer.apple.com/documentation/xcode/supporting-associated-domains) | S | Needs a second GitHub repository | A web link opens the film | Yes. The address it needs is a 404 today |
| Spotlight | Not possible | [CoreSpotlight](https://developer.apple.com/documentation/corespotlight) is marked unavailable on tvOS | – | – | – | Yes, in the developer kit |
| Search in the app | Ship in v1 | SwiftUI search tab | S | None | Finds by title and by caption language | Yes, compiled |
| Search inside captions | Ship in v1 | Own search file | M | None known: all 19,083 lines are 0.42 MB to download | "doorbell" finds the scene | Size measured on today's captions. Speed on an Apple TV: UNVERIFIED |
| SharePlay | Ship in v1 | [GroupActivities](https://developer.apple.com/documentation/groupactivities), [`group-session`](https://developer.apple.com/documentation/bundleresources/entitlements/com.apple.developer.group-session) | M | Needs two TVs and two Apple accounts to test | Two TVs stay in step | Yes, compiled |
| iCloud resume | Ship in v1 | [`NSUbiquitousKeyValueStore`](https://developer.apple.com/documentation/foundation/nsubiquitouskeyvaluestore), [entitlement](https://developer.apple.com/documentation/bundleresources/entitlements/com.apple.developer.ubiquity-kvstore-identifier) | M | Limit of 1,024 entries | Position reaches a second device | Yes. CloudKit isn't needed at this size |
| A list for each viewer | Ship in v1 | [User Management](https://developer.apple.com/documentation/bundleresources/entitlements/com.apple.developer.user-management), `runs-as-current-user-with-user-independent-keychain` | S | A switch in the middle of a film | Two users, two lists | Yes: [Personalizing for each user](https://developer.apple.com/documentation/tvservices/personalizing-your-app-for-each-user-on-apple-tv) |
| Scrubbing previews | Ship in v1 | Generated I-frame playlists | M | Rewind not yet proven | Pictures move both ways at speed | Fast-forward: yes on macOS. Rewind and tvOS: UNVERIFIED. Bunny has no I-frame playlist, and Roku's `.bif` files don't work here |
| Chapters | Ship in v1 | [`AVNavigationMarkersGroup`](https://developer.apple.com/documentation/avkit/avnavigationmarkersgroup), `chapters` in the feed | M | No chapter times exist yet, so they have to be made | Every film over 20 minutes has them | Yes, compiled |
| Apple TV app: Up Next and Universal Search | Not possible | [Video Partner Program](https://developer.apple.com/programs/video-partner/) | – | – | – | Yes: the program is for premium subscription video services. This channel is free |
| Accessibility | Ship in v1 | VoiceOver, Larger Text, Reduce Motion, contrast | M | Mixed-language titles read badly | Whole app usable with the screen covered | Yes, with VoiceOver in the simulator. UNVERIFIED on a real Apple TV |
| iPhone, iPad and Mac versions | After v1 | One purchase for all devices | L | Each needs its own design | – | Not an Apple TV feature |
| Analytics | None | None | – | – | No tracking code in the app | Apple's own App Analytics covers installs and crashes |

## Looked at and left out

| Idea | Why not |
|---|---|
| Several channels on screen at once | Apple's Multiview manager is marked unavailable on tvOS |
| Pop-up alerts ("we're on air") | Apple TV shows no notification text, only a number on the icon |
| Widgets | Don't exist on Apple TV |
| Automatic translation of captions or titles | Apple's Translation tools are marked unavailable on tvOS |
| Apple Intelligence recommendations | Both of Apple's language models are marked unavailable to tvOS apps |
| Game controllers, home lights, camera, music recognition | Possible, but they don't help anyone watch this channel |
