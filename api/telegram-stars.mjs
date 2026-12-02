import { database, json, orderPattern, readSettings, viewer } from '../server/telegram-stars.mjs';

export default {
  async fetch(request) {
    if (request.method!=='GET' && request.method!=='POST') {
      return json({error:'method'},405,{allow:'GET, POST'});
    }
    const settings=readSettings();
    if (!settings.available) return json({available:false},request.method==='GET'?200:503);
    try {
      const owner=await viewer(request,settings);
      if (!owner) return json({error:'auth'},401);

      if (request.method==='GET') {
        const [packs,orders]=await Promise.all([
          database(settings,'skylon_stars_catalog'),
          database(settings,'skylon_stars_history',{p_user:owner})
        ]);
        if (!Array.isArray(packs) || !packs.length || !Array.isArray(orders)) return json({available:false},503);
        return json({
          available:true,packs,
          orders:orders.map(order=>({
            ...order,
            url:order.state==='pending'?startLink(settings.username,order.id):null
          }))
        });
      }

      const body=await request.json().catch(()=>null);
      if (!Number.isSafeInteger(body?.sc)) return json({error:'pack'},400);
      const order=await database(settings,'skylon_stars_create',{p_user:owner,p_sc:body.sc});
      if (order.state==='pack') return json({error:'pack'},400);
      if (order.state==='profile') return json({error:'profile'},403);
      if (order.state==='limit') return json({error:'limit'},429);
      if (order.state!=='ready' || !orderPattern.test('sc_'+order.id)) return json({error:'unavailable'},503);
      return json({...order,url:startLink(settings.username,order.id)},201);
    } catch (error) {
      console.error('Telegram Stars store:',error.message);
      return json({available:false,error:'unavailable'},503);
    }
  }
};

function startLink(bot,id) {
  return 'https://t.me/'+bot+'?start=sc_'+id;
}
