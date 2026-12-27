<<<<<<< HEAD
<h1 align="center">Musicphile</h1>

<p align="center">A lightweight, native macOS client for YouTube Music.</p>

<p align="center">Musicphile is built for people who just want to listen. It uses little memory and CPU, has an Apple Music-style interface, and keeps the focus on the music.</p>

![Musicphile main window](docs/Screnshots/main.png)

> **Status:** Beta (v0.2.0). Some features are still in progress. See the [Roadmap](#roadmap).

---

## Why Swift

Musicphile is built natively with Swift and SwiftUI, not with a web wrapper. That keeps memory and CPU use low and lets it integrate with macOS: Control Center, media keys and the system's audio stack.

On an Intel Mac mini running macOS 26, playback measured about 70–80 MB of memory. See [performance](docs/performance.md) for the full measurements.

## Features

- **Search** with results grouped by type: top results, artists, albums, songs and playlists.
- **Albums** with full track listings, playable from the list or from the start.
- **Playback queue** with context, user and autoplay sections, plus radio-based autoplay.
- **Now Playing** integration: Control Center, media keys and playback controls, even with the window closed.
- **Recents**: your playback history, from the first song you played.

## Requirements

- macOS 26 or later, on Intel (x86_64).

> Apple Silicon (arm64) builds have not been tested yet.

## Installation

1. Go to the [Releases](https://github.com/Rodrxx-264/MusicPhile/releases) page.
2. Under **Assets**, click the file whose name ends in `.zip` to download it.
3. Open the downloaded `.zip` file from your Downloads folder.
4. In the window that appears, drag the **MusicPhile** icon onto the **Applications** folder.
5. Open **MusicPhile** from your Applications folder.

### If macOS says the app can't be opened

Because this is a beta build, macOS may block it the first time. If that happens, open Terminal and run:

```bash
xattr -dr com.apple.quarantine /Applications/MusicPhile.app
```

Then open the app again. This removes the download quarantine flag from the app. Only do this for apps you trust, and only from this project's official releases.

## Using Musicphile

- Search for an artist, album, song or playlist from the search bar at the top.
- Filter results with the tabs under the search bar, or browse them in the order shown.
- Click an album cover to open its tracks, then press play on any track.
- Add songs to the queue from the menu on each track. The queue opens from the button in the player bar.
- Your playback history is in **Recents**.

## Roadmap

- [ ] Playlist page with tracks
- [ ] Artist page with top songs and discography
- [ ] Google account sign-in and synced library
- [ ] Lyrics
- [ ] Track options menu and volume control connected to playback
- [ ] Performance report for the 1.0 release
- [ ] Apple Silicon (arm64) build and testing
- [ ] iOS version
- [ ] Android version

## How it works

Musicphile has two layers:

- **`MusicphileCore`**: a Swift package with the network client, parsers, models, queue, playback service and image cache. It has no UI code and is covered by tests.
- **The app**: SwiftUI views, navigation and system integration.

Playback uses `AVPlayer` with direct audio streams. WebKit is used only for sign-in, which is not implemented yet.

Technical documentation lives in [`docs/`](docs/):

- [`innertube.md`](docs/innertube.md): endpoints, client profiles and response structures.
- [`performance.md`](docs/performance.md): memory and CPU measurements.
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
=======


## Licencia

Este proyecto está bajo la licencia GPL-3.0. Ver [LICENSE](LICENSE).
>>>>>>> c375a5a (integracion de capturas para el readme)
