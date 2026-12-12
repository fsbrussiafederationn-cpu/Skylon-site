import assert from 'node:assert/strict';
import {test} from 'node:test';
import {createHash, verify, randomBytes} from 'node:crypto';
import {handleGameUpdate,service} from '../server/quiet-shift-store.mjs';
import {readSettings} from '../server/telegram-stars.mjs';
import api from '../api/qs-store.mjs';

test('products API, bot settlement, refund and legacy clients use one isolated ledger', async t=>{
  // Intercept the entire transport, including bucket calls. No live requests.
  const data=new Map();
  t.mock.method(globalThis,'fetch',async (url,options)=>{
    const dest=new URL(url);
    assert.equal(dest.hostname,'mock.supabase.co');
    if(dest.pathname.startsWith('/storage/v1/bucket/')) return Response.json({public:false});
    const key=dest.pathname.replace('/object/authenticated/','/object/');
    if(options.method==='POST') {
      assert.equal(options.headers['x-upsert'],'false');
      if(data.has(key))return new Response(null,{status:409});
      data.set(key,JSON.parse(options.body));
      return Response.json({});
    }
    return data.has(key)?Response.json(data.get(key)):new Response(null,{status:404});
  });
  const env={SUPABASE_URL:'https://mock.supabase.co',SUPABASE_SERVICE_ROLE_KEY:randomBytes(32).toString('hex'),
    TELEGRAM_STARS_BOT_TOKEN:'000:mock',TELEGRAM_STARS_BOT_USERNAME:'test_bot',TELEGRAM_STARS_WEBHOOK_SECRET:'mock',
    TELEGRAM_STARS_ENABLED:'true',QUIET_SHIFT_YOOMONEY_READ_TOKEN:''};
  const old=Object.fromEntries(Object.keys(env).map(key=>[key,process.env[key]]));
  t.after(()=>{for(const [k,v] of Object.entries(old)) if(v===undefined)delete process.env[k]; else process.env[k]=v;});
  Object.assign(process.env,env);
  const settings=readSettings();
  const identity=randomBytes(32).toString('hex');
  const owner=createHash('sha256').update(identity).digest('hex');
  async function request(body,modern=true,secret=identity) {
    const headers=secret?{authorization:'Bearer '+secret}:{};
    const args=body?{method:'POST',body:JSON.stringify(body),headers}:{headers};
    return api.fetch(new Request('https://mock.invalid/api/qs-store'+(!body&&modern?'?products=1':''),args));
  }
  const get=async(...args)=>(await request(null,...args)).json();
  const base=await get();
  assert.deepEqual(base.owned_products,[]);
  assert.deepEqual(base.owned,[]);
  const calls=[];
  const message=(payload,user=777)=>({message:{chat:{type:'private',id:user},from:{id:user},...payload}});
  const run=update=>handleGameUpdate(settings,update,service,async(_,method,args)=>calls.push({method,args}));
  const signed=(s,signature)=>verify('RSA-SHA256',Buffer.from(s),base.public_key,Buffer.from(signature,'base64'));
  for(const [product,amount] of [['pass_s1',100],['premium',500]]) {
    const item={product,method:'stars',amount,currency:'XTR'};
    assert.deepEqual(base.products[product],{enabled:true,method:'stars',amount,currency:'XTR'});
    assert.equal((await request(item,true,null)).status,401);
    for(const override of [{amount:1},{amount:String(amount)},{method:'yoomoney'},{currency:'RUB'},{product:'unknown'},{hero:'lera'}]){
      assert.equal((await request({...item,...override})).status,400);
    }
    process.env.TELEGRAM_STARS_ENABLED='false';
    assert.equal((await request(item)).status,503);
    assert.equal((await get()).products[product].enabled,false);
    process.env.TELEGRAM_STARS_ENABLED='true';
    const [invoice,repeat]=await Promise.all([request(item),request(item)]);
    assert.equal(invoice.status,201);
    const {url,order,expires,signature}=await invoice.json();
    assert.equal(order,(await repeat.json()).order);
    assert.equal(url,'https://t.me/test_bot?start='+order);
    assert.ok(signed(['qsi1',owner,product,'XTR',amount,order,expires,url].join('|'),signature));
    await run(message({text:'/start '+order}));
    assert.equal(calls.at(-1).method,'sendInvoice');
    assert.equal(calls.at(-1).args.prices[0].amount,amount);
    const charge={invoice_payload:order,total_amount:amount,currency:'XTR',telegram_payment_charge_id:product+'-test'};
    const precheckout=async(user,price,currency='XTR')=>{
      await run({pre_checkout_query:{id:'query',from:{id:user},invoice_payload:order,total_amount:price,currency}});
      return calls.at(-1).args.ok;
    };
    assert.equal(await precheckout(778,amount),false);
    assert.equal(await precheckout(777,amount+1),false);
    assert.equal(await precheckout(777,amount,'RUB'),false);
    assert.equal(await precheckout(777,amount),true);
    for(const override of [{total_amount:1},{currency:'RUB'}]){
      await assert.rejects(run(message({successful_payment:{...charge,...override}})));
    }
    await assert.rejects(run(message({successful_payment:charge},778)));
    assert.equal((await get()).owned_products.length,0);
    await run(message({successful_payment:charge}));
    await run(message({successful_payment:charge}));
    const paid=await get();
    assert.equal(paid.owned_products.length,1);
    const proof=paid.owned_products[0];
    assert.equal(proof.product,product);
    assert.deepEqual(proof.receipt.split('|').slice(0,5),['qsp1',owner,product,'XTR',String(amount)]);
    assert.ok(signed(proof.receipt,proof.signature));
    assert.deepEqual((await get(true,randomBytes(32).toString('hex'))).owned_products,[]);
    const legacy=await get(false);
    assert.deepEqual(legacy.owned,[]);
    assert.equal(legacy.owned_products,undefined);
    assert.equal(legacy.products,undefined);
    assert.equal((await request(item)).status,409);
    assert.equal(await precheckout(777,amount),false);
    await run(message({successful_payment:{...charge,telegram_payment_charge_id:product+'-double'}}));
    assert.equal(calls.at(-1).method,'refundStarPayment');
    await run(message({refunded_payment:charge}));
    await run(message({successful_payment:charge}));
    assert.deepEqual((await get()).owned_products,[]);
    assert.equal(await precheckout(777,amount),false);
    assert.notEqual((await (await request(item)).json()).order,order);
  }
  assert.equal((await request({method:'stars',hero:'inga'})).status,201);
});
