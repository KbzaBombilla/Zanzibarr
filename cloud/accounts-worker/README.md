# Marea private accounts — initial opt-in service

This service is independent of the existing R2 library Worker. It has no R2 binding, catalog credentials or NZB access. Registration uses email (an unverified identifier) and a password, with manual administrator approval. Sessions and profiles remain optional; the guest library is preserved separately. Existing invitations remain supported. Profile sync sends Cloud item identities, favorite state and viewing progress; credentials and local-only paths are never uploaded.

## Deploy (administrator only)

From this folder with Wrangler authenticated to your own Cloudflare account:

1. Run `npx wrangler d1 create marea-accounts`. Put the returned database ID in
   `wrangler.toml`, replacing the all-zero placeholder.
2. Run `npx wrangler d1 migrations apply marea-accounts --remote`.
3. Generate a fresh random 32-byte admin token represented as 64 lowercase hex
   characters in a local password manager or a secure local generator. Store it
   securely, never commit it, and do not reuse any R2 or Usenet token.
4. Run `npx wrangler secret put ACCOUNTS_ADMIN_TOKEN` and paste it at the
   secret prompt. Run `npx wrangler deploy`. Keep the HTTPS accounts Worker URL.
5. Test registration/login and pairing with synthetic accounts first. Scrypt requires adequate Workers CPU/memory limits; verify on the target plan before opening registration. Set ACCOUNTS_OPEN_REGISTRATION to "true" in wrangler.toml and deploy again when ready. Keep disabled otherwise.
6. The default public accounts origin is https://marea-accounts.kilada.workers.dev. An alternate deployment can override it with the GitHub Actions variable MAREA_ACCOUNTS_URL (origin only; no secrets). Rebuild iOS and TV packages.
7. Users request accounts in Marea → Cuenta Marea. For initial owner setup, register YOUR account on iOS, then on Windows run python admin.py from this folder with the root admin token. Option 1 lists IDs. Option 6 atomically approves the selected password-registered account and grants the single owner role. Verify the ID and email independently before typing OWNER. Sign in with email/password in iOS: Cuenta Marea → Administrar cuentas. Only password-authenticated owner sessions have management access; invitations and paired TVs do not. Approve or reject pending accounts, or disable non-owner accounts (revokes sessions, retains history). The root token remains on the PC. No email verification or password reset is implemented yet. Do not expose registration to untrusted users.
8. On TV, use Cuenta Marea → Generar código (six digits, five minutes). On the signed-in phone, use Cuenta Marea → Vincular TV → Autorizar. The TV polls and receives its own revocable session. Existing accounts created by invitation can set a password once.
9. Select a profile; cloud progress, watched episodes and favorites sync on reads, writes, periodically and via the manual sync button. Guest history remains local; it is not automatically copied into a new account. Existing R2 and Usenet device configuration is unchanged; accounts do not confer library access.

Sessions expire after 90 days; a device can be revoked remotely through the
account screen. The PC administration console can issue new invitations or
disable an account and revoke existing sessions; it is not integrated into
the Reborn GUI yet. Disable is a deliberate action, and there is no public
account deletion or recovery flow. The owner cannot disable itself from the app. A root administrator can disable an owner in an emergency; restoring/transferring that role requires manual database administration.

## Upgrade an already deployed Worker

Keep the existing local wrangler.toml (real D1 UUID), registration setting and Cloudflare secret. Replace worker.mjs, admin.py and add migrations/0003_owner.sql from the updated branch. Run `npx wrangler d1 migrations apply marea-accounts --remote`, then `npx wrangler deploy` from the same directory. Check with synthetic accounts before approving personal accounts. Never create a second D1 database for this upgrade.

## Verify

`node --test worker.test.mjs` (Node 24; local SQLite simulates D1 bound
statements and batch transactions). Run Wrangler local tests and test deploy
with synthetic identities before using personal data. Do not deploy from CI
or change the existing R2 Worker.

All auth tokens are random and stored as SHA-256 digests, not plaintext. The
session-scoped API checks ownership of profiles and device IDs. The state API uses versioned records and explicit tombstones. Only the typed portable API accepts viewing titles, stable cloud identifiers and viewing state; no provider credentials or absolute local paths are accepted. Concurrent changes use server-version conflict resolution. Before public
exposure, add operational request/rate limits and review D1 usage and alerts.
