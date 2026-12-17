import test from 'node:test';
import assert from 'node:assert/strict';
import worker from './worker.mjs';
import {webcrypto} from 'node:crypto';
if (!globalThis.crypto) globalThis.crypto = webcrypto;
const token = 'abcdefghijklmnopqrstuvwxyz0123456789';
const req = (path, method = 'GET', auth = token, extra = {}) => new Request('https://example.com' + path,
  {method, headers: {authorization: 'Bearer ' + auth, ...extra}});
test('rejects unauthorized requests and arbitrary paths before accessing R2', async () => {
  let calls = 0;
  const env = {READ_TOKEN: token, LIBRARY: {get: async () => {calls++; return null;}}};
  assert.equal((await worker.fetch(req('/catalog.json', 'GET', 'bad'), env)).status, 401);
  assert.equal((await worker.fetch(req('/catalog.json', 'PUT'), env)).status, 405);
  assert.equal((await worker.fetch(req('/secret.txt'), env)).status, 404);
  assert.equal((await worker.fetch(req('/catalog.json?token=x'), env)).status, 404);
  assert.equal(calls, 0);
});
test('serves private catalog with ETag and handles conditional GET', async () => {
  const body = '{"version":1,"entries":[]}';
  const env = {READ_TOKEN: token, LIBRARY: {get: async (key, options) => {
    assert.equal(key, 'catalog.json');
    if (options.onlyIf) {
      assert.equal(options.onlyIf.get('if-none-match'), '"abc"');
      return {httpEtag: '"abc"', size: body.length};
    }
    return {httpEtag: '"abc"', size: body.length, body: new Response(body).body};
  }}};
  const first = await worker.fetch(req('/catalog.json'), env);
  assert.equal(first.status, 200);
  assert.equal(first.headers.get('etag'), '"abc"');
  assert.equal(first.headers.get('cache-control'), 'private, no-store');
  assert.equal(await first.text(), body);
  assert.equal((await worker.fetch(req('/catalog.json','GET',token,{'if-none-match':'"abc"'}),env)).status, 304);
});
