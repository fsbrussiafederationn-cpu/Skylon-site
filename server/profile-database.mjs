const project = /^https:\/\/[a-z0-9-]+\.supabase\.co\/?$/i;
const productionUrl = 'https://tecqxmhcahupuwxqphqg.supabase.co';
const productionPublicKey = 'sb_publishable_6I_vruE3TLMGPddEdCs1Ww_hjsGfrcS';

export function profileDatabase() {
  const preview = process.env.VERCEL_ENV === 'preview';
  const url = (preview ? process.env.SKYLON_PREVIEW_SUPABASE_URL : process.env.SUPABASE_URL)?.trim().replace(/\/$/, '');
  const serviceKey = (preview ? process.env.SKYLON_PREVIEW_SUPABASE_SERVICE_ROLE_KEY : process.env.SUPABASE_SERVICE_ROLE_KEY)?.trim();
  const publicKey = preview ? process.env.SKYLON_PREVIEW_SUPABASE_KEY : process.env.SUPABASE_ANON_KEY || (url === productionUrl && productionPublicKey);
  if (!project.test(url || '') || !serviceKey || !publicKey || publicKey === serviceKey) return null;
  return {url, serviceKey, publicKey};
}
