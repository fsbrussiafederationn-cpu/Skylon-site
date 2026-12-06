import {json} from '../server/telegram-stars.mjs';

const uuid = /^[a-f0-9]{8}(?:-[a-f0-9]{4}){3}-[a-f0-9]{12}$/i;
const project = /^https:\/\/[a-z0-9-]+\.supabase\.co\/?$/i;
const bearer = /^Bearer [A-Za-z0-9_-]+\.[A-Za-z0-9_-]+\.[A-Za-z0-9_-]+$/i;

export default {
  async fetch(request) {
    if (request.method !== 'GET') return json({},405,{allow:'GET'});
    const id = new URL(request.url).searchParams.get('id') || '';
    const authorization = request.headers.get('authorization') || '';
    if (!uuid.test(id)) return json({},400);
    if (authorization.length > 8000 || !bearer.test(authorization)) return json({},401);

    const staged = process.env.VERCEL_ENV === 'preview';
    const url = staged ? process.env.SKYLON_PREVIEW_SUPABASE_URL : process.env.SUPABASE_URL;
    const serviceKey = staged ? process.env.SKYLON_PREVIEW_SUPABASE_SERVICE_ROLE_KEY : process.env.SUPABASE_SERVICE_ROLE_KEY;
    // The publishable key is the same public project key shipped in index.html.
    const siteKey = url?.replace(/\/$/, '') === 'https://tecqxmhcahupuwxqphqg.supabase.co'
      ? 'sb_publishable_6I_vruE3TLMGPddEdCs1Ww_hjsGfrcS' : null;
    const publicKey = staged ? process.env.SKYLON_PREVIEW_SUPABASE_KEY : process.env.SUPABASE_ANON_KEY || siteKey;
    if (!project.test(url || '') || !serviceKey || !publicKey || publicKey === serviceKey) return json({},503);
    const base = url.replace(/\/$/, '');
    try {
      // Check this account through the site's regular profile RPC under the visitor's session.
      const profile = await fetch(base + '/rest/v1/rpc/get_public_profile', {
        method:'POST',
        headers:{apikey:publicKey, authorization, 'content-type':'application/json'},
        body:JSON.stringify({uid:id}), redirect:'error', signal:AbortSignal.timeout(2200)
      });
      if (!profile.ok) return json({}, [401,403,404].includes(profile.status) ? profile.status : 503);
      const visible = await profile.json();
      if (!visible || Array.isArray(visible) || typeof visible !== 'object' || !Object.hasOwn(visible, 'nickname')) {
        return json({color:null});
      }

      const headers = {apikey:serviceKey};
      if (!serviceKey.startsWith('sb_secret_')) headers.authorization = 'Bearer ' + serviceKey;
      const account = await fetch(base + '/auth/v1/admin/users/' + id, {
        headers, redirect:'error', signal:AbortSignal.timeout(2200)
      });
      if (account.status === 404) return json({color:null});
      if (!account.ok) return json({},503);
      const record = await account.json();
      const value = record.user_metadata?.skylon_profile_color;
      return json({color:record.id === id && typeof value === 'string' && /^#[0-9a-f]{6}$/i.test(value) ? value.toLowerCase() : null});
    } catch {
      return json({},503);
    }
  }
};
