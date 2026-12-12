import { createCipheriv, createDecipheriv, createHash, createPrivateKey, createPublicKey, generateKeyPairSync, hkdfSync, randomBytes, sign } from 'node:crypto';
import { site, telegram } from './telegram-stars.mjs';

export const catalog=Object.freeze({lera:'Лера',inga:'Инга',mei:'Мэй'});
export const starPrice=1500;
// One-time account purchases. Keep these out of the three-character catalog:
// older clients and the wallet accept only the existing qs1 hero namespace.
export const products=Object.freeze({
  pass_s1:Object.freeze({name:'Battle Pass+',amount:100,description:'Платная дорожка первого сезона в «Тихой смене».'}),
  premium:Object.freeze({name:'Premium',amount:500,description:'Постоянный статус Premium в «Тихой смене».'})
});
const isProduct=id=>typeof id==='string' && Object.hasOwn(products,id);
const signature=(key,text)=>sign('RSA-SHA256',Buffer.from(text),key).toString('base64');
export const rubles=2000;
const wallet='4100119239287808'; // Also used by SKYLON's existing Quickpay form.
const bucket='quiet-shift-store-v1';
const idPattern=/^qs_[0-9a-f]{32}$/;
const day=86400000;
const digest=s=>createHash('sha256').update(s).digest('hex');
const pretty=s=>typeof s==='string' && Object.hasOwn(catalog,s);

