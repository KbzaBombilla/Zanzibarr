import test from 'node:test';
import assert from 'node:assert/strict';
import {DatabaseSync} from 'node:sqlite';
import {readFileSync} from 'node:fs';
import worker from './worker.mjs';

function fixture(){
  const sqlite=new DatabaseSync(':memory:');
  sqlite.exec('PRAGMA foreign_keys=ON');
  sqlite.exec(readFileSync(new URL('./migrations/0001_accounts.sql',import.meta.url),'utf8'));
  sqlite.exec(readFileSync(new URL('./migrations/0002_registration_sync.sql',import.meta.url),'utf8'));
  sqlite.exec(readFileSync(new URL('./migrations/0003_owner.sql',import.meta.url),'utf8'));
  const wrap=(query,args=[])=>({
    bind:(...values)=>wrap(query,values),
    first:async()=>sqlite.prepare(query).get(...args)??null,
    all:async()=>({results:sqlite.prepare(query).all(...args)}),
    run:async()=>({meta:{changes:Number(sqlite.prepare(query).run(...args).changes)}}),
  });
  const db={prepare:wrap,batch:async stmts=>{
    sqlite.exec('BEGIN');
    try{const results=[];for(const stmt of stmts)results.push(await stmt.run());sqlite.exec('COMMIT');return results;}
    catch(e){sqlite.exec('ROLLBACK');throw e;}
  }};
  const admin='a'.repeat(64), env={ACCOUNTS:db,ACCOUNTS_ADMIN_TOKEN:admin,ACCOUNTS_OPEN_REGISTRATION:'true'};
  async function req(path,method='GET',data,auth){
    const headers={};
    if(auth)headers.authorization='Bearer '+auth;
    if(data!==undefined)headers['content-type']='application/json';
    const res=await worker.fetch(new Request('https://accounts.example'+path,{method,headers,body:data===undefined?undefined:JSON.stringify(data)}),env);
    return {status:res.status,data:await res.json(),cache:res.headers.get('cache-control')};
  }
  async function account(email){
    const result=await req('/v1/admin/accounts','POST',{email,profileName:'Principal'},admin);
    assert.equal(result.status,201);
    return result.data;
  }
  async function activate(code){
    return req('/v1/activate','POST',{code,device:'iPhone'});
  }
  return {req,admin,account,activate,sqlite};
}

test('one-time invitations, no raw secrets in D1, revocation and no public registration',async()=>{
  const f=fixture();
  assert.equal((await f.req('/v1/admin/accounts','POST',{email:'one@example.com',profileName:'One'})).status,401);
  const a=await f.account('one@example.com');
  assert.equal((await f.req('/v1/admin/accounts','POST',{email:'one@example.com',profileName:'One'},f.admin)).status,409);
  const result=await f.activate(a.code);
  assert.equal(result.status,201);
  assert.equal(result.cache,'no-store');
  assert.equal((await f.activate(a.code)).status,401);
  const {token,sessionId}=result.data;
  assert.notEqual(f.sqlite.prepare('SELECT token_hash FROM sessions').get().token_hash,token);
  assert.notEqual(f.sqlite.prepare('SELECT token_hash FROM invitations').get().token_hash,a.code);
  assert.equal((await f.req('/v1/me','GET',undefined,token)).data.profiles[0].id,a.profileId);
  assert.equal((await f.req('/v1/devices/'+sessionId,'DELETE',undefined,token)).status,200);
  assert.equal((await f.req('/v1/me','GET',undefined,token)).status,401);
});

test('profile isolation, strict progress, optimistic version and tombstones',async()=>{
  const f=fixture(), a=await f.account('one@example.com'), b=await f.account('two@example.com');
  const ta=(await f.activate(a.code)).data.token, tb=(await f.activate(b.code)).data.token;
  const path='/v1/profiles/'+a.profileId+'/state/progress/'+'f'.repeat(64);
  assert.equal((await f.req(path,'PUT',{expectedVersion:0,value:{positionSeconds:5,durationSeconds:100}},tb)).status,404);
  assert.equal((await f.req(path,'PUT',{expectedVersion:0,value:{positionSeconds:101,durationSeconds:100}},ta)).status,400);
  const ok=await f.req(path,'PUT',{expectedVersion:0,value:{positionSeconds:5,durationSeconds:100}},ta);
  assert.equal(ok.data.version,1);
  assert.equal((await f.req(path,'PUT',{expectedVersion:0,value:null},ta)).status,409);
  assert.equal((await f.req(path,'PUT',{expectedVersion:1,value:null},ta)).data.version,2);
  const state=await f.req('/v1/profiles/'+a.profileId+'/state','GET',undefined,ta);
  assert.equal(state.data.items[0].value,null);
  assert.equal((await f.req('/v1/profiles/'+b.profileId+'/state','GET',undefined,ta)).status,404);
  assert.equal((await f.req('/v1/profiles','POST',{name:'Pareja'},ta)).status,201);
});

