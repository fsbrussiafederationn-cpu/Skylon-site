import assert from 'node:assert/strict';
import test from 'node:test';
import profileColor from '../api/profile-color.mjs';

const id = '00000000-0000-4000-8000-000000000001';
const authorization = 'Bearer fixture.viewer.signature';
const project = 'https://fixture-project.supabase.co';
const visibilityUrl = project + '/rest/v1/rpc/get_public_profile';
const request = () => profileColor.fetch(new Request('https://example.test/api/profile-color?id=' + id, {
  headers:{authorization}
}));

test('Public profile color respects account visibility', async t => {
  const previousEnv = process.env;
  process.env = {...previousEnv, VERCEL_ENV:'production', SUPABASE_URL:project,
    SUPABASE_ANON_KEY:'fixture-public', SUPABASE_SERVICE_ROLE_KEY:'fixture-service',
    SKYLON_PREVIEW_SUPABASE_URL:'', SKYLON_PREVIEW_SUPABASE_KEY:'', SKYLON_PREVIEW_SUPABASE_SERVICE_ROLE_KEY:''};
  t.after(() => { process.env = previousEnv; });

  await t.test('checks visibility as the caller and returns only the approved color', async t => {
    const profile = {id, nickname:'Fixture'};
    const account = {id, email:'fixture@example.test', user_metadata:{skylon_profile_color:'#Ab12Ef', private_note:'fixture'}};
    const calls = t.mock.method(globalThis, 'fetch', async url => Response.json(url === visibilityUrl ? profile : account));
    const response = await request();
    assert.equal(response.status, 200);
    assert.deepEqual(await response.json(), {color:'#ab12ef'});
    assert.match(response.headers.get('cache-control'), /no-store/);
    const [visibility, admin] = calls.mock.calls.map(call => call.arguments);
    assert.equal(calls.mock.callCount(), 2);
    assert.equal(visibility[0], visibilityUrl);
    assert.equal(visibility[1].method, 'POST');
    assert.deepEqual(JSON.parse(visibility[1].body), {uid:id});
    const headers = new Headers(visibility[1].headers);
    assert.equal(headers.get('authorization'), authorization);
    assert.equal(headers.get('apikey'), 'fixture-public');
    assert.equal(admin[0], project + '/auth/v1/admin/users/' + id);
  });

  await t.test('visibility denial and an absent profile stop before the account lookup', async t => {
    for (const [status, body] of [[403, {detail:'fixture'}], [200, null]]) {
      const calls = t.mock.method(globalThis, 'fetch', async () => Response.json(body, {status}));
      const response = await request();
      assert.equal(response.status, status);
      assert.deepEqual(await response.json(), status === 403 ? {} : {color:null});
      assert.deepEqual(calls.mock.calls.map(call => call.arguments[0]), [visibilityUrl]);
      calls.mock.restore();
    }
  });

  await t.test('a project without a public key cannot elevate the visibility check', async t => {
    delete process.env.SUPABASE_ANON_KEY;
    t.after(() => { process.env.SUPABASE_ANON_KEY = 'fixture-public'; });
    const calls = t.mock.method(globalThis, 'fetch', async () => Response.json({}, {status:403}));
    assert.equal((await request()).status, 503);
    assert.equal(calls.mock.callCount(), 0);
  });

  await t.test('invalid metadata or a different account cannot supply a color', async t => {
    for (const [accountId, value] of [[id, 'red'], ['different-account', '#abcdef']]) {
      const account = {id:accountId, user_metadata:{skylon_profile_color:value}};
      const calls = t.mock.method(globalThis, 'fetch', async url =>
        Response.json(url === visibilityUrl ? {id, nickname:'Fixture'} : account));
      const response = await request();
      assert.equal(response.status, 200);
      assert.deepEqual(await response.json(), {color:null});
      calls.mock.restore();
    }
  });

  await t.test('incomplete preview configuration never falls back to production', async t => {
    process.env.VERCEL_ENV = 'preview';
    const calls = t.mock.method(globalThis, 'fetch', async () => Response.json(null));
    const preview = {SKYLON_PREVIEW_SUPABASE_URL:'https://fixture-preview.supabase.co',
      SKYLON_PREVIEW_SUPABASE_KEY:'preview-public', SKYLON_PREVIEW_SUPABASE_SERVICE_ROLE_KEY:'preview-service'};
    for (const missing of Object.keys(preview)) {
      Object.assign(process.env, preview);
      delete process.env[missing];
      const response = await request();
      assert.equal(response.status, 503);
      assert.equal(calls.mock.callCount(), 0);
    }
  });
});