async function fetchStorage(settings,part,options={}) {
  const headers={apikey:settings.databaseKey,'content-type':'application/json',...options.headers};
  if (!settings.databaseKey.startsWith('sb_secret_')) headers.authorization='Bearer '+settings.databaseKey;
  return fetch(settings.databaseUrl+'/storage/v1/'+part,{...options,headers,cache:'no-store',signal:AbortSignal.timeout(4800)});
}
async function absent(response) {
  if(response.status===404) return true;
  if (response.status!==400) return false;
  const e=await response.clone().json().catch(()=>({}));
  return /not.?found|does not exist/i.test(String(e.error||'')+' '+String(e.message||''));
}
export class Ledger {
  constructor(settings) {
    this.settings=settings;
    this.key=Buffer.from(hkdfSync('sha256',settings.databaseKey,'quiet-shift-store-v1','encrypted-ledger',32));
  }
  async ready() {
    let info=await fetchStorage(this.settings,'bucket/'+bucket);
    if (await absent(info)) {
      const created=await fetchStorage(this.settings,'bucket',{method:'POST',body:JSON.stringify({id:bucket,name:bucket,public:false,file_size_limit:32768,allowed_mime_types:['application/json']})});
      if (!created.ok && ![400,409].includes(created.status)) throw Error('storage unavailable');
      info=await fetchStorage(this.settings,'bucket/'+bucket);
    }
    if (!info.ok || (await info.json()).public!==false) throw Error('private storage unavailable');
  }
  async read(path) {
    const response=await fetchStorage(this.settings,'object/authenticated/'+bucket+'/'+path+'?v='+Date.now());
    if(await absent(response)) return null;
    if (!response.ok) throw Error('ledger read failed');
    const blob=await response.json();
    const cipher=createDecipheriv('aes-256-gcm',this.key,Buffer.from(blob.iv,'base64'));
    cipher.setAAD(Buffer.from(path));
    cipher.setAuthTag(Buffer.from(blob.tag,'base64'));
    return JSON.parse(Buffer.concat([cipher.update(Buffer.from(blob.data,'base64')),cipher.final()]).toString('utf8'));
  }
  async first(path,record) {
    const iv=randomBytes(12), cipher=createCipheriv('aes-256-gcm',this.key,iv);
    cipher.setAAD(Buffer.from(path));
    const bytes=Buffer.concat([cipher.update(JSON.stringify(record),'utf8'),cipher.final()]);
    const blob={iv:iv.toString('base64'),tag:cipher.getAuthTag().toString('base64'),data:bytes.toString('base64')};
    const r=await fetchStorage(this.settings,'object/'+bucket+'/'+path,{method:'POST',headers:{'x-upsert':'false','cache-control':'no-store'},body:JSON.stringify(blob)});
    if(r.ok) return record;
    if([400,409].includes(r.status)) {
      const winner=await this.read(path);
      if(winner) return winner;
    }
    throw Error('ledger write failed');
  }
}
let cached=null;
export async function service(settings) {
  if(!settings.database) throw Error('no database');
  if(!cached) {
    cached=(async()=>{
      const ledger=new Ledger(settings);
      await ledger.ready();
      const path='service/receipt-v1.json';
      let info=await ledger.read(path);
      if(!info) {
        const pair=generateKeyPairSync('rsa',{modulusLength:2048});
        info=await ledger.first(path,{pkcs8:pair.privateKey.export({format:'pem',type:'pkcs8'})});
      }
      const key=createPrivateKey(info.pkcs8);
      return {ledger,key,publicKey:createPublicKey(key).export({format:'pem',type:'spki'})};
    })().catch(e=>{cached=null;throw e});
  }
  return cached;
}
export function deviceId(request) {
  const token=request.headers.get('authorization')?.match(/^Bearer ([0-9a-f]{64})$/)?.[1];
  return token?digest(token):null;
}
export function signedGrant(key,owner,hero,now=Date.now()) {
  const receipt=['qs1',owner,hero,Math.floor((now+30*day)/1000)].join('|');
  return {hero,receipt,signature:sign('RSA-SHA256',Buffer.from(receipt),key).toString('base64')};
}
export function signedProductGrant(key,owner,product,now=Date.now()) {
  if(!isProduct(product))throw Error('invalid game product');
  // Like qs1, the signed *offline proof* is renewed when synchronizing.
  // Entitlements stay in the merchant ledger until a confirmed refund.
  const receipt=['qsp1',owner,product,'XTR',products[product].amount,Math.floor((now+30*day)/1000)].join('|');
  return {product,receipt,signature:signature(key,receipt)};
}
export function productOffer(id,enabled) {
  return {enabled:Boolean(enabled),method:'stars',currency:'XTR',amount:products[id].amount};
}
export function signedProductInvoice(key,order,username,now=Date.now()) {
  const {id,owner,product,amount,method}=order;
  if(!isProduct(product)||method!=='stars'||amount!==products[product].amount)throw Error('invalid game order');
  const url='https://t.me/'+username+'?start='+id;
  const expires=Math.floor(now/1000)+900;
  const content=['qsi1',owner,product,'XTR',amount,id,expires,url].join('|');
  return {product,order:id,method,currency:'XTR',amount,url,expires,signature:signature(key,content)};
}
export async function newProductOrder(ledger,owner,request) {
  const {product,method,currency,amount}=request;
  if(!isProduct(product)||method!=='stars'||currency!=='XTR'||amount!==products[product].amount)return null;
  const slot=await grantSlot(ledger,owner,product);
  if(slot.item)return null;
  const id=orderId(owner,product,method,slot.path);
  return ledger.first(orderPath(id),{id,owner,product,method,amount:products[product].amount,created:Date.now()});
}
export function orderId(owner,hero,method,seed) {
  return 'qs_'+digest([owner,hero,method,seed].join('|')).slice(0,32);
}
const orderPath=id=>'orders/'+id+'.json';
const payerPath=id=>'payer/'+id+'.json';
const refundPath=charge=>'refunds/'+digest(charge)+'.json';

