#!/usr/bin/env python3
"""Private, explicitly authorized Stremio metadata snapshot. No stream requests."""
import argparse
import datetime as dt
import gzip
import hashlib
import hmac
import http.client
import ipaddress
import json
import os
import re
import socket
import sqlite3
import ssl
import time
import threading
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer
from urllib.parse import quote, urlsplit, urlunsplit

CAPS = {'movie': 35000, 'series': 15000}
MAX_BODY = 8 * 1024 * 1024
MAX_SNAPSHOT = 64 * 1024 * 1024
MAX_REQUESTS = 1200
KEY_RE = re.compile(r'^[a-f0-9]{64}$')
ID_RE = re.compile(r'^[A-Za-z0-9_.:-]{1,256}$')


class SyncError(Exception):
    def __init__(self, reason, retry=3600):
        super().__init__(reason)
        self.retry = retry


def manifest_url(s):
    # Caller supplies the exact normalized installed URL, not an arbitrary HTTP route.
    u = urlsplit(s)
    if (u.scheme != 'https' or not u.hostname or u.port not in (443, None)
            or u.username or u.password or u.query or u.fragment
            or not u.path.endswith('/manifest.json') or s != s.strip()):
        raise ValueError('Expected normalized HTTPS manifest URL, no query/fragment/userinfo')
    return s


def key_for(url):
    return hashlib.sha256(url.encode('utf-8')).hexdigest()


def config(path):
    with open(path, encoding='utf-8') as f:
        c = json.load(f)
    if c.get('authorized_metadata_cache') is not True:
        raise ValueError('Explicit provider cache permission required')
    c['manifest_url'] = manifest_url(c['manifest_url'])
    c['key'] = key_for(c['manifest_url'])
    if not re.fullmatch(r'[0-9a-f]{64}', c['token']):
        raise ValueError('Generate independent random bearer token: openssl rand -hex 32')
    if not os.path.isabs(c['database']):
        raise ValueError('Database path must be absolute')
    c['interval_seconds'] = max(3600, int(c.get('interval_seconds', 43200)))
    # Set at or below provider's allowed request frequency.
    c['request_spacing_seconds'] = max(2, float(c.get('request_spacing_seconds', 10)))
    c['image_hosts'] = {h.lower() for h in c.get('image_hosts', [])}
    if urlsplit(c['manifest_url']).hostname in c['image_hosts']:
        raise ValueError('Do not permit credential-bearing upstream host as image host')
    return c


def connect_public(host, port, timeout=20):
    addresses = socket.getaddrinfo(host, port, type=socket.SOCK_STREAM)
    if not addresses or any(not ipaddress.ip_address(a[4][0]).is_global for a in addresses):
        raise SyncError('upstream address rejected')
    # Pin the validated IP, preserve hostname for TLS SNI and certificate checking.
    return socket.create_connection((addresses[0][4][0], port), timeout)


class PinnedHTTPS(http.client.HTTPSConnection):
    def connect(self):
        raw = connect_public(self.host, self.port, self.timeout)
        try:
            self.sock = self._context.wrap_socket(raw, server_hostname=self.host)
        except Exception:
            raw.close()
            raise


class Upstream:
    def __init__(self, c):
        self.c = c
        self.last = 0.0
        self.requests = 0

    def get(self, url):
        if self.requests >= MAX_REQUESTS:
            raise SyncError('request budget exhausted')
        base, u = urlsplit(self.c['manifest_url']), urlsplit(url)
        if (u.scheme, u.hostname, u.port) != (base.scheme, base.hostname, base.port):
            raise SyncError('upstream origin changed')
        time.sleep(max(0, self.c['request_spacing_seconds'] - (time.monotonic() - self.last)))
        self.last = time.monotonic()
        self.requests += 1
        conn = PinnedHTTPS(u.hostname, u.port or 443, timeout=25, context=ssl.create_default_context())
        try:
            conn.request('GET', u.path, headers={'Accept': 'application/json',
                         'Accept-Encoding': 'identity', 'User-Agent': 'MareaPrivateCatalog/1'})
            response = conn.getresponse()
            if response.status != 200:
                retry = response.getheader('Retry-After', '')
                try:
                    seconds = int(retry)
                except ValueError:
                    try:
                        import email.utils
                        seconds = int(email.utils.parsedate_to_datetime(retry).timestamp() - time.time())
                    except (ValueError, TypeError, OverflowError):
                        seconds = 43200
                raise SyncError('upstream HTTP ' + str(response.status), max(3600, seconds))
            if response.getheader('Content-Encoding', 'identity').lower() != 'identity':
                raise SyncError('unsupported upstream encoding')
            raw = response.read(MAX_BODY + 1)
            if len(raw) > MAX_BODY:
                raise SyncError('upstream body too large')
            cache = response.getheader('Cache-Control', '')
            return json.loads(raw), cache
        except SyncError:
            raise
        except Exception:
            # URLs/credentials must never appear in error logs.
            raise SyncError('upstream transport or JSON error') from None
        finally:
            conn.close()


