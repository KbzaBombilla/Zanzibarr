<p align="center">
  <img src="assets/zanzibarr-logo.png" alt="Zanzibarr" width="128" height="128">
</p>

<h1 align="center">Zanzibarr</h1>

<p align="center">
  <strong>Stream anything from Usenet. Own nothing. Wait for nothing.</strong>
</p>

<p align="center">
  <a href="https://github.com/envermeister/zanzibarr/actions/workflows/windows-build.yml"><img src="https://github.com/envermeister/zanzibarr/actions/workflows/windows-build.yml/badge.svg" alt="Windows build"></a>
  <a href="https://github.com/envermeister/zanzibarr/actions/workflows/android-build.yml"><img src="https://github.com/envermeister/zanzibarr/actions/workflows/android-build.yml/badge.svg" alt="Android build"></a>
  <a href="https://github.com/envermeister/zanzibarr/releases/latest"><img src="https://img.shields.io/github/v/release/envermeister/zanzibarr?label=release" alt="Latest release"></a>
  <img src="https://img.shields.io/badge/platform-macOS%20%C2%B7%20Windows%20%C2%B7%20Linux%20%C2%B7%20Android%20%C2%B7%20Android%20TV%20%C2%B7%20iOS%20%C2%B7%20Tizen%20%C2%B7%20webOS-blue" alt="platforms">
  <img src="https://img.shields.io/badge/tests-350%20Rust%20%2B%20379%20Flutter-brightgreen" alt="tests">
  <a href="https://buymeacoffee.com/envermeister"><img src="https://img.shields.io/badge/Buy%20Me%20a%20Coffee-support%20Zanzibarr-FFDD00?logo=buy-me-a-coffee&logoColor=black" alt="Support on Buy Me a Coffee"></a>
  <a href="https://ko-fi.com/envermeister"><img src="https://img.shields.io/badge/Ko--fi-support%20Zanzibarr-F16061?logo=ko-fi&logoColor=white" alt="Support on Ko-fi"></a>
</p>

---

Zanzibarr turns Usenet into your personal streaming library. Point it at any `.nzb` and the video starts playing in seconds — **no download queue, no waiting for the full file, no disk space sacrificed**. Scrub to the final scene of a 4K remux before the first act would have finished downloading. It feels like magic; it's really just a very disciplined engine.

## Screenshots

<p align="center">
  <img src="docs/screenshots/demo.gif" alt="Zanzibarr demo" width="720">
</p>

<p align="center">
  <img src="docs/screenshots/home_dark.png" alt="Home — dark" width="720">
</p>

<p align="center">
  <img src="docs/screenshots/player_controls.png" alt="Player" width="720">
</p>

<details>
  <summary>More screenshots</summary>
  <p align="center"><img src="docs/screenshots/search.png" alt="Multi-source search with NZB health badges" width="720"></p>
  <p align="center"><img src="docs/screenshots/up_next.png" alt="Automatic next episode with Up next countdown" width="720"></p>
  <p align="center"><img src="docs/screenshots/advanced_settings.png" alt="Video & audio settings" width="720"></p>
  <p align="center"><img src="docs/screenshots/smart_canvas.png" alt="Smart Canvas" width="720"></p>
  <p align="center"><img src="docs/screenshots/settings.png" alt="Multiple provider, indexer and OpenSubtitles settings" width="720"></p>
  <p align="center"><img src="docs/screenshots/home_light.png" alt="Home — light" width="720"></p>
</details>

## New in v2.3

- **TMDB + OMDb metadata in search** — release names resolve to cached poster thumbnails, ratings, genres, runtime and a details sheet with optional IMDb/Metascore/director/cast enrichment. Add your own TMDB key in Settings; OMDb is optional, secrets stay in the OS keychain and playback never waits for metadata.
- **TMDB catalog + local tracking library** — browse localized movie/series shelves, inspect cast and season details, track titles and mark movies or individual episodes watched. Indexer searches always use the original English title (`Title Year` or `Title SxxExx`) while the catalog stays localized.
- **In-app trailers on desktop** — yt-dlp + ffmpeg cache one 720–1080p-preferred file for repeat playback. Mobile and native TV profiles retain the external-browser fallback without requiring media_kit.
- **Linux H/W video** — the vendored media_kit_video isolated-EGL fix keeps Impeller enabled and avoids the Flutter 3.38+ silent software-rendering fallback. Linux still uses system libmpv.
- **NVIDIA Shield compatibility + D-pad repair** — a Shield-only Impeller fallback addresses the upstream black-video/ImageReader path; Tune opens settings directly, slider focus traps are removed and software-decoding choices survive inactive DV resets.
- **StreamNZB NZB grab fix** — missing, stale or alias API-key parameters are renewed from the profile that produced the result, only on the same origin. Sealed `t=get` links work without forwarding credentials to external hosts.

