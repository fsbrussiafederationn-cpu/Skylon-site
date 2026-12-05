import assert from 'node:assert/strict';
import {test} from 'node:test';
import {generateKeyPairSync,verify} from 'node:crypto';
import {handleGameUpdate,grantSlot,newOrder,credit,deviceId,signedGrant,orderId,catalog} from '../server/quiet-shift-store.mjs';
import api from '../api/qs-store.mjs';
class Memory {
  data=new Map();
  async first(path,data){if(!this.data.has(path))this.data.set(path,data);return this.data.get(path)}
  async read(path){return this.data.get(path)||null}
}
const settings={available:true,token:'mock'};
const device='a'.repeat(64),account=deviceId(new Request('https://localhost',{headers:{authorization:'Bearer '+device}}));
const fixture=async()=>{
 const ledger=new Memory(); const calls=[];
 const start=(payer,id)=>({message:{text:'/start '+id,from:{id:payer},chat:{id:payer,type:'private'}}});
 const pre=(payer,id,amount)=>({pre_checkout_query:{id:'abc',from:{id:payer},invoice_payload:id,currency:'XTR',total_amount:amount}});
 const pay=(payer,id,amount,ref='ch1',refund=false)=>({message:{from:{id:payer},chat:{id:payer,type:'private'},[refund?'refunded_payment':'successful_payment']:{invoice_payload:id,currency:'XTR',total_amount:amount,telegram_payment_charge_id:ref}}});
 const run=u=>handleGameUpdate(settings,u,async()=>({ledger}),async(_,call,args)=>{calls.push({call,args})});
 return {ledger,calls,start,pre,pay,run};
};
test('original SKYLON layouts are handled by their existing handler',async()=>{
 const t=await fixture();
 for(const prefix of ['sc','rc','pc','skyid','other']) assert.equal(await t.run(t.start(7,prefix+'_abc')),false);
 assert.equal(await t.run({message:{text:'/help'}}),false);assert.equal(t.calls.length,0);
});
test('fixed server catalog, client receipts, idempotent concurrent orders',async()=>{
 const t=await fixture(),ledger=t.ledger;
 assert.deepEqual(Object.keys(catalog).sort(),['inga','lera','mei']);
 assert.equal(await newOrder(ledger,account,'damir','stars'),null);
 const [a,b]=await Promise.all([newOrder(ledger,account,'lera','stars'),newOrder(ledger,account,'lera','stars')]);assert.deepEqual(a,b);
 assert.equal(await t.run(t.start(777,a.id)),true);
 assert.equal(t.calls.at(-1).args.prices[0].amount,1500);
 await t.run(t.pre(777,a.id,100));assert.equal(t.calls.at(-1).args.ok,false);
 await t.run(t.pre(778,a.id,1500));assert.equal(t.calls.at(-1).args.ok,false);
 await t.run(t.pre(777,a.id,1500));assert.equal(t.calls.at(-1).args.ok,true);
 assert.equal((await grantSlot(ledger,account,'lera')).item,null);
 await assert.rejects(t.run(t.pay(777,a.id,1))); assert.equal((await grantSlot(ledger,account,'lera')).item,null);
 await t.run(t.pay(777,a.id,1500));await t.run(t.pay(777,a.id,1500));
 assert.equal((await grantSlot(ledger,account,'lera')).item.charge,'tg:ch1');
 await t.run(t.pre(777,a.id,1500));assert.equal(t.calls.at(-1).args.ok,false);
 assert.equal(await newOrder(ledger,account,'lera','stars'),null);
 const pair=generateKeyPairSync('rsa',{modulusLength:2048}),right=signedGrant(pair.privateKey,account,'lera',0);
 assert.ok(verify('RSA-SHA256',Buffer.from(right.receipt),pair.publicKey,Buffer.from(right.signature,'base64')));
 assert.equal(right.receipt,'qs1|'+account+'|lera|2592000');
 await t.run(t.pay(777,a.id,1500,'other'));assert.equal(t.calls.at(-1).call,'refundStarPayment');
 await t.run(t.pay(777,a.id,1500,'ch1',true));assert.equal((await grantSlot(ledger,account,'lera')).item,null);
 await t.run(t.pay(777,a.id,1500));assert.equal((await grantSlot(ledger,account,'lera')).item,null);
 assert.notEqual((await newOrder(ledger,account,'lera','stars')).id,a.id);
});
test('two settlement attempts have one winner',async()=>{
 const t=await fixture(),order=await newOrder(t.ledger,account,'mei','stars');
 const r=await Promise.all([credit(t.ledger,order,'tg:one'),credit(t.ledger,order,'tg:two')]);assert.deepEqual(r.sort(),['duplicate','paid']);
});
test('API is disabled when unconfigured, preflight available, no purchases',async()=>{
 const r=await api.fetch(new Request('https://localhost/api/qs-store',{method:'OPTIONS'}));assert.equal(r.status,204);assert.ok(r.headers.has('access-control-allow-origin'));
 const bad=await api.fetch(new Request('https://localhost/api/qs-store'));assert.equal(bad.status,503);
});
