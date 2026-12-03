import assert from 'node:assert/strict';
import test from 'node:test';
import integrations from '../api/developer-integrations.mjs';

const auth='Bearer fixture.header.signature';
const endpoint='https://skylon.example/api/developer-integrations';
const response=(data,status=200)=>Response.json(data,{status});
const request=(options={})=>new Request(endpoint,{method:'POST',headers:{authorization:auth,...options}});

test('Developer integrations enforce the workspace authorization boundary',async t=>{
  const settings={
    SUPABASE_URL:'https://test-db.supabase.co',SUPABASE_ANON_KEY:'test-public',
    DEV_WORKSPACE_GITHUB_REPO:'test/skylon',DEV_WORKSPACE_GITHUB_TOKEN:'test-github',
    DEV_WORKSPACE_VERCEL_PROJECT_ID:'prj_fixture',DEV_WORKSPACE_VERCEL_TOKEN:'test-vercel'
  };
  const old=Object.fromEntries(Object.keys(settings).map(key=>[key,process.env[key]]));
  Object.assign(process.env,settings);
  const oldFetch=globalThis.fetch;
  t.after(()=>{
    globalThis.fetch=oldFetch;
    for (const [key,value] of Object.entries(old)) {
      if (value===undefined) delete process.env[key];
      else process.env[key]=value;
    }
  });

  await t.test('rejects unauthenticated, cross-origin and non-POST requests',async()=>{
    globalThis.fetch=()=>assert.fail('Reached upstream for an invalid request');
    assert.equal((await integrations.fetch(new Request(endpoint))).status,405);
    assert.equal((await integrations.fetch(request({authorization:''}))).status,401);
    assert.equal((await integrations.fetch(request({origin:'https://other.example'}))).status,403);
  });
  await t.test('rejects users denied by the database before contacting providers',async()=>{
    let requests=0;
    globalThis.fetch=(url,options)=>{
      requests++;
      assert.match(url,/\/rpc\/skylon_dev_command$/);
      assert.equal(options.headers.authorization,auth);
      assert.equal(options.headers.apikey,'test-public');
      return Promise.resolve(response({message:'dev_forbidden'},403));
    };
    assert.equal((await integrations.fetch(request())).status,403);
    assert.equal(requests,1);
  });
  await t.test('returns real provider fields, never server credentials',async()=>{
    const calls=[];
    globalThis.fetch=async url=>{
      calls.push(url);
      if (url.includes('.supabase.co/')) return response({ok:true});
      if (url.includes('github.com')) return response([{sha:'abcdefghijk',html_url:'https://github.com/test/skylon/commit/abc',
        commit:{message:'Change\nDetails',committer:{date:'2026-12-03T00:00:00Z'}},author:{login:'example'}}]);
      return response({deployments:[{target:'production',readyState:'ERROR',createdAt:1700000000000,meta:{githubCommitSha:'abcdef'}}]});
    };
    const res=await integrations.fetch(request());
    assert.match(res.headers.get('cache-control'),/no-store/);
    const data=await res.json();
    assert.equal(data.github[0].title,'Change');
    assert.equal(data.vercel[0].state,'ERROR');
    assert.equal(data.vercel[0].environment,'Production');
    assert.doesNotMatch(JSON.stringify(data),/test-github|test-vercel|test-public/);
    assert.equal(calls.filter(url=>url.includes('.supabase.co/')).length,2);
  });
  await t.test('stays in manual mode without provider credentials',async()=>{
    delete process.env.DEV_WORKSPACE_GITHUB_TOKEN;
    delete process.env.DEV_WORKSPACE_VERCEL_TOKEN;
    globalThis.fetch=async url=>{
      assert.match(url,/\.supabase\.co\//);
      return response({ok:true});
    };
    assert.deepEqual(await (await integrations.fetch(request())).json(),{github:null,vercel:null});
    process.env.DEV_WORKSPACE_GITHUB_TOKEN=settings.DEV_WORKSPACE_GITHUB_TOKEN;
    process.env.DEV_WORKSPACE_VERCEL_TOKEN=settings.DEV_WORKSPACE_VERCEL_TOKEN;
  });
  await t.test('discards provider data if access was revoked mid-request',async()=>{
    let checked=0;
    globalThis.fetch=async url=>{
      if (url.includes('.supabase.co/')) return ++checked===1?response({ok:true}):response({},403);
      return response(url.includes('github.com')?[]:{deployments:[]});
    };
    assert.equal((await integrations.fetch(request())).status,403);
  });
});
