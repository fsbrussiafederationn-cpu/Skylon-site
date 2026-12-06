import test from 'node:test';
import assert from 'node:assert/strict';
import {readFile} from 'node:fs/promises';
import {publishExclusiveGifts} from '../scripts/publish-exclusive-gifts.mjs';

const goldPrices={plush_pepe_emo_boi:20000,voodoo_doll_emo_curse:35000,snoop_dogg_black_diamond:30000};
const base='https://tecqxmhcahupuwxqphqg.supabase.co';
test('release publishes the three Gold editions once without changing sold inventory',async t=>{
  const before=process.env;
  process.env={...before,VERCEL_ENV:'production',SUPABASE_URL:base,SUPABASE_SERVICE_ROLE_KEY:'service-fixture',SUPABASE_ANON_KEY:'publishable-fixture'};
  t.after(()=>{process.env=before;});
  const records=new Map();
  let inserts=0;
  t.mock.method(globalThis,'fetch',async (input,options)=>{
    const url=new URL(input);
    assert.equal(url.origin,base);
    assert.equal(url.pathname,'/rest/v1/skylon_gift_catalog');
    assert.equal(options.headers.apikey,'service-fixture');
    if (options.method==='POST') {
      assert.equal(url.searchParams.get('on_conflict'),'code');
      assert.equal(options.headers.Prefer,'resolution=ignore-duplicates,return=minimal');
      for (const row of JSON.parse(options.body)) {
        if (records.has(row.code)) continue;
        records.set(row.code,{...row,release_price_sc:null});
      }
      inserts++;
      return new Response(null,{status:201});
    }
    assert.deepEqual(url.searchParams.get('code').slice(4,-1).split(',').sort(),Object.keys(goldPrices).sort());
    return Response.json([...records.values()]);
  });
  assert.deepEqual(await publishExclusiveGifts(),{status:'ready',count:3});
  assert.equal(inserts,1);
  assert.deepEqual(Object.fromEntries([...records].map(([key,row])=>[key,row.price])),goldPrices);
  const old=records.get('plush_pepe_emo_boi');
  old.sold=7;
  assert.deepEqual(await publishExclusiveGifts(),{status:'ready',count:3});
  assert.equal(inserts,1);
  assert.equal(old.sold,7);
  const migration=await readFile(new URL('../supabase/migrations/202612060001_exclusive_animated_gifts.sql',import.meta.url),'utf8');
  for (const row of records.values()) assert.ok(migration.includes("('"+row.code+"','"+row.name+"','Immortal',"+row.price+",2147483647,0)"));
  old.release_price_sc=15;
  assert.deepEqual(await publishExclusiveGifts(),{status:'catalog_conflict',code:old.code});
  assert.equal(inserts,1);

  process.env.VERCEL_ENV='preview';
  assert.deepEqual(await publishExclusiveGifts(),{status:'skipped'});
});

test('separate catalog read and write grants report only confirmed outcomes',async t=>{
  const before=process.env;
  process.env={...before,VERCEL_ENV:'production',SUPABASE_URL:base,SUPABASE_SERVICE_ROLE_KEY:'service-fixture',SUPABASE_ANON_KEY:'publishable-fixture'};
  t.after(()=>{process.env=before;});

  const denied=()=>Response.json({code:'42501'},{status:403});
  async function run(readStatus,writeAllowed){
    const operations=[];
    const mock=t.mock.method(globalThis,'fetch',async (input,options)=>{
      assert.equal(options.headers.apikey,'service-fixture');
      if (options.method==='POST') {
        operations.push('insert');
        assert.equal(new URL(input).searchParams.get('on_conflict'),'code');
        assert.equal(options.headers.Prefer,'resolution=ignore-duplicates,return=minimal');
        assert.deepEqual(Object.fromEntries(JSON.parse(options.body).map(row=>[row.code,row.price])),goldPrices);
        return writeAllowed ? new Response(null,{status:201}) : denied();
      }
      operations.push('read');
      return readStatus===403 ? denied() : Response.json({code:'OTHER'},{status:readStatus});
    });
    const result=await publishExclusiveGifts();
    mock.mock.restore();
    return {result,operations};
  }

  assert.deepEqual(await run(403,true),{
    result:{status:'catalog_write_accepted_unverified',http:403,code:'42501'},operations:['read','insert','read']
  });
  assert.deepEqual(await run(403,false),{
    result:{status:'catalog_insert_forbidden',http:403,code:'42501'},operations:['read','insert']
  });
  assert.deepEqual(await run(500,true),{
    result:{status:'catalog_read',http:500,code:'OTHER'},operations:['read']
  });
});
