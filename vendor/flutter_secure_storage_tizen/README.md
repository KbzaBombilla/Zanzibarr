# Vendored flutter_secure_storage_tizen 0.1.6

Upstream: <https://github.com/flutter-tizen/plugins/tree/main/packages/flutter_secure_storage>
(upstream package license retained in `LICENSE`).

Zanzibarr carries one minimal cold-start patch in `tizen/src/secure_storage.cc`:

- the `SecureStorage` constructor no longer calls `CreateAesKeyOnce()` during
  native plugin registration;
- `Write()` creates/checks the CKMC AES key immediately before encryption,
  replaces even unreadable previous aliases and reports CKMC save failures to
  Dart instead of returning false success.
- CKMC parameter/encryption/decryption return values and pointers are checked;
  failed reads return no value instead of dereferencing null, `ReadAll()` skips
  failed values, and application-ID lookup failures return an empty alias list.

This keeps secure Tizen Key Manager storage while avoiding synchronous key
creation before Dart `main()` on a cold launch. Drop this path override only
when the upstream package includes equivalent lazy initialization and the TV
startup regression tests have been reviewed.
