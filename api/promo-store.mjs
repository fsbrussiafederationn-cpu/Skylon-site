import { database, json, promoOrderPattern, readSettings, viewer } from '../server/telegram-stars.mjs';

export default {
  async fetch(request) {
    if (request.method!=='GET' && request.method!=='POST') return json({error:'method'},405,{allow:'GET, POST'});
    const settings=readSettings();
    if (!settings.available) return json({available:false},request.method==='GET'?200:503);
    try {
      const owner=await viewer(request,settings);
      if (!owner) return json({error:'auth'},401);
      const create=request.method==='POST';
      const result=await database(settings,'skylon_promo_store',{p_owner:owner,p_create:create});
      if (result.state==='profile') return json({error:'profile'},403);
      if (!create) return json({available:true,...result,orders:result.orders.map(order=>({
        ...order,url:order.state==='pending'?startLink(settings.username,order.id):null
      }))});
      if (['sold_out','checkout'].includes(result.state)) return json({error:result.state},409);
      if (result.state!=='ready' || !promoOrderPattern.test('pc_'+result.id)) return json({error:'unavailable'},503);
      return json({id:result.id,url:startLink(settings.username,result.id)},201);
    } catch (error) {
      console.error('Promo store:',error.message);
      return json({available:false,error:'unavailable'},503);
    }
  }
};

function startLink(bot,id) {
  return 'https://t.me/'+bot+'?start=pc_'+id;
}