export async function grantSlot(ledger,owner,hero) {
  let slot='first';
  for(let depth=0;depth<128;depth++){
    const path='access/'+owner+'/'+hero+'/'+slot+'.json';
    const item=await ledger.read(path);
    if(!item) return {path,item:null};
    if(!await ledger.read(refundPath(item.charge))) return {path,item};
    slot=digest(item.charge);
  }
  throw Error('entitlement history requires review');
}
export async function credit(ledger,order,charge) {
  if(await ledger.read(refundPath(charge))) return 'refunded';
  const {path,item}=await grantSlot(ledger,order.owner,order.product??order.hero);
  // A stale invoice from a refunded product generation cannot revive access.
  if(order.product && order.id!==orderId(order.owner,order.product,'stars',path))return 'duplicate';
  const winner=item||await ledger.first(path,{charge,order:order.id,method:order.method});
  return winner.charge===charge?'paid':'duplicate';
}
export async function newOrder(ledger,owner,hero,method) {
  if(!pretty(hero) || !['stars','yoomoney'].includes(method)) return null;
  const slot=await grantSlot(ledger,owner,hero);
  if(slot.item) return null;
  // Each entitlement generation has one pending order per method, including across retries.
  const id=orderId(owner,hero,method,slot.path);
  return ledger.first(orderPath(id),{id,owner,hero,method,created:Date.now()});
}
export async function readOrder(ledger,id) {
  return idPattern.test(id)?ledger.read(orderPath(id)):null;
}
export async function handleGameUpdate(settings,update,connect=service,bot=telegram) {
  const msg=update.message;
  const query=update.pre_checkout_query;
  const paid=msg?.successful_payment;
  const refunded=msg?.refunded_payment;
  const command=typeof msg?.text==='string'?msg.text.trim().match(/^\/start(?:@\w+)?\s+(qs_[a-f0-9]{32})$/):null;
  const id=query?.invoice_payload||paid?.invoice_payload||refunded?.invoice_payload||command?.[1];
  if(typeof id!=='string'||!idPattern.test(id)) return false;
  const payer=query?.from?.id||msg?.from?.id;
  if(!Number.isSafeInteger(payer) || (!query && (msg?.chat?.type!=='private'||msg?.chat?.id!==payer))) return true;
  const {ledger}=await connect(settings);
  const order=await readOrder(ledger,id);
  const sku=order?.product;
  const product=isProduct(sku)?products[sku]:null;
  const valid=order?.method==='stars' && (sku===undefined ? pretty(order.hero)
    : Boolean(product && !order.hero && product.amount===order.amount && order.id===id));
  const price=product?.amount??starPrice;
  const isOpen=async()=>{
    if(!valid)return false;
    const slot=await grantSlot(ledger,order.owner,sku??order.hero);
    return !slot.item && (!product||id===orderId(order.owner,sku,'stars',slot.path));
  };
  const send=(text)=>bot(settings.token,'sendMessage',{chat_id:payer,text});
  if(query) {
    const bound=valid?await ledger.read(payerPath(id)):null;
    const open=await isOpen();
    const ok=Boolean(settings.available && open && bound?.payer===payer && query.currency==='XTR' && query.total_amount===price);
    await bot(settings.token,'answerPreCheckoutQuery',{pre_checkout_query_id:query.id,ok,...(ok?{}:{error_message:'Этот заказ сейчас недоступен. Откройте магазин игры заново.'})}).catch(e=>{if(e.code!=='expired_query')throw e});
    return true;
  }
  if(refunded || paid) {
    const charge=refunded||paid;
    if(!valid || charge.currency!=='XTR' || charge.total_amount!==price || typeof charge.telegram_payment_charge_id!=='string' || !charge.telegram_payment_charge_id) throw Error('game payment requires review');
    const bound=await ledger.read(payerPath(id));
    if(bound?.payer!==payer) throw Error('unexpected game payee');
    const ref='tg:'+charge.telegram_payment_charge_id;
    if(refunded) await ledger.first(refundPath(ref),{id});
    else if(await credit(ledger,order,ref)==='duplicate') {
      await bot(settings.token,'refundStarPayment',{user_id:payer,telegram_payment_charge_id:charge.telegram_payment_charge_id}).catch(e=>{if(e.code!=='already_refunded')throw e});
      await ledger.first(refundPath(ref),{id});
    }
    return true;
  }
  if(!settings.available || !await isOpen()) {
    await send('Заказ закрыт или оплата временно недоступна. Вернитесь в «Тихую смену».');return true;
  }
  const bound=await ledger.first(payerPath(id),{payer});
  if(bound.payer!==payer) {await send('Этот заказ привязан к другому аккаунту Telegram.');return true;}
  const title='«Тихая смена» · '+(product?.name??catalog[order.hero]);
  if(product){
    const description=product.description+' Разовая покупка для профиля, создавшего заказ. После оплаты вернитесь в игру. Поддержка: /paysupport.';
    await bot(settings.token,'sendInvoice',{chat_id:payer,title,description,payload:id,start_parameter:id,provider_token:'',currency:'XTR',prices:[{label:title,amount:price}]});
    return true;
  }
  await bot(settings.token,'sendInvoice',{chat_id:payer,title,description:'Постоянный доступ к персонажу в профиле игры, создавшем заказ. После оплаты вернитесь в игру. Поддержка: /paysupport.',payload:id,start_parameter:id,provider_token:'',currency:'XTR',prices:[{label:title,amount:starPrice}]});
  return true;
}