Read the [full v2.3 release notes](https://github.com/envermeister/zanzibarr/releases/tag/v2.3).

## Why Zanzibarr is different

**Play instantly, never download**
The Rust engine maps every seek position to the exact Usenet segments that hold it, fetches only those, decodes yEnc on the fly and serves the result through a lazy, range-aware local stream. Pause the player and the network goes quiet. Close the app and nothing is left behind on your disk.

**Find it and play it — without leaving the app**
Connect multiple Newznab-compatible indexers — including Prowlarr and NZBHydra2 endpoints — and Zanzibarr searches every enabled profile in parallel. Easynews web search joins automatically when Easynews is your active provider, duplicates collapse into one result, and recent/saved searches are one chip away. Release names become quality badges (2160p · HEVC · DV · HDR10+ · TrueHD · Atmos · group); a single tap streams the NZB straight into the player.

**Discover a title, track your progress**
The TMDB catalog offers localized movie/series shelves, search, cast and season details, while OMDb can enrich search results with IMDb and Metascore data. Track titles and watched episodes locally, then send the original English movie title/year or episode code to your configured indexers. Your TMDB/OMDb keys remain in the OS keychain; the tracking library never requires an online account.

**Check health before committing**
A capped, time-boxed sample of NNTP `STAT` responses, NZB structure and PAR2 recovery capacity produces Good / Repairable / Risky / Incomplete badges before playback. No article bodies are downloaded for the pre-check, and its NZB is reused when you press play.

**One episode ends, the next is ready**
Season packs form a natural-order queue. Watched entries are badged, the first unwatched episode is focused, and an Up next countdown can auto-play, finish or clear the queue. Queue setup fetches nothing; the next stream starts only at the transition.

**Seek like it's a local file**
Byte offsets are resolved from the decoded yEnc `begin/end` positions of every segment — never guessed from article sizes. The result is frame-accurate seeking across thousands of segments, even mid-segment, even on 100+ GB releases.

**It opens the archives others won't**
Straight video NZBs, multi-volume **RAR5** sets, legacy **RAR4** volumes and split **7z** releases — **LZMA/LZMA2-compressed** and **AES-256 encrypted** sets included — are reassembled into a single virtual, seekable file entirely in memory. Nothing is extracted to disk. **Compressed RAR** (method > STORE, `-hp` encrypted included) plays too: the compressed set is spooled to a temporary directory and decoded ahead by a vendored libunrar, so the decoded prefix is seekable instantly and the rest streams in as it decodes — temporary disk is reclaimed when you close the player.

**Scratches don't stop the show**
Missing or corrupt Usenet segments no longer kill the movie: hit **Repair with PAR2** on the error screen and the engine verifies every slice of the recovery set, rebuilds the damaged ones with Reed-Solomon (byte-exact against par2cmdline) and serves them from a local overlay. Playback resumes exactly where it failed.

**A picture pipeline that respects your content**
- Dynamic range selector that adapts to the file: **SDR · HDR · HDR10 · Dolby Vision** — modes the content doesn't carry stay visibly disabled, so you always know exactly what you're watching.
- Dolby Vision handled honestly: **Profile 5** is reshaped on the GPU via libplacebo — on macOS via Vulkan → Metal, on Android via a custom mpv 0.41 + FFmpeg 8.1.2 + libplacebo build with an 8-bit reshape path that survives drivers lacking 16-bit linear sampling (Samsung Xclipse) as well as Adreno. HDR10-based profiles ride the natural decoder path — no pink-and-green fakeouts, and the player shows live engine status when a device can't run the correction.
- BT.2390 tone mapping with per-frame peak detection for clean SDR conversion.
- Custom libmpv 0.41 + full FFmpeg 8.1 build: **TrueHD / Atmos, DTS-HD MA**, AV1 and everything else your releases actually use.
- Video presets (Natural / Cinema / Vivid), GPU scaling quality, and audio presets (Balanced / Dialogue / Night) — one tap, no filter graphs.
- Hardware or software decoding, your call.

**Smart Canvas**
Letterboxed rip? Draw your own crop with draggable handles, preview the aspect ratio live, and apply it on the GPU surface without touching hardware decode.

**A player that gets out of the way**
Auto-hiding controls, double-click to seek ±10 s, click-to-pause, frame stepping, speed control, audio sync nudge, volume slider, Picture-in-Picture, and external audio/subtitle loading alongside the embedded tracks. Your preferred audio language is remembered across episodes.

**Subtitles that find you**
Search OpenSubtitles from the player by release name and moviehash, filter by language and apply the result without restarting. Language and downloaded-file associations carry into the next episode. On Android, fontconfig can fall back to system fonts while the bundled Zanzibarr fonts preserve deterministic Arabic shaping and music symbols. OpenSubtitles requires your own consumer API key (and an account login for free-tier downloads). External files are local-player only, not forwarded to cast receivers.

**Speaks your language**
14 fully localized interfaces: English, Türkçe, Español, Deutsch, Français, Português, Italiano, Русский, 中文, 日本語, 한국어, हिन्दी, العربية and فارسی — with proper RTL layout. Dark and light themes, of course.

**Built for the couch and the desk**
Native apps for **macOS**, **Windows**, **Linux**, **Android** and **Android TV** (leanback launcher, remote-friendly focus, hardware decode and an optional low-memory mode), plus an unsigned iOS package for sideloading. The v2.3 release also includes **Samsung Tizen TV** and **LG webOS 26 Re:New+** packages with their native video players and the same lazy Rust streaming engine. One codebase, no Electron, no compromises.

**Your credentials stay yours**
Your Usenet, indexer and OpenSubtitles logins live exclusively in the operating system's secure keychain — never in files, never in logs, never on a server. Save multiple NNTP accounts and make one active for streaming, or keep several indexers enabled for search. Zanzibarr is fully on-device: no Zanzibarr accounts, no telemetry, no cloud.

## How it works

```
 .nzb ──▶ NZB parser ──▶ segment map (yEnc begin/end)
                              │
                 NNTP pool (TLS, pipelined)
                              │
              fetch → yEnc decode → CRC32 verify
                              │
        archive layer (RAR5 / 7z STORE·AES → virtual file)
                              │
              localhost HTTP server (Range requests)
                              │
            libmpv / media_kit (desktop/mobile)
            native video_player (Tizen/webOS)
```

Everything heavy — parsing, decoding, archive surgery, NNTP networking — is Rust (`flutter_rust_bridge` under the hood). Everything you touch is Flutter. The engine only ever downloads the slices you actually watch.

## Getting started

1. Grab the latest build for your platform from [Releases](https://github.com/envermeister/zanzibarr/releases/latest) (Windows `.zip`, signed/notarized macOS `.zip`, Linux `.tar.gz`, Android `.apk` — pick `arm64-v8a` for most phones and TV boxes; unsigned iOS `.ipa` for sideloading). TV previews: [Samsung Tizen 6.0](https://github.com/envermeister/zanzibarr/releases/latest/download/zanzibarr-tizen-6.0-arm.tpk), [Samsung Tizen 10 / 2026](https://github.com/envermeister/zanzibarr/releases/latest/download/zanzibarr-tizen-10.0-arm.tpk) and [LG webOS 26](https://github.com/envermeister/zanzibarr/releases/latest/download/zanzibarr-webos26-arm.ipk). The TPKs use a test signing profile and the IPK is a test-development package; physical Samsung/LG validation is still pending.
2. Open the settings gear and save your Usenet provider's NNTP host, port, username and password. Add named backup accounts if you like; the saved account becomes active and secrets stay in the OS keychain.
3. Optionally enable Newznab/Prowlarr/NZBHydra2 search profiles and configure an OpenSubtitles consumer API key. Add TMDB/OMDb keys under **Metadata** to enable search-card details, the catalog and local tracking library.
4. Drop in any `.nzb` or tap a search result and press play. Multi-episode posts can continue automatically through the play queue.

You need your own Usenet provider account and NZB sources — Zanzibarr is the player, not the library.

## Building from source

Requirements: Flutter (stable), Rust toolchain, and for macOS the Xcode command line tools.

```bash
git clone https://github.com/envermeister/zanzibarr.git
cd zanzibarr
flutter pub get
flutter gen-l10n
flutter run            # macOS / Windows / Linux desktop
flutter run -d android # Android device / TV box
```

Run the test suites:

```bash
flutter test           # Flutter side
cargo test             # inside rust/ — engine side
```

CI produces the Windows `.zip`, Linux `.tar.gz`, Android `.apk` and iOS (unsigned `.ipa`) release artifacts (see `.github/workflows/`). The macOS Apple Silicon `.zip` is built locally, Developer ID signed, notarized and stapled before upload.

Android release signing, CI verification and the one-time migration from legacy debug-signed installations are documented in [`docs/BUILDING.android.md`](docs/BUILDING.android.md). The universal APK is still produced, but APK architecture selection does not bypass Android's certificate-continuity rule.

Samsung Tizen 6.0/10.0 and LG webOS 26 build instructions, native player limitations and package verification are documented in [`docs/BUILDING.tv.md`](docs/BUILDING.tv.md). The three TV packages have passed CI and independent ABI/package checks; physical Samsung/LG device validation is still pending.

The **Linux** build links against the system libmpv — install the runtime first (`sudo apt install libmpv2` on Ubuntu/Debian; DV tone-mapping needs a libplacebo-enabled build, which Ubuntu 24.04 ships). Detailed notes: [`docs/BUILDING.linux.md`](docs/BUILDING.linux.md).

## Roadmap

- [x] Streaming playback with true seek (STORE releases)
- [x] Multi-volume RAR5 & split 7z (STORE, AES-256) as virtual files
- [x] HDR / HDR10 / Dolby Vision mode selection & tone mapping
- [x] Android TV, 14 languages, dark & light themes
- [x] Newznab indexer search (browse & play without leaving the app)
- [x] Compressed 7z (LZMA/LZMA2, solid) stream-seek & RAR4 STORE sets
- [x] PAR2 engine: packet parsing, slice health check, Reed-Solomon repair (verified byte-exact against par2cmdline)
- [x] PAR2 repair wired into playback (user-triggered from the player error screen; repaired slices served from a local overlay)
- [x] Compressed RAR stream-seek (vendored libunrar; decode-ahead onto a temp spool with range-serving)
- [x] Linux build (system libmpv, Ubuntu 24.04 verified)
- [x] iOS build (unsigned `.ipa` via CI; sideload with AltStore/Sideloadly — TestFlight needs a paid developer account setup)
- [x] Chromecast & AirPlay casting (token-gated LAN streaming straight from the engine)
- [x] Obfuscated NZB sets (content-sniffed RAR volume ordering for hash-named posts)
- [x] Subtitle font picker (Noto-based Zanzibarr Sans/Serif/Mono with Arabic and music glyph coverage, remembered per title)
- [x] Android TV D-pad navigation overhaul (settings & search fully remote-driven)
- [x] Multi-file NZB picker — choose the episode inside season packs (direct videos, RAR/7z & obfuscated sets)
- [x] Play queue — natural-order auto-play, watched badges and an Up next countdown
- [x] NZB health pre-check — STAT sampling + structure/PAR2 analysis before playback
- [x] Multiple indexer accounts — parallel search, Prowlarr/NZBHydra2 and cross-source dedup
- [x] Easynews web search — automatic alongside NNTP when Easynews is the provider
- [x] Recent & saved searches — keyboard/D-pad-friendly history chips
- [x] OpenSubtitles — release/moviehash search, downloads and per-episode preferences
- [x] Arabic subtitle glyph fallback — bundled Noto Arabic fonts
- [x] Multiple NNTP accounts — named profiles with an active streaming account
- [x] Audio-language preference — remembered and applied across queue episodes
- [x] Runtime HDR10+ detection — passive HEVC ST 2094-40 scan without extra fetches
- [x] Signed, notarized & stapled macOS Apple Silicon distribution
- [x] Samsung Tizen TV (6.0 and 10) + LG webOS 26 native players — test-signed/test-development packages in v2.3; physical-device validation pending
- [x] Low-memory Android TV playback — smaller bounded caches/prefetch, two-connection profile and app-wide playback defaults
- [x] Android TV text fields — D-pad focus without an unsolicited keyboard, OK to edit
- [x] RAR QuickOpen/SERVICE tail compatibility + Android fontconfig subtitle fallback
- [x] Desktop multi-tab playback — independent sessions, duplicate focus, background pause/resume and right-click new tab
- [x] Open in Browser — loopback-only external browser handoff with local pause
- [x] Sharpening + frame interpolation — native mpv controls alongside quality upscaling
- [x] TMDB + OMDb metadata — cached search-card posters, ratings and details with keychain-backed user keys
- [x] TMDB catalog + local tracking — localized shelves, original-title indexer search, seasons and watched progress
- [x] Linux isolated-EGL H/W video — Impeller-compatible media_kit rendering without the silent S/W fallback
- [x] NVIDIA Shield compatibility — scoped black-video fallback, direct tuning and D-pad slider exits (physical confirmation pending)
- [x] StreamNZB/Newznab grab repair — same-origin API-key renewal for sealed download links
- [ ] iOS TestFlight distribution
- [ ] Android TV Play Store listing
- [ ] Sleep timer

## License

Zanzibarr is available under the [MIT License](LICENSE). Vendored third-party components retain their respective licenses.

## Support the project

Zanzibarr is free and open source, built in spare time. If it saved you a download queue, you can buy the next coffee that funds the engine on [Buy Me a Coffee](https://buymeacoffee.com/envermeister) or [Ko-fi](https://ko-fi.com/envermeister). One-off or monthly — both keep the commits coming.

## A note on responsibility

Zanzibarr is a neutral playback engine. You are responsible for the content you access and for complying with the laws of your jurisdiction and the terms of your Usenet provider.
