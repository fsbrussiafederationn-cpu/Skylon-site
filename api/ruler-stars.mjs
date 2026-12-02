import { database, json, readSettings, rulerOrderPattern, viewer } from '../server/telegram-stars.mjs';

const codes={pack:400,profile:403,limit:429,pending:409,owned:409,closed:503};

export default {
  async fetch(request) {
    if (request.method!=='POST') return json({error:'method'},405,{allow:'POST'});
    const settings=readSettings();
    if (!settings.available) return json({error:'unavailable'},503);
    try {
      const owner=await viewer(request,settings);
      if (!owner) return json({error:'auth'},401);
      const body=await request.json().catch(()=>null);
      if (!Number.isSafeInteger(body?.rc) || body.rc<0 || body.rc>5000) return json({error:'pack'},400);
      const order=await database(settings,'skylon_ruler_create',{p_user:owner,p_rc:body.rc});
      if (codes[order.state]) return json({error:order.state},codes[order.state]);
      const payload='rc_'+order.id;
      if (order.state!=='ready' || !rulerOrderPattern.test(payload)) return json({error:'unavailable'},503);
      return json({...order,url:'https://t.me/'+settings.username+'?start='+payload},201);
    } catch (error) {
      console.error('Ruler Stars checkout:',error.message);
      return json({error:'unavailable'},503);
    }
  }
};