async function yooApi(token,path,params={}) {
  const r=await fetch('https://yoomoney.ru/api/'+path,{method:'POST',headers:{authorization:'Bearer '+token},body:new URLSearchParams(params),redirect:'error',signal:AbortSignal.timeout(3800)});
  if(!r.ok) throw Error('wallet unavailable');
  const data=await r.json();
  if(data.error) throw Error('wallet authorization unavailable');
  return data;
}
let yooCheck={at:0,valid:false};
export async function walletReady() {
  const token=process.env.QUIET_SHIFT_YOOMONEY_READ_TOKEN;
  if(!token) return false;
  if(Date.now()-yooCheck.at<60000)return yooCheck.valid;
  try {
    const [account,history]=await Promise.all([yooApi(token,'account-info'),yooApi(token,'operation-history',{type:'deposition',label:'qs_readiness_check',records:'1'})]);
    yooCheck={at:Date.now(),valid:account.account===wallet && Array.isArray(history.operations)};
  }catch{yooCheck={at:Date.now(),valid:false};}
  return yooCheck.valid;
}
export async function syncWallet(ledger,owner,hero) {
  const slot=await grantSlot(ledger,owner,hero);
  if(slot.item || !process.env.QUIET_SHIFT_YOOMONEY_READ_TOKEN)return;
  const order=await readOrder(ledger,orderId(owner,hero,'yoomoney',slot.path));
  if(!order) return;
  const history=await yooApi(process.env.QUIET_SHIFT_YOOMONEY_READ_TOKEN,'operation-history',{type:'deposition',label:order.id,records:'50'});
  for(const op of history.operations||[]) {
    // PC Quickpay deducts the 1% recipient fee; the published example truncates to kopecks.
    const netKopecks=Math.floor(rubles*10000/101);
    const kopecks=Math.round(Number(op.amount)*100);
    if(op.status!=='success'||op.type!=='incoming-transfer'||op.direction!=='in'||op.label!==order.id||
       ![netKopecks,Math.round(rubles*10000/101)].includes(kopecks)||typeof op.operation_id!=='string'||!op.operation_id)continue;
    await credit(ledger,order,'ym:'+op.operation_id);
    break;
  }
}
export function walletPage(order) {
  const url=site+'/api/qs-store?returned=1';
  const body='<!doctype html><html lang="ru"><meta charset="utf-8"><meta name="viewport" content="width=device-width,initial-scale=1"><title>Тихая смена · ЮMoney</title><main><h1>'+catalog[order.hero]+'</h1><p>Персонаж игры «Тихая смена»</p><form method="post" action="https://yoomoney.ru/quickpay/confirm">'+Object.entries({receiver:wallet,label:order.id,'quickpay-form':'button',paymentType:'PC',sum:rubles.toFixed(2),successURL:url}).map(([k,v])=>'<input type="hidden" name="'+k+'" value="'+v+'">').join('')+'<button>Оплатить 2 000 ₽ кошельком ЮMoney</button></form><p>После оплаты вернитесь в игру.</p></main></html>';
  return new Response(body,{headers:{'content-type':'text/html; charset=utf-8','cache-control':'no-store','referrer-policy':'no-referrer','content-security-policy':"default-src 'none'; form-action https://yoomoney.ru; frame-ancestors 'none'; base-uri 'none'"}});
}
