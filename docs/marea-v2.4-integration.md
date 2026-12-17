# Marea — selective Zanzibarr v2.4 integration

Base: fix/marea-cast-discovery (e0195f3ff5e11b02a5a303074fcb54cdb314d56b).
Upstream: https://github.com/envermeister/Zanzibarr/releases/tag/v2.4

- Imported upstream account deletion fixes, optional token-protected LAN settings editor, HTTP User-Agent setting, corresponding HTTP and OpenSubtitles changes, and paired Rust/Dart bridge files.
- Retained the existing library, history, player, native iOS Cast implementation and signing/bundle configuration.
- Merged new translation keys without deleting existing library keys; Spanish translations added.
- iOS workflow regenerates localization and runs targeted account, HTTP and web-settings regression tests before creating an unsigned IPA.
- Web settings are explicitly opt-in and use unencrypted local HTTP. Use a trusted network only and stop the server when finished.
- Native TV packages, remaining TV-specific changes, DLNA, manual IP and device-level Cast validation are not included. No claim is made that physical TV casting has been verified.
