import test from 'node:test';
import assert from 'node:assert/strict';
import { createHmac, randomBytes } from 'node:crypto';
import { handleChess, checkChessBridge } from '../server/chess-stars.mjs';
import { site } from '../server/telegram-stars.mjs';

const settings={botTokenValid:true,secretValid:true,available:true,username:'Skystarmediabot',token:'test'};
const payload='chess_'+'a'.repeat(40);
const sender={from:{id:42},chat:{type:'private',id:42}};

function configure(t) {
  const previous=process.env.CHESS_STARS_BRIDGE_SECRET;
  const key=randomBytes(32).toString('hex');
  process.env.CHESS_STARS_BRIDGE_SECRET=key;
  t.after(()=>{
    if (previous===undefined) delete process.env.CHESS_STARS_BRIDGE_SECRET;
    else process.env.CHESS_STARS_BRIDGE_SECRET=previous;
  });
  return value=>createHmac('sha256',key).update(value).digest('hex');
}

test('existing products pass through, forwarded messages cannot create invoices',async t=>{
  t.mock.method(globalThis,'fetch',async()=>assert.fail('unexpected external request'));
  for (const prefix of ['sc_','pc_','rc_','qs_','sid_']) {
    assert.equal(await handleChess(settings,{message:{...sender,text:'/start '+prefix+'a'.repeat(32)}}),false);
  }
  for (const extra of [{forward_origin:{}},{chat:{type:'group',id:42}},{from:{id:1}}]) {
    assert.equal(await handleChess(settings,{message:{...sender,...extra,text:'/start '+payload}}),true);
  }
});

test('readiness verifies the signature and never acts on posted Telegram messages',async t=>{
  const sign=configure(t);
  const ts=String(Date.now());
  const proof=sign('chess-stars-probe:v1:'+ts);
  const probe=value=>new Request('https://example.org/',{
    method:'POST',headers:{'x-chess-time':ts,'x-chess-probe':value},
    body:JSON.stringify({operation:'register'})
  });
  const calls=[];
  t.mock.method(globalThis,'fetch',async(url,init)=>{
    const method=url.split('/').pop();
    calls.push(method);
    if (method==='stars') {
      assert.deepEqual(JSON.parse(init.body),{action:'probe'});
      assert.equal(init.headers['x-chess-signature'],sign('chess-stars:v1:'+init.headers['x-chess-time']+':'+init.body));
      return Response.json({decision:'ready',checkout:true});
    }
    const result=method==='getMe'?{username:settings.username}:{url:site+'/api/telegram-stars-webhook',allowed_updates:['message','pre_checkout_query']};
    return Response.json({ok:true,result});
  });
  assert.equal((await checkChessBridge(settings,probe('0'.repeat(64)))).status,403);
  assert.deepEqual(calls,[]);
  const status=await (await checkChessBridge(settings,probe(proof))).json();
  assert.deepEqual(status,{bot:true,webhook:true,updates:true,peer:true,checkout:true,store:true});
  assert.deepEqual(calls.sort(),['getMe','getWebhookInfo','stars']);
});

test('unexpected totals cannot reach sendInvoice and arbitrary relay methods are ignored',async t=>{
  configure(t);
  const actions=[];
  t.mock.method(globalThis,'fetch',async(url,init)=>{
    if (url.endsWith('/api/stars')) {
      assert.deepEqual(JSON.parse(init.body),{action:'invoice',buyer:42,payload});
      return Response.json({decision:'invoice',amount:1,method:'refundStarPayment',chat_id:91});
    }
    actions.push([url.split('/').pop(),JSON.parse(init.body).chat_id]);
    return Response.json({ok:true,result:true});
  });
  await handleChess(settings,{message:{...sender,text:'/start '+payload}});
  assert.deepEqual(actions,[['sendMessage',42]]);
});