def cache_lifetime(header, default):
    parts = {p.strip().lower().split('=', 1)[0]: p.strip().lower().split('=', 1)[-1]
             for p in header.split(',') if p.strip()}
    if 'no-store' in parts or 'no-cache' in parts:
        raise SyncError('upstream disallows reusable cache', default)
    try:
        age = int(parts.get('max-age', default))
    except ValueError:
        raise SyncError('invalid cache lifetime')
    if age <= 0:
        raise SyncError('upstream cache lifetime zero', default)
    # This is a private cache, not a shared public cache. No stale serving past max-age.
    return age


def metadata(raw, kind, image_hosts):
    if not isinstance(raw, dict):
        raise SyncError('invalid catalog item')
    identifier, name = raw.get('id'), raw.get('name')
    if (not isinstance(identifier, str) or not ID_RE.fullmatch(identifier)
            or not isinstance(name, str) or not name.strip() or raw.get('type') != kind):
        raise SyncError('invalid catalog identity')
    result = {'id': identifier, 'name': name[:512], 'type': kind}
    for field in ('imdbId', 'imdb_id', 'tmdbId', 'tmdb_id'):
        v = raw.get(field)
        if isinstance(v, int) and not isinstance(v, bool) or isinstance(v, str) and re.fullmatch(r'(?:tt)?[0-9]{1,14}', v):
            result[field] = str(v) if field.startswith('imdb') else v
    for field in ('description', 'releaseInfo', 'imdbRating', 'posterShape', 'runtime'):
        v = raw.get(field)
        if isinstance(v, str):
            result[field] = v[:4096] if field == 'description' else v[:128]
    for field in ('genres', 'cast', 'director', 'writer', 'country'):
        v = raw.get(field)
        if isinstance(v, list):
            result[field] = [s[:128] for s in v[:32] if isinstance(s, str)]
    for field in ('poster', 'background', 'logo'):
        v = raw.get(field)
        if isinstance(v, str) and len(v) <= 1024:
            try:
                u = urlsplit(v)
                if (u.scheme == 'https' and u.hostname in image_hosts and u.port in (None, 443)
                        and not u.query and not u.fragment and not u.username and not u.password):
                    result[field] = v
            except ValueError:
                pass
    return result


def declared_catalogs(manifest):
    if not isinstance(manifest, dict):
        raise SyncError('invalid manifest')
    if not any(r == 'catalog' or isinstance(r, dict) and r.get('name') == 'catalog'
               for r in manifest.get('resources', [])):
        raise SyncError('no declared catalog capability')
    candidates = {'movie': [], 'series': []}
    for c in manifest.get('catalogs', [])[:100]:
        if not isinstance(c, dict) or c.get('type') not in CAPS:
            continue
        if not isinstance(c.get('id'), str) or not ID_RE.fullmatch(c['id']) or c['id'] in ('.', '..'):
            continue
        extra = c.get('extra', [])
        if not isinstance(extra, list) or any(not isinstance(e, dict) for e in extra):
            continue
        required = set(c.get('extraRequired', [])) | {
            e.get('name') for e in extra if e.get('isRequired') is True}
        if required - {'skip'}:
            continue
        skip = any(e.get('name') == 'skip' for e in extra) or 'skip' in c.get('extraSupported', [])
        declared_skip = next((e for e in extra if e.get('name') == 'skip'), {})
        raw = declared_skip.get('options')
        options = set()
        if isinstance(raw, list):
            for value in raw:
                if re.fullmatch(r'[0-9]+', str(value)):
                    options.add(int(value))
            if raw and not options:
                skip = False
        skip_required = 'skip' in required
        if skip_required and (not skip or options and 0 not in options):
            continue
        item = (c['type'], c['id'], skip, skip_required, options)
        label = str(c.get('name', c['id']))
        full = re.search(r'complet|full|^all$', label, re.IGNORECASE) is not None
        candidates[c['type']].append((full, item))
    if any(not items for items in candidates.values()):
        raise SyncError('both movie and series browse catalogs must be declared')
    return [next((item for full, item in items if full), items[0][1]) for items in candidates.values()]


