import test from 'node:test';
import assert from 'node:assert/strict';
import {DatabaseSync} from 'node:sqlite';
import {readFileSync} from 'node:fs';
import worker from './worker.mjs';

function fixture(){
  const sqlite=new DatabaseSync(':memory:');
  sqlite.exec('PRAGMA foreign_keys=ON');
  sqlite.exec(readFileSync(new URL('./migrations/0001_accounts.sql',import.meta.url),'utf8'));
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
  const admin='a'.repeat(64), env={ACCOUNTS:db,ACCOUNTS_ADMIN_TOKEN:admin};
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
