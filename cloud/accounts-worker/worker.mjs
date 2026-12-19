// Private account service. Deliberately has no R2 binding or catalog access.
const NO_CACHE = {'cache-control':'no-store','content-type':'application/json; charset=utf-8','x-content-type-options':'nosniff'};
const TOKEN = /^[a-f0-9]{64}$/;
const ID = /^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/;
const DAY = 86400_000;
const LIMIT = 8192;
const response = (status, data) => new Response(JSON.stringify(data), {status, headers:NO_CACHE});
const fail = (status, error) => response(status,{error});
const token = () => Array.from(crypto.getRandomValues(new Uint8Array(32)), (x)=>x.toString(16).padStart(2,'0')).join('');
const hash = async (value) => Array.from(new Uint8Array(await crypto.subtle.digest('SHA-256',new TextEncoder().encode(value))), (x)=>x.toString(16).padStart(2,'0')).join('');
const bearer = (request) => {
  const header = request.headers.get('authorization') || '';
  const value = header.startsWith('Bearer ') ? header.slice(7) : '';
  return TOKEN.test(value) ? value : null;
};
const sql = (db, query, ...args) => db.prepare(query).bind(...args);
const changes = (result) => result.meta.changes;
const validName = (value) => typeof value === 'string' && value.trim().length > 0 && value.trim().length <= 64 && !/[\x00-\x1f\x7f]/.test(value);
const validEmail = (value) => typeof value === 'string' && value.length <= 254 && /^[^\s@]+@[^\s@]+\.[^\s@]+$/.test(value);
async function body(request) {
  if (!(request.headers.get('content-type') || '').toLowerCase().startsWith('application/json')) throw new Error('body');
  if (Number(request.headers.get('content-length')) > LIMIT || !request.body) throw new Error('body');
  const reader = request.body.getReader();
  const decoder = new TextDecoder('utf-8', {fatal:true});
  let text = '', size = 0;
  try {
    while (true) {
      const {value,done} = await reader.read();
      if (done) break;
      size += value.byteLength;
      if (size > LIMIT) { await reader.cancel(); throw new Error('body'); }
      text += decoder.decode(value,{stream:true});
    }
    text += decoder.decode();
  } finally { reader.releaseLock(); }
  const value = JSON.parse(text);
  if (!value || Array.isArray(value) || typeof value !== 'object') throw new Error('body');
  return value;
}
async function parsed(request) {
  try { return await body(request); } catch { return null; }
}
async function adminAuthorized(request, secret) {
  const given = bearer(request);
  if (!given || typeof secret !== 'string' || !TOKEN.test(secret)) return false;
  const [a,b] = await Promise.all([hash(given),hash(secret)]);
  let diff=0;
  for(let i=0;i<a.length;i++) diff |= a.charCodeAt(i)^b.charCodeAt(i);
  return diff===0;
}
async function session(request,db,now) {
  const raw = bearer(request);
  if(!raw) return null;
  return sql(db,`SELECT s.id,s.account_id,a.email FROM sessions s JOIN accounts a ON a.id=s.account_id
    WHERE s.token_hash=? AND s.revoked_at IS NULL AND s.expires_at>? AND a.disabled_at IS NULL`,
    await hash(raw),now).first();
}
async function invite(db, accountId, now) {
  const code=token();
  const result=await sql(db,`INSERT INTO invitations(token_hash,account_id,expires_at)
    SELECT ?,id,? FROM accounts WHERE id=? AND disabled_at IS NULL`,
    await hash(code),now+DAY,accountId).run();
  return changes(result)===1 ? {code,expiresAt:now+DAY} : null;
}
async function admin(request,db,parts,now) {
  if(parts.length===3 && parts[2]==='accounts') {
    if(request.method==='GET') {
      const result=await sql(db,'SELECT id,email,created_at,disabled_at FROM accounts ORDER BY created_at DESC LIMIT 500').all();
      return response(200,{accounts:result.results});
    }
    if(request.method==='POST') {
      const data=await parsed(request);
      if(!data || !validEmail(data.email) || !validName(data.profileName)) return fail(400,'invalid_account');
      const email=data.email.trim().toLowerCase(), accountId=crypto.randomUUID(), profileId=crypto.randomUUID(), code=token();
      // Conflict-safe create: related inserts only occur if this ID exists.
      const result=await db.batch([
        sql(db,'INSERT INTO accounts(id,email,created_at) VALUES(?,?,?) ON CONFLICT(email) DO NOTHING',accountId,email,now),
        sql(db,'INSERT INTO profiles(id,account_id,name,created_at) SELECT ?,id,?,? FROM accounts WHERE id=?',profileId,data.profileName.trim(),now,accountId),
        sql(db,'INSERT INTO invitations(token_hash,account_id,expires_at) SELECT ?,id,? FROM accounts WHERE id=?',await hash(code),now+DAY,accountId),
      ]);
      if(changes(result[0])!==1) return fail(409,'account_exists');
      return response(201,{accountId,profileId,code,expiresAt:now+DAY});
    }
  }
  if(parts.length===5 && parts[2]==='accounts' && ID.test(parts[3]) && request.method==='POST') {
    const id=parts[3];
    if(parts[4]==='invites') {
      const result=await invite(db,id,now);
      return result ? response(201,result):fail(404,'not_found');
    }
    if(parts[4]==='disable') {
      const result=await db.batch([
        sql(db,'UPDATE accounts SET disabled_at=? WHERE id=? AND disabled_at IS NULL',now,id),
        sql(db,'UPDATE sessions SET revoked_at=? WHERE account_id=? AND revoked_at IS NULL',now,id),
      ]);
      return changes(result[0])===1 ? response(200,{disabled:true}):fail(404,'not_found');
    }
  }
  return fail(404,'not_found');
}
async function activate(request,db,now) {
  const data=await parsed(request);
  if(!data || typeof data.code!=='string' || !TOKEN.test(data.code) || !validName(data.device)) return fail(400,'invalid_invitation');
  const raw=token(), digest=await hash(raw), invitation=await hash(data.code), id=crypto.randomUUID();
  const result=await db.batch([
    sql(db,`UPDATE invitations SET consumed_session_hash=? WHERE token_hash=? AND consumed_session_hash IS NULL
      AND expires_at>? AND EXISTS (SELECT 1 FROM accounts WHERE id=invitations.account_id AND disabled_at IS NULL)`,digest,invitation,now),
    sql(db,`INSERT INTO sessions(id,token_hash,account_id,device,created_at,expires_at)
      SELECT ?,?,account_id,?,?,? FROM invitations WHERE token_hash=? AND consumed_session_hash=?`,
      id,digest,data.device.trim(),now,now+90*DAY,invitation,digest),
  ]);
  if(changes(result[0])!==1 || changes(result[1])!==1) return fail(401,'invalid_invitation');
  return response(201,{token:raw,sessionId:id,expiresAt:now+90*DAY});
}
async function profileState(request,db,parts,auth,now) {
  const profile=await sql(db,'SELECT id FROM profiles WHERE id=? AND account_id=?',parts[2],auth.account_id).first();
  if(!profile) return fail(404,'not_found');
  if(parts.length===4 && request.method==='GET') {
    const rows=await sql(db,'SELECT kind,item_key,value_json,version,updated_at FROM profile_state WHERE profile_id=? ORDER BY kind,item_key LIMIT 5001',profile.id).all();
    if(rows.results.length>5000) return fail(409,'state_limit');
    return response(200,{items:rows.results.map(({value_json,...row})=>({...row,value:JSON.parse(value_json)}))});
  }
  if(parts.length!==6 || request.method!=='PUT') return fail(404,'not_found');
  const [kind,key]=parts.slice(4);
  if(!['progress','watched','favorite'].includes(kind) || !TOKEN.test(key)) return fail(400,'invalid_state');
  const data=await parsed(request);
  if(!data || !Number.isSafeInteger(data.expectedVersion) || data.expectedVersion<0) return fail(400,'invalid_state');
  const v=data.value;
  const progress=v===null || (v && typeof v==='object' && !Array.isArray(v) &&
    Object.keys(v).sort().join(',')==='durationSeconds,positionSeconds' &&
    Number.isFinite(v.positionSeconds) && Number.isFinite(v.durationSeconds) &&
    v.positionSeconds>=0 && v.durationSeconds>=v.positionSeconds && v.durationSeconds<=86400);
  if(kind==='progress' ? !progress : typeof v!=='boolean') return fail(400,'invalid_state');
  // Atomic compare-and-swap per record. Null progress/false are tombstones.
  let result;
  if(data.expectedVersion===0) {
    result=await sql(db,`INSERT INTO profile_state(profile_id,kind,item_key,value_json,version,updated_at)
      SELECT ?,?,?,?,1,? WHERE (SELECT COUNT(*) FROM profile_state WHERE profile_id=?)<5000
      ON CONFLICT(profile_id,kind,item_key) DO NOTHING`,profile.id,kind,key,JSON.stringify(v),now,profile.id).run();
  } else {
    result=await sql(db,`UPDATE profile_state SET value_json=?,version=version+1,updated_at=?
      WHERE profile_id=? AND kind=? AND item_key=? AND version=?`,JSON.stringify(v),now,profile.id,kind,key,data.expectedVersion).run();
  }
  if(changes(result)!==1) return fail(409,'version_conflict');
  return response(200,{version:data.expectedVersion+1,updatedAt:now});
}
export default {
  async fetch(request,env) {
    try {
      const url=new URL(request.url);
      if(url.search || !url.pathname.startsWith('/v1/')) return fail(404,'not_found');
      const parts=url.pathname.slice(1).split('/');
      const now=Date.now(), db=env.ACCOUNTS;
      if(!db) return fail(503,'unavailable');
      if(parts[1]==='admin') {
        if(!await adminAuthorized(request,env.ACCOUNTS_ADMIN_TOKEN)) return fail(401,'unauthorized');
        return await admin(request,db,parts,now);
      }
      if(url.pathname==='/v1/activate' && request.method==='POST') return await activate(request,db,now);
      const auth=await session(request,db,now);
      if(!auth) return fail(401,'unauthorized');
      if(url.pathname==='/v1/me' && request.method==='GET') {
        const profiles=await sql(db,'SELECT id,name FROM profiles WHERE account_id=? ORDER BY created_at',auth.account_id).all();
        return response(200,{accountId:auth.account_id,email:auth.email,sessionId:auth.id,profiles:profiles.results});
      }
      if(url.pathname==='/v1/profiles' && request.method==='POST') {
        const data=await parsed(request);
        if(!data || !validName(data.name)) return fail(400,'invalid_profile');
        const id=crypto.randomUUID();
        const result=await sql(db,`INSERT INTO profiles(id,account_id,name,created_at)
          SELECT ?,?,?,? WHERE (SELECT COUNT(*) FROM profiles WHERE account_id=?)<8`,
          id,auth.account_id,data.name.trim(),now,auth.account_id).run();
        return changes(result)===1 ? response(201,{id,name:data.name.trim()}):fail(409,'profile_limit');
      }
      if(parts[1]==='profiles' && ID.test(parts[2]||'') && parts[3]==='state') return await profileState(request,db,parts,auth,now);
      if(url.pathname==='/v1/devices' && request.method==='GET') {
        const rows=await sql(db,`SELECT id,device,created_at,expires_at FROM sessions
          WHERE account_id=? AND revoked_at IS NULL AND expires_at>? ORDER BY created_at DESC LIMIT 100`,auth.account_id,now).all();
        return response(200,{devices:rows.results});
      }
      if(parts.length===3 && parts[1]==='devices' && ID.test(parts[2]) && request.method==='DELETE') {
        const result=await sql(db,'UPDATE sessions SET revoked_at=? WHERE id=? AND account_id=? AND revoked_at IS NULL',now,parts[2],auth.account_id).run();
        return changes(result)===1 ? response(200,{revoked:true}):fail(404,'not_found');
      }
      return fail(404,'not_found');
    } catch { return fail(503,'unavailable'); }
  },
};