def db_open(path):
    conn = sqlite3.connect(path, timeout=30)
    conn.execute('PRAGMA journal_mode=WAL')
    conn.execute('CREATE TABLE IF NOT EXISTS snapshot (source TEXT PRIMARY KEY, version TEXT, body BLOB, expires REAL)')
    conn.execute('CREATE TABLE IF NOT EXISTS schedule (source TEXT PRIMARY KEY, next_attempt REAL, failures INTEGER)')
    return conn


def snapshot(c, get, now=time.time):
    start = now()
    manifest, cc = get(c['manifest_url'])
    expires = start + cache_lifetime(cc, c['interval_seconds'] * 2)
    catalogs = declared_catalogs(manifest)
    results = {k: {} for k in CAPS}
    complete = {'movies': False, 'series': False}
    bounded = {'movies': False, 'series': False}
    root = c['manifest_url'].removesuffix('manifest.json')
    for kind, catalog_id, has_skip, skip_required, skip_options in catalogs:
        plural = 'movies' if kind == 'movie' else 'series'
        if bounded[plural]:
            continue
        offset = 0
        seen_pages = set()
        for attempt in range(MAX_REQUESTS):
            url = root + 'catalog/' + kind + '/' + quote(catalog_id, safe='')
            if offset or skip_required:
                url += '/skip=' + str(offset)
            data, cc = get(url + '.json')
            expires = min(expires, now() + cache_lifetime(cc, c['interval_seconds'] * 2))
            if not isinstance(data, dict) or not isinstance(data.get('metas'), list):
                raise SyncError('invalid catalog response')
            items = data['metas']
            if not items:
                break
            clean = [metadata(item, kind, c['image_hosts']) for item in items]
            ids = tuple(item['id'] for item in clean)
            if ids in seen_pages:
                raise SyncError('catalog pagination repeated')
            seen_pages.add(ids)
            for item in clean:
                results[kind][item['id']] = item
                if len(results[kind]) == CAPS[kind]:
                    bounded[plural] = True
                    break
            if bounded[plural]:
                break
            if not has_skip:
                break
            offset += len(items)
            if skip_options and offset not in skip_options:
                break
        else:
            raise SyncError('catalog page budget exhausted')
        complete['movies' if kind == 'movie' else 'series'] = True
    if now() >= expires:
        raise SyncError('snapshot expired during traversal')
    # Refuse to expose any credential-like manifest path component copied into metadata.
    secret_parts = [p for p in urlsplit(c['manifest_url']).path.split('/') if len(p) >= 16 and p != 'manifest.json']
    if any(secret in json.dumps(results, ensure_ascii=False) for secret in secret_parts):
        raise SyncError('metadata contains credential-like upstream path component')
    payload = {'sourceKey': c['key'], 'movies': list(results['movie'].values()),
               'series': list(results['series'].values()), 'complete': complete, 'bounded': bounded}
    payload['catalogIds'] = {'movies' if kind == 'movie' else 'series': id for kind, id, _, _, _ in catalogs}
    # Stable version for unchanged metadata regardless of refresh time.
    payload['version'] = hashlib.sha256(json.dumps(payload, sort_keys=True,
                      ensure_ascii=False, separators=(',', ':')).encode()).hexdigest()
    payload['updatedAt'] = dt.datetime.fromtimestamp(now(), dt.timezone.utc).isoformat()
    raw = json.dumps(payload, ensure_ascii=False, separators=(',', ':')).encode()
    if len(raw) > MAX_SNAPSHOT:
        raise SyncError('snapshot too large')
    return payload['version'], gzip.compress(raw, mtime=0), expires


