<p align="center">
  <img src="docs/Screnshots/Icon.webp" width="128" alt="Musicphile icon">
</p>

<h1 align="center">Musicphile</h1>

<p align="center">A lightweight, native macOS client for YouTube Music.</p>

<p align="center">
  <img src="https://img.shields.io/badge/macOS-15.6%2B-blue" alt="macOS 15.6+">
  <img src="https://img.shields.io/badge/SwiftUI-native-orange" alt="SwiftUI">
  <img src="https://img.shields.io/badge/license-GPL--3.0-green" alt="License GPL-3.0">
</p>

<p align="center">Musicphile is built for people who just want to listen. It uses little memory and CPU, has an Apple Music-style interface, and keeps the focus on the music.</p>

![Musicphile main window](docs/Screnshots/main.webp)

> **Status:** Beta (v0.3.4). Some features are still in progress. See the [Roadmap](#roadmap).

---

## Why Swift

Musicphile is built natively with Swift and SwiftUI, not with a web wrapper. That keeps memory and CPU use low and lets it integrate with macOS: Control Center, media keys and the system's audio stack.

On an Intel Mac mini, playback measured about 70–80 MB of memory. See [performance](docs/performance.md) for the full measurements.

## Features

- **Home and Radio** sections to discover and start listening quickly.
- **Search** with results grouped by type: top results, artists, albums, songs and playlists, plus filter tabs.
- **Albums and artists** with full track listings, top songs and discography, playable from any track.
- **Playlists** browser and detail views, plus local library sections (recently played, artists, albums and songs).
- **Playback queue** with context, user and autoplay sections, shuffle, repeat modes, «play next» / «add to queue» and radio-based autoplay.
- **Now Playing** integration: Control Center, media keys and playback controls, plus in-app volume control.
- **Track context menu** and theme accents based on album artwork.
- **Settings** view and clean split-view navigation.

## Requirements

- **macOS 15.6 (Sequoia) or later.** macOS Monterey (12.x) and earlier versions are **not supported**.
- Built and tested on **Intel (x86_64)**. Apple Silicon (arm64) builds have not been tested yet.

## Installation

1. Go to the [Releases](https://github.com/Rodrxx-264/MusicPhile/releases) page.
2. Under **Assets**, download the `.zip` file.
3. Open the downloaded `.zip` file from your Downloads folder.
4. In the window that appears, drag the **MusicPhile** icon onto the **Applications** folder.
5. Open **MusicPhile** from your Applications folder.

### If macOS says the app can't be opened

Because this is a beta build, macOS may block it the first time. If that happens, open Terminal and run:

```bash
xattr -dr com.apple.quarantine /Applications/MusicPhile.app
```

Then open the app again. This removes the download quarantine flag from the app. Only do this for apps you trust, and only from this project's official releases.

### Building from source

Requirements: **Xcode 16 or later** on macOS 15.6+.

```bash
git clone https://github.com/Rodrxx-264/MusicPhile.git
cd MusicPhile
open MusicPhile.xcodeproj
```

Or build from the command line:

```bash
xcodebuild -scheme Musicphile -destination 'platform=macOS' build
```

## Using Musicphile

- Browse **Home**, **Radio** or search for an artist, album, song or playlist from the sidebar.
- Filter search results with the tabs under the search bar, or browse them in the order shown.
- Click an album cover to open its tracks, then press play on any track.
- Use the context menu on any track to play it next, add it to the queue or open related actions.
- Open the **Queue** from the player bar to reorder, shuffle or change repeat mode.
- Your playback history is in **Recents**, and the **Settings** view lets you customize the app.

## Roadmap

- [ ] Google account sign-in and synced library
- [ ] Lyrics
- [ ] Sync volume control with system volume (CoreAudio)
- [ ] Performance report for the 1.0 release
- [ ] Apple Silicon (arm64) build and testing
- [ ] iOS version
- [ ] Android version

## How it works

Musicphile has two layers:

- **`MusicphileCore`**: a Swift package (`MusicPhile/Package.swift`) with the network client, parsers, models, queue, playback service and image cache. It has no UI code and is covered by tests.
- **The app**: SwiftUI views, navigation and system integration.

Playback uses `AVPlayer` with direct audio streams. WebKit is only planned for future sign-in support, which is not implemented yet.

Technical documentation lives in [`docs/`](docs/):

- [`compatibility.md`](docs/compatibility.md): supported macOS versions and compatibility notes.
- [`innertube.md`](docs/innertube.md): endpoints, client profiles and response structures.
- [`performance.md`](docs/performance.md): memory and CPU measurements.
- [`queue-rules.md`](docs/queue-rules.md): queue model, shuffle and repeat rules.
- [`audio-quality.md`](docs/audio-quality.md): audio volume behavior and limitations.
- [`errors.md`](docs/errors.md): user-facing error states.
- [`images.md`](docs/images.md): image cache limits and behavior.

## Important notice

Musicphile is an **unofficial** client. It uses internal, undocumented YouTube Music interfaces (InnerTube). These can change at any time and break features without notice.

The project is not affiliated with, endorsed by or sponsored by YouTube or Google.

Use it for personal listening. Do not redistribute content obtained through it.

## Contributing

Contributions are welcome. Read [`AGENTS.md`](AGENTS.md) first; it describes the project rules, including how to handle fixtures and credentials.

**Never commit cookies, tokens, account identifiers or unsanitized API responses.** Fixtures must be sanitized before they are added.

## License

Musicphile is licensed under the **GNU General Public License v3.0**. See [LICENSE](LICENSE).
