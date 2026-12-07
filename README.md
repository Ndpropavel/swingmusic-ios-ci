<div align="center" style="display: flex; justify-content: center; align-items: center;">
  <img src='github/images/icon.png' width="96">
</div>
<div align="center" style="font-size: 2rem"><b>Swing Music iOS Client</b></div>

<div align="center"><b><sub><code>v1.0.0 Beta 10</code></sub></b></div>

**<div align="center" style="padding-top: 1.25rem">[Join the Beta](https://testflight.apple.com/join/68bWKBss) • <a href="https://github.com/sponsors/swingmx" target="_blank">Sponsor Us ❤️</a> • [Swing Music Docs](https://swingmx.com/guide/introduction.html) • [r/SwingMusicApp](https://www.reddit.com/r/SwingMusicApp)</div>**

##

![Image](github/images/readme.webp)
This client application allows you to stream music on your iPhone and iPad from your Swing Music server.

### Features

Below is a list of the currently implemented features:

**Playback**
- Streaming with selectable audio quality (up to lossless)
- Queue with shuffle, repeat and autoplay
- Recently played in the queue
- Crossfade
- Sleep timer
- Equalizer (UI only for now)
- AirPlay
- Downloads for offline listening
- Listening history synced to your server

**Lyrics**
- Lyrics from your server (`GET /api/lyrics/<trackhash>`): `.lrc` next to the file, tags, duplicates and the server's own provider, synced or plain
- Optional (off by default): word-by-word timings from third-party services (Musixmatch, LDDC)
- Word-by-word synced lyrics with background vocals
- Songwriter credits

**Library**
- Rescan the library from Settings (`POST /api/scan`, incremental or full)
- Download by link: paste a SoundCloud / Yandex Music link, follow the server's job track by track (`/api/drop`)
- Albums, Artists and Playlists view
- Folders view
- Favorites
- Mixes
- Add songs to playlists
- Search Tracks, Albums, Artists
- Explicit badges
- Artist bios and listening stats

**iPhone & iPad**
- iPad layout with landscape player and sidebar
- Widgets
- Live Activity and Lock Screen controls
- Swipe actions on songs
- Light and dark theme (dark by default)
- VoiceOver labels on the player controls

**Connection**
- Server address check before signing in (https and http are tried)
- Tokens in the Keychain; the session is renewed with the refresh token and an expired one returns to the login screen
- Readable network and login errors (English and Russian)
- Works with Tailscale and custom domains
- Self-signed certificates supported
- Report a problem right from the app

More features will be implemented in the future.

### How to use

Install the app via [TestFlight](https://testflight.apple.com/join/68bWKBss). When you launch the app, enter your server address (e.g. `http://192.168.1.10:1970`), tap **Check Connection**, then sign in with your username (or e-mail) and password — or scan the pairing QR code from the web app. On servers with e-mail accounts you can also tap **Create Account** to register; the first account on a fresh server becomes its administrator.

### Building

Requirements: macOS with Xcode 26 (iOS 26 SDK) and [XcodeGen](https://github.com/yonaskolb/XcodeGen).

```sh
brew install xcodegen
xcodegen generate                 # SwingMusicApp.xcodeproj from project.yml
open SwingMusicApp.xcodeproj      # or build from the command line:
xcodebuild build -project SwingMusicApp.xcodeproj -scheme SwingMusicApp \
  -destination 'platform=iOS Simulator,name=iPhone 16' CODE_SIGNING_ALLOWED=NO
```

`project.yml` is the source of truth: the checked-in `.xcodeproj` may lag behind it, so regenerate after pulling. New Swift files under `SwingMusic/` and `SwingMusicTests/` are picked up automatically.

### Tests

Unit tests (Swift Testing) live in `SwingMusicTests`: JSON shapes of the server's responses, the network layer's error/URL handling, lyrics conversion, the scan and download-by-link flows, the player's interruption/resume rules, cover fallbacks and localization.

```sh
xcodebuild test -project SwingMusicApp.xcodeproj -scheme SwingMusicApp \
  -destination 'platform=iOS Simulator,name=iPhone 16' CODE_SIGNING_ALLOWED=NO
```

CI (`.github/workflows/ios.yml`) generates the project, builds, runs the tests, captures screenshots and packages an unsigned IPA.

### Server compatibility

The client targets the Swing Music server API (`src/swingmusic/api`). Routes it relies on beyond upstream Swing Music: `/api/lyrics`, `/api/scan`, `/api/drop`, `/api/auth/register` and `/api/auth/login` (e-mail accounts), and the `X-Cover-Fallback` header on cover images. Against a server without `/api/auth/*`, e-mail sign-in shows a clear "not supported" message and username sign-in keeps working through `/auth/login`. Server reachability is checked with `GET /onboarding-data` (the server has no `/api/ping`).

### Thanks to

- [MeloX](https://github.com/youshen2/MeloX)
- [Apple Music-like Lyrics (AMLL)](https://github.com/Steve-xmh/applemusic-like-lyrics)
- [Spicy Lyrics](https://github.com/Spikerko/spicy-lyrics)
- [LDDC](https://github.com/chenmozhijin/LDDC)
- [LNPopupUI](https://github.com/LeoNatan/LNPopupUI)
- [MusicBrainz](https://musicbrainz.org) & [Wikipedia](https://www.wikipedia.org)

### License

This software is provided to you with terms stated in the AGPLv3 License. Read the full text in the `LICENSE` file located at the root of this repository.
