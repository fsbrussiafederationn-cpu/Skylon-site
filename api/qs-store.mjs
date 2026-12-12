import { readSettings,site } from '../server/telegram-stars.mjs';
import { products,productOffer,signedProductGrant,signedProductInvoice,newProductOrder,catalog,deviceId,grantSlot,newOrder,readOrder,service,signedGrant,syncWallet,walletPage,walletReady } from '../server/quiet-shift-store.mjs';

const cors={
  'access-control-allow-origin':'*','access-control-allow-methods':'GET, POST, OPTIONS',
  'access-control-allow-headers':'authorization, content-type','cache-control':'no-store'
};
const json=(data,status=200)=>Response.json(data,{status,headers:cors});
export default {
  async fetch(request) {
    if(request.method==='OPTIONS')return new Response(null,{status:204,headers:cors});
    if(!['GET','POST'].includes(request.method))return json({error:'method'},405);
    try {
      const settings=readSettings();
      const url=new URL(request.url);
      if(request.method==='GET' && url.searchParams.has('returned'))return new Response('Вернитесь в «Тихую смену». Игра проверит поступление оплаты в ЮMoney.',{headers:{'content-type':'text/plain; charset=utf-8','cache-control':'no-store'}});
      const store=await service(settings);
      const available={yoomoney:await walletReady(),stars:settings.available};
      if(request.method==='GET' && url.searchParams.has('checkout')){
        if(!available.yoomoney)return json({error:'unavailable'},503);
        const order=await readOrder(store.ledger,url.searchParams.get('checkout'));
        if(!order||order.method!=='yoomoney')return json({error:'order'},404);
        if((await grantSlot(store.ledger,order.owner,order.hero)).item)return json({error:'already_owned'},409);
        return walletPage(order);
      }
      const owner=deviceId(request);
      if(request.method==='GET'){
        if(!owner && request.headers.has('authorization'))return json({error:'auth'},401);
        if(!owner)return json({available,public_key:store.publicKey});
        const result=await Promise.all(Object.keys(catalog).map(async hero=>{
          if(available.yoomoney) await syncWallet(store.ledger,owner,hero);
          return (await grantSlot(store.ledger,owner,hero)).item?signedGrant(store.key,owner,hero):null;
        }));
        const response={available,public_key:store.publicKey,owned:result.filter(Boolean)};
        if(url.searchParams.get('products')==='1'){
          const ids=Object.keys(products);
          const entitlements=await Promise.all(ids.map(async id=>
            (await grantSlot(store.ledger,owner,id)).item?signedProductGrant(store.key,owner,id):null
          ));
          response.products=Object.fromEntries(ids.map(id=>[id,productOffer(id,available.stars)]));
          response.owned_products=entitlements.filter(Boolean);
        }
        return json(response);
      }
      if(!owner)return json({error:'auth'},401);
      const body=await request.json().catch(()=>null);
      if(body && Object.hasOwn(body,'product')){
        const sku=body.product;
        if(typeof sku!=='string'||!Object.hasOwn(products,sku)||Object.hasOwn(body,'hero')||
           body.method!=='stars'||body.currency!=='XTR'||body.amount!==products[sku].amount)
          return json({error:'product'},400);
        if(!available.stars)return json({error:'unavailable',available},503);
        const order=await newProductOrder(store.ledger,owner,body);
        if(!order)return json({error:'already_owned'},409);
        return json(signedProductInvoice(store.key,order,settings.username),201);
      }
      if(!Object.hasOwn(catalog,body?.hero)||!['stars','yoomoney'].includes(body.method))return json({error:'product'},400);
      if(!available[body.method])return json({error:'unavailable',available},503);
      const order=await newOrder(store.ledger,owner,body.hero,body.method);
      if(!order)return json({error:'already_owned'},409);
      const checkout=body.method==='stars'?'https://t.me/'+settings.username+'?start='+order.id:site+'/api/qs-store?checkout='+order.id;
      return json({order:order.id,url:checkout},201);
    }catch(error){
      console.error('Quiet Shift store:',error.message);
      return json({error:'unavailable',available:{stars:false,yoomoney:false}},503);
    }
  }
};
