# Marea private accounts — initial opt-in service

This service is independent of the existing R2 library Worker. It has **no R2
binding, no catalog read/write credentials, and no NZB access**. Until deployed,
the existing mobile/TV catalog and playback work as before. Account login is
optional. Profile selection/history/favorites isolation and cloud synchronization
in the actual players still need client integration. The per-profile state API
is prepared and tested, but not connected to the player. There is no public
registration or password/email recovery in this version. Email is only an
administrator-supplied identifier; one-time invitations authenticate devices.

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
5. On the Windows PC, run `python admin.py` from this folder. Enter that URL
   and the admin token at the hidden prompt. Create the first account and
   profile. Copy the invitation to the intended user privately; it expires
   in 24 hours and can be redeemed only once.
6. In Marea, enter **Gestionar biblioteca → Cuenta Marea** (native TV: account
   button in the library toolbar). Paste the *accounts* Worker URL, invitation
   and device name. Create another one-time invite for each additional device.
   A short TV pairing flow is not yet implemented. Never put the admin token
   or R2 credentials inside the app.

Sessions expire after 90 days; a device can be revoked remotely through the
account screen. The PC administration console can issue new invitations or
disable an account and revoke existing sessions; it is not integrated into
the Reborn GUI yet. Disable is a deliberate action, and there is no public
account deletion or recovery flow.

## Verify

`node --test worker.test.mjs` (Node 24; local SQLite simulates D1 bound
statements and batch transactions). Run Wrangler local tests and test deploy
with synthetic identities before using personal data. Do not deploy from CI
or change the existing R2 Worker.

All auth tokens are random and stored as SHA-256 digests, not plaintext. The
session-scoped API checks ownership of profiles and device IDs. The state API
uses versioned records and explicit tombstones; no absolute local paths, video
names, provider credentials or arbitrary payloads are accepted. Before public
exposure, add operational request/rate limits and review D1 usage and alerts.
