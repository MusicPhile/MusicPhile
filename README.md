# Musicphile

A lightweight, native macOS client for YouTube Music, built with Swift and SwiftUI.

Musicphile is made for people who just want to play music. It uses little memory and CPU, has a familiar Apple Music-style interface, and keeps the focus on listening.

> **Status:** Beta (v0.2.0). Some features are still in progress. See [Roadmap](#roadmap).

## Features

- Search with results grouped by type: top results, artists, albums, songs and playlists.
- Album pages with track listings, playable from the list or from the start.
- Playback queue with three sections (context, user, autoplay) and radio-based autoplay.
- Now Playing integration: Control Center, media keys and playback controls with the window closed.
- Playback history (Recents).
- Clear error messages when there is no connection or no results.
- Small footprint: roughly 80 MB of memory during playback.

## Requirements

- macOS 14 (Sonoma) or later.
- Xcode 16 or later to build from source.

## Build from source

```bash
git clone https://github.com/YOUR_USER/Musicphile.git
cd Musicphile/MusicPhile
swift build
swift test
```

To run the app, open `MusicPhile.xcodeproj` in Xcode and press `⌘R`.

Run the app without the debugger (`⌃⌘R`) when measuring memory. The debugger adds overhead that does not reflect real usage.

## Architecture

Musicphile is split into two layers:

- **`MusicphileCore`** (Swift package): network client, parsers, models, queue, playback service and image cache. It has no UI code and is covered by tests.
- **App** (SwiftUI): views, navigation and system integration.

Playback uses `AVPlayer` with direct audio streams. WebKit is used only for sign-in, which is not implemented yet.

More details are in the [`docs/`](docs/) folder:

- [`innertube.md`](docs/innertube.md): endpoints, client profiles and response structures.
- [`performance.md`](docs/performance.md): memory and CPU measurements.
- [`errors.md`](docs/errors.md): user-facing error states.
- [`images.md`](docs/images.md): image cache limits and behavior.

## Important notice

Musicphile is an unofficial client. It uses internal, undocumented YouTube Music interfaces (InnerTube). These can change without notice and break features. The project is not affiliated with, endorsed by, or sponsored by YouTube or Google.

Use it for personal listening. Do not redistribute content obtained through it.

## Roadmap

- [ ] Playlist detail page with tracks
- [ ] Artist page with top songs and discography
- [ ] Google account sign-in and synced library
- [ ] Lyrics
- [ ] Track options menu and volume control connected to playback
- [ ] Performance report for the 1.0 release
- [ ] iOS version
- [ ] Android version

## Contributing

Contributions are welcome. Please read [`AGENTS.md`](AGENTS.md) first; it lists the project rules, including how to handle fixtures and credentials.

Never commit cookies, tokens, account identifiers or unsanitized API responses. Fixtures must be sanitized before they are added.

## License

Musicphile is licensed under the GNU General Public License v3.0. See [LICENSE](LICENSE).
