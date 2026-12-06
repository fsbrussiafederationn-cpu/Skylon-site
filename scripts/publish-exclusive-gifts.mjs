import {pathToFileURL} from 'node:url';
import {profileDatabase} from '../server/profile-database.mjs';
import {exclusiveEditions} from '../web/exclusive-gifts.js';

const production = 'https://tecqxmhcahupuwxqphqg.supabase.co';
// The legacy Gold checkout requires an integer supply and allocates integer serials.
const maxSerial = 2_147_483_647;
const catalog = Object.values(exclusiveEditions).map(({code,name,price}) => ({
  code, name, price, rarity:'Immortal', supply:maxSerial, sold:0
}));

export async function publishExclusiveGifts() {
  if (process.env.VERCEL_ENV !== 'production') return {status:'skipped'};
  const db = profileDatabase();
  if (db?.url !== production) return {status:'configuration'};

  const headers = {apikey:db.serviceKey, 'content-type':'application/json'};
  if (!db.serviceKey.startsWith('sb_secret_')) headers.authorization = 'Bearer ' + db.serviceKey;
  const url = production + '/rest/v1/skylon_gift_catalog';
  const filter = new URLSearchParams({select:'*',code:'in.(' + catalog.map(row=>row.code).join(',') + ')'});
  const read = () => fetch(url + '?' + filter, {
    headers, redirect:'error', cache:'no-store', signal:AbortSignal.timeout(15000)
  });
  async function errorStatus(response,stage) {
    const body = await response.json().catch(()=>({}));
    const code = typeof body?.code === 'string' && /^[A-Z0-9_]{1,16}$/i.test(body.code) ? body.code : 'unknown';
    return {status:stage,http:response.status,code};
  }
  function matches(saved,release) {
    return saved.name === release.name && saved.rarity === release.rarity &&
      Number(saved.price) === release.price && Number(saved.supply) === maxSerial &&
      saved.release_price_sc == null && Number.isSafeInteger(Number(saved.sold)) &&
      Number(saved.sold) >= 0 && Number(saved.sold) <= maxSerial;
  }

  try {
    const response = await read();
    let current = [];
    if (response.ok) {
      current = await response.json();
    } else {
      const error = await errorStatus(response,'catalog_read');
      // PostgreSQL grants SELECT and INSERT separately. This path still uses
      // the same release role and the same non-overwriting catalog insert.
      if (error.http !== 403 || error.code !== '42501') return error;
    }
    if (!Array.isArray(current)) return {status:'invalid_catalog'};
    const missing = [];
    for (const release of catalog) {
      const saved = current.find(row=>row.code===release.code);
      if (!saved) missing.push(release);
      else if (!matches(saved,release)) return {status:'catalog_conflict',code:release.code};
    }
    if (!missing.length) return {status:'ready',count:catalog.length};

    // Insert one batch with DO NOTHING on conflict. Releases never write back a sold counter.
    const inserted = await fetch(url + '?on_conflict=code',{
      method:'POST', headers:{...headers,Prefer:'resolution=ignore-duplicates,return=minimal'},
      body:JSON.stringify(missing), redirect:'error', cache:'no-store', signal:AbortSignal.timeout(15000)
    });
    if (!inserted.ok) {
      const error = await errorStatus(inserted,'catalog_insert');
      if (error.http === 403 && error.code === '42501') error.status = 'catalog_insert_forbidden';
      return error;
    }
    const check = await read();
    if (!check.ok) return errorStatus(check,'catalog_write_accepted_unverified');
    const rows = await check.json();
    const ready = Array.isArray(rows) && catalog.every(release=>rows.some(row=>row.code===release.code && matches(row,release)));
    return {status:ready ? 'ready' : 'incomplete',count:ready ? catalog.length : undefined};
  } catch (error) {
    return {status:error.name==='TimeoutError' ? 'catalog_timeout' : 'catalog_connection'};
  }
}

if (process.argv[1] && import.meta.url === pathToFileURL(process.argv[1]).href) {
  const result = await publishExclusiveGifts();
  console.log('Exclusive gift catalog',JSON.stringify(result));
  if (process.argv.includes('--strict') && !['ready','skipped'].includes(result.status)) process.exitCode=1;
}
