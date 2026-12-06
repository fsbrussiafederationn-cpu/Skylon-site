import {json} from '../server/telegram-stars.mjs';
import {profileDatabase} from '../server/profile-database.mjs';
import {isLegacyAdmin} from '../web/admin-access.js';

const uuid = /^[a-f0-9]{8}(?:-[a-f0-9]{4}){3}-[a-f0-9]{12}$/i;
const alias = /^[a-z0-9_]{1,32}$/;
const bearer = /^Bearer [a-zA-Z0-9_-]+\.[a-zA-Z0-9_-]+\.[a-zA-Z0-9_-]+$/;
const bucket = 'skylon-collectible-usernames-v1';
const normalize = value => typeof value === 'string' ? value.trim().replace(/^@/, '').toLowerCase() : '';
const nameKey = name => 'names/' + name + '.json';
const membershipKey = (id, name) => 'owners/' + id + '/' + name + '.json';

async function missing(response) {
  if (response.status === 404) return true;
  if (response.status !== 400) return false;
  const error = await response.clone().json().catch(() => ({}));
  return String(error.statusCode) === '404' || /not.?found|does not exist|no.?such.?(?:bucket|key)/i.test([error.error,error.message,error.code].join(' '));
}

class DependencyError extends Error {
  constructor(stage,status) { super(stage); this.stage=stage; this.status=status; }
}

