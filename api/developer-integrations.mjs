const headers = {'content-type':'application/json; charset=utf-8','cache-control':'private, no-store','x-content-type-options':'nosniff'};
const reply = (value,status=200) => new Response(JSON.stringify(value),{status,headers});
const bearerPattern = /^Bearer [A-Za-z0-9_-]+\.[A-Za-z0-9_-]+\.[A-Za-z0-9_-]+$/;
const projectPattern = /^https:\/\/[a-z\d-]+\.supabase\.co\/?$/i;

async function requestJson(url, options={}) {
  const response=await fetch(url,{...options,redirect:'error',signal:AbortSignal.timeout(6000)});
  if (!response.ok) throw new Error('upstream');
  return response.json();
}

async function github() {
  const repo=process.env.DEV_WORKSPACE_GITHUB_REPO;
  const token=process.env.DEV_WORKSPACE_GITHUB_TOKEN;
  if (!repo || !token || !/^[\w.-]+\/[\w.-]+$/.test(repo)) return null;
  try {
    const data=await requestJson(`https://api.github.com/repos/${repo}/commits?per_page=8`,{
      headers:{authorization:`Bearer ${token}`,accept:'application/vnd.github+json','x-github-api-version':'2022-11-28','user-agent':'SKYLON-Developer-Workspace'}
    });
    return data.slice(0,8).map(c=>({
      sha:c.sha?.slice(0,9), title:c.commit?.message?.split('\n')[0]?.slice(0,180),
      date:c.commit?.committer?.date, author:c.author?.login || c.commit?.author?.name, url:c.html_url
    }));
  } catch { return {error:true}; }
}

async function vercel() {
  const token=process.env.DEV_WORKSPACE_VERCEL_TOKEN;
  const project=process.env.DEV_WORKSPACE_VERCEL_PROJECT_ID;
  if (!token || !project || !/^prj_[\w-]+$/.test(project)) return null;
  const query=new URLSearchParams({projectId:project,limit:'8'});
  const team=process.env.DEV_WORKSPACE_VERCEL_TEAM_ID;
  if (team && /^team_[\w-]+$/.test(team)) query.set('teamId',team);
  try {
    const {deployments}=await requestJson('https://api.vercel.com/v6/deployments?'+query,{
      headers:{authorization:`Bearer ${token}`,accept:'application/json'}
    });
    return deployments.slice(0,8).map(d=>({
      title:d.meta?.githubCommitMessage?.split('\n')[0]?.slice(0,180),
      sha:d.meta?.githubCommitSha?.slice(0,9), date:d.createdAt || d.created,
      state:d.readyState || d.state, environment:d.target==='production'?'Production':'Preview'
    }));
  } catch { return {error:true}; }
}

export default {
  async fetch(request) {
    if (request.method!=='POST') return new Response(null,{status:405,headers:{...headers,allow:'POST'}});
    const authorization=request.headers.get('authorization') || '';
    if (!bearerPattern.test(authorization) || authorization.length>6000) return reply({error:'auth'},401);
    const origin=request.headers.get('origin');
    if (origin && origin!==new URL(request.url).origin) return reply({error:'origin'},403);
    const staged=process.env.VERCEL_ENV==='preview' && process.env.SKYLON_PREVIEW_SUPABASE_URL;
    const db=staged || process.env.SUPABASE_URL;
    const anon=staged ? process.env.SKYLON_PREVIEW_SUPABASE_KEY : process.env.SUPABASE_ANON_KEY;
    if (!projectPattern.test(db || '') || !anon) return reply({error:'configuration'},503);

    async function check(action) {
      try {
        const response=await fetch(db.replace(/\/$/,'')+'/rest/v1/rpc/skylon_dev_command',{
          method:'POST',headers:{authorization,apikey:anon,'content-type':'application/json'},
          redirect:'error',signal:AbortSignal.timeout(6000),body:JSON.stringify({p_action:action,p_data:{}})
        });
        if (response.status===401 || response.status===403) return 403;
        if (!response.ok) return 503;
        const verdict=await response.json();
        if (verdict?.error==='dev_rate') return 429;
        return verdict?.ok===true ? 200 : 403;
      } catch { return 503; }
    }

    const allowed=await check('integration');
    if (allowed!==200) return reply({error:'access'},allowed);
    const sources=await Promise.all([github(),vercel()]);
    // A provider can take seconds to respond. Recheck access before sending the results.
    const stillAllowed=await check('integration_confirm');
    if (stillAllowed!==200) return reply({error:'access'},stillAllowed);
    return reply({github:sources[0],vercel:sources[1]});
  }
};
