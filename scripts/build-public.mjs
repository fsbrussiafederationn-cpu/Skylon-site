import { cp, mkdir, rm } from 'node:fs/promises';

const root = new URL('../', import.meta.url);
const output = new URL('dist/', root);
await rm(output, {recursive:true,force:true});
await mkdir(output);
for (const path of ['index.html','admin.html','web','legal','lumo.png','mascot.png','season.jpg']) {
  await cp(new URL(path,root),new URL(path,output),{recursive:true});
}
