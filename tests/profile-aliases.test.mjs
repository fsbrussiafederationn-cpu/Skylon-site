import test from 'node:test';
import assert from 'node:assert/strict';
import api from '../api/profile-aliases.mjs';

const admin = '00000000-0000-4000-8000-000000000001';
const first = '00000000-0000-4000-8000-000000000002';
const second = '00000000-0000-4000-8000-000000000003';
const bucket = 'skylon-collectible-usernames-v1';
const ok = (data,status=200) => Response.json(data,{status});
const token = 'Bearer fixture.' + Buffer.from(JSON.stringify({aal:'aal1',sub:admin})).toString('base64url') + '.fixture';
function call(query='',body,actor=token) {
  return api.fetch(new Request('https://skylon.example/api/profile-aliases'+query,{
    method:body?'POST':'GET',headers:{authorization:actor,'content-type':'application/json'},body:body?JSON.stringify(body):undefined
  }));
}

function fixture(t) {
  const seen=[], objects=new Map(), primary=new Map([[first,'ordinary'],[second,'other']]);
  const state={allowed:true,visible:true,exists:false,primary,objects,seen};
  t.mock.method(globalThis,'fetch',async (path,options) => {
    const url=new URL(path), headers=new Headers(options.headers);
    const body=options.body?JSON.parse(options.body):null;
    const route=url.pathname;
    seen.push(route);
    if (route==='/auth/v1/user') {
      assert.equal(headers.get('apikey'),'public-fixture');
      assert.equal(headers.get('authorization'),token);
      return ok(state.actor || {id:admin,email:'admin@example.test'});
    }
    if (route.startsWith('/rest/v1/rpc/')) {
      assert.equal(headers.get('authorization'),token);
      assert.equal(headers.get('apikey'),'public-fixture');
      switch(route.split('/').at(-1)) {
        case 'get_public_profile': return ok(state.visible?{nickname:'Fixture'}:null);
        case 'is_admin':
        case 'skylon_dev_allowed': return ok(typeof state.allowed==='function'?state.allowed():state.allowed);
        case 'skylon_set_username': state.renamed=body.new_name;return ok(null);
      }
    }
    if (route==='/rest/v1/profiles') {
      // The deployed database does not grant this table to the storage service role.
      if (headers.get('apikey')==='service-fixture') return ok({code:'42501'},403);
      assert.equal(headers.get('apikey'),'public-fixture');
      assert.equal(headers.get('authorization'),token);
      if (url.searchParams.has('id')) {
        const id=url.searchParams.get('id').slice(3);
        return ok(primary.has(id)?[{id}]:[]);
      }
      state.onPrimaryLookup?.();
      const name=url.searchParams.get('username').slice(6).replaceAll('\\_','_');
      return ok([...primary].filter(([,v])=>v.toLowerCase()===name.toLowerCase()).map(([id,username])=>({id,username})));
    }
    assert.equal(headers.get('apikey'),'service-fixture');
    if (route==='/storage/v1/bucket' && options.method==='POST') {
      if (state.exists) return ok({statusCode:'409',error:'Duplicate',message:'The resource already exists'},400);
      state.exists=true;
      return ok({name:bucket});
    }
    if (route==='/storage/v1/bucket/'+bucket) return state.exists
      ? ok({id:bucket,name:bucket,public:false})
      : ok({statusCode:'404',error:'Bucket not found',message:'Bucket not found'},400);
    if (route==='/storage/v1/object/list/'+bucket) {
      const list=[...objects.keys()].filter(k=>k.startsWith(body.prefix+'/')).sort().map(k=>({name:k.split('/').at(-1)}));
      return ok(list.slice(body.offset,body.offset+body.limit));
    }
    const get='/storage/v1/object/authenticated/'+bucket+'/';
    const put='/storage/v1/object/'+bucket+'/';
    if (route.startsWith(get)) {
      const key=route.slice(get.length);
      return objects.has(key)?ok(objects.get(key)):ok({statusCode:'404',error:'not_found',message:'Object not found'},400);
    }
    if (route.startsWith(put)) {
      const key=route.slice(put.length);
      assert.equal(headers.get('x-upsert'),'false');
      if (state.failClaim && key.startsWith('names/')) return ok({},500);
      if (objects.has(key)) return ok({statusCode:'409',error:'Duplicate',message:'The resource already exists'},400);
      objects.set(key,body);return ok({},200);
    }
    throw Error('unexpected '+route);
  });
  return state;
}

