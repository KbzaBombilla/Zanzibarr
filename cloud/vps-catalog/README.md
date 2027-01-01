# Marea private VPS catalog (experimental)

Separate from existing NZB/R2 library and AutoHuella. The service stores only allowlisted catalog metadata for one explicitly authorized personal add-on account. No stream resolution, downloads, proxying, add-on credential export, or playback requests. Do not configure an actual provider unless its operator permits server-side catalog caching and the request quota and cache lifetime are confirmed. The client must use the same normalized installed manifest URL locally and direct playback to its own authorized add-on.

## Contract

GET /v1/catalog/{sourceKey}/snapshot; Authorization: Bearer <independent per-source server token>. sourceKey is SHA-256 lowercase hex of the exact normalized HTTPS manifest URL, UTF-8. The service does not accept a URL from a request. One configured instance serves one source/user trust boundary; do not share the token with unrelated accounts. URL must end in /manifest.json, no query/fragment/userinfo, and standard HTTPS port. Use the exact same normalized URL in app and config. Run check to see sourceKey, not the URL.

Returns JSON {sourceKey,version,updatedAt,movies,series,complete,bounded,catalogIds}. Movie/series lists contain standard metadata preview objects. complete means both declared browse catalogs successfully traversed up to the configured per-type local bound (35000 movies, 15000 series); bounded true means cap reached, not provider exhaustion. No undisclosed or invented paging; only declared skip-supported browse routes, no required filters. For each type, choose the first browse catalog whose name matches complet/full/^all$ (case insensitive), otherwise first browse; catalogIds records those exact IDs. Client must verify selected catalog IDs match and reject mismatch (e.g. user picked another category). Required search/other-extra catalogs are not traversed; required skip is accepted only when declared and 0 is allowed, and explicit skip-options constrain all pages. Titles are deduplicated by type/id. A catalog with no pagination supplies only its declared single response. No stream, video or raw provider URLs in output. Only explicitly allowlisted HTTPS poster/image hosts; query strings and upstream host are rejected. Set image_hosts only to providers' verified public, credential-free image hosts. No live image fetching.

Version is SHA-256 of metadata content, not the refresh date; ETag is its quoted value. If-None-Match accepts exact ETag; matching version returns 304 without body or large BLOB read. gzip supported. No fresh snapshot = 503. Wrong token = 401; wrong source = 404. Apps should preserve prior local catalog and use existing local/direct fallback on failure. HTTP endpoint is loopback-only, TLS via dedicated reverse proxy. No CORS or unauthenticated public endpoint.

## Limits and failure behavior

One serialized sync at scheduled cadence, not on device open. Default interval 12 hours, minimum 1 hour; request spacing defaults 10 seconds, minimum 2 seconds. Set interval/spacing to comply with provider quota (do not lower to bypass). The sync obeys declared pagination, stops at cache caps and limits requests to 1200, rejects repeated page cycles, malformed identity, invalid schemas, oversized response (>8 MiB/request), oversize snapshot (>64 MiB uncompressed), redirects, same-origin violations, and private/non-global DNS addresses. DNS is pinned for each request with hostname TLS validation. Retry-After (seconds/date) and exponential backoff persisted in SQLite. Last successfully verified snapshot is replaced atomically only after successful traversal. No partial state is published. Auth denial or explicit upstream no-cache/no-store also disables serving the prior snapshot. HTTP worker threads are bounded (4, 15-second socket timeout). Traversal can take hours; after failure a later scheduled traversal restarts from the first declared page, not guessed offsets. Respect no-store, no-cache and max-age; expired snapshots are not served. If provider lifetime is shorter than full bounded traversal or its permitted interval, this design cannot produce a continuously fresh catalog; leave off and use direct app fallback. No quota bypass. No assumption of an incremental feed.

## Synthetic preflight (no network provider)

```sh
cd cloud/vps-catalog
python3 -m unittest -v
```

Tests include 50k synthetic metadata, gzip and 304/401 on local loopback, backoff persistence, failure retention, cap, duplicate pages, no-store, declared capability and SSRF guard.

## Installation on Debian 13 (separate service, not automatic)

Administrator reviews the provider authorization and VPS capacity first, backs up current config, ensures /opt/marea-catalog, /var/lib/marea-catalog, /etc/marea-catalog and port 18761 are unused. Do not change AutoHuella database or service. Create a dedicated system user with no login and own isolated state directory:

```sh
sudo useradd --system --home-dir /var/lib/marea-catalog --shell /usr/sbin/nologin marea-catalog
sudo install -d -o root -g root -m 755 /opt/marea-catalog
sudo install -d -o marea-catalog -g marea-catalog -m 700 /var/lib/marea-catalog
sudo install -d -o root -g marea-catalog -m 750 /etc/marea-catalog
sudo install -m 644 catalog_server.py /opt/marea-catalog/
sudo install -m 640 -o root -g marea-catalog config.example.json /etc/marea-catalog/config.json
sudoedit /etc/marea-catalog/config.json
```

Replace placeholders privately and set authorized_metadata_cache=true only after provider authorization has been confirmed. Generate independent random token locally (openssl rand -hex 32); never commit, paste into logs, or send alongside source credential. Use app secure storage and TLS. No live request until explicit service start. Config check is local only:

```sh
sudo -u marea-catalog python3 /opt/marea-catalog/catalog_server.py check --config /etc/marea-catalog/config.json
sudo install -m 644 marea-catalog.service marea-catalog-sync.service marea-catalog-sync.timer /etc/systemd/system/
sudo systemd-analyze verify /etc/systemd/system/marea-catalog*.service /etc/systemd/system/marea-catalog-sync.timer
sudo systemctl daemon-reload
sudo systemctl start marea-catalog.service
# Only after approval of actual provider and quota:
sudo systemctl enable --now marea-catalog.service marea-catalog-sync.timer
```

Review systemd status and resource usage, not secrets. Timer runs every 15 minutes but durable schedule prevents provider requests more often than configured. Dedicated service limits CPU/memory, nice priority, no privilege escalation. If the VPS does not have sufficient headroom, do not enable. Server only accessible on 127.0.0.1:18761; never open that port on firewall.

For Caddy, review caddy.example separately. Choose a dedicated hostname with correct DNS and TLS. Save backup of existing Caddy config, validate merged config before reload, never overwrite AutoHuella config. The example disables access logging for the dedicated host and forwards only the authenticated snapshot path; upstream requires bearer. A private VPN is preferable if available. Use a configured auth token on both apps (not URL query). Test authenticated request with a local secure curl config file (0600), not bearer on command line. Before enabling automatic refresh, check synthetic tests and the application's offline/304 behavior.

Rollback: disable and stop only marea-catalog.service and marea-catalog-sync.timer; stop marea-catalog-sync.service if running. Remove only the new dedicated Caddy site (restore previous config, validate, reload), leave all AutoHuella routes/services untouched. Keep encrypted/private state for rollback if still authorized; delete separately only if authorized. Disable VPS cache in app settings to restore local behavior.
