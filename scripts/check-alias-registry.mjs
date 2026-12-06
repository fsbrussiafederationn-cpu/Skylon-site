import {pathToFileURL} from 'node:url';
import {profileDatabase} from '../server/profile-database.mjs';

// This deployment check must only send credentials to the production project.
const allowedOrigin = 'https://tecqxmhcahupuwxqphqg.supabase.co';
const knownCodes = new Set([
  'NoSuchBucket','AccessDenied','InvalidJWT','InvalidSignature','InvalidApiKey',
  'invalid_jwt','bad_jwt','not_admin','validation_failed',
  'PGRST301','PGRST302','PGRST303','PGRST205','42501','42703'
]);

function responseCode(body) {
  for (const value of [body?.error_code,body?.code,body?.error]) {
    if (knownCodes.has(value)) return value;
  }
  if (body?.message === 'Bucket not found') return 'NoSuchBucket';
  if (body?.message === 'Invalid API key') return 'InvalidApiKey';
  if (body?.msg === 'user_id must be an UUID' || body?.message === 'user_id must be an UUID') return 'validation_failed';
  return 'unclassified';
}

export async function checkAliasRegistry() {
  if (process.env.VERCEL_ENV !== 'production') return {ready:false,configuration:'outside_production'};
  const db = profileDatabase();
  if (!db || db.url !== allowedOrigin) return {ready:false,configuration:'invalid_project_configuration'};
  const headers = {apikey:db.serviceKey};
  if (!db.serviceKey.startsWith('sb_secret_')) headers.authorization = 'Bearer ' + db.serviceKey;

  async function check(path, kind) {
    try {
      const response = await fetch(allowedOrigin + path,{
        headers,redirect:'error',cache:'no-store',signal:AbortSignal.timeout(6000)
      });
      const status = response.status;
      const body = await response.json().catch(() => null);
      const code = responseCode(body);
      if (kind === 'bucket' && [400,404].includes(status) && code === 'NoSuchBucket') {
        return {ready:true,status,code:'new_bucket'};
      }
      if (!response.ok) return {ready:false,status,code};
      if (kind === 'bucket') return {ready:body?.public === false,status,code:body?.public === false ? 'private' : 'unexpected_bucket'};
      const empty = Array.isArray(body) && body.length === 0;
      return {ready:empty,status,code:empty ? 'zero_rows' : 'unexpected_response'};
    } catch (error) {
      return {ready:false,status:0,code:error?.name === 'TimeoutError' ? 'timeout' : 'connection'};
    }
  }

  const filter = new URLSearchParams({select:'id,username',username:'ilike.registry\\_check',limit:'0'});
  const [profiles,bucket] = await Promise.all([
    check('/rest/v1/profiles?' + filter,'profiles'),
    check('/storage/v1/bucket/skylon-collectible-usernames-v1','bucket')
  ]);
  return {ready:profiles.ready && bucket.ready,profiles,bucket};
}

if (process.argv[1] && import.meta.url === pathToFileURL(process.argv[1]).href) {
  const result = await checkAliasRegistry();
  console.log('Alias registry check',JSON.stringify(result));
  if (process.argv.includes('--strict') && !result.ready) process.exitCode = 1;
}