export default {
  async fetch(request) {
    const url = new URL(request.url);
    if (!['GET','POST'].includes(request.method)) return json({},405,{allow:'GET, POST'});
    if (request.headers.has('origin') && request.headers.get('origin') !== url.origin) return json({error:'forbidden'},403);
    const authorization = request.headers.get('authorization') || '';
    if (authorization.length > 8000 || !bearer.test(authorization)) return json({error:'auth'},401);
    const db = profileDatabase();
    if (!db) return json({error:process.env.VERCEL_ENV === 'preview' ? 'preview_config' : 'service_config'},503);
    const caller = {apikey:db.publicKey,authorization};
    const service = {apikey:db.serviceKey};
    if (!db.serviceKey.startsWith('sb_secret_')) service.authorization = 'Bearer ' + db.serviceKey;

    const stages = new WeakMap();
    async function upstream(path, headers, method = 'GET', data) {
      const stage = path.startsWith('/storage/') ? 'registry' : path.startsWith('/auth/') ? 'session' : 'database';
      try {
        const response = await fetch(db.url + path, {
          method, headers:{...headers,'content-type':'application/json'}, body:data === undefined ? undefined : JSON.stringify(data),
          cache:'no-store', redirect:'error', signal:AbortSignal.timeout(11000)
        });
        stages.set(response,stage);
        return response;
      } catch { throw new DependencyError(stage,0); }
    }
    const rpc = (name, data) => upstream('/rest/v1/rpc/' + name,caller,'POST',data);
    const storage = (path, method, data, headers) => upstream('/storage/v1/' + path,{...service,...headers},method,data);
    const denied = status => json({error:status === 401 ? 'auth' : 'forbidden'},status === 401 ? 401 : 403);
    const requireOk = async response => {
      if (!response.ok) throw new DependencyError(stages.get(response),response.status);
      return response.json();
    };

    async function privateBucket(create) {
      let response = await storage('bucket/' + bucket);
      if (await missing(response)) {
        if (!create) return false;
        const made = await storage('bucket','POST',{id:bucket,name:bucket,public:false,file_size_limit:4096,allowed_mime_types:['application/json']});
        if (!made.ok && ![400,409].includes(made.status)) throw new DependencyError('registry',made.status);
        response = await storage('bucket/' + bucket);
      }
      if ((await requireOk(response)).public !== false) throw new DependencyError('registry',0);
      return true;
    }

    async function readClaim(name) {
      const response = await storage('object/authenticated/' + bucket + '/' + nameKey(name) + '?v=' + Date.now());
      if (await missing(response)) return null;
      const record = await requireOk(response);
      if (record.name !== name || !uuid.test(record.ownerId) || !Number.isFinite(Date.parse(record.issuedAt))) throw Error('invalid record');
      return record;
    }
    async function insertOnly(path, record) {
      const res = await storage('object/' + bucket + '/' + path,'POST',record,{'x-upsert':'false','cache-control':'no-cache'});
      if (res.ok) return true;
      if (res.status === 409) return false;
      if (res.status === 400) {
        const value = await res.json().catch(() => ({}));
        if (/duplicate|already exists|alreadyexists/i.test([value.error,value.code,value.message].join(' '))) return false;
      }
      throw new DependencyError('registry',res.status);
    }

    try {
      if (request.method === 'GET') {
        const id = (url.searchParams.get('id') || '').toLowerCase();
        const cursor = url.searchParams.get('cursor');
        if (!uuid.test(id) || (cursor !== null && !/^(?:0|[1-9][0-9]{0,8})$/.test(cursor))) return json({error:'invalid'},400);
        const visible = await rpc('get_public_profile',{uid:id});
        if ([401,403].includes(visible.status)) return denied(visible.status);
        const profile = await requireOk(visible);
        const empty = cursor === null ? {aliases:[]} : {aliases:[],nextCursor:null};
        if (!profile || !Object.hasOwn(profile,'nickname')) return cursor === null ? json(empty) : json({error:'profile'},404);
        if (!await privateBucket(false)) return json(empty);
        const aliases = [];
        const prefix = 'owners/' + id;
        const limit = 40;
        for (let offset = Number(cursor); ; offset += limit) {
          const listed = await requireOk(await storage('object/list/' + bucket,'POST',{prefix,limit,offset,sortBy:{column:'name',order:'asc'}}));
          if (!Array.isArray(listed)) throw Error('registry list failed');
          const names = listed.map(row => row.name?.match(/^([a-z0-9_]{1,32})\.json$/)?.[1]).filter(Boolean);
          const claims = await Promise.all(names.map(readClaim));
          for (const claim of claims) if (claim?.ownerId === id) aliases.push({name:claim.name,issuedAt:claim.issuedAt});
          if (cursor !== null) return json({aliases,nextCursor:listed.length === limit ? offset + limit : null});
          if (listed.length < limit) break;
        }
        return json({aliases});
      }

      if (!request.headers.get('content-type')?.includes('application/json')) return json({error:'invalid'},415);
      const body = await request.json().catch(() => null);
      const name = normalize(body?.name);
      if (!alias.test(name)) return json({error:'invalid'},400);
      if (url.searchParams.get('action') === 'primary') {
        if (name.length < 5) return json({error:'invalid'},400);
        const viewer = await upstream('/auth/v1/user',caller);
        if ([401,403].includes(viewer.status)) return denied(viewer.status);
        const account = await requireOk(viewer);
        if (!uuid.test(account.id)) return denied(403);
        if (await privateBucket(false)) {
          const claim = await readClaim(name);
          if (claim && claim.ownerId !== account.id) return json({error:'taken'},409);
        }
        const result = await rpc('skylon_set_username',{new_name:body.name.trim().replace(/^@/,'')});
        if (result.ok) return json({ok:true});
        const error = await result.json().catch(() => ({}));
        if (error.code === '23505') return json({error:'taken'},409);
        if ([401,403].includes(result.status)) return denied(result.status);
        return json({error:'rename'},result.status < 500 ? 400 : 503);
      }

      const id = typeof body.profileId === 'string' ? body.profileId.toLowerCase() : '';
      if (!uuid.test(id)) return json({error:'invalid'},400);
      const viewer = await upstream('/auth/v1/user',caller);
      if ([401,403].includes(viewer.status)) return denied(viewer.status);
      const actor = await requireOk(viewer);
      if (!uuid.test(actor.id)) return denied(403);
      const legacy = isLegacyAdmin(actor);
      // The Auth server has already verified this exact token before its assurance level is used.
      if (legacy && actor.factors?.some(factor => factor.status === 'verified')) {
        const claims = JSON.parse(Buffer.from(authorization.split('.')[1],'base64url').toString('utf8'));
        if (claims.aal !== 'aal2' || claims.sub !== actor.id) return denied(403);
      }
      async function canIssue() {
        const permission = await rpc(legacy ? 'is_admin' : 'skylon_dev_allowed',{});
        if ([401,403].includes(permission.status)) return false;
        return await requireOk(permission) === true;
      }
      if (!await canIssue()) return denied(403);

      const match = new URLSearchParams({select:'id,username',username:'ilike.' + name.replace(/_/g,'\\_')});
      async function takenByOtherPrimary() {
        const rows = await requireOk(await upstream('/rest/v1/profiles?' + match,service));
        if (!Array.isArray(rows)) throw Error('primary lookup failed');
        return rows.some(user => normalize(user.username) === name && user.id !== id);
      }
      const [users, taken] = await Promise.all([
        upstream('/rest/v1/profiles?select=id&id=eq.' + id, service).then(requireOk), takenByOtherPrimary()
      ]);
      if (!Array.isArray(users) || !users.some(user => user.id === id)) return json({error:'profile'},404);
      if (taken) return json({error:'taken'},409);
      await privateBucket(true);
      // Publish the index first. A partial write is invisible until a matching global claim exists.
      await insertOnly(membershipKey(id,name),{name});
      const proposed = {name,ownerId:id,issuedAt:new Date().toISOString(),issuerId:actor.id};
      const [stillAllowed, nowTaken] = await Promise.all([canIssue(),takenByOtherPrimary()]);
      if (!stillAllowed) return denied(403);
      if (nowTaken) return json({error:'taken'},409);
      const won = await insertOnly(nameKey(name),proposed);
      const claim = won ? proposed : await readClaim(name);
      if (!claim) throw Error('claim unavailable');
      if (claim.ownerId !== id) return json({error:'taken'},409);
      return json({alias:{name,issuedAt:claim.issuedAt}},won ? 201 : 200);
    } catch (error) {
      const stage = error instanceof DependencyError ? error.stage : 'service';
      console.warn('Collectible name request failed',stage,error instanceof DependencyError ? error.status : 0);
      return json({error:stage + '_unavailable'},503);
    }
  }
};
