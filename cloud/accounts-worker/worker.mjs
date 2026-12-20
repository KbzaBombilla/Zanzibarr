import {scrypt, timingSafeEqual, randomInt} from 'node:crypto';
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
  return sql(db,`SELECT s.id,s.account_id,a.email,a.is_owner,s.password_login FROM sessions s JOIN accounts a ON a.id=s.account_id
    WHERE s.token_hash=? AND s.revoked_at IS NULL AND s.expires_at>? AND a.disabled_at IS NULL AND a.pending_at IS NULL`,
    await hash(raw),now).first();
}
async function invite(db, accountId, now) {
  const code=token();
  const result=await sql(db,`INSERT INTO invitations(token_hash,account_id,expires_at)
    SELECT ?,id,? FROM accounts WHERE id=? AND disabled_at IS NULL AND pending_at IS NULL`,
    await hash(code),now+DAY,accountId).run();
  return changes(result)===1 ? {code,expiresAt:now+DAY} : null;
}
async function admin(request,db,parts,now) {
  if(parts.length===3 && parts[2]==='accounts') {
    if(request.method==='GET') {
      const result=await sql(db,'SELECT id,email,created_at,disabled_at,pending_at,is_owner FROM accounts ORDER BY created_at DESC LIMIT 500').all();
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
    if(parts[4]==='owner') {
      // Only the root admin token may bootstrap one owner, never an app session.
      // The selected account must already have a password; approve it atomically.
      const result=await sql(db,`UPDATE accounts SET is_owner=1,pending_at=NULL
        WHERE id=? AND disabled_at IS NULL AND password_hash IS NOT NULL AND is_owner=0
        AND NOT EXISTS(SELECT 1 FROM accounts WHERE is_owner=1)`,id).run();
      return changes(result)===1 ? response(200,{owner:true}):fail(409,'owner_already_set_or_invalid_account');
    }
    if(parts[4]==='invites') {
      const result=await invite(db,id,now);
      return result ? response(201,result):fail(404,'not_found');
    }
    if(parts[4]==='approve') {
      const result=await sql(db,'UPDATE accounts SET pending_at=NULL WHERE id=? AND disabled_at IS NULL AND pending_at IS NOT NULL',id).run();
      return changes(result)===1 ? response(200,{approved:true}):fail(404,'not_found');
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
async function ownerAccounts(request,db,parts,auth,now) {
  // Password-authenticated sessions only. Invitation and paired-TV tokens are
  // intentionally not administrative, even if they belong to the owner.
  if(auth.is_owner!==1 || auth.password_login!==1) return fail(403,'forbidden');
  if(!await rate(db,'owner:'+auth.account_id,100,now)) return fail(429,'rate_limited');
  if(parts.length===3 && parts[2]==='accounts' && request.method==='GET') {
    const rows=await sql(db,`SELECT id,email,created_at,disabled_at,pending_at,is_owner
      FROM accounts ORDER BY (pending_at IS NOT NULL AND disabled_at IS NULL) DESC,created_at DESC LIMIT 500`).all();
    return response(200,{accounts:rows.results});
  }
  if(parts.length!==5 || parts[2]!=='accounts' || !ID.test(parts[3]) || request.method!=='POST') return fail(404,'not_found');
  const id=parts[3];
  if(id===auth.account_id) return fail(403,'forbidden');
  if(parts[4]==='approve') {
    const result=await sql(db,'UPDATE accounts SET pending_at=NULL WHERE id=? AND is_owner=0 AND disabled_at IS NULL AND pending_at IS NOT NULL',id).run();
    return changes(result)===1 ? response(200,{approved:true}):fail(404,'not_found');
  }
  if(parts[4]==='disable') {
    const result=await db.batch([
      sql(db,'UPDATE accounts SET disabled_at=? WHERE id=? AND is_owner=0 AND disabled_at IS NULL',now,id),
      sql(db,'UPDATE sessions SET revoked_at=? WHERE account_id=? AND revoked_at IS NULL AND EXISTS(SELECT 1 FROM accounts WHERE id=? AND is_owner=0 AND disabled_at IS NOT NULL)',now,id,id),
    ]);
    return changes(result[0])===1 ? response(200,{disabled:true}):fail(404,'not_found');
  }
  return fail(404,'not_found');
}

async function activate(request,db,now) {
  const data=await parsed(request);
  if(!data || typeof data.code!=='string' || !TOKEN.test(data.code) || !validName(data.device)) return fail(400,'invalid_invitation');
  const raw=token(), digest=await hash(raw), invitation=await hash(data.code), id=crypto.randomUUID();
  const result=await db.batch([
    sql(db,`UPDATE invitations SET consumed_session_hash=? WHERE token_hash=? AND consumed_session_hash IS NULL
      AND expires_at>? AND EXISTS (SELECT 1 FROM accounts WHERE id=invitations.account_id AND disabled_at IS NULL AND pending_at IS NULL)`,digest,invitation,now),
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
// Slow salted password derivation, no plaintext storage. Deploy on a Worker
// with sufficient CPU budget; do not lower the cost to fit a free plan.
const passwordOk = v => typeof v==='string' && v.length>=15 && v.length<=128 && !/[\x00-\x1f\x7f]/.test(v);
const derive = (password,salt) => new Promise((resolve,reject) =>
  scrypt(password,Buffer.from(salt,'hex'),32,{N:32768,r:8,p:3,maxmem:64*1024*1024},
    (error,result)=>error?reject(error):resolve(result.toString('hex'))));
const equalDigest = (a,b) => TOKEN.test(a||'') && TOKEN.test(b||'') && timingSafeEqual(Buffer.from(a,'hex'),Buffer.from(b,'hex'));
async function rate(db,key,limit,now,window=600000) {
  const bucket=await hash(key), start=Math.floor(now/window)*window;
  const result=await sql(db,`INSERT INTO auth_limits(bucket,window_start,attempts) VALUES(?,?,1)
    ON CONFLICT(bucket) DO UPDATE SET window_start=excluded.window_start,
      attempts=CASE WHEN auth_limits.window_start=excluded.window_start THEN auth_limits.attempts+1 ELSE 1 END
    WHERE auth_limits.window_start<>excluded.window_start OR auth_limits.attempts<?`,bucket,start,limit).run();
  return changes(result)===1;
}
const ip = request => request.headers.get('CF-Connecting-IP') || 'unknown';
async function createSession(db,accountId,device,now) {
  const raw=token(), id=crypto.randomUUID();
  const result=await sql(db,`INSERT INTO sessions(id,token_hash,account_id,device,created_at,expires_at,password_login)
    SELECT ?,?,id,?,?,?,1 FROM accounts WHERE id=? AND disabled_at IS NULL AND pending_at IS NULL`,
    id,await hash(raw),device.trim(),now,now+90*DAY,accountId).run();
  return changes(result)===1 ? response(201,{token:raw,sessionId:id,expiresAt:now+90*DAY}):fail(401,'invalid_credentials');
}
async function register(request,db,env,now) {
  if(env.ACCOUNTS_OPEN_REGISTRATION!=='true') return fail(403,'registration_closed');
  if(!await rate(db,'register:'+ip(request),5,now,DAY) || !await rate(db,'register:global',100,now,DAY)) return fail(429,'rate_limited');
  const data=await parsed(request);
  if(!data || !validEmail(data.email) || !validName(data.profileName) || !passwordOk(data.password)) return fail(400,'invalid_account');
  const email=data.email.trim().toLowerCase(), id=crypto.randomUUID(), profile=crypto.randomUUID(), salt=token(), digest=await derive(data.password,salt);
  // Identical response for an already registered address. Admin approval
  // is required and the email is not considered verified by registration.
  await db.batch([
    sql(db,'INSERT INTO accounts(id,email,created_at,password_salt,password_hash,pending_at) VALUES(?,?,?,?,?,?) ON CONFLICT(email) DO NOTHING',id,email,now,salt,digest,now),
    sql(db,'INSERT INTO profiles(id,account_id,name,created_at) SELECT ?,id,?,? FROM accounts WHERE id=?',profile,data.profileName.trim(),now,id)
  ]);
  return response(202,{pending:true});
}
async function login(request,db,now) {
  const data=await parsed(request);
  if(!data || !validEmail(data.email) || !passwordOk(data.password) || !validName(data.device)) return fail(400,'invalid_credentials');
  const email=data.email.trim().toLowerCase();
  if(!await rate(db,'login:ip:'+ip(request),25,now) || !await rate(db,'login:email:'+email,8,now)) return fail(429,'rate_limited');
  const account=await sql(db,'SELECT id,password_salt,password_hash,pending_at,disabled_at FROM accounts WHERE email=?',email).first();
  const digest=await derive(data.password,account?.password_salt || '0'.repeat(64));
  if(!account || !equalDigest(digest,account.password_hash) || account.disabled_at!==null) return fail(401,'invalid_credentials');
  if(account.pending_at!==null) return fail(403,'pending_approval');
  return createSession(db,account.id,data.device,now);
}
async function setPassword(request,db,auth,now) {
  if(!await rate(db,'password:'+auth.account_id,3,now,DAY)) return fail(429,'rate_limited');
  const data=await parsed(request);
  if(!data || !passwordOk(data.password)) return fail(400,'invalid_password');
  const salt=token(), digest=await derive(data.password,salt);
  // An existing invitation-authenticated account can add a password once.
  // Never replace an already configured password via a mere device session.
  const result=await sql(db,'UPDATE accounts SET password_salt=?,password_hash=? WHERE id=? AND password_hash IS NULL AND disabled_at IS NULL AND pending_at IS NULL',salt,digest,auth.account_id).run();
  return changes(result)===1?response(200,{configured:true}):fail(409,'password_exists');
}
const pairDigest=(env,code)=>hash(env.ACCOUNTS_ADMIN_TOKEN+':pair:'+code);
async function startPair(request,db,env,now) {
  if(!TOKEN.test(env.ACCOUNTS_ADMIN_TOKEN||'')) return fail(503,'unavailable');
  if(!await rate(db,'pair:ip:'+ip(request),15,now) || !await rate(db,'pair:global',300,now)) return fail(429,'rate_limited');
  const data=await parsed(request);
  if(!data || !validName(data.device)) return fail(400,'invalid_device');
  await sql(db,'DELETE FROM device_pairs WHERE expires_at<=?',now).run();
  await sql(db,'DELETE FROM auth_limits WHERE window_start<?',now-2*DAY).run();
  for(let i=0;i<5;i++){
    const raw=token(), code=String(randomInt(100000,1000000));
    const result=await sql(db,'INSERT INTO device_pairs(device_hash,code_hash,device,expires_at) VALUES(?,?,?,?) ON CONFLICT DO NOTHING',await hash(raw),await pairDigest(env,code),data.device.trim(),now+5*60000).run();
    if(changes(result)===1) return response(201,{deviceToken:raw,code,expiresAt:now+5*60000,interval:5});
  }
  return fail(503,'unavailable');
}
async function approvePair(request,db,env,auth,now) {
  if(!TOKEN.test(env.ACCOUNTS_ADMIN_TOKEN||'')) return fail(503,'unavailable');
  if(!await rate(db,'pair:approval:'+auth.account_id,8,now) || !await rate(db,'pair:approval:ip:'+ip(request),20,now)) return fail(429,'rate_limited');
  const data=await parsed(request);
  if(!data || typeof data.code!=='string' || !/^\d{6}$/.test(data.code)) return fail(400,'invalid_code');
  const result=await sql(db,'UPDATE device_pairs SET account_id=? WHERE code_hash=? AND account_id IS NULL AND consumed_session_hash IS NULL AND expires_at>?',auth.account_id,await pairDigest(env,data.code),now).run();
  return changes(result)===1?response(200,{approved:true}):fail(404,'invalid_code');
}
async function pollPair(request,db,now) {
  const data=await parsed(request);
  if(!data || !TOKEN.test(data.deviceToken||'')) return fail(400,'invalid_device');
  const digest=await hash(data.deviceToken);
  const updated=await sql(db,'UPDATE device_pairs SET last_poll=? WHERE device_hash=? AND expires_at>? AND consumed_session_hash IS NULL AND last_poll<=?',now,digest,now,now-4500).run();
  if(changes(updated)!==1) return fail(429,'expired_or_slow_down');
  const pair=await sql(db,'SELECT account_id,device FROM device_pairs WHERE device_hash=? AND expires_at>? AND consumed_session_hash IS NULL',digest,now).first();
  if(!pair) return fail(401,'expired');
  if(!pair.account_id) return response(202,{pending:true});
  const raw=token(), sessionHash=await hash(raw), id=crypto.randomUUID();
  const result=await db.batch([
    sql(db,`UPDATE device_pairs SET consumed_session_hash=? WHERE device_hash=? AND consumed_session_hash IS NULL AND expires_at>?
      AND EXISTS(SELECT 1 FROM accounts WHERE id=device_pairs.account_id AND disabled_at IS NULL AND pending_at IS NULL)`,sessionHash,digest,now),
    sql(db,`INSERT INTO sessions(id,token_hash,account_id,device,created_at,expires_at)
      SELECT ?,?,account_id,device,?,? FROM device_pairs WHERE device_hash=? AND consumed_session_hash=?`,id,sessionHash,now,now+90*DAY,digest,sessionHash)
  ]);
  return changes(result[0])===1&&changes(result[1])===1?response(201,{token:raw,sessionId:id,expiresAt:now+90*DAY}):fail(401,'expired');
}

const PORTABLE_PATH=/^marea_cloud\/[a-f0-9]{64}\/files\/[a-f0-9]{64}\.nzb$/;
const FAVORITE_ID=/^favorite:(?:tmdb:\d+|series:(?:tmdb:\d+|title:[^\x00-\x1f]{1,250})|movie:marea_cloud\/[a-f0-9]{64}\/files\/[a-f0-9]{64}\.nzb)$/;
async function portableSync(request,db,parts,auth,now) {
  const profile=await sql(db,'SELECT id FROM profiles WHERE id=? AND account_id=?',parts[2],auth.account_id).first();
  if(!profile) return fail(404,'not_found');
  const kind=parts[4], key=parts[5]||'';
  if(!['progress','watched','favorite'].includes(kind)) return fail(400,'invalid_kind');
  if(request.method==='GET' && (parts.length===5 || parts.length===6 && TOKEN.test(key))) {
    const rows=await sql(db,`SELECT item_key,value_json,version,updated_at FROM portable_state
      WHERE profile_id=? AND kind=? AND item_key>? ORDER BY item_key LIMIT 201`,profile.id,kind,key).all();
    const page=rows.results.slice(0,200);
    return response(200,{items:page.map(({value_json,...row})=>({...row,value:JSON.parse(value_json)})),next:rows.results.length>200?page.at(-1).item_key:null});
  }
  if(request.method!=='PUT' || parts.length!==6 || !TOKEN.test(key)) return fail(404,'not_found');
  const data=await parsed(request), v=data?.value;
  if(!data || !Number.isSafeInteger(data.expectedVersion) || data.expectedVersion<0 || !v || typeof v!=='object' ||
      typeof v.id!=='string' || (v.entryKey!==null && (typeof v.entryKey!=='string'||v.entryKey.length>512)) ||
      Object.keys(v).sort().join(',')!=='data,entryKey,id' ||
      (kind==='favorite'? !FAVORITE_ID.test(v.id)||v.entryKey!==null : !PORTABLE_PATH.test(v.id)) ||
      await hash(JSON.stringify([v.id,v.entryKey]))!==key) return fail(400,'invalid_state');
  const d=v.data;
  if(d!==null) {
    if(kind==='favorite') {if(d!==true) return fail(400,'invalid_state');}
    else if(!d || typeof d!=='object'||typeof d.title!=='string'||d.title.length>512||
      !Number.isSafeInteger(d.updatedAtMs)||d.updatedAtMs<0||d.updatedAtMs>now+DAY) return fail(400,'invalid_state');
    else if(kind==='progress' && (Object.keys(d).sort().join(',')!=='durationSeconds,positionSeconds,title,updatedAtMs' ||
      !Number.isFinite(d.positionSeconds)||!Number.isFinite(d.durationSeconds)||d.positionSeconds<0||
      d.durationSeconds<d.positionSeconds||d.durationSeconds>86400)) return fail(400,'invalid_state');
    else if(kind==='watched' && Object.keys(d).sort().join(',')!=='title,updatedAtMs') return fail(400,'invalid_state');
  }
  let result;
  if(data.expectedVersion===0) {
    result=await sql(db,`INSERT INTO portable_state(profile_id,kind,item_key,value_json,version,updated_at)
      SELECT ?,?,?,?,1,? WHERE (SELECT COUNT(*) FROM portable_state WHERE profile_id=? AND kind=?)<5000
      ON CONFLICT(profile_id,kind,item_key) DO NOTHING`,profile.id,kind,key,JSON.stringify(v),now,profile.id,kind).run();
  } else {
    result=await sql(db,`UPDATE portable_state SET value_json=?,version=version+1,updated_at=?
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
      if(request.method==='POST') {
        if(url.pathname==='/v1/register') return await register(request,db,env,now);
        if(url.pathname==='/v1/login') return await login(request,db,now);
        if(url.pathname==='/v1/pair/start') return await startPair(request,db,env,now);
        if(url.pathname==='/v1/pair/poll') return await pollPair(request,db,now);
      }
      const auth=await session(request,db,now);
      if(!auth) return fail(401,'unauthorized');
      if(parts[1]==='owner') return await ownerAccounts(request,db,parts,auth,now);
      if(url.pathname==='/v1/pair/approve' && request.method==='POST') return await approvePair(request,db,env,auth,now);
      if(url.pathname==='/v1/password' && request.method==='POST') return await setPassword(request,db,auth,now);
      if(url.pathname==='/v1/me' && request.method==='GET') {
        const profiles=await sql(db,'SELECT id,name FROM profiles WHERE account_id=? ORDER BY created_at',auth.account_id).all();
        return response(200,{accountId:auth.account_id,email:auth.email,sessionId:auth.id,canManageAccounts:auth.is_owner===1&&auth.password_login===1,profiles:profiles.results});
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
      if(parts[1]==='profiles' && ID.test(parts[2]||'') && parts[3]==='sync') return await portableSync(request,db,parts,auth,now);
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
