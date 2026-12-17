// Private, read-only gateway. READ_TOKEN is a Worker secret.
const allowedObject = /^\/objects\/[a-f0-9]{64}\.(?:nzb|manifest\.json)$/;
const noCache = { "cache-control": "private, no-store", "x-content-type-options": "nosniff" };

async function authorized(request, token) {
  if (typeof token !== "string" || token.length < 32) return false;
  const header = request.headers.get("authorization") || "";
  if (!header.startsWith("Bearer ") || header.length > 263) return false;
  const enc = new TextEncoder();
  const a = new Uint8Array(await crypto.subtle.digest("SHA-256", enc.encode(header.slice(7))));
  const b = new Uint8Array(await crypto.subtle.digest("SHA-256", enc.encode(token)));
  let diff = 0;
  for (let i = 0; i < a.length; i++) diff |= a[i] ^ b[i];
  return diff === 0;
}

export default {
  async fetch(request, env) {
    if (!(await authorized(request, env.READ_TOKEN))) {
      return new Response("Unauthorized", {status: 401, headers: noCache});
    }
    if (request.method !== "GET") return new Response("Method not allowed", {status: 405, headers: noCache});
    const url = new URL(request.url);
    const catalog = url.pathname === "/catalog.json";
    if (url.search || (!catalog && !allowedObject.test(url.pathname))) {
      return new Response("Not found", {status: 404, headers: noCache});
    }
    try {
      const match = request.headers.get("if-none-match");
      const object = await env.LIBRARY.get(url.pathname.slice(1),
        match ? {onlyIf: new Headers({"if-none-match": match})} : {});
      if (!object) return new Response("Not found", {status: 404, headers: noCache});
      const headers = new Headers(noCache);
      headers.set("etag", object.httpEtag);
      if (!("body" in object)) return new Response(null, {status: 304, headers});
      const max = catalog ? 16 * 1024 * 1024 : 32 * 1024 * 1024;
      if (object.size > max) {
        await object.body.cancel();
        return new Response("Object too large", {status: 413, headers: noCache});
      }
      headers.set("content-type", url.pathname.endsWith(".json") ? "application/json" : "application/xml");
      headers.set("content-length", String(object.size));
      return new Response(object.body, {headers});
    } catch (_) {
      return new Response("Storage unavailable", {status: 503, headers: noCache});
    }
  }
};
