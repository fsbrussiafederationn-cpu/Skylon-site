import {randomUUID} from 'node:crypto';

const expected = 'https://tecqxmhcahupuwxqphqg.supabase.co';
const bucket = 'skylon-collectible-usernames-v1';
const key = process.env.SUPABASE_SERVICE_ROLE_KEY?.trim();
const url = process.env.SUPABASE_URL?.trim().replace(/\/+$/, '');
const outcome = [];
function note(stage, status, code = '') {
  console.log(['alias-probe', stage, status, code].filter(Boolean).join(' '));
}
function check(stage, passed, status, code = '') {
  outcome.push(passed);
  note(stage, status, code);
  return passed;
}
async function call(path, method = 'GET', body, extra = {}) {
  const headers = {apikey:key, 'content-type':'application/json', ...extra};
  if (!key.startsWith('sb_secret_')) headers.authorization = 'Bearer ' + key;
  try {
    const response = await fetch(url + path, {headers, method,
      body:body === undefined ? undefined : JSON.stringify(body),
      redirect:'error', cache:'no-store', signal:AbortSignal.timeout(14000)});
    const raw = await response.text();
    let data = null;
    try { data = JSON.parse(raw); } catch {}
    const labels = [data?.code, data?.error].filter(v=>typeof v === 'string');
    const known = ['NoSuchBucket','NoSuchKey','BucketNotFound','ObjectNotFound','not_found','not found','NoSuchUpload',
      'Duplicate','ResourceAlreadyExists','BucketAlreadyExists','KeyAlreadyExists','Asset Already Exists',
      'InvalidKey','InvalidJWT','AccessDenied','Unauthorized','InvalidRequest','InvalidParameter','InvalidInput',
      'Forbidden','DatabaseError','InternalError','InternalServerError','invalid_jwt','PGRST301','PGRST302','42501','23505','42P01','42703','JWT expired','Invalid API key','InvalidMimeType'];
    const code = labels.find(label=>known.some(k=>k.toLowerCase()===label.toLowerCase())) || (response.ok?'':'unclassified');
    return {ok:response.ok, status:response.status, data, code};
  } catch (e) {
    return {ok:false,status:'network-failure',code:e.name==='TimeoutError'?'timeout':'network',data:null};
  }
}
function missing(r) {
  return r.status===404 || ([400,403].includes(r.status) && /no.?such.?bucket|bucket.?not.?found|bucket does not exist/i.test([r.data?.error,r.data?.code,r.data?.message].join(' ')));
}
async function main() {
  const configured = url === expected && typeof key==='string' && (key.startsWith('sb_secret_') || key.split('.').length===3);
  check('production-config',configured,configured?'ok':'invalid');
  if (!configured) return;
  const rest = await call('/rest/v1/profiles?select=id,username&limit=0');
  check('database-zero-rows',rest.ok && Array.isArray(rest.data) && rest.data.length===0,rest.status,rest.code);

  let info = await call('/storage/v1/bucket/'+bucket);
  note('bucket-initial',info.status,info.code);
  if (missing(info)) {
    const made = await call('/storage/v1/bucket','POST',{id:bucket,name:bucket,public:false,file_size_limit:4096,allowed_mime_types:['application/json']});
    note('bucket-provision',made.status,made.code);
    info = await call('/storage/v1/bucket/'+bucket);
  }
  if (!check('verified-private-bucket',info.ok && info.data?.public===false && info.data?.id===bucket,info.status,info.code)) return;

  const folder = 'probes/'+randomUUID();
  const keys = ['first','second'].map(label=>folder+'/'+label+'.json');
  const attempted=[];
  try {
    for (const [i, path] of keys.entries()) {
      const body = {probe:i+1};
      attempted.push(path);
      const write = await call('/storage/v1/object/'+bucket+'/'+path,'POST',body,{'x-upsert':'false','cache-control':'no-cache'});
      check('write-'+(i+1),write.ok,write.status,write.code);
      if (write.ok) {
        const read = await call('/storage/v1/object/authenticated/'+bucket+'/'+path+'?v='+Date.now());
        check('read-'+(i+1),read.ok && read.data?.probe===i+1,read.status,read.code);
      }
    }
    const list = await call('/storage/v1/object/list/'+bucket,'POST',{prefix:folder,limit:10,offset:0,sortBy:{column:'name',order:'asc'}});
    check('list-both',list.ok && Array.isArray(list.data) && keys.every(p=>list.data.some(r=>r.name===p.split('/').pop())),list.status,list.code);
  } finally {
    if (attempted.length) {
      const cleanup = await call('/storage/v1/object/'+bucket,'DELETE',{prefixes:attempted});
      check('clean-up',cleanup.ok,cleanup.status,cleanup.code);
    }
  }
}
await main();
const passed = outcome.length>=8 && outcome.every(Boolean);
note('aggregate',passed?'pass':'fail');
if (!passed) throw Error('SKYLON alias probe failed; see stage statuses above.');