test('Collectible names can only be awarded by an authorized administrator',async t=>{
  const saved=process.env;
  process.env={...saved,VERCEL_ENV:'production',SUPABASE_URL:'https://fixture.supabase.co',SUPABASE_ANON_KEY:'public-fixture',SUPABASE_SERVICE_ROLE_KEY:'service-fixture'};
  t.after(()=>{process.env=saved;});
  await t.test('access and enrolled MFA are checked before storage; revocation prevents publication',async t=>{
    const f=fixture(t);
    assert.equal((await call('',{profileId:first,name:'test'},'')).status,401);
    f.allowed=false;
    assert.equal((await call('',{profileId:first,name:'test'})).status,403);
    assert.equal(f.exists,false);
    f.actor={id:admin,email:'skylon.verified@gmail.com',factors:[{status:'verified'}]};
    f.allowed=true;
    assert.equal((await call('',{profileId:first,name:'test'})).status,403);
    delete f.actor;
    let checks=0; f.allowed=()=>++checks===1;
    assert.equal((await call('',{profileId:first,name:'test'})).status,403);
    assert.ok(!f.objects.has('names/test.json'));
  });
  await t.test('existing primary can be awarded only to its owner and a nonexistent target cannot receive a grant',async t=>{
    const f=fixture(t);
    assert.equal((await call('',{profileId:second,name:'@Ordinary'})).status,409);
    assert.equal((await call('',{profileId:admin,name:'new'})).status,404);
    assert.equal(f.exists,false);
    const res=await call('',{profileId:first,name:'@Ordinary'});
    assert.equal(res.status,201);
    assert.equal((await res.json()).alias.name,'ordinary');
  });
  await t.test('a primary changed during grant setup is checked again before a grant becomes visible',async t=>{
    const f=fixture(t);
    let reads=0;
    f.onPrimaryLookup=()=>{if(++reads===2)f.primary.set(second,'recent');};
    assert.equal((await call('',{profileId:first,name:'recent'})).status,409);
    assert.ok(!f.objects.has('names/recent.json'));
    assert.deepEqual(await (await call('?id='+first)).json(),{aliases:[]});
  });
  await t.test('first normalized grant wins concurrently; duplicates are idempotent and stale owner indices do not confer ownership',async t=>{
    const f=fixture(t);
    const grants=await Promise.all([call('',{profileId:first,name:'@BHOP'}),call('',{profileId:second,name:'bhop'})]);
    assert.deepEqual(grants.map(x=>x.status).sort(),[201,409]);
    const winner=f.objects.get('names/bhop.json').ownerId;
    const loser=winner===first?second:first;
    const same=await call('',{profileId:winner,name:'bHop'});
    assert.equal(same.status,200);
    const data=await (await call('?id='+winner)).json();
    assert.equal(data.aliases.length,1);assert.deepEqual(Object.keys(data.aliases[0]).sort(),['issuedAt','name']);
    assert.equal(data.aliases[0].name,'bhop');
    assert.deepEqual(await (await call('?id='+loser)).json(),{aliases:[]});
  });
  await t.test('many grants accumulate on the same profile, including past two storage-list pages',async t=>{
    const f=fixture(t);
    const names=Array.from({length:85},(_,i)=>'alias_'+String(i+1).padStart(3,'0'));
    for (const name of names) {
      const grant=await call('',{profileId:first,name:'@'+name});
      assert.equal(grant.status,201,name);
    }
    const additional=await call('',{profileId:second,name:'guest_alias'});
    assert.equal(additional.status,201);
    assert.equal((await call('',{profileId:first,name:'@ALIAS_041'})).status,200);
    assert.equal((await call('',{profileId:second,name:'@ALIAS_041'})).status,409);
    const mine=await call('?id='+first);
    assert.equal(mine.status,200);
    const {aliases}=await mine.json();
    assert.deepEqual(aliases.map(a=>a.name).sort(),names);
    assert.ok(aliases.every(a=>Number.isFinite(Date.parse(a.issuedAt))));
    const paged=[];
    let cursor=0;
    do {
      const res=await call('?id='+first+'&cursor='+cursor);
      assert.equal(res.status,200);
      const page=await res.json();
      assert.ok(page.aliases.length<=40);
      paged.push(...page.aliases);
      assert.equal(page.nextCursor,paged.length<names.length?paged.length:null);
      cursor=page.nextCursor;
    } while (cursor!==null);
    assert.deepEqual(paged,aliases);
    const theirs=await call('?id='+second);
    assert.deepEqual((await theirs.json()).aliases.map(a=>a.name),['guest_alias']);
    assert.equal(f.primary.get(first),'ordinary');
  });
  await t.test('a page checks visibility before reading the index and rejects invalid cursors',async t=>{
    const f=fixture(t);
    assert.deepEqual(await (await call('?id='+first+'&cursor=0')).json(),{aliases:[],nextCursor:null});
    for (const cursor of ['-1','00','1.5','Infinity']) {
      assert.equal((await call('?id='+first+'&cursor='+cursor)).status,400);
    }
    f.visible=false;
    f.seen.length=0;
    assert.equal((await call('?id='+first+'&cursor=40')).status,404);
    assert.deepEqual(f.seen,['/rest/v1/rpc/get_public_profile']);
  });
  await t.test('a partial write can be retried, and a hidden profile cannot reveal the registry',async t=>{
    const f=fixture(t);
    assert.deepEqual(await (await call('?id='+first)).json(),{aliases:[]});
    assert.equal(f.exists,false);
    f.failClaim=true;
    assert.equal((await call('',{profileId:first,name:'lamb'})).status,503);
    assert.deepEqual(await (await call('?id='+first)).json(),{aliases:[]});
    f.failClaim=false;
    assert.equal((await call('',{profileId:first,name:'lamb'})).status,201);
    f.visible=false; f.seen.length=0;
    assert.deepEqual(await (await call('?id='+first)).json(),{aliases:[]});
    assert.deepEqual(f.seen,['/rest/v1/rpc/get_public_profile']);
  });
  await t.test('the ordinary edit route rejects an issued name belonging to someone else',async t=>{
    const f=fixture(t);
    await call('',{profileId:first,name:'collectible'});
    assert.equal((await call('?action=primary',{name:'COLLECTIBLE'})).status,409);
    assert.equal(f.renamed,undefined);
    assert.equal((await call('?action=primary',{name:'Regular'})).status,200);
    assert.equal(f.renamed,'Regular');
  });
});
