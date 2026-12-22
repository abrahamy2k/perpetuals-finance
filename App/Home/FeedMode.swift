/// The feed's mode for the demo: live, Stale (no marks for over 10 s), or never connected.
enum FeedMode: String {
    case live
    case stale
    case error
}
