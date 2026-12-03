import { cp, mkdir, readFile, rm, writeFile } from 'node:fs/promises';

const root = new URL('../', import.meta.url);
const output = new URL('dist/', root);
const preview = process.env.VERCEL_ENV === 'preview';
const previewUrl = process.env.SKYLON_PREVIEW_SUPABASE_URL;
const previewKey = process.env.SKYLON_PREVIEW_SUPABASE_KEY;
const htmlSupabase = /createClient\('https:\/\/[a-z\d-]+\.supabase\.co', 'sb_publishable_[a-z\d_-]+'\)/i;
const previewDatabase = preview && (previewUrl || previewKey);
if (previewDatabase && (!/^https:\/\/[a-z\d-]+\.supabase\.co$/i.test(previewUrl || '') || !/^sb_publishable_[a-z\d_-]+$/i.test(previewKey || ''))) {
  throw new Error('Preview requires a Supabase HTTPS URL and a public sb_publishable_ key.');
}

await rm(output, {recursive:true,force:true});
await mkdir(output);
for (const path of ['index.html','admin.html','web','legal','lumo.png','mascot.png','season.jpg']) {
  await cp(new URL(path,root),new URL(path,output),{recursive:true});
}
if (previewDatabase) {
  for (const path of ['index.html','admin.html']) {
    const file = new URL(path,output);
    const html = await readFile(file,'utf8');
    if (!htmlSupabase.test(html)) throw new Error(`Supabase client entry missing in ${path}`);
    await writeFile(file,html.replace(htmlSupabase,`createClient(${JSON.stringify(previewUrl)}, ${JSON.stringify(previewKey)})`));
  }
}