test('disabled account denies sessions and unused invitations',async()=>{
  const f=fixture(), a=await f.account('one@example.com');
  const ta=(await f.activate(a.code)).data.token;
  const next=await f.req('/v1/admin/accounts/'+a.accountId+'/invites','POST',{},f.admin);
  assert.equal(next.status,201);
  assert.equal((await f.req('/v1/admin/accounts/'+a.accountId+'/disable','POST',{},f.admin)).status,200);
  assert.equal((await f.req('/v1/me','GET',undefined,ta)).status,401);
  assert.equal((await f.activate(next.data.code)).status,401);
});

test('registration requires approval, login with password, and TV pairing is one-time',async()=>{
  const f=fixture(), email='new@example.com', password='TESTPASS123-test-only';
  assert.equal((await f.req('/v1/register','POST',{email,password,profileName:'Principal'})).status,202);
  const a=f.sqlite.prepare('SELECT * FROM accounts WHERE email=?').get(email);
  assert.notEqual(a.password_hash,password);
  assert.equal((await f.req('/v1/login','POST',{email,password,device:'Phone'})).status,403);
  assert.equal((await f.req('/v1/admin/accounts/'+a.id+'/approve','POST',{},f.admin)).status,200);
  assert.equal((await f.req('/v1/login','POST',{email,password:'TESTPASS123-wrong',device:'Phone'})).status,401);
  const login=await f.req('/v1/login','POST',{email,password,device:'Phone'});
  assert.equal(login.status,201);
  const pair=await f.req('/v1/pair/start','POST',{device:'LG TV'});
  assert.equal(pair.status,201);
  assert.match(pair.data.code,/^\d{6}$/);
  assert.equal((await f.req('/v1/pair/poll','POST',{deviceToken:pair.data.deviceToken})).status,202);
  assert.equal((await f.req('/v1/pair/approve','POST',{code:pair.data.code},login.data.token)).status,200);
  f.sqlite.prepare('UPDATE device_pairs SET last_poll=0').run();
  const tv=await f.req('/v1/pair/poll','POST',{deviceToken:pair.data.deviceToken});
  assert.equal(tv.status,201);
  assert.equal((await f.req('/v1/me','GET',undefined,tv.data.token)).data.accountId,a.id);
  assert.notEqual(tv.data.token,login.data.token);
  assert.equal((await f.req('/v1/pair/poll','POST',{deviceToken:pair.data.deviceToken})).status,429);
});
test('portable state isolates profiles and uses CAS tombstones',async()=>{
  const f=fixture(), a=await f.account('one@example.com'), b=await f.account('two@example.com');
  const ta=(await f.activate(a.code)).data.token,tb=(await f.activate(b.code)).data.token;
  const id='marea_cloud/'+'a'.repeat(64)+'/files/'+'b'.repeat(64)+'.nzb', entryKey=null;
  const key=Array.from(new Uint8Array(await crypto.subtle.digest('SHA-256',new TextEncoder().encode(JSON.stringify([id,entryKey])))),x=>x.toString(16).padStart(2,'0')).join('');
  const base='/v1/profiles/'+a.profileId+'/sync/progress';
  const value={id,entryKey,data:{title:'Example',updatedAtMs:Date.now(),positionSeconds:25,durationSeconds:100}};
  assert.equal((await f.req(base+'/'+key,'PUT',{expectedVersion:0,value},tb)).status,404);
  assert.equal((await f.req(base+'/'+key,'PUT',{expectedVersion:0,value},ta)).status,200);
  assert.equal((await f.req(base+'/'+key,'PUT',{expectedVersion:0,value},ta)).status,409);
  assert.equal((await f.req(base+'/'+key,'PUT',{expectedVersion:1,value:{...value,data:null}},ta)).status,200);
  const result=await f.req(base,'GET',undefined,ta);
  assert.equal(result.data.items[0].value.data,null);
});

