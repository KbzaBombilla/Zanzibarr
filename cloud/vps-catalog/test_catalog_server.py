import gzip
import json
import tempfile
import threading
import time
import unittest
from pathlib import Path
from urllib.request import urlopen, Request
from urllib.error import HTTPError

import catalog_server as s


class CatalogTests(unittest.TestCase):
    def setUp(self):
        self.temp = tempfile.TemporaryDirectory()
        self.c = dict(manifest_url='https://provider.example/install/manifest.json',
                      key=s.key_for('https://provider.example/install/manifest.json'),
                      image_hosts={'images.example'}, database=str(Path(self.temp.name) / 'db.sqlite'),
                      token='x' * 40, interval_seconds=3600, request_spacing_seconds=2)
        self.manifest = {'resources': ['catalog'], 'catalogs': [
            {'type': t, 'id': 'test', 'extra': [{'name': 'skip'}]} for t in s.CAPS]}

    def tearDown(self):
        self.temp.cleanup()

    def getter(self, count=3):
        def get(url):
            if url.endswith('manifest.json'):
                return self.manifest, 'max-age=7200'
            kind = 'movie' if '/movie/' in url else 'series'
            skip = int(url.split('skip=')[-1].split('.')[0]) if 'skip=' in url else 0
            limit = count if isinstance(count, int) else count[kind]
            items = [{'type': kind, 'id': kind + ':' + str(i), 'name': 'Synthetic title ' + str(i),
                      'poster': 'https://images.example/poster.jpg',
                      'streams': [{'url': 'https://secret.example/video'}],
                      'background': 'https://secret.example/token.jpg'}
                     for i in range(skip, min(skip+100, limit))]
            return {'metas': items}, 'max-age=7200'
        return get

    def test_snapshot_50k_and_conditional_http(self):
        self.assertTrue(s.sync(self.c, self.getter(s.CAPS)))
        http = s.BoundedHTTPServer(('127.0.0.1', 0), s.handler(self.c))
        thread = threading.Thread(target=http.serve_forever, daemon=True)
        thread.start()
        self.addCleanup(http.server_close)
        self.addCleanup(thread.join, 2)
        self.addCleanup(http.shutdown)
        url = 'http://127.0.0.1:' + str(http.server_port) + '/v1/catalog/' + self.c['key'] + '/snapshot'
        auth = {'Authorization': 'Bearer ' + self.c['token'], 'Accept-Encoding': 'gzip'}
        with urlopen(Request(url, headers=auth)) as response:
            version = response.headers['ETag']
            body = json.loads(gzip.decompress(response.read()))
            self.assertEqual(len(body['movies']), 35000)
            self.assertEqual(len(body['series']), 15000)
            self.assertEqual(body['complete'], {'movies': True, 'series': True})
            self.assertEqual(body['catalogIds'], {'movies': 'test', 'series': 'test'})
            self.assertEqual(version, '"' + body['version'] + '"')
            self.assertNotIn('streams', body['movies'][0])
            self.assertNotIn('background', body['movies'][0])
        with s.db_open(self.c['database']) as db:
            calls = []
            db.set_trace_callback(calls.append)
            self.assertEqual(s.read_snapshot(db, self.c['key'], version), (version, None))
            self.assertFalse(any('SELECT body' in q for q in calls))
        for headers, status in (({}, 401), ({**auth, 'If-None-Match': version}, 304)):
            with self.assertRaises(HTTPError) as err:
                urlopen(Request(url, headers=headers))
            self.assertEqual(err.exception.code, status)
            err.exception.close()

    def test_failure_retains_snapshot_and_defers_retry(self):
        self.assertTrue(s.sync(self.c, self.getter()))
        t = time.time() + 3700
        with s.db_open(self.c['database']) as db:
            prior = db.execute('SELECT * FROM snapshot').fetchall()
        def bad(url):
            if url.endswith('manifest.json'):
                return self.manifest, 'max-age=7200'
            raise s.SyncError('synthetic outage', 5000)
        self.assertFalse(s.sync(self.c, bad, lambda: t))
        with s.db_open(self.c['database']) as db:
            self.assertEqual(prior, db.execute('SELECT * FROM snapshot').fetchall())
            self.assertGreaterEqual(db.execute('SELECT next_attempt FROM schedule').fetchone()[0], t + 5000)
        self.assertFalse(s.sync(self.c, lambda _: self.fail('request during backoff'), lambda: t+1))

    def test_repeat_and_cache_restrictions(self):
        def repeat(url):
            if url.endswith('manifest.json'):
                return self.manifest, 'max-age=7200'
            return self.getter()(url.split('/skip=')[0] + ('.json' if 'skip=' in url else ''))
        with self.assertRaisesRegex(s.SyncError, 'repeated'):
            s.snapshot(self.c, repeat)
        for cc in ('no-store', 'private, no-cache', 'max-age=0'):
            with self.assertRaises(s.SyncError):
                s.cache_lifetime(cc, 7200)

    def test_non_declared_skip_and_required_filters(self):
        self.manifest['catalogs'] = [{'type': t, 'id': 'one'} for t in s.CAPS] + [
            {'type': 'movie', 'id': 'required', 'extra': [{'name': 'genre', 'isRequired': True}]}]
        version, body, expires = s.snapshot(self.c, self.getter())
        self.assertEqual(len(json.loads(gzip.decompress(body))['movies']), 3)

    def test_required_skip_and_declared_offsets(self):
        self.manifest['catalogs'] = [{'type': t, 'id': 'test', 'extra': [{'name': 'skip', 'isRequired': True, 'options': ['0', '100']}]} for t in s.CAPS]
        urls = []
        def get(url):
            urls.append(url)
            return self.getter(300)(url)
        _, body, _ = s.snapshot(self.c, get)
        self.assertEqual(len(json.loads(gzip.decompress(body))['movies']), 200)
        self.assertEqual(sum('skip=0' in u for u in urls), 2)
        self.assertEqual(sum('skip=100' in u for u in urls), 2)
        self.assertFalse(any('skip=200' in u for u in urls))

    def test_prefers_full_named_catalog(self):
        self.manifest['catalogs'].append({'type': 'movie', 'id': 'all-movies', 'name': 'Catálogo completo'})
        _, body, _ = s.snapshot(self.c, self.getter())
        self.assertEqual(json.loads(gzip.decompress(body))['catalogIds']['movies'], 'all-movies')

    def test_private_address_rejected_and_cap_fail_closed(self):
        from unittest.mock import patch
        with patch.object(s.socket, 'getaddrinfo', return_value=[
                (None,None,None,None,('127.0.0.1',443))]):
            with self.assertRaises(s.SyncError):
                s.connect_public('provider.example', 443)
        _, body, _ = s.snapshot(self.c, self.getter({'movie': 35001, 'series': 1}))
        result = json.loads(gzip.decompress(body))
        self.assertEqual(len(result['movies']), 35000)
        self.assertTrue(result['bounded']['movies'])


if __name__ == '__main__':
    unittest.main()
