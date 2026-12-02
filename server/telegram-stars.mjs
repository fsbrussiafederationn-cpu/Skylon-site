export const site = 'https://skylon-orpin.vercel.app';
export const botNamePattern = /^[a-z][a-z0-9_]{1,28}bot$/i;
export const botTokenPattern = /^\d+:[a-z0-9_-]+$/i;
export const webhookSecretPattern = /^[a-z0-9_-]{1,256}$/i;
export const orderPattern = /^sc_([0-9a-f]{8}-(?:[0-9a-f]{4}-){3}[0-9a-f]{12})$/i;
export const promoOrderPattern = /^pc_([0-9a-f]{8}-(?:[0-9a-f]{4}-){3}[0-9a-f]{12})$/i;
export const rulerOrderPattern = /^rc_([0-9a-f]{8}-(?:[0-9a-f]{4}-){3}[0-9a-f]{12})$/i;

export function readSettings() {
  const {
    SUPABASE_URL: databaseUrl,
    SUPABASE_SERVICE_ROLE_KEY: databaseKey,
    TELEGRAM_STARS_BOT_TOKEN: rawToken,
    TELEGRAM_STARS_BOT_USERNAME: rawUsername,
    TELEGRAM_STARS_WEBHOOK_SECRET: secret,
    TELEGRAM_STARS_ENABLED: enabled
  } = process.env;
  const token=rawToken?.trim();
  const username=rawUsername?.trim().replace(/^@/,'');
  const database = /^https:\/\/[a-z\d-]+\.supabase\.co\/?$/i.test(databaseUrl||'') && Boolean(databaseKey);
  const botTokenValid=botTokenPattern.test(token||'');
  const secretValid=webhookSecretPattern.test(secret||'');
  return {
    databaseUrl: databaseUrl?.replace(/\/$/,''),
    databaseKey,
    token,
    username,
    secret,
    database,
    botTokenValid,
    secretValid,
    available: botTokenValid && secretValid && database && botNamePattern.test(username||'') && enabled==='true'
  };
}

export function json(data, status=200, headers={}) {
  return Response.json(data,{status,headers:{'cache-control':'no-store',...headers}});
}

export async function telegram(token, method, data={}) {
  let response;
  try {
    response=await fetch('https://api.telegram.org/bot'+token+'/'+method,{
      method:'POST',
      headers:{'content-type':'application/json'},
      body:JSON.stringify(data),
      signal:AbortSignal.timeout(3500)
    });
  } catch {
    // The request URL contains the bot token. Keep it out of errors and logs.
    throw new Error('Telegram request failed: '+method);
  }
  const body=await response.json().catch(()=>null);
  if (!response.ok || !body?.ok) {
    const error=new Error('Telegram rejected '+method+' ('+response.status+')');
    if (method==='answerPreCheckoutQuery' && body?.error_code===400 &&
        /query is too old|query id is invalid/i.test(body.description||'')) error.code='expired_query';
    if (method==='refundStarPayment' && body?.error_code===400 &&
        /charge_already_refunded|payment (?:has )?already been refunded/i.test(body.description||'')) {
      error.code='already_refunded';
    }
    throw error;
  }
  return body.result;
}

function supabaseHeaders(settings, accessToken) {
  const {databaseKey}=settings;
  const headers={apikey:databaseKey,'content-type':'application/json'};
  if (accessToken) headers.authorization='Bearer '+accessToken;
  else if (!databaseKey.startsWith('sb_secret_')) headers.authorization='Bearer '+databaseKey;
  return headers;
}

export async function viewer(request, settings) {
  const token=request.headers.get('authorization')?.match(/^Bearer (\S+)$/i)?.[1];
  if (!token) return null;
  const response=await fetch(settings.databaseUrl+'/auth/v1/user',{
    headers:supabaseHeaders(settings,token),
    signal:AbortSignal.timeout(2800)
  });
  if (response.status===401 || response.status===403) return null;
  if (!response.ok) throw new Error('Supabase authentication failed');
  const user=await response.json();
  if (!user?.id) return null;
  // GoTrue has already validated this access token and returned the account's factors.
  if (user.factors?.some(factor => factor.status==='verified')) {
    try {
      const claims=JSON.parse(Buffer.from(token.split('.')[1], 'base64url').toString('utf8'));
      if (claims.aal!=='aal2') return null;
    } catch { return null; }
  }
  return user.id;
}

export async function database(settings, method, args={}) {
  const response=await fetch(settings.databaseUrl+'/rest/v1/rpc/'+method,{
    method:'POST',
    headers:supabaseHeaders(settings),
    body:JSON.stringify(args),
    signal:AbortSignal.timeout(2800)
  });
  if (!response.ok) throw new Error('Supabase rejected '+method+' ('+response.status+')');
  return response.json();
}

export async function registerBot(settings) {
  const {token,username,secret}=settings;
  if (!botNamePattern.test(username||'')) throw new Error('Telegram bot username is missing');
  const bot=await telegram(token,'getMe');
  if (bot.username?.toLowerCase()!==username.toLowerCase()) throw new Error('Telegram bot username does not match');
  const url=site+'/api/telegram-stars-webhook';
  const current=await telegram(token,'getWebhookInfo');
  if (current.url && current.url!==url) throw new Error('Telegram bot already has a different webhook');
  await telegram(token,'setMyCommands',{commands:[
    {command:'start',description:'Открыть заказ SKYLON'},
    {command:'paysupport',description:'Помощь с оплатой'},
    {command:'terms',description:'Условия покупки SKYLON'}
  ]});
  await telegram(token,'setWebhook',{
    url,secret_token:secret,allowed_updates:['message','pre_checkout_query']
  });
  const result=await telegram(token,'getWebhookInfo');
  if (result.url!==url) throw new Error('Telegram did not confirm the webhook');
  return {ok:true,username:bot.username};
}
