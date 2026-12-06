import {pathToFileURL} from 'node:url';
import {profileDatabase} from '../server/profile-database.mjs';

const origin = 'https://tecqxmhcahupuwxqphqg.supabase.co';
const bucket = 'skylon-collectible-usernames-v1';
const registryFormat = {format:'skylon-collectible-usernames',version:1};
const descriptor = bucket + '/meta/format-v1.json';

function codeFor(body) {
  if (body?.message === 'Invalid API key') return 'InvalidApiKey';
  const code = body?.code || body?.error_code || body?.error || '';
  return /^[a-z_0-9]{2,40}$/i.test(code) ? code : 'unclassified';
}
function absent(result) {
  return result.status === 404 || (result.status === 400 && (
    String(result.data?.statusCode) === '404' || /no.?such|not.?found/i.test([result.data?.error,result.data?.code,result.data?.message].join(' '))));
}
const summary = (r,ready,code) => ({ready,status:r.status,code:code || codeFor(r.data)});

export async function checkAliasRegistry(initialize = false) {
  if (process.env.VERCEL_ENV !== 'production') return {ready:false,configuration:'outside_production'};
  const db = profileDatabase();
  if (db?.url !== origin) return {ready:false,configuration:'invalid_project_configuration'};
  const storageHeaders = {apikey:db.serviceKey,'content-type':'application/json'};
  if (!db.serviceKey.startsWith('sb_secret_')) storageHeaders.authorization = 'Bearer ' + db.serviceKey;

  async function request(path, headers, method='GET', data) {
    try {
      const result = await fetch(origin + path, {method,headers,body:data && JSON.stringify(data),
        redirect:'error',cache:'no-store',signal:AbortSignal.timeout(12000)});
      return {ok:result.ok,status:result.status,data:await result.json().catch(()=>null)};
    } catch (error) {
      return {ok:false,status:0,data:{code:error.name === 'TimeoutError' ? 'timeout' : 'connection'}};
    }
  }
  const storage = (path, method, value, extra={}) => request('/storage/v1/' + path,{...storageHeaders,...extra},method,value);
  async function checkStore() {
    const bucketPath = 'bucket/' + bucket;
    let info = await storage(bucketPath);
    if (initialize && absent(info)) {
      const created = await storage('bucket','POST',{id:bucket,name:bucket,public:false,file_size_limit:4096,allowed_mime_types:['application/json']});
      info = await storage(bucketPath);
      if (!info.ok && !created.ok) return {...summary(created,false),stage:'provision'};
    }
    if (!info.ok || info.data?.public !== false || info.data?.id !== bucket) return {...summary(info,false),stage:'bucket'};
    const readPath = 'object/authenticated/' + descriptor + '?v=' + Date.now();
    let format = await storage(readPath);
    if (initialize && absent(format)) {
      const saved = await storage('object/' + descriptor,'POST',registryFormat,{'x-upsert':'false','cache-control':'no-cache'});
      format = await storage(readPath + '1');
      if (!format.ok && !saved.ok) return {...summary(saved,false),stage:'set_format'};
    }
    const matches = format.ok && format.data?.format === registryFormat.format && format.data?.version === registryFormat.version;
    return {...summary(format,matches,matches ? 'private_v1' : null),stage:'read_format'};
  }
  // The site reads profile rows under its normal user key. This release check requests zero rows.
  const filter = new URLSearchParams({select:'id,username',username:'ilike.registry_check',limit:'0'});
  const [rows,storageState] = await Promise.all([
    request('/rest/v1/profiles?' + filter,{apikey:db.publicKey}), checkStore()
  ]);
  const empty = rows.ok && Array.isArray(rows.data) && rows.data.length === 0;
  const profiles = summary(rows,empty,empty ? 'zero_rows' : null);
  return {ready:profiles.ready && storageState.ready,profiles,bucket:storageState};
}

if (process.argv[1] && import.meta.url === pathToFileURL(process.argv[1]).href) {
  const result = await checkAliasRegistry(process.argv.includes('--initialize'));
  console.log('Alias registry check', JSON.stringify(result));
  if (process.argv.includes('--strict') && !result.ready) process.exitCode = 1;
}