def sync(c, get=None, now=time.time):
    with db_open(c['database']) as db:
        row = db.execute('SELECT next_attempt,failures FROM schedule WHERE source=?', (c['key'],)).fetchone()
        if row and row[0] > now():
            return False
    try:
        version, body, expires = snapshot(c, get or Upstream(c).get, now)
    except (SyncError, ValueError, TypeError, KeyError) as e:
        if not isinstance(e, SyncError):
            e = SyncError('invalid upstream schema')
        failures = (row[1] if row else 0) + 1
        wait = max(e.retry, min(86400, 3600 * 2 ** min(failures - 1, 5)))
        with db_open(c['database']) as db:
            db.execute('INSERT OR REPLACE INTO schedule VALUES (?,?,?)',
                       (c['key'], now() + wait, failures))
            if str(e) in ('upstream HTTP 401', 'upstream HTTP 403', 'upstream disallows reusable cache',
                           'upstream cache lifetime zero'):
                db.execute('UPDATE snapshot SET expires=0 WHERE source=?', (c['key'],))
        print('Sync deferred: ' + str(e), flush=True)
        return False
    with db_open(c['database']) as db:
        db.execute('INSERT OR REPLACE INTO snapshot VALUES (?,?,?,?)',
                   (c['key'], version, body, expires))
        db.execute('INSERT OR REPLACE INTO schedule VALUES (?,?,0)',
                   (c['key'], now() + c['interval_seconds']))
    print('Snapshot updated', flush=True)
    return True


def read_snapshot(db, source, conditional, now=None):
    # Read a tiny index row first. SQLite snapshot transaction keeps version and body consistent.
    db.execute('BEGIN')
    row = db.execute('SELECT version,expires FROM snapshot WHERE source=?', (source,)).fetchone()
    if not row or (now if now is not None else time.time()) >= row[1]:
        return None
    etag = '"' + row[0] + '"'
    if conditional == etag:
        return etag, None
    blob = db.execute('SELECT body FROM snapshot WHERE source=? AND version=?', (source, row[0])).fetchone()
    return (etag, blob[0]) if blob else None


class BoundedHTTPServer(ThreadingHTTPServer):
    daemon_threads = True
    slots = threading.BoundedSemaphore(4)

    def get_request(self):
        request, addr = super().get_request()
        request.settimeout(15)
        return request, addr

    def process_request(self, request, client_address):
        if not self.slots.acquire(blocking=False):
            self.shutdown_request(request)
            return
        try:
            super().process_request(request, client_address)
        except BaseException:
            self.slots.release()
            raise

    def process_request_thread(self, request, client_address):
        try:
            super().process_request_thread(request, client_address)
        finally:
            self.slots.release()


def handler(c):
    class Handler(BaseHTTPRequestHandler):
        def log_message(self, *_):
            pass  # No request paths or authorization material in logs.

        def do_GET(self):
            auth = self.headers.get('Authorization', '')
            if not hmac.compare_digest(auth.encode(), ('Bearer ' + c['token']).encode()):
                self.send_error(401)
                return
            if self.path != '/v1/catalog/' + c['key'] + '/snapshot':
                self.send_error(404)
                return
            with db_open(c['database']) as db:
                result = read_snapshot(db, c['key'], self.headers.get('If-None-Match'))
            if not result:
                self.send_error(503, 'No fresh authorized snapshot')
                return
            etag, blob = result
            unchanged = blob is None
            self.send_response(304 if unchanged else 200)
            self.send_header('ETag', etag)
            self.send_header('Cache-Control', 'private, max-age=0, must-revalidate')
            self.send_header('Vary', 'Authorization, Accept-Encoding')
            if unchanged:
                self.end_headers()
                return
            compress = any(p.strip().lower() in ('gzip', 'gzip;q=1.0', 'gzip;q=1')
                           for p in self.headers.get('Accept-Encoding', '').split(','))
            raw = blob if compress else gzip.decompress(blob)
            if compress:
                self.send_header('Content-Encoding', 'gzip')
            self.send_header('Content-Type', 'application/json; charset=utf-8')
            self.send_header('Content-Length', str(len(raw)))
            self.end_headers()
            self.wfile.write(raw)
    return Handler


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument('action', choices=['sync', 'serve', 'check'])
    parser.add_argument('--config', required=True)
    parser.add_argument('--port', type=int, default=18761)
    args = parser.parse_args()
    try:
        c = config(args.config)
        os.umask(0o077)
        if args.action == 'check':
            print('Configuration valid; sourceKey: ' + c['key'])
        elif args.action == 'sync':
            # systemd single oneshot instance; explicit flock guards manual concurrent sync.
            import fcntl
            with open(c['database'] + '.lock', 'a') as lock:
                try:
                    fcntl.flock(lock, fcntl.LOCK_EX | fcntl.LOCK_NB)
                except BlockingIOError:
                    return
                sync(c)
        else:
            with BoundedHTTPServer(('127.0.0.1', args.port), handler(c)) as server:
                server.serve_forever()
    except (ValueError, OSError, sqlite3.Error):
        raise SystemExit('Configuration or local service error; inspect permissions') from None


if __name__ == '__main__':
    main()