test('only root token can grant the first owner; password session manages accounts, TV cannot',async()=>{
  const f=fixture(), password='a unique synthetic password';
  const reg=await f.req('/v1/register','POST',{email:'owner@example.com',profileName:'Owner',password,is_owner:1});
  assert.equal(reg.status,202);
  const a=f.sqlite.prepare('SELECT id,is_owner FROM accounts WHERE email=?').get('owner@example.com');
  assert.equal(a.is_owner,0);
  assert.equal((await f.req('/v1/login','POST',{email:'owner@example.com',password,device:'iPhone'})).status,403);
  const b=await f.account('other@example.com');
  const normal=(await f.activate(b.code)).data.token;
  assert.equal((await f.req('/v1/admin/accounts/'+a.id+'/owner','POST',{},normal)).status,401);
  assert.equal((await f.req('/v1/owner/accounts','GET',undefined,normal)).status,403);
  assert.equal((await f.req('/v1/admin/accounts/'+a.id+'/owner','POST',{},f.admin)).status,200);
  const login=await f.req('/v1/login','POST',{email:'owner@example.com',password,device:'iPhone'});
  assert.equal(login.status,201);
  const owner=login.data.token;
  assert.equal((await f.req('/v1/me','GET',undefined,owner)).data.canManageAccounts,true);
  assert.equal((await f.req('/v1/owner/accounts','GET',undefined,owner)).status,200);
  assert.equal((await f.req('/v1/owner/accounts/'+a.id+'/disable','POST',{},owner)).status,403);
  assert.equal((await f.req('/v1/owner/accounts/'+b.accountId+'/owner','POST',{},owner)).status,404);
  assert.equal((await f.req('/v1/register','POST',{email:'pending@example.com',profileName:'Pending',password})).status,202);
  const pending=f.sqlite.prepare('SELECT id FROM accounts WHERE email=?').get('pending@example.com').id;
  assert.equal((await f.req('/v1/admin/accounts/'+pending+'/owner','POST',{},f.admin)).status,409);
  assert.equal((await f.req('/v1/owner/accounts/'+pending+'/approve','POST',{},owner)).status,200);
  assert.equal((await f.req('/v1/login','POST',{email:'pending@example.com',password,device:'Phone'})).status,201);
  const pair=await f.req('/v1/pair/start','POST',{device:'TV'});
  assert.equal(pair.status,201);
  assert.equal((await f.req('/v1/pair/approve','POST',{code:pair.data.code},owner)).status,200);
  const tv=(await f.req('/v1/pair/poll','POST',{deviceToken:pair.data.deviceToken})).data.token;
  assert.ok(tv);
  assert.equal((await f.req('/v1/me','GET',undefined,tv)).data.canManageAccounts,false);
  assert.equal((await f.req('/v1/owner/accounts','GET',undefined,tv)).status,403);
  const invite=await f.req('/v1/admin/accounts/'+a.id+'/invites','POST',{},f.admin);
  const invited=(await f.activate(invite.data.code)).data.token;
  assert.equal((await f.req('/v1/owner/accounts','GET',undefined,invited)).status,403);
  assert.equal((await f.req('/v1/owner/accounts/'+b.accountId+'/disable','POST',{},owner)).status,200);
  assert.equal((await f.req('/v1/me','GET',undefined,normal)).status,401);
});

test('same account profiles and linked devices keep independent progress, watched and favorites',async()=>{
  const f=fixture(), a=await f.account('family@example.com');
  const first=(await f.activate(a.code)).data.token;
  const invitation=await f.req('/v1/admin/accounts/'+a.accountId+'/invites','POST',{},f.admin);
  const second=(await f.activate(invitation.data.code)).data.token;
  const other=await f.req('/v1/profiles','POST',{name:'Pareja'},first);
  assert.equal(other.status,201);
  const list=await f.req('/v1/me','GET',undefined,second);
  assert.deepEqual(new Set(list.data.profiles.map(p=>p.id)),new Set([a.profileId,other.data.id]));
  const id='marea_cloud/'+'a'.repeat(64)+'/files/'+'b'.repeat(64)+'.nzb';
  for(const [kind,value] of [
    ['progress',{id,entryKey:null,data:{title:'Synthetic',updatedAtMs:Date.now(),positionSeconds:25,durationSeconds:100}}],
    ['watched',{id,entryKey:null,data:{title:'Synthetic',updatedAtMs:Date.now()}}],
    ['favorite',{id:'favorite:tmdb:123',entryKey:null,data:true}],
  ]){
    const key=Array.from(new Uint8Array(await crypto.subtle.digest('SHA-256',new TextEncoder().encode(JSON.stringify([value.id,value.entryKey])))),x=>x.toString(16).padStart(2,'0')).join('');
    const base='/v1/profiles/'+a.profileId+'/sync/'+kind;
    const separate='/v1/profiles/'+other.data.id+'/sync/'+kind;
    assert.equal((await f.req(base+'/'+key,'PUT',{expectedVersion:0,value},first)).status,200);
    assert.deepEqual((await f.req(base,'GET',undefined,second)).data.items[0].value,value);
    assert.deepEqual((await f.req(separate,'GET',undefined,second)).data.items,[]);
    assert.equal((await f.req(separate+'/'+key,'PUT',{expectedVersion:0,value},second)).status,200);
    assert.equal((await f.req(base+'/'+key,'PUT',{expectedVersion:1,value:{...value,data:null}},first)).status,200);
    assert.deepEqual((await f.req(separate,'GET',undefined,first)).data.items[0].value,value);
  }
  for(let i=2;i<8;i++) assert.equal((await f.req('/v1/profiles','POST',{name:'Profile '+i},first)).status,201);
  assert.equal((await f.req('/v1/profiles','POST',{name:'Ninth'},first)).status,409);
});
